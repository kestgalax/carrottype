import Foundation
import HuggingFace

/// Per-attempt byte counters kept by ModelManager. The UI percentage is monotonic; the diagnostics
/// keep the raw lower bound so checks can distinguish a paused body from a frozen UI (#8).
struct PackageDownloadDiagnostics: Equatable, Sendable {
    var receivedBytes: Int64
    var totalBytes: Int64?
    var lastGrowthAt: Date?
    var activeDownloads: Int
}

@MainActor
final class ModelManager: ObservableObject {
    #if DEBUG
    /// Test-only seams. `testHubClientFactory` exercises the profile-client constructor boundary;
    /// `testInstallValidation` blocks the post-transfer phase without touching production code.
    nonisolated(unsafe) static var testHubClientFactory: (@Sendable (URLSession) -> HubClient)?
    nonisolated(unsafe) static var testInstallValidation: (@Sendable (URL) throws -> Void)?
    #endif

    @Published private(set) var catalog: ModelCatalogFile
    @Published private(set) var statuses: [String: PackageInstallStatus] = [:]
    @Published var selectedSTTPackageID: String
    @Published var cleanupMode: CleanupMode = .light
    @Published var lastError: String?

    private let fileManager: FileManager
    private let modelsRoot: URL
    /// One defaults instance for selection/migration. The real app passes the profile's
    /// bundle-scoped domain; test fixtures pass a temporary suite.
    private let defaults: UserDefaults
    /// One Hub cache used for cache size/clearing. Isolated profiles pin a fixed directory;
    /// production keeps the SDK's environment-based default.
    private let hubCache: HubCache
    /// Per-attempt client factory for isolated profiles. Each attempt builds its own foreground
    /// `URLSession`; this closure returns a client pinned to the profile cache/host with no token.
    private let hubClientFactory: (@Sendable (URLSession) -> HubClient)?
    private var snapshotTasks: [String: Task<Void, Never>] = [:]
    /// Most recent attempt task, retained while a cancelled task unwinds so an immediate Retry can
    /// wait for the old writer before touching the same destination.
    private var attemptTasks: [String: (token: UUID, task: Task<Void, Never>)] = [:]
    /// Per-package download generation: a superseded/cancelled task cannot publish or clear state.
    private var downloadGenerations: [String: UUID] = [:]
    private var attemptProgress: [String: MLXAttemptProgress] = [:]
    /// Raw transfer counters for checks; updated even when the visible percent does not change.
    private(set) var downloadDiagnostics: [String: PackageDownloadDiagnostics] = [:]
    @Published private(set) var legacySTTPackages: [LegacySTTPackage] = []

    init(
        catalog: ModelCatalogFile = BundledModelCatalog.load(),
        fileManager: FileManager = .default,
        modelsRoot: URL? = nil,
        defaults: UserDefaults = .standard,
        hubCache: HubCache? = nil,
        hubClientFactory: (@Sendable (URLSession) -> HubClient)? = nil
    ) {
        self.catalog = catalog
        self.fileManager = fileManager
        self.selectedSTTPackageID = BundledModelCatalog.recommendedSTTID
        self.defaults = defaults
        self.hubCache = hubCache ?? .default
        self.hubClientFactory = hubClientFactory

        let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        self.modelsRoot = modelsRoot ?? support
            .appendingPathComponent("carrottype", isDirectory: true)
            .appendingPathComponent("models", isDirectory: true)

        try? fileManager.createDirectory(at: self.modelsRoot, withIntermediateDirectories: true)
        refreshStatusesFromDisk()
        restoreSelection()
        refreshLegacySTTPackages()
    }

    // MARK: - Compatibility / Settings API

    var lastErrorMessage: String? { lastError }

    var activeSTTID: String { selectedSTTPackageID }

    var sttPackages: [CatalogPackage] {
        catalog.packages.filter { $0.role == .stt && $0.id == BundledModelCatalog.parakeetUltraSTTID }
    }

    /// STT packages that are on disk and can be selected as active.
    var selectableSTTPackages: [CatalogPackage] {
        sttPackages.filter { status(for: $0.id).isReady }
    }

    var cleanupPackages: [CatalogPackage] {
        catalog.packages.filter { $0.role == .cleanup }
    }

