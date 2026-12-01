import Combine
import Foundation
import ServiceManagement

enum LoginItemStatus: Equatable { case notRegistered, enabled, requiresApproval, notFound, unavailable }

@MainActor protocol LoginItemClient {
    var status: LoginItemStatus { get }
    func register() throws
    func unregister() throws
    func openSettings()
}

@MainActor private final class SystemLoginItemClient: LoginItemClient {
    var status: LoginItemStatus {
        switch SMAppService.mainApp.status {
        case .notRegistered: return .notRegistered
        case .enabled: return .enabled
        case .requiresApproval: return .requiresApproval
        case .notFound: return .notFound
        @unknown default: return .unavailable
        }
    }
    func register() throws { try SMAppService.mainApp.register() }
    func unregister() throws { try SMAppService.mainApp.unregister() }
    func openSettings() { SMAppService.openSystemSettingsLoginItems() }
}

/// Test builds must never call SMAppService, including refresh/register/unregister/openSettings.
@MainActor private final class UnavailableLoginItemClient: LoginItemClient {
    var status: LoginItemStatus { .unavailable }
    func register() throws {}
    func unregister() throws {}
    func openSettings() {}
}

/// macOS owns the state. Constructing/refreshing this object never changes login items.
@MainActor final class LaunchAtLoginService: ObservableObject {
    @Published private(set) var status: LoginItemStatus
    @Published private(set) var hasError = false
    let isAvailable: Bool
    let isInstalled: Bool
    private let client: any LoginItemClient

    init(client: (any LoginItemClient)? = nil, installed: Bool? = nil, enabled: Bool = true) {
        self.isAvailable = enabled
        let client = client ?? (enabled ? SystemLoginItemClient() : UnavailableLoginItemClient())
        self.client = client
        self.isInstalled = enabled && (installed ?? Self.isInstalledApplication(Bundle.main.bundleURL))
        self.status = client.status
    }

    var isRequested: Bool { status == .enabled || status == .requiresApproval }
    var canChange: Bool { isAvailable && status != .unavailable && (isInstalled || isRequested) }

    func refresh() {
        guard isAvailable else {
            if status != .unavailable { status = .unavailable }
            return
        }
        let next = client.status
        if next != status { hasError = false }
        status = next
    }

    func setEnabled(_ enabled: Bool) {
        guard isAvailable else { return }
        refresh()
        guard canChange, !enabled || isInstalled else { return }
        hasError = false
        guard enabled != isRequested else { return }
        do {
            if enabled { try client.register() } else { try client.unregister() }
        } catch { hasError = true }
        // Registration can succeed but still require approval; do not claim it is enabled.
        status = client.status
    }

    func openSettings() {
        guard isAvailable else { return }
        client.openSettings()
    }

    static func isInstalledApplication(_ bundle: URL, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Bool {
        let path = bundle.resolvingSymlinksInPath().standardizedFileURL.path
        return [URL(fileURLWithPath: "/Applications"), home.appendingPathComponent("Applications")].contains { root in
            path.hasPrefix(root.resolvingSymlinksInPath().standardizedFileURL.path + "/") && bundle.pathExtension == "app"
        }
    }
}
