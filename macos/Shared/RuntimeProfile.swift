import Foundation

/// Compile-time profile of a CarrotType binary. The app and the nested cleanup helper are built
/// in the same configuration, so a mismatch between the compiled flavor and the signed bundle
/// metadata is always a packaging error and must fail closed.
enum RuntimeBuildConfiguration: String, CaseIterable, Sendable {
    case debug
    case release

    static var compiled: RuntimeBuildConfiguration {
        #if DEBUG
        return .debug
        #else
        return .release
        #endif
    }
}

/// The identity policy selected at process start. It is intentionally explicit instead of a
/// boolean "is test" flag: production, the manually shared Test copy, automated fixtures and the
/// Sparkle staging harness have different privileges.
enum RuntimeFlavor: String, Sendable {
    case production
    case manualTest = "manual-test"
    case fixture
    case updateStaging = "update-staging"

    var isIsolated: Bool { self != .production }
}

/// Pure, testable resolver result. All further services are built only after this succeeds.
enum RuntimeProfileResolution: Sendable {
    case resolved(RuntimeProfile)
    case rejected(RuntimeProfileRejection)
}

enum RuntimeProfileRejection: Error, Equatable, Sendable {
    case missingBundleIdentifier
    case unknownBundleIdentifier(String)
    case buildFlavorMismatch(expected: String, actual: String?)
    case unexpectedMarker(String)
    case debugWithProductionIdentity
    case releaseWithTestIdentity(String)
    case productionMarkedForTest
    case manualTestHasProductionFeed
    case stagingFeedIsNotLoopback
    case unsafeProfileRoot(String)

    var shortReason: String {
        switch self {
        case .missingBundleIdentifier:
            return "bundle identifier is missing"
        case .unknownBundleIdentifier(let id):
            return "unknown bundle identifier \(id)"
        case .buildFlavorMismatch(let expected, let actual):
            return "build flavor mismatch (compiled \(expected), plist \(actual ?? "missing"))"
        case .unexpectedMarker(let marker):
            return "unsupported runtime marker \(marker)"
        case .debugWithProductionIdentity:
            return "Debug build must not use the production identity"
        case .releaseWithTestIdentity(let id):
            return "Release build must not use test identity \(id)"
        case .productionMarkedForTest:
            return "production identity carries a test marker"
        case .manualTestHasProductionFeed:
            return "manual-test bundle still references a production update feed"
        case .stagingFeedIsNotLoopback:
            return "staging bundle must use a loopback update feed"
        case .unsafeProfileRoot(let path):
            return "profile root is a symlink or escapes its parent: \(path)"
        }
    }
}

/// Filesystem and privilege description of one runtime identity. Kept in Shared so the nested
/// helper derives exactly the same jail and cache roots from its enclosing signed app bundle.
struct RuntimeProfile: Equatable, Sendable {
    static let productionBundleID = "app.carrottype.macos"
    static let manualTestBundleID = "app.carrottype.macos.manual-test"
    static let fixtureBundleID = "app.carrottype.macos.update-test"
    static let setupFixtureBundleID = "app.carrottype.macos.setup-test"

    /// Signed metadata key written by XcodeGen per configuration.
    static let buildFlavorInfoKey = "CarrotTypeBuildFlavor"
    /// Optional explicit marker for bundles whose identity alone is ambiguous (staging vs fixture).
    static let runtimeMarkerInfoKey = "CarrotTypeRuntimeProfile"

    let flavor: RuntimeFlavor
    let bundleIdentifier: String
    let displayName: String
    /// Folder name directly under `~/Library/Application Support`.
    let supportDirectoryName: String
    let supportRoot: URL
    let modelsRoot: URL
    let statsFileURL: URL
    /// Fixed Hub cache for isolated profiles. `nil` means the SDK's environment-based default
    /// (production keeps its historical `~/.cache/huggingface/hub` / `HF_HOME` behavior).
    let hubCacheRoot: URL?
    /// Fixed temp directory for isolated profiles. `nil` keeps the system temporary directory.
    let temporaryRoot: URL?
    /// True only for production. Test copies never register system-wide chords.
    let registersGlobalHotkeys: Bool
    let allowsUpdater: Bool
    let allowsLoginItem: Bool
    /// Manual-test may register exactly one explicit probe chord on request.
    let allowsTestHotkey: Bool