    /// Cleanup modes available for the active-mode picker (Off/Light always; Smart* when ready).
    var selectableCleanupModes: [CleanupMode] {
        CleanupMode.allCases.filter { ($0 != .smartPlus || cleanupMode == .smartPlus) && isCleanupPackageReady(for: $0) }
    }

    var activeSTTStatus: PackageInstallStatus {
        status(for: selectedSTTPackageID)
    }

    var hasHardFailure: Bool {
        if case .failed = activeSTTStatus { return true }
        return false
    }

    var totalInstalledBytes: Int64 {
        catalog.packages.reduce(0) { sum, package in
            guard case .ready = status(for: package.id) else { return sum }
            return sum + installedBytes(for: package)
        }
    }

    /// Hugging Face hub cache bytes for catalog repos only (Storage → Download cache).
    @Published private(set) var downloadCacheBytes: Int64 = 0

    /// Ready packages with non-zero on-disk size, largest first (Storage pane).
    var installedPackageFootprints: [InstalledPackageFootprint] {
        catalog.packages.compactMap { package in
            guard case .ready = status(for: package.id) else { return nil }
            let bytes = installedBytes(for: package)
            guard bytes > 0 else { return nil }
            return InstalledPackageFootprint(
                id: package.id,
                displayName: package.displayName,
                bytes: bytes
            )
        }
        .sorted { $0.bytes > $1.bytes }
    }

    /// Matches `deleteUnusedPackages`: active STT, dictation formatting package, or any transform-binding model.
    func isActiveInstalledPackage(_ packageID: String) -> Bool {
        guard let package = package(id: packageID) else { return false }
        switch package.role {
        case .stt:
            return packageID == selectedSTTPackageID
        case .cleanup:
            if cleanupMode.requiredPackageID == packageID { return true }
            return TransformBindingsStore.referencedCleanupPackageIDs(defaults: defaults).contains(packageID)
        }
    }

    var selectedSTTPackage: CatalogPackage? {
        catalog.packages.first { $0.id == selectedSTTPackageID }
    }

    /// Active STT package advertises live-draft streaming (Parakeet v3 / Ultra).
    var selectedSTTSupportsStreaming: Bool {
        selectedSTTPackage?.supportsStreaming == true
    }

    var isSelectedSTTReady: Bool { activeSTTStatus.isReady }

    var isDownloadingAnything: Bool {
        statuses.values.contains { $0.isActiveDownload }
    }

    func package(id: String) -> CatalogPackage? {
        catalog.packages.first { $0.id == id }
    }

    func status(for packageID: String) -> PackageInstallStatus {
        if statuses[packageID]?.isReady == true { return .ready }
        if let package = package(id: packageID), !package.downloadable {
            return .unavailable(reason: "Runtime ещё не подключён")
        }
        return statuses[packageID] ?? .notDownloaded
    }

    func refreshStatusesFromDisk() {
        var next: [String: PackageInstallStatus] = [:]
        for package in catalog.packages {
            if isReadyOnDisk(package) { next[package.id] = .ready; continue }
            if !package.downloadable {
                next[package.id] = .unavailable(reason: "Runtime ещё не подключён")
                continue
            }
            if statuses[package.id]?.isActiveDownload == true {
                next[package.id] = statuses[package.id]!
                continue
            }
            next[package.id] = isReadyOnDisk(package) ? .ready : .notDownloaded
        }
        statuses = next
    }

    func selectSTT(_ packageID: String) {
        guard let package = package(id: packageID), package.role == .stt else { return }
        guard status(for: packageID).isReady else {
            lastError = String(
                format: L10n.t("error.select_stt_download_first"),
                package.displayName
            )
            return
        }
        selectedSTTPackageID = packageID
        defaults.set(packageID, forKey: Keys.selectedSTT)
        lastError = nil
    }

    func selectCleanup(_ mode: CleanupMode) {
        guard (mode != .smartPlus || cleanupMode == .smartPlus), isCleanupPackageReady(for: mode) else {
            lastError = String(
                format: L10n.t("error.select_cleanup_download_first"),
                mode.title(locale: L10n.preferredLocale)
            )
            return
        }
        cleanupMode = mode
        persistCleanupMode()
        lastError = nil
    }

    func downloadRecommendedIfNeeded() {
        guard let recommended = catalog.packages.first(where: { $0.recommended && $0.downloadable })
            ?? catalog.packages.first(where: { $0.role == .stt && $0.downloadable })
        else { return }
        download(recommended.id)
    }

