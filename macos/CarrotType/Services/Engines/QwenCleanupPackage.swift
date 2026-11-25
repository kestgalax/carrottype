import Foundation
import CryptoKit
import HuggingFace

/// Immutable progress sample for one MLX download attempt.
///
/// The Hub's aggregate `Progress` is kept as one estimate, but it is not the only source: the
/// attempt also reads the bytes of its own `URLSession` download tasks. An immutable sample crosses
/// actor boundaries so the UI never observes a half-mutated `Progress`.
struct MLXDownloadSample: Sendable, Equatable {
    /// Aggregate Hub fraction (the parent `Progress` weighs its child file progresses).
    var hubFraction: Double?
    /// Byte total advertised by the Hub snapshot (sum of tree entry sizes), when byte-sized.
    var snapshotTotalBytes: Int64?
    /// Lower bound of bytes received by this attempt, from its own download tasks.
    var receivedBytes: Int64
    /// Download tasks of this repo/revision currently running.
    var activeDownloadCount: Int
    /// Whether `receivedBytes` grew since the previous sample of this attempt.
    var didGrow: Bool
}

/// Transfer/verification boundary of one MLX package attempt.
enum MLXDownloadPhase: Sendable, Equatable {
    case transferring
    case verifying
}

/// Lock-protected copy of the Hub progress callback values.
///
/// `Progress.fractionCompleted` and `totalUnitCount` are read on the Hub's main-actor callback and
/// copied immediately: the `Progress` object keeps mutating after the callback returns.
private final class HubProgressBox: @unchecked Sendable {
    private let lock = NSLock()
    private var fraction: Double?
    private var totalBytes: Int64?

    func update(_ progress: Progress) {
        let raw = progress.fractionCompleted
        let total = progress.totalUnitCount
        lock.lock()
        if raw.isFinite {
            fraction = min(max(raw, 0), 1)
        }
        // The Hub builds the parent with byte weights (one byte for unknown entries). A total of
        // 0/1 carries no usable denominator.
        if total > 1 {
            totalBytes = total
        }
        lock.unlock()
    }

    func read() -> (fraction: Double?, totalBytes: Int64?) {
        lock.lock()
        defer { lock.unlock() }
        return (fraction, totalBytes)
    }
}

/// Samples the download tasks that belong to one attempt's own `URLSession`.
///
/// This is the public-Foundation counter used instead of guessing from the on-disk cache: a
/// `URLSessionDownloadTask` writes into a temporary file until it finishes, so on-disk bytes stay
/// at zero for the whole body on a fresh cache.
actor SnapshotDownloadTaskSampler {
    private let session: URLSession
    private let repoID: String
    private let revision: String
    /// Sizes of files with a verified same-revision marker, keyed by repo path.
    private let verifiedFiles: [String: Int64]
    /// Per-file maxima within this attempt. A task may disappear from `allTasks` after finishing,
    /// so the maximum is retained; a retried path never moves the counter backwards.
    private var maxima: [String: Int64] = [:]
    private var previousBytes: Int64 = 0

    init(
        session: URLSession,
        repoID: String,
        revision: String,
        verifiedFiles: [String: Int64] = [:]
    ) {
        self.session = session
        self.repoID = repoID
        self.revision = revision
        self.verifiedFiles = verifiedFiles
    }

    func sample() async -> (bytes: Int64, active: Int, didGrow: Bool) {
        let tasks = await session.allTasks
        var perFile: [String: Int64] = [:]
        var active = 0
        for task in tasks {
            guard let download = task as? URLSessionDownloadTask,
                  let path = Self.repoPath(
                    from: download.originalRequest?.url,
                    repoID: repoID,
                    revision: revision
                  ),
                  let response = download.response as? HTTPURLResponse,
                  let transferred = Self.transferredBytes(
                    statusCode: response.statusCode,
                    contentRange: response.value(forHTTPHeaderField: "Content-Range"),
                    countOfBytesReceived: download.countOfBytesReceived,
                    countOfBytesExpectedToReceive: download.countOfBytesExpectedToReceive
                  )
            else { continue }
            if download.state == .running {
                active += 1
            }
            perFile[path] = max(perFile[path] ?? 0, transferred)
        }
        for (path, bytes) in perFile {
            maxima[path] = max(maxima[path] ?? 0, bytes)
        }
        var union = maxima
        for (path, bytes) in verifiedFiles {
            union[path] = max(union[path] ?? 0, bytes)
        }
        let total = union.values.reduce(Int64(0), +)
        let didGrow = total > previousBytes
        previousBytes = total
        return (total, active, didGrow)
    }

    /// Repo-relative path of a Hub `resolve` request, before any cross-host CDN redirect.
    /// `originalRequest` keeps the Hub URL; `currentRequest` may already point at the CDN.
    nonisolated static func repoPath(
        from url: URL?,
        repoID: String,
        revision: String
    ) -> String? {
        guard let url else { return nil }
        let marker = "/\(repoID)/resolve/\(revision)/"
        guard let range = url.path.range(of: marker) else { return nil }
        let path = String(url.path[range.upperBound...])
        return path.isEmpty ? nil : path
    }

    /// Bytes transferred for one download task, or nil when it cannot be attributed to this attempt.
    ///
    /// A 206 offset is applied only when the server confirms it with `Content-Range`; a 206 without
    /// that header counts from zero instead of guessing. HEAD and error responses never count.
    nonisolated static func transferredBytes(
        statusCode: Int,
        contentRange: String?,
        countOfBytesReceived: Int64,
        countOfBytesExpectedToReceive: Int64
    ) -> Int64? {
        guard statusCode == 200 || statusCode == 206, countOfBytesReceived >= 0 else {
            return nil
        }
        var headerTotal: Int64?
        let offset: Int64
        if statusCode == 206,
           let contentRange,
           let parsed = parseContentRange(contentRange) {
            offset = parsed.start
            headerTotal = parsed.total
        } else {
            offset = 0
        }
        var bytes = offset + countOfBytesReceived
        if countOfBytesExpectedToReceive > 0 {
            let expectedTotal = offset + countOfBytesExpectedToReceive
            let limit = headerTotal.map { min($0, expectedTotal) } ?? expectedTotal
            bytes = min(bytes, limit)
        } else if let headerTotal {
            bytes = min(bytes, headerTotal)
        }
        return max(0, bytes)
    }

    nonisolated static func parseContentRange(_ value: String) -> (start: Int64, total: Int64?)? {
        // "bytes 500-999/1000" or "bytes 500-999/*"
        let parts = value.split(separator: " ")
        guard parts.count == 2, parts[0].lowercased() == "bytes" else { return nil }
        let rangeAndTotal = parts[1].split(separator: "/", maxSplits: 1)
        guard rangeAndTotal.count == 2 else { return nil }
        let bounds = rangeAndTotal[0].split(separator: "-", maxSplits: 1)
        guard bounds.count == 2, let start = Int64(bounds[0]) else { return nil }
        let total = rangeAndTotal[1] == "*" ? nil : Int64(rangeAndTotal[1])
        return (start, total)
    }
}

