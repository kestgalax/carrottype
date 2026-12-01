import Foundation

enum CleanupEngineError: LocalizedError {
    case modelMissing
    case generationFailed
    case notAppleSilicon
    case helperMissing

    var errorDescription: String? {
        switch self {
        case .modelMissing: return L10n.t("error.cleanup_model_missing")
        case .generationFailed: return L10n.t("error.cleanup_failed")
        case .notAppleSilicon: return L10n.t("error.cleanup_not_silicon")
        case .helperMissing: return L10n.t("error.cleanup_failed")
        }
    }
}

/// Spawns `CarrotTypeCleanupHelper` for Smart/Smart+/Gemma (ADR-009 / ADR-010). No in-process MLX.
actor QwenCleanupEngine: CleanupEngine {
    /// Wall-clock budget for cold load + generate (helper is killed on timeout).
    private static let timeoutNanoseconds: UInt64 = 120_000_000_000
    /// Limited environment for isolated builds; nil keeps the production parent environment.
    private let helperEnvironment: [String: String]?

    init(profile: RuntimeProfile? = nil) {
        helperEnvironment = profile?.helperEnvironment()
    }

    func formatDictation(text: String, mode: CleanupMode, modelDirectory: URL?, rules: DictationRules) async throws -> String {
        // Personal triggers are already tokenized in the host; the helper never needs the pair list.
        try await run(
            text: text, mode: mode.rawValue, modelDirectory: modelDirectory,
            instructions: nil, operation: .dictation,
            rules: rules.normalized.withoutPersonalReplacements
        )
    }

    func cleanup(text: String, mode: CleanupMode, modelDirectory: URL?, instructions: String?) async throws -> String {
        do {
            return try await run(
                text: text, mode: mode.rawValue, modelDirectory: modelDirectory,
                instructions: instructions, operation: .custom, rules: nil
            )
        } catch let failure as DictationModelFailure {
            // Selection transforms retain their existing localised error contract (ADR-012).
            throw failure == .modelUnavailable ? CleanupEngineError.modelMissing : .generationFailed
        }
    }

    /// Selection transform with a structured operation (v4). The specialized package ID is only
    /// sent for an explicit Translate-only choice; general modes keep the previous framing.
    func cleanup(
        text: String,
        mode: String,
        modelDirectory: URL?,
        instructions: String?,
        operation: CleanupOperation,
        targetCode: String?,
        specializedModelID: String?
    ) async throws -> String {
        do {
            return try await run(
                text: text, mode: mode, modelDirectory: modelDirectory,
                instructions: instructions, operation: operation, targetCode: targetCode,
                specializedModelID: specializedModelID, rules: nil
            )
        } catch let failure as DictationModelFailure {
            throw failure == .modelUnavailable ? CleanupEngineError.modelMissing : .generationFailed
        }
    }

    private func run(
        text: String,
        mode: String,
        modelDirectory: URL?,
        instructions: String?,
        operation: CleanupOperation,
        targetCode: String? = nil,
        specializedModelID: String? = nil,
        rules: DictationRules?
    ) async throws -> String {
        if operation == .dictation || operation == .custom {
            if let cleanupMode = CleanupMode(rawValue: mode) {
                switch cleanupMode {
                case .off:
                    return text
                case .light:
                    return TextCleanup.apply(text, mode: .light)
                case .smart, .smartPlus, .gemma:
                    break
                }
            }
        }

        #if arch(arm64)
        guard let modelDirectory else { throw DictationModelFailure.modelUnavailable }
        if specializedModelID == nil {
            guard QwenCleanupPackage.isPackageReady(at: modelDirectory) else {
                throw DictationModelFailure.modelUnavailable
            }
        }
        guard let helperURL = Self.helperExecutableURL() else {
            throw CleanupEngineError.helperMissing
        }

        let request = CleanupHelperRequest(
            text: text,
            mode: mode,
            modelDirectory: modelDirectory.path,
            operation: operation,
            instructions: instructions,
            targetCode: targetCode,
            specializedModelID: specializedModelID,
            dictationRules: rules
        )
        let requestData = try JSONEncoder().encode(request)
        let data: Data
        do {
            data = try await CleanupHelperTransport.run(
                executable: helperURL,
                request: requestData,
                timeout: Double(Self.timeoutNanoseconds) / 1_000_000_000,
                environment: helperEnvironment
            )
        } catch is CancellationError {
            throw CancellationError()
        } catch CleanupHelperTransportError.timedOut {
            throw DictationModelFailure.timedOut
        } catch CleanupHelperTransportError.outputLimit {
            throw DictationModelFailure.contextLimit
        } catch {
            throw CleanupEngineError.generationFailed
        }
        guard let response = try? CleanupHelperResponse.decode(data) else {
            throw CleanupEngineError.generationFailed
        }
        if response.ok, let cleaned = response.text, !cleaned.isEmpty {
            return cleaned
        }
        switch response.error {
        case "modelMissing": throw DictationModelFailure.modelUnavailable
        case "notAppleSilicon": throw CleanupEngineError.notAppleSilicon
        default: throw DictationModelFailure(rawValue: response.error ?? "") ?? .generationFailed
        }
        #else
        throw CleanupEngineError.notAppleSilicon
        #endif
    }

    func unload() async {
        // Helper exits after each request; nothing resident in the host.
    }

    /// Only the nested helper at the fixed path inside this signed app. A sibling executable next
    /// to the host (or a path derived from the environment) is never trusted.
    private static func helperExecutableURL() -> URL? {
        let bundleURL = Bundle.main.bundleURL.resolvingSymlinksInPath().standardizedFileURL
        guard bundleURL.pathExtension == "app" else { return nil }
        let helper = bundleURL
            .appendingPathComponent("Contents", isDirectory: true)
            .appendingPathComponent("MacOS", isDirectory: true)
            .appendingPathComponent("CarrotTypeCleanupHelper", isDirectory: false)
            .standardizedFileURL
        guard FileManager.default.isExecutableFile(atPath: helper.path) else { return nil }
        return helper
    }

}
