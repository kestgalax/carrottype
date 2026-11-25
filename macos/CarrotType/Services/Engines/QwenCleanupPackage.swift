import Foundation
import CryptoKit
import HuggingFace

/// Host-side Hub download + readiness for MLX cleanup packages (Qwen / Gemma; no inference).
enum QwenCleanupPackage {
    #if DEBUG
    /// Test-only seam: delays install validation so a cancellation can be injected exactly at the
    /// validation/Ready boundary. Never set outside checks; production paths leave it at zero.
    nonisolated(unsafe) static var testValidationDelay: TimeInterval = 0
    #endif

    /// Download an MLX Hub snapshot into `directory`.
    /// Readiness markers are **not** written here: the host publishes them in one commit on the main
    /// actor after this call returns, so a cancel that lands after the transfer (for example during
    /// the ~1 GB SHA-256) can never leave `.ready`/`.hub-revision` behind (review R1).
    /// - Parameter revision: Hugging Face git revision (branch, tag, or commit). Prefer catalog `hubRevision`.
    /// - Parameter installValidation: optional integrity check that must pass before the host publishes readiness.
    /// - Parameter onProgress: fraction in `[0, 1]` — same signature / hop style as Parakeet STT.
    static func downloadPackage(
        repoID: String,
        to directory: URL,
        revision: String = "main",
        client: HubClient? = nil,
        onProgress: (@Sendable (Double) -> Void)? = nil,
        installValidation: ((URL) throws -> Void)? = nil
    ) async throws {
        #if arch(arm64)
        guard let id = Repo.ID(rawValue: repoID) else {
            throw CleanupEngineError.modelMissing
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        // Run Hub I/O off the caller's actor (ModelManager is @MainActor). FluidAudio/Parakeet
        // already yields off-main; without this, Hub work on MainActor starves the UI.
        // Forward cancellation to the detached task: otherwise “Cancel” only hides the status while
        // the transfer completes and writes Ready markers behind the UI’s back.
        let pinnedRevision = revision
        // Isolated profiles pass an explicit client pinned to their own cache and with no user
        // token; production keeps HubClient.default (environment-based) behavior.
        let hubClient = client ?? HubClient.default
        let downloadTask = Task.detached {
            try await hubClient.downloadSnapshot(
                of: id,
                to: directory,
                revision: pinnedRevision,
                progressHandler: { progress in
                    // Hub handler is @MainActor sync (like FluidAudio); forward like Parakeet.
                    onProgress?(Self.fraction(from: progress))
                }
            )
        }
        do {
            _ = try await withTaskCancellationHandler {
                try await downloadTask.value
            } onCancel: {
                downloadTask.cancel()
            }
        } catch {
            // URLSession/Xet surfaces cancellation as NSURLError -999; normalize it so the host’s
            // cancel path reports “not downloaded” instead of a generic failure.
            if Task.isCancelled || (error as? URLError)?.code == .cancelled {
                throw CancellationError()
            }
            throw error
        }
        // Never publish readiness for a cancelled run; a partial snapshot stays unresumed until the
        // next explicit Retry, which the Hub client resumes from its incomplete blob.
        try Task.checkCancellation()

        onProgress?(1)
        try installValidation?(directory)
        // The commit itself happens in ModelManager on the main actor, serialized with Cancel.
        #else
        throw CleanupEngineError.notAppleSilicon
        #endif
    }

    /// Single readiness commit for an MLX package: writes `.ready`, then `.hub-revision` as the last
    /// marker. Only call after a successful, non-cancelled download+validation.
    static func publishReady(at directory: URL, revision: String) throws {
        let marker = ModelPackageLayout.readyMarker(in: directory)
        try Data().write(to: marker, options: .atomic)
        let revisionMarker = ModelPackageLayout.hubRevisionMarker(in: directory)
        try Data(revision.utf8).write(to: revisionMarker, options: .atomic)
    }

    /// Remove readiness markers written by this package only (cancel/rollback); weights stay for retry.
    static func removeReadinessMarkers(at directory: URL) {
        try? FileManager.default.removeItem(at: ModelPackageLayout.readyMarker(in: directory))
        try? FileManager.default.removeItem(at: ModelPackageLayout.hubRevisionMarker(in: directory))
    }

    /// - Parameter expectedRevision: when set (catalog `hubRevision`), require matching `.hub-revision` marker.
    static func isPackageReady(at directory: URL, expectedRevision: String? = nil) -> Bool {
        let config = directory.appendingPathComponent("config.json")
        guard FileManager.default.fileExists(atPath: config.path) else { return false }
        let contents = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        let hasWeights = contents.contains { $0.hasSuffix(".safetensors") || $0 == "model.safetensors.index.json" }
        guard hasWeights else { return false }

        guard let expected = expectedRevision?.trimmingCharacters(in: .whitespacesAndNewlines),
              !expected.isEmpty
        else {
            return true
        }
        let markerURL = ModelPackageLayout.hubRevisionMarker(in: directory)
        guard let data = try? Data(contentsOf: markerURL),
              let actual = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
              !actual.isEmpty
        else {
            return false
        }
        return actual.caseInsensitiveCompare(expected) == .orderedSame
    }

    // MARK: - Translate-only package (ADR-012 amendment)

    enum TranslationPackageError: Error, LocalizedError {
        case missingFile(String)
        case unsafeFile(String)
        case unexpectedConfig
        case unexpectedQuantization
        case shardMismatch(String)
        case weightSize(expected: Int64, actual: Int64)
        case weightDigest

        var errorDescription: String? {
            switch self {
            case .missingFile(let name): return "Translator package is missing \(name)."
            case .unsafeFile(let name): return "Translator file \(name) is a symlink or escapes the package."
            case .unexpectedConfig: return "Translator package config is not the pinned model."
            case .unexpectedQuantization: return "Translator package is not 4-bit affine/group 64."
            case .shardMismatch(let name): return "Translator package shard \(name) is incomplete."
            case .weightSize(let expected, let actual):
                return "Translator weights are \(actual) bytes, expected \(expected)."
            case .weightDigest: return "Translator weights SHA-256 does not match the pinned digest."
            }
        }
    }

    /// Structural check used on relaunch: revision marker, required files and shard sizes.
    /// Never re-hashes 1 GB on the UI thread.
    static func isTranslationPackageReady(
        at directory: URL,
        expectedRevision: String,
        expectedWeightBytes: Int64? = nil
    ) -> Bool {
        // `.ready` + pinned `.hub-revision` are both required: the host writes them together in one
        // main-actor commit, so a cancel before the commit can never look installed.
        guard FileManager.default.fileExists(atPath: ModelPackageLayout.readyMarker(in: directory).path) else {
            return false
        }
        guard isPackageReady(at: directory, expectedRevision: expectedRevision) else { return false }
        return (try? validateTranslationStructure(at: directory, expectedWeightBytes: expectedWeightBytes)) != nil
    }

    /// Full install-time validation: structure + exact weight size + optional SHA-256.
    /// Call before writing `.ready` / `.hub-revision` so a partial snapshot never becomes Ready.
    static func validateTranslationPackage(
        at directory: URL,
        expectedWeightBytes: Int64?,
        expectedSHA256: String?
    ) throws {
        #if DEBUG
        if testValidationDelay > 0 { Thread.sleep(forTimeInterval: testValidationDelay) }
        #endif
        try Task.checkCancellation()
        try validateTranslationStructure(at: directory, expectedWeightBytes: expectedWeightBytes)
        if let expectedSHA256, !expectedSHA256.isEmpty {
            let weightURL = directory.appendingPathComponent(HyTranslationModel.weightFileName)
            guard try sha256Hex(ofFileAt: weightURL)
                .caseInsensitiveCompare(expectedSHA256) == .orderedSame
            else { throw TranslationPackageError.weightDigest }
        }
    }

    private static func validateTranslationStructure(
        at directory: URL,
        expectedWeightBytes: Int64?
    ) throws {
        let fm = FileManager.default
        for name in HyTranslationModel.requiredFileNames {
            let url = directory.appendingPathComponent(name)
            guard fm.fileExists(atPath: url.path) else { throw TranslationPackageError.missingFile(name) }
            guard ModelPackageFilePolicy.isRegularFileInsidePackage(url, packageDirectory: directory) else {
                throw TranslationPackageError.unsafeFile(name)
            }
        }

        let configURL = directory.appendingPathComponent("config.json")
        guard let configData = try? Data(contentsOf: configURL),
              let config = (try? JSONSerialization.jsonObject(with: configData)) as? [String: Any]
        else { throw TranslationPackageError.unexpectedConfig }
        guard config["model_type"] as? String == "hunyuan_v1_dense" else {
            throw TranslationPackageError.unexpectedConfig
        }
        let quantization = (config["quantization"] as? [String: Any])
            ?? (config["quantization_config"] as? [String: Any])
        guard quantization?["bits"] as? Int == 4,
              quantization?["group_size"] as? Int == 64,
              quantization?["mode"] as? String == "affine"
        else { throw TranslationPackageError.unexpectedQuantization }

        let indexURL = directory.appendingPathComponent("model.safetensors.index.json")
        guard let indexData = try? Data(contentsOf: indexURL),
              let index = (try? JSONSerialization.jsonObject(with: indexData)) as? [String: Any],
              let weightMap = index["weight_map"] as? [String: String]
        else { throw TranslationPackageError.missingFile("model.safetensors.index.json") }
        let shards = Set(weightMap.values)
        guard !shards.isEmpty else { throw TranslationPackageError.shardMismatch("model.safetensors") }

        var total: Int64 = 0
        for shard in shards {
            let url = directory.appendingPathComponent(shard)
            guard ModelPackageFilePolicy.isRegularFileInsidePackage(url, packageDirectory: directory),
                  let attributes = try? fm.attributesOfItem(atPath: url.path),
                  let size = (attributes[.size] as? NSNumber)?.int64Value,
                  size > 0
            else { throw TranslationPackageError.shardMismatch(shard) }
            total += size
        }
        if let expected = expectedWeightBytes, total != expected {
            throw TranslationPackageError.weightSize(expected: expected, actual: total)
        }
    }

    /// Streaming SHA-256 (1 MB chunks) so a 1 GB shard does not become a single allocation.
    /// Cooperative: a cancel during the hash aborts before readiness can be published.
    static func sha256Hex(ofFileAt url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            try Task.checkCancellation()
            hasher.update(data: chunk)
        }
        try Task.checkCancellation()
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func fraction(from progress: Progress) -> Double {
        let raw = progress.fractionCompleted
        if raw.isFinite, raw > 0 {
            return min(max(raw, 0), 1)
        }
        let total = progress.totalUnitCount
        let completed = progress.completedUnitCount
        if total > 0, completed > 0 {
            return min(max(Double(completed) / Double(total), 0), 1)
        }
        if raw.isFinite {
            return min(max(raw, 0), 1)
        }
        return 0
    }
}
