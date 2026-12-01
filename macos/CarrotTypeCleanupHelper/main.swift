import Foundation

/// CLI entry: one JSON request on stdin → one JSON response on stdout → exit (ADR-009).

func emit(_ response: CleanupHelperResponse) {
    let encoder = JSONEncoder()
    guard let data = try? encoder.encode(response) else {
        FileHandle.standardOutput.write(
            Data(#"{"v":1,"ok":false,"error":"invalidRequest"}"#.utf8)
        )
        return
    }
    FileHandle.standardOutput.write(data)
    FileHandle.standardOutput.write(Data("\n".utf8))
}

func failInvalid() -> Never {
    emit(.failure("invalidRequest"))
    exit(2)
}

/// Profile of the app bundle that contains this helper. Derived independently from the real
/// executable path, never from stdin or environment. Any mismatch exits before model access.
let executableURL = URL(fileURLWithPath: CommandLine.arguments.first ?? Bundle.main.executableURL?.path ?? "")
let helperProfileResolution = RuntimeProfileResolver.resolveHelper(executableURL: executableURL)
let helperProfile: RuntimeProfile
switch helperProfileResolution {
case .resolved(let profile):
    helperProfile = profile
case .rejected(let rejection):
    emit(.failure("runtimeProfileRejected"))
    FileHandle.standardError.write(Data("CarrotTypeCleanupHelper profile rejected: \(rejection.shortReason)\n".utf8))
    exit(78)
}

/// Pin the isolated Hub cache and drop inherited user overrides before any SDK access.
if helperProfile.flavor.isIsolated {
    for key in ProcessInfo.processInfo.environment.keys
    where key.hasPrefix("HF_") || key == "TRANSFORMERS_CACHE" || key == "XDG_CACHE_HOME" {
        unsetenv(key)
    }
    if let cache = helperProfile.hubCacheRoot {
        setenv("HF_HOME", cache.deletingLastPathComponent().path, 1)
        setenv("HF_HUB_CACHE", cache.path, 1)
        setenv("TRANSFORMERS_CACHE", cache.path, 1)
        setenv("HF_HUB_OFFLINE", "1", 1)
    }
    if let temporary = helperProfile.temporaryRoot {
        setenv("TMPDIR", temporary.path, 1)
    }
}

/// Same layout as `ModelManager.modelsRoot` for this profile (ADR-015 path jail).
func allowedModelsRoot() -> URL { helperProfile.modelsJailRoot }

/// True if `candidate` is the models root or a subdirectory (symlink-resolved, `/`-boundary safe).
func isAllowedModelDirectory(_ candidate: URL) -> Bool {
    let rootPath = allowedModelsRoot().resolvingSymlinksInPath().standardizedFileURL.path
    let candPath = candidate.resolvingSymlinksInPath().standardizedFileURL.path
    if candPath == rootPath { return true }
    let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
    return candPath.hasPrefix(prefix)
}

/// The Translate-only package must be exactly `<modelsRoot>/<packageID>` with the pinned revision.
func isPinnedTranslationDirectory(_ candidate: URL) -> Bool {
    let expected = allowedModelsRoot()
        .appendingPathComponent(HyTranslationModel.packageID, isDirectory: true)
        .resolvingSymlinksInPath().standardizedFileURL.path
    let candPath = candidate.resolvingSymlinksInPath().standardizedFileURL.path
    guard candPath == expected else { return false }
    let marker = candidate.appendingPathComponent(HyTranslationModel.revisionMarkerName)
    guard let data = try? Data(contentsOf: marker),
          let actual = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
    else { return false }
    guard actual.caseInsensitiveCompare(HyTranslationModel.revision) == .orderedSame else { return false }
    // No hashing at request time, but a truncated shard or an escaping file symlink must never
    // reach the loader (ADR-015 file-level confinement).
    let weight = candidate.appendingPathComponent(HyTranslationModel.weightFileName)
    guard let attributes = try? FileManager.default.attributesOfItem(atPath: weight.path),
          let size = (attributes[.size] as? NSNumber)?.int64Value,
          size == HyTranslationModel.weightByteCount
    else { return false }
    for name in HyTranslationModel.requiredFileNames {
        let url = candidate.appendingPathComponent(name)
        if !FileManager.default.fileExists(atPath: url.path) { return false }
        if !ModelPackageFilePolicy.isRegularFileInsidePackage(url, packageDirectory: candidate) {
            return false
        }
    }
    return true
}

let data = FileHandle.standardInput.readDataToEndOfFile()
guard !data.isEmpty else { failInvalid() }

let request: CleanupHelperRequest
do {
    request = try JSONDecoder().decode(CleanupHelperRequest.self, from: data)
} catch {
    failInvalid()
}

guard request.v == CleanupHelperProtocol.version else { failInvalid() }

let generalModes = ["smart", "smartPlus", "gemma"]
let hasInstructions = request.instructions?.isEmpty == false
let specialized = request.specializedModelID?.trimmingCharacters(in: .whitespacesAndNewlines)
let hasSpecialized = !(specialized?.isEmpty ?? true)

// Personal replacement pairs stay in the host; the helper must never receive them.
guard (request.dictationRules?.customRules.count ?? 0) <= DictationRules.customLimit,
      (request.dictationRules?.removedWords.count ?? 0) <= 500,
      request.dictationRules?.replacements.isEmpty != false
else { failInvalid() }

switch request.operation {
case .dictation:
    guard !hasSpecialized,
          request.targetCode == nil,
          generalModes.contains(request.mode),
          !hasInstructions
    else { failInvalid() }
case .custom:
    guard !hasSpecialized,
          request.targetCode == nil,
          generalModes.contains(request.mode),
          hasInstructions,
          request.dictationRules == nil
    else { failInvalid() }
case .translate:
    guard request.dictationRules == nil else { failInvalid() }
    if hasSpecialized {
        guard specialized == HyTranslationModel.packageID,
              request.mode == HyTranslationModel.packageID,
              !hasInstructions,
              let target = request.targetCode,
              HyTranslationModel.isAllowedTarget(target)
        else { failInvalid() }
    } else {
        guard generalModes.contains(request.mode),
              hasInstructions,
              request.targetCode == nil
        else { failInvalid() }
    }
}

let directory = URL(fileURLWithPath: request.modelDirectory, isDirectory: true)
guard isAllowedModelDirectory(directory) else {
    emit(.failure("modelPathRejected"))
    exit(0)
}
if hasSpecialized {
    guard isPinnedTranslationDirectory(directory) else {
        emit(.failure("modelPathRejected"))
        exit(0)
    }
}
guard FileManager.default.fileExists(atPath: directory.appendingPathComponent("config.json").path) else {
    emit(.failure("modelMissing"))
    exit(0)
}

#if arch(arm64)
do {
    let text = try await QwenCleanupCore.cleanup(
        text: request.text,
        modelDirectory: directory,
        mode: request.mode,
        operation: request.operation,
        instructions: request.instructions,
        targetCode: request.targetCode,
        rules: request.dictationRules
    )
    emit(.success(text))
    exit(0)
} catch let failure as DictationModelFailure {
    emit(.failure(failure.rawValue))
    exit(0)
} catch {
    emit(.failure("generationFailed"))
    exit(0)
}
#else
emit(.failure("notAppleSilicon"))
exit(0)
#endif
