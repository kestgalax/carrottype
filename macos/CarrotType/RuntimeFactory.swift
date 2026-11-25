import Foundation
import HuggingFace

/// The single startup factory. It is the only place where profile-specific service
/// implementations are chosen, so "no updater / no login item / no global hotkeys" is a
/// property of construction rather than a later guard.
@MainActor
enum AppRuntimeFactory {
    static func makeState(profile: RuntimeProfile, defaults overrideDefaults: UserDefaults? = nil) -> AppState {
        // The signed bundle has a distinct identifier per profile, so its standard defaults
        // domain is already isolated. One instance is passed to every service that reads or
        // writes preferences. The probe may inject a temporary suite (never a production run).
        let defaults = overrideDefaults ?? UserDefaults.standard

        let hubCache: HubCache
        let hubClientFactory: (@Sendable (URLSession) -> HubClient)?
        if let cacheRoot = profile.hubCacheRoot {
            let cache = HubCache(cacheDirectory: cacheRoot)
            hubCache = cache
            // Each attempt builds its own session; this factory pins that client to the profile
            // cache and an explicit public host with no user token or endpoint override.
            hubClientFactory = { session in
                HubClient(
                    session: session,
                    host: HubClient.defaultHost,
                    userAgent: nil,
                    bearerToken: nil,
                    cache: cache
                )
            }
        } else {
            hubCache = .default
            hubClientFactory = nil
        }

        let modelManager = ModelManager(
            modelsRoot: profile.modelsRoot,
            defaults: defaults,
            hubCache: hubCache,
            hubClientFactory: hubClientFactory
        )
        let permissions = PermissionService(defaults: defaults)
        let hotkey = HotkeyService(
            defaults: defaults,
            registersGlobalHotkeys: profile.registersGlobalHotkeys,
            allowsTestHotkey: profile.allowsTestHotkey
        )
        let audioInput = AudioInputService(defaults: defaults)
        let usageStats = UsageStatsStore(fileURL: profile.statsFileURL)
        let updates = AppUpdateService(enabled: profile.allowsUpdater, defaults: defaults)
        let login = LaunchAtLoginService(enabled: profile.allowsLoginItem)

        return AppState(
            modelManager: modelManager,
            permissions: permissions,
            hotkey: hotkey,
            audioInput: audioInput,
            usageStats: usageStats,
            defaults: defaults,
            updates: updates,
            launchAtLogin: login,
            profile: profile,
            mediaTemporaryDirectory: profile.temporaryRoot
        )
    }
}

/// Early diagnostic entry point in the *same* executable. It uses the real resolver and the
/// real service factory, creates no UI observers, and exits before SwiftUI's scene is built.
@MainActor
enum RuntimeProbe {
    /// `profile` resolves only (safe for the production identity); `factory` also constructs the
    /// real service graph. `1` is kept as an alias for `factory`.
    static var mode: String? {
        ProcessInfo.processInfo.environment["CARROTTYPE_RUNTIME_PROBE"]
    }

    static var isRequested: Bool { mode != nil }

    static func run(profile: RuntimeProfile) -> Never {
        let probeMode = mode == "profile" ? "profile" : "factory"
        var factoryState: AppState?
        var probeDefaultsDomain = profile.bundleIdentifier
        if probeMode == "factory" {
            let suite = ProcessInfo.processInfo.environment["CARROTTYPE_RUNTIME_PROBE_SUITE"]
            let defaults = suite.flatMap { UserDefaults(suiteName: $0) }
            if let suite { probeDefaultsDomain = suite }
            factoryState = AppRuntimeFactory.makeState(profile: profile, defaults: defaults)
        }
        let payload: [String: Any] = [
            "probe": true,
            "probeMode": probeMode,
            "compiled": RuntimeBuildConfiguration.compiled.rawValue,
            "flavor": profile.flavor.rawValue,
            "bundleIdentifier": profile.bundleIdentifier,
            "displayName": profile.displayName,
            "defaultsDomain": probeDefaultsDomain,
            "supportRoot": profile.supportRoot.path,
            "modelsRoot": profile.modelsRoot.path,
            "statsFile": profile.statsFileURL.path,
            "hubCacheRoot": profile.hubCacheRoot?.path ?? "",
            "temporaryRoot": profile.temporaryRoot?.path ?? "",
            "registersGlobalHotkeys": profile.registersGlobalHotkeys,
            "allowsTestHotkey": profile.allowsTestHotkey,
            "updaterAvailable": factoryState?.updates.isAvailable ?? profile.allowsUpdater,
            "loginAvailable": factoryState?.launchAtLogin.isAvailable ?? profile.allowsLoginItem,
            "testHotkeyRegistered": factoryState?.hotkey.isTestHotkeyRegistered ?? false,
            "helperPresent": FileManager.default.isExecutableFile(
                atPath: Bundle.main.bundleURL
                    .appendingPathComponent("Contents/MacOS/CarrotTypeCleanupHelper").path
            ),
            "modelStatuses": factoryState?.modelManager.statuses.mapValues { String(describing: $0) } ?? [:],
        ]
        if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]) {
            FileHandle.standardOutput.write(data)
            FileHandle.standardOutput.write(Data("\n".utf8))
        }
        exit(0)
    }
}