/// One Hub download attempt: a dedicated foreground session, the Hub client built on it, and the
/// sampler that reads that session's own tasks.
///
/// The construction seam is deliberate: branch `debug-profile-isolation` (#9) passes a client that
/// owns the profile's host/credentials/cache, while this class keeps one session per attempt.
final class MLXDownloadAttempt: @unchecked Sendable {
    let repoID: String
    let session: URLSession
    let client: HubClient
    let sampler: SnapshotDownloadTaskSampler
    /// Bytes of files proven to belong to the same revision by `.hub-revision`. A cancelled
    /// attempt removes that marker, so unverified partial weights never become a fallback.
    let verifiedBytes: Int64
    private let hubProgress = HubProgressBox()
    private let finishLock = NSLock()
    private var finished = false

    init(
        repoID: String,
        session: URLSession,
        client: HubClient,
        sampler: SnapshotDownloadTaskSampler,
        verifiedBytes: Int64
    ) {
        self.repoID = repoID
        self.session = session
        self.client = client
        self.sampler = sampler
        self.verifiedBytes = verifiedBytes
    }

    func recordHubProgress(_ progress: Progress) {
        hubProgress.update(progress)
    }

    func sample() async -> MLXDownloadSample {
        let taskSample = await sampler.sample()
        let hub = hubProgress.read()
        return MLXDownloadSample(
            hubFraction: hub.fraction,
            snapshotTotalBytes: hub.totalBytes,
            receivedBytes: taskSample.bytes,
            activeDownloadCount: taskSample.active,
            didGrow: taskSample.didGrow
        )
    }

    /// Ends the attempt exactly once: cancel drops in-flight URLSession tasks; a normal finish only
    /// lets them complete and then invalidates the session.
    func finish(cancel: Bool) {
        finishLock.lock()
        defer { finishLock.unlock() }
        guard !finished else { return }
        finished = true
        if cancel {
            session.invalidateAndCancel()
        } else {
            session.finishTasksAndInvalidate()
        }
    }
}

/// Host-side Hub download + readiness for MLX cleanup packages (Qwen / Gemma; no inference).
enum QwenCleanupPackage {
    #if DEBUG
    /// Test-only seam: delays install validation so a cancellation can be injected exactly at the
    /// validation/Ready boundary. Never set outside checks; production paths leave it at zero.
    nonisolated(unsafe) static var testValidationDelay: TimeInterval = 0
    #endif