    var isManualTest: Bool { flavor == .manualTest }

    /// Exact models root used by the helper path jail.
    var modelsJailRoot: URL { modelsRoot }

    /// Environment handed to the nested helper. Isolated profiles never inherit user HF/cache or
    /// token overrides; production keeps inheriting its parent environment.
    func helperEnvironment(inheriting parent: [String: String] = ProcessInfo.processInfo.environment) -> [String: String]? {
        guard flavor.isIsolated else { return nil }
        var environment: [String: String] = [:]
        environment["HOME"] = parent["HOME"] ?? FileManager.default.homeDirectoryForCurrentUser.path
        environment["PATH"] = parent["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        environment["TMPDIR"] = (temporaryRoot ?? FileManager.default.temporaryDirectory).path
        environment["LANG"] = parent["LANG"] ?? "en_US.UTF-8"
        if let hubCacheRoot {
            environment["HF_HOME"] = hubCacheRoot.deletingLastPathComponent().path
            environment["HF_HUB_CACHE"] = hubCacheRoot.path
            environment["TRANSFORMERS_CACHE"] = hubCacheRoot.path
            environment["HF_HUB_OFFLINE"] = "1"
        }
        return environment
    }

    /// Strip inherited HF endpoints/tokens and pin the local cache before any SDK access.
    /// Called by the helper itself as a second line of defence.
    static func sanitizedProcessEnvironment(
        for profile: RuntimeProfile,
        from parent: [String: String] = ProcessInfo.processInfo.environment
    ) -> [String: String] {
        guard profile.flavor.isIsolated else { return parent }
        var environment = parent.filter { key, _ in
            !key.hasPrefix("HF_") && key != "TRANSFORMERS_CACHE" && key != "XDG_CACHE_HOME"
        }
        environment["TMPDIR"] = (profile.temporaryRoot ?? FileManager.default.temporaryDirectory).path
        if let hubCacheRoot = profile.hubCacheRoot {
            environment["HF_HOME"] = hubCacheRoot.deletingLastPathComponent().path
            environment["HF_HUB_CACHE"] = hubCacheRoot.path
            environment["TRANSFORMERS_CACHE"] = hubCacheRoot.path
            environment["HF_HUB_OFFLINE"] = "1"
        }
        return environment
    }
}

struct RuntimeBaseDirectories: Sendable {
    let applicationSupport: URL
    let caches: URL
    let temporary: URL