    func download(_ packageID: String) {
        download(packageID: packageID)
    }

    func download(packageID: String) {
        guard let package = package(id: packageID) else { return }
        guard package.downloadable else {
            lastError = String(
                format: L10n.t("error.package_not_downloadable"),
                package.displayName
            )
            return
        }
        if statuses[packageID]?.isActiveDownload == true { return }
        if isReadyOnDisk(package) {
            setStatus(packageID, .ready)
            return
        }

        lastError = nil
        setStatus(packageID, .downloading(PackageDownloadTransfer(fraction: 0, receivedBytes: 0, totalBytes: nil)))

        switch package.runtimeHint {
        case "parakeet-fluidaudio":
            downloadParakeetSnapshot(package)
        case "mlx-lm":
            downloadMLXSnapshot(package)
        default:
            setStatus(
                packageID,
                .failed(message: String(format: L10n.t("error.unknown_runtime"), package.runtimeHint))
            )
        }
    }

    func cancelDownload(_ packageID: String) {
        cancelDownload(packageID: packageID)
    }

    func cancelDownload(packageID: String) {
        // Cancel only an operation that is actually running (transfer or verification). Once the
        // host committed Ready (or the package was already installed) there is nothing to cancel
        // and markers must stay untouched.
        guard snapshotTasks[packageID] != nil || statuses[packageID]?.isActiveDownload == true else { return }
        snapshotTasks[packageID]?.cancel()
        snapshotTasks[packageID] = nil
        downloadGenerations[packageID] = nil
        attemptProgress[packageID] = nil
        downloadDiagnostics[packageID] = nil
        setStatus(packageID, .notDownloaded)
    }

    func deletePackage(_ packageID: String) {
        remove(packageID: packageID)
    }

    func remove(packageID: String) {
        cancelDownload(packageID: packageID)
        guard let package = package(id: packageID) else { return }
        do {
            if package.runtimeHint == "parakeet-fluidaudio" {
                try ParakeetSTTEngine.removeInstalled(
                    modelsRoot: modelsRoot,
                    packageDirectory: packageDirectory(for: package),
                    packageID: package.id
                )
            } else {
                let dir = packageDirectory(for: package)
                if fileManager.fileExists(atPath: dir.path) {
                    try fileManager.removeItem(at: dir)
                }
            }
            setStatus(packageID, .notDownloaded)
            reconcileSelectionAfterRemoval(of: package)
            // Confirm gone on disk (catches partial deletes).
            if isReadyOnDisk(package) {
                lastError = String(
                    format: L10n.t("error.package_still_on_disk"),
                    package.displayName
                )
                setStatus(packageID, .ready)
            } else {
                lastError = nil
            }
        } catch {
            lastError = String(
                format: L10n.t("error.delete_failed"),
                package.displayName,
                error.localizedDescription
            )
            refreshStatusesFromDisk()
        }
    }

    func refreshLegacySTTPackages() {
        legacySTTPackages = LegacySTTStorage.inventory(modelsRoot: modelsRoot, fileManager: fileManager)
    }