    /// Builds one download attempt with its own foreground session.
    ///
    /// `clientFactory` is the constructor seam kept for branch `debug-profile-isolation` (#9): the
    /// profile branch returns a client whose host/credentials/cache belong to the selected profile.
    /// Until that integration, the default preserves `HubClient.default` behavior (auto-detected
    /// host/token, default HF cache, no custom user agent) on a fresh per-attempt session.
    static func makeDownloadAttempt(
        repoID: String,
        revision: String,
        directory: URL,
        clientFactory: (@Sendable (URLSession) -> HubClient)? = nil
    ) -> MLXDownloadAttempt {
        let session = URLSession(configuration: .default)
        let client = clientFactory?(session)
            ?? HubClient(session: session, userAgent: nil, cache: .default)
        let verified = verifiedSameRevisionFileSizes(at: directory, revision: revision)
        let sampler = SnapshotDownloadTaskSampler(
            session: session,
            repoID: repoID,
            revision: revision,
            verifiedFiles: verified
        )
        return MLXDownloadAttempt(
            repoID: repoID,
            session: session,
            client: client,
            sampler: sampler,
            verifiedBytes: verified.values.reduce(Int64(0), +)
        )
    }

    /// Sizes of files already present in `directory`, only when `.hub-revision` proves that they
    /// belong to the requested revision. Cancel removes that marker, so unfinished weights are
    /// never counted as verified progress; a partial transfer is not promised for reuse.
    static func verifiedSameRevisionFileSizes(
        at directory: URL,
        revision: String
    ) -> [String: Int64] {
        let marker = ModelPackageLayout.hubRevisionMarker(in: directory)
        guard let data = try? Data(contentsOf: marker),
              let actual = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
              actual.caseInsensitiveCompare(revision) == .orderedSame
        else { return [:] }
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: directory,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else { return [:] }
        var sizes: [String: Int64] = [:]
        for case let url as URL in enumerator {
            guard let values = try? url.resourceValues(
                forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey]
            ), values.isSymbolicLink != true,
               values.isRegularFile == true,
               let size = values.fileSize
            else { continue }
            let relative = url.path.hasPrefix(directory.path + "/")
                ? String(url.path.dropFirst(directory.path.count + 1))
                : url.lastPathComponent
            sizes[relative] = Int64(size)
        }
        return sizes
    }

    /// Download an MLX Hub snapshot into `directory` using `attempt`'s session.
    /// Readiness markers are **not** written here: the host publishes them in one commit on the main
    /// actor after this call returns, so a cancel that lands after the transfer (for example during
    /// the ~1 GB SHA-256) can never leave `.ready`/`.hub-revision` behind (review R1).
    ///
    /// The transfer phase is closed before `installValidation` runs. Progress callbacks after that
    /// point belong to verification, never to the transfer.
    /// - Parameter revision: Hugging Face git revision (branch, tag, or commit). Prefer catalog `hubRevision`.
    /// - Parameter installValidation: optional integrity check that must pass before the host publishes readiness.
    /// - Parameter onPhase: transfer → verifying boundary, delivered before the SHA/validation phase.
    static func downloadPackage(
        attempt: MLXDownloadAttempt,
        to directory: URL,
        revision: String = "main",
        installValidation: ((URL) throws -> Void)? = nil,
        onPhase: (@Sendable (MLXDownloadPhase) -> Void)? = nil
    ) async throws {
        #if arch(arm64)
        guard let id = Repo.ID(rawValue: attempt.repoID) else {
            throw CleanupEngineError.modelMissing
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        onPhase?(.transferring)

        // Run Hub I/O off the caller's actor (ModelManager is @MainActor). FluidAudio/Parakeet
        // already yields off-main; without this, Hub work on MainActor starves the UI.
        // Forward cancellation to the detached task and drop its URLSession tasks: otherwise
        // “Cancel” only hides the status while the transfer completes behind the UI’s back.
        let pinnedRevision = revision
        let downloadTask = Task.detached {
            try await attempt.client.downloadSnapshot(
                of: id,
                to: directory,
                revision: pinnedRevision,
                progressHandler: { progress in
                    // Hub handler is @MainActor; copy immutable values immediately.
                    attempt.recordHubProgress(progress)
                }
            )
        }
        do {
            _ = try await withTaskCancellationHandler {
                try await downloadTask.value
            } onCancel: {
                downloadTask.cancel()
                attempt.finish(cancel: true)
            }
        } catch {
            // URLSession/Xet surfaces cancellation as NSURLError -999; normalize it so the host’s
            // cancel path reports “not downloaded” instead of a generic failure.
            if Task.isCancelled || (error as? URLError)?.code == .cancelled {
                throw CancellationError()
            }
            throw error
        }
        defer { attempt.finish(cancel: Task.isCancelled) }
        // Never publish readiness for a cancelled run. A partial snapshot is left as-is: the next
        // explicit Retry starts a new attempt and no reuse of unfinished weights is promised.
        try Task.checkCancellation()

        // Close the byte-transfer phase before hashing/validation. Late transfer samples are ignored
        // by the host because it only accepts them in the downloading state.
        onPhase?(.verifying)
        try installValidation?(directory)
        try Task.checkCancellation()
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

}