    static func user(fileManager: FileManager = .default) -> RuntimeBaseDirectories {
        let applicationSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support", isDirectory: true)
        let caches = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Caches", isDirectory: true)
        return RuntimeBaseDirectories(
            applicationSupport: applicationSupport,
            caches: caches,
            temporary: fileManager.temporaryDirectory
        )
    }
}

enum RuntimeProfileResolver {
    /// Resolve the identity of the host application. Must be the first operation in `App.init`.
    static func resolveApplication(
        bundleIdentifier: String?,
        info: [String: Any],
        buildConfiguration: RuntimeBuildConfiguration = .compiled,
        baseDirectories: RuntimeBaseDirectories = .user(),
        fileManager: FileManager = .default
    ) -> RuntimeProfileResolution {
        guard let bundleIdentifier, !bundleIdentifier.isEmpty else {
            return .rejected(.missingBundleIdentifier)
        }

        let actualFlavor = info[RuntimeProfile.buildFlavorInfoKey] as? String
        guard actualFlavor == buildConfiguration.rawValue else {
            return .rejected(.buildFlavorMismatch(
                expected: buildConfiguration.rawValue,
                actual: actualFlavor
            ))
        }

        let marker = (info[RuntimeProfile.runtimeMarkerInfoKey] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let markerValue = (marker?.isEmpty ?? true) ? nil : marker

        let flavor: RuntimeFlavor
        switch buildConfiguration {
        case .release:
            guard bundleIdentifier == RuntimeProfile.productionBundleID else {
                return .rejected(.releaseWithTestIdentity(bundleIdentifier))
            }
            if let markerValue, markerValue != RuntimeFlavor.production.rawValue {
                return .rejected(.unexpectedMarker(markerValue))
            }
            flavor = .production

        case .debug:
            if bundleIdentifier == RuntimeProfile.productionBundleID {
                return .rejected(.debugWithProductionIdentity)
            }

            if bundleIdentifier == RuntimeProfile.manualTestBundleID {
                switch markerValue {
                case nil, RuntimeFlavor.manualTest.rawValue:
                    break
                case RuntimeFlavor.production.rawValue:
                    return .rejected(.productionMarkedForTest)
                default:
                    return .rejected(.unexpectedMarker(markerValue ?? ""))
                }
                let feed = (info["SUFeedURL"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !feed.isEmpty, !isLoopbackFeed(feed) {
                    return .rejected(.manualTestHasProductionFeed)
                }
                flavor = .manualTest
            } else if isFixtureBundleIdentifier(bundleIdentifier) {
                switch markerValue {
                case nil, RuntimeFlavor.fixture.rawValue:
                    flavor = .fixture
                case RuntimeFlavor.updateStaging.rawValue:
                    let feed = (info["SUFeedURL"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    guard isLoopbackFeed(feed) else { return .rejected(.stagingFeedIsNotLoopback) }
                    flavor = .updateStaging
                case RuntimeFlavor.production.rawValue:
                    return .rejected(.productionMarkedForTest)
                default:
                    return .rejected(.unexpectedMarker(markerValue ?? ""))
                }
            } else {
                return .rejected(.unknownBundleIdentifier(bundleIdentifier))
            }
        }

        let displayName: String
        switch flavor {
        case .manualTest:
            displayName = "CarrotType Test"
        case .production, .fixture, .updateStaging:
            let sanitized = (info["CFBundleDisplayName"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if let sanitized, !sanitized.isEmpty, !sanitized.hasPrefix("$(") {
                displayName = sanitized
            } else {
                displayName = flavor.isIsolated ? "CarrotType Test" : "CarrotType"
            }
        }

        let supportName = supportDirectoryName(for: bundleIdentifier)
        let profile = makeProfile(
            flavor: flavor,
            bundleIdentifier: bundleIdentifier,
            displayName: displayName,
            supportName: supportName,
            baseDirectories: baseDirectories
        )
        if let rejection = unsafeRootRejection(for: profile, fileManager: fileManager) {
            return .rejected(rejection)
        }
        return .resolved(profile)
    }

    /// Resolve the profile from the helper executable's *real* location inside a signed app.
    /// A CLI tool has no host bundle, so `Bundle.main` cannot be trusted here.
    static func resolveHelper(
        executableURL: URL,
        buildConfiguration: RuntimeBuildConfiguration = .compiled,
        baseDirectories: RuntimeBaseDirectories = .user(),
        fileManager: FileManager = .default
    ) -> RuntimeProfileResolution {
        let executable = executableURL.resolvingSymlinksInPath().standardizedFileURL
        guard executable.lastPathComponent == "CarrotTypeCleanupHelper" else {
            return .rejected(.unknownBundleIdentifier(executable.lastPathComponent))
        }
        let macosDirectory = executable.deletingLastPathComponent()
        guard macosDirectory.lastPathComponent == "MacOS" else {
            return .rejected(.unknownBundleIdentifier(executable.lastPathComponent))
        }
        let contentsDirectory = macosDirectory.deletingLastPathComponent()
        guard contentsDirectory.lastPathComponent == "Contents" else {
            return .rejected(.unknownBundleIdentifier(executable.lastPathComponent))
        }
        let appBundle = contentsDirectory.deletingLastPathComponent()
        guard appBundle.pathExtension == "app" else {
            return .rejected(.unknownBundleIdentifier(executable.lastPathComponent))
        }
        let infoURL = contentsDirectory.appendingPathComponent("Info.plist", isDirectory: false)
        guard let data = try? Data(contentsOf: infoURL),
              let propertyList = try? PropertyListSerialization.propertyList(from: data, format: nil),
              let info = propertyList as? [String: Any]
        else {
            return .rejected(.unknownBundleIdentifier("missing app Info.plist"))
        }
        return resolveApplication(
            bundleIdentifier: info["CFBundleIdentifier"] as? String,
            info: info,
            buildConfiguration: buildConfiguration,
            baseDirectories: baseDirectories,
            fileManager: fileManager
        )
    }

    static func isFixtureBundleIdentifier(_ bundleIdentifier: String) -> Bool {
        bundleIdentifier == RuntimeProfile.fixtureBundleID
            || bundleIdentifier == RuntimeProfile.setupFixtureBundleID
            || bundleIdentifier.hasPrefix(RuntimeProfile.fixtureBundleID + ".")
    }

    static func supportDirectoryName(for bundleIdentifier: String) -> String {
        switch bundleIdentifier {
        case RuntimeProfile.productionBundleID:
            return "carrottype"
        case RuntimeProfile.manualTestBundleID:
            return RuntimeProfile.manualTestBundleID
        default:
            let suffix = bundleIdentifier.hasPrefix(RuntimeProfile.productionBundleID + ".")
                ? String(bundleIdentifier.dropFirst(RuntimeProfile.productionBundleID.count + 1))
                : bundleIdentifier
            return "carrottype-" + suffix
        }
    }

    private static func makeProfile(
        flavor: RuntimeFlavor,
        bundleIdentifier: String,
        displayName: String,
        supportName: String,
        baseDirectories: RuntimeBaseDirectories
    ) -> RuntimeProfile {
        let supportRoot = baseDirectories.applicationSupport
            .appendingPathComponent(supportName, isDirectory: true)
        let modelsRoot = supportRoot.appendingPathComponent("models", isDirectory: true)
        let statsFile = supportRoot
            .appendingPathComponent("stats", isDirectory: true)
            .appendingPathComponent("daily.json", isDirectory: false)
        let isolated = flavor.isIsolated
        let cacheBase = baseDirectories.caches.appendingPathComponent(bundleIdentifier, isDirectory: true)
        let temporaryRoot = isolated
            ? cacheBase.appendingPathComponent("tmp", isDirectory: true)
            : nil
        return RuntimeProfile(
            flavor: flavor,
            bundleIdentifier: bundleIdentifier,
            displayName: displayName,
            supportDirectoryName: supportName,
            supportRoot: supportRoot,
            modelsRoot: modelsRoot,
            statsFileURL: statsFile,
            hubCacheRoot: isolated ? cacheBase.appendingPathComponent("huggingface", isDirectory: true) : nil,
            temporaryRoot: temporaryRoot,
            registersGlobalHotkeys: flavor == .production,
            allowsUpdater: flavor == .production || flavor == .updateStaging,
            allowsLoginItem: flavor == .production,
            allowsTestHotkey: flavor == .manualTest
        )
    }

    private static func unsafeRootRejection(
        for profile: RuntimeProfile,
        fileManager: FileManager
    ) -> RuntimeProfileRejection? {
        func isSymlink(_ url: URL) -> Bool {
            guard fileManager.fileExists(atPath: url.path) else { return false }
            return (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true
        }
        for root in [profile.supportRoot, profile.modelsRoot] where isSymlink(root) {
            return .unsafeProfileRoot(root.path)
        }
        let standardizedSupport = profile.supportRoot.standardizedFileURL.path
        let supportParent = profile.supportRoot.deletingLastPathComponent().standardizedFileURL.path
        if standardizedSupport != supportParent + "/" + profile.supportDirectoryName {
            return .unsafeProfileRoot(profile.supportRoot.path)
        }
        return nil
    }

    private static func isLoopbackFeed(_ raw: String) -> Bool {
        guard let url = URL(string: raw), url.scheme == "http" else { return false }
        return url.host == "127.0.0.1" || url.host == "localhost" || url.host == "::1"
    }
}