    func deleteLegacySTTPackage(_ id: String) {
        do {
            try LegacySTTStorage.remove(id: id, modelsRoot: modelsRoot, fileManager: fileManager)
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
        refreshLegacySTTPackages()
    }

    /// Recompute catalog-scoped HF hub cache size (call when opening Storage).
    func refreshDownloadCacheBytes() {
        downloadCacheBytes = catalogHubCacheDirectories().reduce(Int64(0)) { sum, url in
            sum + (Self.directorySizeNonisolated(at: url, fileManager: fileManager) ?? 0)
        }
    }

    /// Removes only `~/.cache/huggingface/hub/models--*` folders for catalog Hub repos (not Application Support packages).
    func clearDownloadCache() {
        for url in catalogHubCacheDirectories() where fileManager.fileExists(atPath: url.path) {
            do {
                try fileManager.removeItem(at: url)
            } catch {
                lastError = String(
                    format: L10n.t("error.delete_failed"),
                    url.lastPathComponent,
                    error.localizedDescription
                )
                refreshDownloadCacheBytes()
                return
            }
        }
        lastError = nil
        refreshDownloadCacheBytes()
    }

    func deleteUnusedPackages() {
        for package in catalog.packages where package.role == .stt && package.id != selectedSTTPackageID {
            if case .ready = status(for: package.id) {
                remove(packageID: package.id)
            }
        }
        for package in catalog.packages where package.role == .cleanup {
            let needed = isActiveInstalledPackage(package.id)
            if !needed, case .ready = status(for: package.id) {
                remove(packageID: package.id)
            }
        }
    }

    /// Ultra CoreML directory, available only after an explicit download/previous installation.
    func selectedSTTModelPath() -> String? {
        guard let package = selectedSTTPackage,
              package.downloadable,
              case .ready = statuses[package.id]
        else { return nil }

        switch package.runtimeHint {
        case "parakeet-fluidaudio":
            let cache = ParakeetSTTEngine.fluidCacheDirectory(
                modelsRoot: modelsRoot,
                packageID: package.id
            )
            return ParakeetSTTEngine.isPackageReady(
                modelsRoot: modelsRoot,
                packageDirectory: packageDirectory(for: package),
                packageID: package.id
            ) ? cache.path : nil
        default:
            return nil
        }
    }

    /// Directory with MLX weights for the active Smart/Smart+/Gemma mode, if ready.
    func cleanupModelDirectory() -> URL? {
        cleanupModelDirectory(for: cleanupMode)
    }

    /// Directory with MLX weights for an explicit cleanup mode, if ready.
    func cleanupModelDirectory(for mode: CleanupMode) -> URL? {
        guard let packageID = mode.requiredPackageID,
              let package = package(id: packageID),
              case .ready = statuses[packageID]
        else { return nil }
        let dir = packageDirectory(for: package)
        return QwenCleanupPackage.isPackageReady(at: dir, expectedRevision: package.hubRevision) ? dir : nil
    }

    func isCleanupPackageReady(for mode: CleanupMode) -> Bool {
        guard let packageID = mode.requiredPackageID else { return true }
        return status(for: packageID).isReady
    }

    // MARK: - Optional Translate-only package (ADR-012 amendment)

    /// Cleanup-role packages that are only selectable by an explicit Translate binding.
    var translateOnlyPackages: [CatalogPackage] {
        cleanupPackages.filter(\.translateOnly)
    }

    func isTranslatePackageReady(packageID: String) -> Bool {
        guard let package = package(id: packageID), package.translateOnly else { return false }
        return status(for: packageID).isReady
    }

    /// Directory for an explicitly chosen Translate-only package, if Ready with the pinned revision.
    func translationModelDirectory(packageID: String) -> URL? {
        guard let package = package(id: packageID),
              package.translateOnly,
              status(for: packageID).isReady
        else { return nil }
        let dir = packageDirectory(for: package)
        let revision = package.hubRevision ?? HyTranslationModel.revision
        return QwenCleanupPackage.isTranslationPackageReady(at: dir, expectedRevision: revision, expectedWeightBytes: package.hubWeightBytes) ? dir : nil
    }

    // MARK: - Private

    private func downloadParakeetSnapshot(_ package: CatalogPackage) {
        let packageID = package.id
        let destination = packageDirectory(for: package)
        let root = modelsRoot
        snapshotTasks[packageID] = Task { [weak self] in
            do {
                try await ParakeetSTTEngine.downloadPackage(
                    modelsRoot: root,
                    packageDirectory: destination,
                    packageID: packageID
                ) { fraction in
                    Task { @MainActor in
                        self?.applyFractionalProgress(packageID: packageID, fraction: fraction)
                    }
                }
                await MainActor.run {
                    guard let self, !Task.isCancelled else { return }
                    self.snapshotTasks[packageID] = nil
                    self.setStatus(packageID, .ready)
                    self.selectSTT(package.id)
                }
            } catch is CancellationError {
                await MainActor.run {
                    self?.snapshotTasks[packageID] = nil
                    self?.setStatus(packageID, .notDownloaded)
                }
            } catch {
                await MainActor.run {
                    self?.snapshotTasks[packageID] = nil
                    self?.setStatus(packageID, .failed(message: error.localizedDescription))
                    self?.lastError = error.localizedDescription
                }
            }
        }
    }

    /// Per-attempt counters. The three estimates (session bytes, Hub fraction, disk fallback) are
    /// merged with `max`, never added; the published fraction itself is monotonic.
    private struct MLXAttemptProgress {
        var receivedBytes: Int64 = 0
        var diskBytes: Int64 = 0
        var hubFraction: Double = 0
        var denominatorBytes: Int64?
        var publishedFraction: Double = 0
        var lastGrowthAt: Date?
        var activeDownloads = 0
    }

    private func downloadMLXSnapshot(_ package: CatalogPackage) {
        let packageID = package.id
        let repoID = package.hubRepoID
            ?? hubRepoID(from: package.downloadURL)
            ?? ""
        guard !repoID.isEmpty else {
            setStatus(packageID, .failed(message: L10n.t("error.missing_hub_repo")))
            return
        }
        let destination = packageDirectory(for: package)
        // Fail closed on a nested symlink or a catalog id that escapes `modelsRoot`: the attempt
        // must only ever write inside this profile's own directory.
        guard Self.isSafePackageDirectory(destination, modelsRoot: modelsRoot) else {
            let message = L10n.t("error.unsafe_model_path")
            lastError = message
            setStatus(packageID, .failed(message: message))
            return
        }
        let approximateTotalBytes: Int64? = package.approximateBytes > 0 ? package.approximateBytes : nil
        let pinnedRevision: String = {
            if let trimmed = package.hubRevision?.trimmingCharacters(in: .whitespacesAndNewlines),
               !trimmed.isEmpty {
                return trimmed
            }
            return "main"
        }()

        // A generation token keeps a superseded task from publishing or clearing a newer operation.
        let generation = UUID()
        downloadGenerations[packageID] = generation
        attemptProgress[packageID] = MLXAttemptProgress(denominatorBytes: approximateTotalBytes)
        downloadDiagnostics[packageID] = PackageDownloadDiagnostics(
            receivedBytes: 0, totalBytes: approximateTotalBytes, lastGrowthAt: nil, activeDownloads: 0)
        setStatus(packageID, .downloading(PackageDownloadTransfer(
            fraction: approximateTotalBytes == nil ? nil : 0,
            receivedBytes: 0,
            totalBytes: approximateTotalBytes
        )))

        // An immediate Retry must not race the previous (cancelled) writer into the same directory.
        let previousAttempt = attemptTasks[packageID]?.task
        let task = Task { [weak self] in
            if let previousAttempt {
                _ = await previousAttempt.value
            }
            guard let self else { return }

            let attempt = QwenCleanupPackage.makeDownloadAttempt(
                repoID: repoID,
                revision: pinnedRevision,
                directory: destination,
                clientFactory: attemptHubClientFactory
            )

            // Reuse the existing 200 ms cadence: bytes come from the attempt's own session tasks and
            // are copied into immutable samples off-main. The disk fallback is only the verified
            // same-revision total computed once at attempt start; a shared repo cache cannot be
            // attributed to one revision safely, so it is never scanned here.
            if attempt.verifiedBytes > 0 {
                await MainActor.run {
                    self.applyDiskFallback(
                        packageID: packageID, generation: generation, bytes: attempt.verifiedBytes)
                }
            }
            let samplerTask = Task.detached { [weak self] in
                while !Task.isCancelled {
                    let sample = await attempt.sample()
                    guard let self else { return }
                    await self.applyDownloadSample(
                        packageID: packageID, generation: generation, sample: sample)
                    try? await Task.sleep(nanoseconds: 200_000_000)
                }
            }
            defer { samplerTask.cancel() }

            do {
                try await QwenCleanupPackage.downloadPackage(
                    attempt: attempt,
                    to: destination,
                    revision: pinnedRevision,
                    installValidation: Self.installValidation(for: package),
                    onPhase: { phase in
                        guard phase == .verifying else { return }
                        Task { @MainActor in
                            self.applyDownloadPhase(
                                packageID: packageID, generation: generation, phase: phase)
                        }
                    }
                )
                await MainActor.run {
                    guard !Task.isCancelled,
                          self.downloadGenerations[packageID] == generation else { return }
                    // One atomic commit, serialized with `cancelDownload` on the main actor:
                    // either Cancel lands first (no markers) or this commit lands first (Ready).
                    do {
                        try QwenCleanupPackage.publishReady(at: destination, revision: pinnedRevision)
                        self.downloadGenerations[packageID] = nil
                        self.snapshotTasks[packageID] = nil
                        self.attemptTasks[packageID] = nil
                        self.attemptProgress[packageID] = nil
                        self.setStatus(packageID, .ready)
                    } catch {
                        QwenCleanupPackage.removeReadinessMarkers(at: destination)
                        self.downloadGenerations[packageID] = nil
                        self.snapshotTasks[packageID] = nil
                        self.attemptProgress[packageID] = nil
                        self.setStatus(packageID, .failed(message: error.localizedDescription))
                        self.lastError = error.localizedDescription
                    }
                }
            } catch is CancellationError {
                await MainActor.run {
                    // A superseded generation must not clear the state of a newer Retry.
                    guard self.downloadGenerations[packageID] == generation else { return }
                    QwenCleanupPackage.removeReadinessMarkers(at: destination)
                    self.downloadGenerations[packageID] = nil
                    self.snapshotTasks[packageID] = nil
                    self.attemptProgress[packageID] = nil
                    self.downloadDiagnostics[packageID] = nil
                    self.setStatus(packageID, .notDownloaded)
                }
            } catch {
                await MainActor.run {
                    guard self.downloadGenerations[packageID] == generation else { return }
                    self.downloadGenerations[packageID] = nil
                    self.snapshotTasks[packageID] = nil
                    self.attemptProgress[packageID] = nil
                    self.setStatus(packageID, .failed(message: error.localizedDescription))
                    self.lastError = error.localizedDescription
                }
            }
        }
        snapshotTasks[packageID] = task
        attemptTasks[packageID] = (generation, task)
    }

    /// Hub client construction for one attempt. The per-attempt `URLSession` is created by
    /// `QwenCleanupPackage`; this closure pins the client to the selected profile (fixed cache,
    /// explicit host, no user token) while production keeps the SDK's environment-based default.
    private nonisolated var attemptHubClientFactory: (@Sendable (URLSession) -> HubClient)? {
        #if DEBUG
        if let testHubClientFactory { return testHubClientFactory }
        #endif
        return hubClientFactory
    }

    private nonisolated static func installValidation(
        for package: CatalogPackage
    ) -> ((URL) throws -> Void)? {
        if package.translateOnly {
            return { url in
                try QwenCleanupPackage.validateTranslationPackage(
                    at: url,
                    expectedWeightBytes: package.hubWeightBytes,
                    expectedSHA256: package.hubWeightSHA256
                )
            }
        }
        #if DEBUG
        return testInstallValidation
        #else
        return nil
        #endif
    }

    /// Parakeet/FluidAudio still reports a plain fraction; keep the same whole-percent policy.
    private func applyFractionalProgress(packageID: String, fraction: Double) {
        guard fraction.isFinite,
              case .downloading(let current) = statuses[packageID] else { return }
        let clamped = min(max(fraction, 0), 0.99)
        guard Int(clamped * 100) != Int(current.fraction.map { $0 * 100 } ?? 0) else { return }
        setStatus(packageID, .downloading(PackageDownloadTransfer(
            fraction: clamped, receivedBytes: 0, totalBytes: nil)))
    }

    private func applyDownloadSample(
        packageID: String,
        generation: UUID,
        sample: MLXDownloadSample
    ) {
        // Late callbacks after the transfer phase are ignored: only `.downloading` accepts them.
        guard downloadGenerations[packageID] == generation,
              case .downloading = statuses[packageID],
              var state = attemptProgress[packageID]
        else { return }

        let grew = sample.didGrow || sample.receivedBytes > state.receivedBytes
        state.receivedBytes = max(state.receivedBytes, sample.receivedBytes)
        state.hubFraction = max(state.hubFraction, sample.hubFraction ?? 0)
        if let total = sample.snapshotTotalBytes, total > 1 {
            // The Hub snapshot total is byte-weighted; prefer it over the catalog estimate.
            state.denominatorBytes = total
        }
        state.activeDownloads = sample.activeDownloadCount
        if grew { state.lastGrowthAt = Date() }
        attemptProgress[packageID] = state
        downloadDiagnostics[packageID] = PackageDownloadDiagnostics(
            receivedBytes: state.receivedBytes,
            totalBytes: state.denominatorBytes,
            lastGrowthAt: state.lastGrowthAt,
            activeDownloads: state.activeDownloads
        )
        publishAttemptProgress(packageID: packageID, generation: generation, state: state)
    }

    private func applyDiskFallback(
        packageID: String,
        generation: UUID,
        bytes: Int64
    ) {
        guard downloadGenerations[packageID] == generation,
              case .downloading = statuses[packageID],
              var state = attemptProgress[packageID]
        else { return }
        state.diskBytes = max(state.diskBytes, bytes)
        attemptProgress[packageID] = state
        publishAttemptProgress(packageID: packageID, generation: generation, state: state)
    }

    private func applyDownloadPhase(
        packageID: String,
        generation: UUID,
        phase: MLXDownloadPhase
    ) {
        guard phase == .verifying,
              downloadGenerations[packageID] == generation,
              case .downloading = statuses[packageID]
        else { return }
        setStatus(packageID, .verifying)
    }

    /// Publishes only a changed visible whole percent. Neither the timer nor a repeated sample can
    /// increase it; the value is capped below 1 until the host commits Ready.
    private func publishAttemptProgress(
        packageID: String,
        generation: UUID,
        state: MLXAttemptProgress
    ) {
        guard downloadGenerations[packageID] == generation,
              case .downloading(let current) = statuses[packageID]
        else { return }

        var candidates: [Double] = []
        if let total = state.denominatorBytes, total > 0 {
            candidates.append(Double(state.receivedBytes) / Double(total))
            if state.diskBytes > 0 {
                candidates.append(Double(state.diskBytes) / Double(total))
            }
        }
        if state.hubFraction > 0 {
            candidates.append(state.hubFraction)
        }

        let honestFraction = candidates.max().map { min(max($0, 0), 0.99) }
        let next = max(state.publishedFraction, honestFraction ?? state.publishedFraction)
        var updated = state
        updated.publishedFraction = next
        attemptProgress[packageID] = updated

        if honestFraction == nil {
            // No denominator and no usable Hub fraction: show transfer bytes, never a made-up percent.
            if current.receivedBytes != state.receivedBytes || current.fraction != nil {
                setStatus(packageID, .downloading(PackageDownloadTransfer(
                    fraction: nil,
                    receivedBytes: state.receivedBytes,
                    totalBytes: nil
                )))
            }
            return
        }
        guard Int(next * 100) != Int(current.fraction.map { $0 * 100 } ?? 0) else { return }
        setStatus(packageID, .downloading(PackageDownloadTransfer(
            fraction: next,
            receivedBytes: state.receivedBytes,
            totalBytes: state.denominatorBytes
        )))
    }

    nonisolated private static func directorySizeNonisolated(at url: URL, fileManager: FileManager) -> Int64? {
        guard fileManager.fileExists(atPath: url.path),
              let enumerator = fileManager.enumerator(
                at: url,
                includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles]
              )
        else { return nil }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(
                forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey]
            ) else { continue }
            // Count regular files only — skip symlinks (HF snapshots → blobs) to avoid double count.
            if values.isSymbolicLink == true { continue }
            guard values.isRegularFile == true, let size = values.fileSize else { continue }
            total += Int64(size)
        }
        return total
    }

    private func isReadyOnDisk(_ package: CatalogPackage) -> Bool {
        let dir = packageDirectory(for: package)
        switch package.runtimeHint {
        case "parakeet-fluidaudio":
            return ParakeetSTTEngine.isPackageReady(
                modelsRoot: modelsRoot,
                packageDirectory: dir,
                packageID: package.id
            )
        case "mlx-lm":
            if package.translateOnly {
                guard let revision = package.hubRevision else { return false }
                return QwenCleanupPackage.isTranslationPackageReady(at: dir, expectedRevision: revision, expectedWeightBytes: package.hubWeightBytes)
            }
            return QwenCleanupPackage.isPackageReady(at: dir, expectedRevision: package.hubRevision)
        default:
            return false
        }
    }

    private func installedBytes(for package: CatalogPackage) -> Int64 {
        let dir = packageDirectory(for: package)
        var total = directorySize(at: dir) ?? 0
        if package.runtimeHint == "parakeet-fluidaudio" {
            let fluid = ParakeetSTTEngine.fluidCacheDirectory(
                modelsRoot: modelsRoot,
                packageID: package.id
            )
            if fluid.path != dir.path {
                total += directorySize(at: fluid) ?? 0
            }
        }
        return total
    }

    private func reconcileSelectionAfterRemoval(of package: CatalogPackage) {
        if package.role == .stt, package.id == selectedSTTPackageID {
            if let fallback = selectableSTTPackages.first {
                selectSTT(fallback.id)
            }
            // If nothing else is ready, keep the saved id but readiness stays Almost.
        }
        if package.role == .cleanup, cleanupMode.requiredPackageID == package.id {
            cleanupMode = .light
            persistCleanupMode()
        }
        if package.role == .cleanup {
            let fallback = firstReadyCleanupMode(excludingPackageID: package.id) ?? .smart
            TransformBindingsStore.remapCleanupMode(
                removingPackageID: package.id,
                fallback: fallback,
                defaults: defaults
            )
        }
    }

    private func firstReadyCleanupMode(excludingPackageID: String) -> CleanupMode? {
        for mode in [CleanupMode.smart, .gemma] {
            guard let id = mode.requiredPackageID, id != excludingPackageID else { continue }
            if isCleanupPackageReady(for: mode) { return mode }
        }
        return nil
    }

    private func packageDirectory(for package: CatalogPackage) -> URL {
        ModelPackageLayout.directory(modelsRoot: modelsRoot, packageID: package.id)
    }

    /// True only for a direct child of this profile's models root that is not itself a symlink.
    /// Used before a download so a substituted package path cannot redirect writes/reads.
    nonisolated static func isSafePackageDirectory(_ directory: URL, modelsRoot: URL) -> Bool {
        let fm = FileManager.default
        if let values = try? directory.resourceValues(forKeys: [.isSymbolicLinkKey]),
           values.isSymbolicLink == true {
            return false
        }
        let root = modelsRoot.resolvingSymlinksInPath().standardizedFileURL
        let parent = directory.deletingLastPathComponent()
            .resolvingSymlinksInPath().standardizedFileURL
        guard parent == root else { return false }
        let resolved = directory.resolvingSymlinksInPath().standardizedFileURL
        let prefix = root.path.hasSuffix("/") ? root.path : root.path + "/"
        return resolved.path.hasPrefix(prefix)
    }

    private func hubRepoID(from downloadURL: String) -> String? {
        guard let url = URL(string: downloadURL) else { return nil }
        let parts = url.path.split(separator: "/").map(String.init)
        guard parts.count >= 2 else { return nil }
        return "\(parts[0])/\(parts[1])"
    }

    /// Unique Hub cache directories for packages with catalog `hubRepoID` (Parakeet / MLX snapshots).
    /// Always the selected profile's cache: never the user's global `~/.cache/huggingface/hub`.
    private func catalogHubCacheDirectories() -> [URL] {
        var seen = Set<String>()
        var urls: [URL] = []
        let repos = catalog.packages.compactMap(\.hubRepoID) + ["FluidInference/parakeet-tdt-0.6b-v3-coreml"]
        for repoID in repos where !repoID.isEmpty && seen.insert(repoID).inserted {
            if let id = Repo.ID(rawValue: repoID) {
                urls.append(hubCache.repoDirectory(repo: id, kind: .model))
            }
        }
        return urls
    }

    private func directorySize(at url: URL) -> Int64? {
        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                  values.isRegularFile == true,
                  let size = values.fileSize
            else { continue }
            total += Int64(size)
        }
        return total
    }

    private func setStatus(_ packageID: String, _ status: PackageInstallStatus) {
        var next = statuses
        next[packageID] = status
        statuses = next
    }

    private func restoreSelection() {
        // The only dictation runtime is Ultra. No download is triggered by migrating this preference.
        selectedSTTPackageID = DictationModelPolicy.restoreSelection(defaults: defaults)
        if let raw = defaults.string(forKey: Keys.cleanupMode),
           let mode = CleanupMode(rawValue: raw) {
            if isCleanupPackageReady(for: mode) {
                cleanupMode = mode
            } else {
                cleanupMode = .light
                persistCleanupMode()
            }
        }
    }

    func persistCleanupMode() {
        defaults.set(cleanupMode.rawValue, forKey: Keys.cleanupMode)
    }

    private enum Keys {
        static let selectedSTT = "carrottype.selectedSTT"
        static let cleanupMode = "carrottype.cleanupMode"
    }
}
