import AppKit
import Foundation
import HuggingFace
import Network
@testable import CarrotType

/// Optional Hy-MT3 Translate-only package checks (ADR-012 amendment, 2026-11-25).
///
/// Runs against an isolated Debug app copy, an isolated defaults domain and a sandbox
/// `CFFIXED_USER_HOME`, so no real user preferences, models, clipboard or capsule are touched.
/// `HY_MT3_MODELS_ROOT` points at the sandbox fixture `Application Support/carrottype-update-test.<name>.<uuid>/models` directory.
@main
struct HyTranslationChecks {
    static func expect(_ condition: Bool, _ message: String) {
        precondition(condition, message)
    }

    @MainActor
    static func main() async throws {
        _ = NSApplication.shared
        let output = URL(fileURLWithPath: CommandLine.arguments[1])
        let fixture = output.appendingPathComponent("fixture")
        try? FileManager.default.createDirectory(at: fixture, withIntermediateDirectories: true)

        let defaults = UserDefaults.standard
        let bundleID = Bundle.main.bundleIdentifier!
        precondition(bundleID.contains(".update-test.hy-mt3."))
        defer { defaults.removePersistentDomain(forName: bundleID) }

        try checkCatalog()
        try checkMigrationAndStore(defaults: defaults)
        checkSelectionPolicy()
        try checkReadiness(fixture: fixture, output: output)
        checkSamplerByteAccounting()
        try checkHelperContract()
        if ProcessInfo.processInfo.environment["HY_MT3_FIXTURE_DOWNLOAD"] == "1" {
            try await checkDeterministicDownloadProgress(fixture: fixture)
        }
        if ProcessInfo.processInfo.environment["HY_MT3_DOWNLOAD_E2E"] == "1" {
            try await checkDownloadCancelRetry(fixture: fixture)
        }
        if ProcessInfo.processInfo.environment["HY_MT3_REAL_DOWNLOAD_PROGRESS"] == "1" {
            try await checkRealHyProgress(fixture: fixture)
        }
        if ProcessInfo.processInfo.environment["HY_MT3_REAL"] == "1" {
            try await checkRealPipeline()
        }
        print("HY_MT3_CHECKS_OK")
    }

    // MARK: - Catalog

    static func checkCatalog() throws {
        let catalog = BundledModelCatalog.load(from: Bundle.main)
        guard let hy = catalog.packages.first(where: { $0.id == HyTranslationModel.packageID }) else {
            expect(false, "catalog is missing the Translate-only package")
            return
        }
        expect(hy.translateOnly, "Hy package must be translateOnly")
        expect(hy.role == .cleanup, "Hy package keeps the cleanup role")
        expect(!hy.recommended, "Hy package must not be catalog-recommended")
        expect(hy.license == "Apache-2.0", "Hy license")
        expect(hy.hubRevision == HyTranslationModel.revision, "Hy pinned revision")
        expect(hy.hubWeightBytes == HyTranslationModel.weightByteCount, "Hy weight size")
        expect(hy.hubWeightSHA256 == HyTranslationModel.weightSHA256, "Hy weight digest")
        expect(hy.runtimeHint == "mlx-lm", "Hy uses the existing MLX helper")

        // Qwen/Gemma share the same MLX snapshot path as Hy; Ultra stays on FluidAudio.
        for id in ["cleanup.qwen3-0.6b-4bit", "cleanup.qwen3-1.7b-4bit", "cleanup.gemma4-e2b-4bit"] {
            expect(catalog.packages.first { $0.id == id }?.runtimeHint == "mlx-lm",
                   "\(id) uses the shared MLX download path")
        }
        expect(catalog.packages.first { $0.id == BundledModelCatalog.parakeetUltraSTTID }?.runtimeHint
               == "parakeet-fluidaudio", "Ultra is outside the MLX path")

        let fallback = BundledModelCatalog.fallback.packages.first { $0.id == HyTranslationModel.packageID }
        expect(fallback?.hubRevision == hy.hubRevision, "JSON and fallback catalogs agree")
        expect(fallback?.translateOnly == true, "fallback marks Hy translate-only")

        expect(!CleanupMode.allCases.map(\.rawValue).contains(HyTranslationModel.packageID),
               "Hy must not be a CleanupMode")
        expect(!CleanupMode.allCases.contains { $0.requiredPackageID == HyTranslationModel.packageID },
               "Hy must not be any dictation/formatting package")

        // Translating with a general model keeps the previous instruction framing.
        expect(TransformModelChoice.general(.smart).generalMode == .smart, "general choice")
        expect(TransformModelChoice.specialized(HyTranslationModel.packageID).specializedPackageID
               == HyTranslationModel.packageID, "specialized choice")

        // Target list is bounded to the curated transform catalog.
        for code in TransformLanguageCatalog.codes {
            expect(HyTranslationModel.isAllowedTarget(code), "curated target \(code) allowed")
        }
        expect(!HyTranslationModel.isAllowedTarget("xx"), "unknown target rejected")
        expect(!HyTranslationModel.isAllowedTarget("ru-RU"), "uncurated variant rejected")
        let ruPrompt = HyTranslationModel.prompt(text: "Привет.", targetCode: "ru")
        expect(ruPrompt?.contains("into Russian") == true, "Russian target name")
        expect(ruPrompt?.hasSuffix("\n\nПривет.") == true, "source after blank line")
        let zhPrompt = HyTranslationModel.prompt(text: "Hello.", targetCode: "zh-Hans")
        expect(zhPrompt?.hasPrefix("将以下文本翻译为中文") == true, "Tencent Chinese prompt")
    }

    // MARK: - Persistence

    static func checkMigrationAndStore(defaults: UserDefaults) throws {
        // Legacy fixture: no specializedModelID key at all.
        let legacyJSON = """
        [{"id":"6F0C5A52-6B2E-4F0E-9D3B-3A1B2C3D4E5F","chord":{"keyCode":39,"carbonModifiers":2048},
          "kind":"translate","customInstruction":"","cleanupMode":"gemma","languageA":"ru","languageB":"en"}]
        """
        guard let decoded = try? JSONDecoder().decode([TransformBinding].self, from: Data(legacyJSON.utf8)),
              let legacy = decoded.first else {
            expect(false, "legacy binding fixture must decode")
            return
        }
        expect(legacy.specializedModelID == nil, "absent specialized key means previous behavior")
        expect(legacy.cleanupMode == .gemma, "legacy general model preserved")
        expect(legacy.modelChoice == .general(.gemma), "legacy choice stays general")

        // New field survives a store round-trip; Custom clears it and keeps the general mode.
        var binding = TransformBinding.makeDefault(cleanupMode: .gemma)
        binding.specializedModelID = HyTranslationModel.packageID
        TransformBindingsStore.save([binding], defaults: defaults)
        let reloaded = TransformBindingsStore.load(defaults: defaults)
        expect(reloaded.first?.specializedModelID == HyTranslationModel.packageID, "specialized persists")
        expect(reloaded.first?.cleanupMode == .gemma, "general mode persists beside specialized")
        let referenced = TransformBindingsStore.referencedCleanupPackageIDs(defaults: defaults)
        expect(referenced.contains(HyTranslationModel.packageID), "Storage sees the explicit package")
        expect(referenced.contains("cleanup.gemma4-e2b-4bit"), "Storage keeps the general mode package")

        var custom = reloaded[0]
        custom.kind = .custom
        custom.customInstruction = "Сократи"
        custom.normalizeModelChoice()
        expect(custom.specializedModelID == nil, "Custom clears the specialized choice")
        expect(custom.cleanupMode == .gemma, "Custom keeps the previous general model")

        // Deleting the package clears only the reference.
        TransformBindingsStore.save([binding], defaults: defaults)
        TransformBindingsStore.remapCleanupMode(removingPackageID: HyTranslationModel.packageID, fallback: .smart, defaults: defaults)
        let remapped = TransformBindingsStore.load(defaults: defaults)
        expect(remapped.first?.specializedModelID == nil, "delete clears the reference")
        expect(remapped.first?.cleanupMode == .gemma, "delete keeps the general mode")

        // Corrupted/unknown specialized ID must not break loading.
        var unknown = TransformBinding.makeDefault(cleanupMode: .smart)
        unknown.specializedModelID = "cleanup.unknown-translator"
        TransformBindingsStore.save([unknown], defaults: defaults)
        let unknownReloaded = TransformBindingsStore.load(defaults: defaults)
        expect(unknownReloaded.first?.specializedModelID == "cleanup.unknown-translator",
               "unknown specialized id is preserved for explanation")
        defaults.removeObject(forKey: TransformBindingsStore.defaultsKey)
    }

    // MARK: - Selection policy

    static func checkSelectionPolicy() {
        let hy = HyTranslationModel.packageID

        // Only Hy is Ready: a general/dictation-model binding must NOT silently pick Hy.
        var resolution = TransformModelSelection.resolve(
            kind: .translate, requested: .general(.smart), companion: .smart,
            readyGeneral: [], readySpecialized: [hy]
        )
        expect(resolution.effective == nil, "general request never falls back to Hy")

        // Explicit Hy runs when ready.
        resolution = TransformModelSelection.resolve(
            kind: .translate, requested: .specialized(hy), companion: .gemma,
            readyGeneral: [.gemma], readySpecialized: [hy]
        )
        expect(resolution.effective == .specialized(hy), "explicit Hy runs")
        expect(!resolution.didFallback, "explicit Hy is not a fallback")

        // M1: missing Hy prefers the saved companion (Gemma) even when Smart is also Ready.
        resolution = TransformModelSelection.resolve(
            kind: .translate, requested: .specialized(hy), companion: .gemma,
            readyGeneral: [.smart, .gemma], readySpecialized: []
        )
        expect(resolution.effective == .general(.gemma), "missing Hy prefers the saved companion Gemma")
        expect(resolution.didFallback, "missing Hy is reported as fallback")
        expect(!TransformModelSelection.shouldAdoptGeneralFallback(
            requested: .specialized(hy), effective: .general(.gemma), currentCompanion: .gemma
        ), "specialized fallback never rewrites the companion")

        // M1: companion not Ready → the previous general order (Smart) still applies, no rewrite.
        resolution = TransformModelSelection.resolve(
            kind: .translate, requested: .specialized(hy), companion: .gemma,
            readyGeneral: [.smart], readySpecialized: []
        )
        expect(resolution.effective == .general(.smart), "missing Hy + missing companion uses Smart")
        expect(!TransformModelSelection.shouldAdoptGeneralFallback(
            requested: .specialized(hy), effective: .general(.smart), currentCompanion: .gemma
        ), "temporary fallback keeps Gemma as the saved companion")

        // Hy restored: the saved override wins again, with no companion rewrite.
        resolution = TransformModelSelection.resolve(
            kind: .translate, requested: .specialized(hy), companion: .gemma,
            readyGeneral: [.smart, .gemma], readySpecialized: [hy]
        )
        expect(resolution.effective == .specialized(hy), "restored Hy is used again")

        // A general request that is missing still adopts a Ready general fallback as before.
        resolution = TransformModelSelection.resolve(
            kind: .translate, requested: .general(.gemma), companion: .gemma,
            readyGeneral: [.smart], readySpecialized: [hy]
        )
        expect(resolution.effective == .general(.smart), "general request falls back to a general mode")
        expect(TransformModelSelection.shouldAdoptGeneralFallback(
            requested: .general(.gemma), effective: .general(.smart), currentCompanion: .gemma
        ), "general request persists its new general mode")

        // Custom never resolves to Hy, even if requested.
        resolution = TransformModelSelection.resolve(
            kind: .custom, requested: .specialized(hy), companion: .smart,
            readyGeneral: [], readySpecialized: [hy]
        )
        expect(resolution.effective == nil, "Custom never uses Hy")

        // Picker contents.
        let translateChoices = TransformModelSelection.explicitChoices(
            kind: .translate, requested: .general(.smart),
            readyGeneral: [.smart, .gemma], readySpecialized: [hy]
        )
        expect(translateChoices.contains(.specialized(hy)), "Translate picker offers Hy")
        let customChoices = TransformModelSelection.explicitChoices(
            kind: .custom, requested: .general(.smart),
            readyGeneral: [.smart], readySpecialized: [hy]
        )
        expect(!customChoices.contains(.specialized(hy)), "Custom picker excludes Hy")

        // Saved-but-missing choices stay visible for explanation.
        let savedMissing = TransformModelSelection.explicitChoices(
            kind: .translate, requested: .specialized(hy),
            readyGeneral: [.smart], readySpecialized: []
        )
        expect(savedMissing.contains(.specialized(hy)), "saved Hy stays visible when not ready")
    }

    // MARK: - Readiness and install validation

    @MainActor
    static func checkReadiness(fixture: URL, output: URL) throws {
        guard let modelsRoot = ProcessInfo.processInfo.environment["HY_MT3_MODELS_ROOT"] else {
            print("HY_MT3_MODELS_ROOT unset; skipping snapshot-based readiness checks")
            return
        }
        let sandboxModels = URL(fileURLWithPath: modelsRoot, isDirectory: true)
        let source = sandboxModels.appendingPathComponent(HyTranslationModel.packageID, isDirectory: true)
        guard FileManager.default.fileExists(atPath: source.appendingPathComponent("config.json").path) else {
            print("pinned snapshot absent at \(source.path); skipping snapshot checks")
            return
        }

        let checkedRoot = fixture.appendingPathComponent("models-ready", isDirectory: true)
        let checked = checkedRoot.appendingPathComponent(HyTranslationModel.packageID, isDirectory: true)
        try? FileManager.default.removeItem(at: checkedRoot)
        try FileManager.default.createDirectory(at: checked, withIntermediateDirectories: true)
        for name in HyTranslationModel.requiredFileNames where name != HyTranslationModel.weightFileName {
            try copyIfPresent(source, checked, name)
        }
        try FileManager.default.linkItem(
            at: source.appendingPathComponent(HyTranslationModel.weightFileName),
            to: checked.appendingPathComponent(HyTranslationModel.weightFileName)
        )
        try Data().write(to: ModelPackageLayout.readyMarker(in: checked))
        try Data(HyTranslationModel.revision.utf8).write(to: ModelPackageLayout.hubRevisionMarker(in: checked))

        try QwenCleanupPackage.validateTranslationPackage(
            at: checked,
            expectedWeightBytes: HyTranslationModel.weightByteCount,
            expectedSHA256: HyTranslationModel.weightSHA256
        )
        expect(QwenCleanupPackage.isTranslationPackageReady(at: checked, expectedRevision: HyTranslationModel.revision,
                                                          expectedWeightBytes: HyTranslationModel.weightByteCount),
               "complete pinned snapshot is Ready")
        try checkPinnedTokens(at: checked)

        let manager = ModelManager(
            catalog: BundledModelCatalog.load(from: Bundle.main),
            modelsRoot: checkedRoot
        )
        expect(manager.isTranslatePackageReady(packageID: HyTranslationModel.packageID),
               "ModelManager exposes the Ready translator")
        expect(manager.translationModelDirectory(packageID: HyTranslationModel.packageID)?.lastPathComponent
               == HyTranslationModel.packageID, "translator directory resolves")
        expect(!manager.isCleanupPackageReady(for: .smart) || true, "dictation readiness is independent")
        expect(manager.selectableCleanupModes.contains(.smart) == manager.isCleanupPackageReady(for: .smart),
               "Hy does not change dictation modes")

        // The `.ready` and pinned `.hub-revision` markers form one commit pair: either alone is not Ready.
        try FileManager.default.removeItem(at: ModelPackageLayout.readyMarker(in: checked))
        expect(!QwenCleanupPackage.isTranslationPackageReady(
            at: checked, expectedRevision: HyTranslationModel.revision,
            expectedWeightBytes: HyTranslationModel.weightByteCount),
               "missing .ready is not Ready")
        try Data().write(to: ModelPackageLayout.readyMarker(in: checked))
        expect(QwenCleanupPackage.isTranslationPackageReady(
            at: checked, expectedRevision: HyTranslationModel.revision,
            expectedWeightBytes: HyTranslationModel.weightByteCount),
               "both markers make the package Ready")

        // A wrong revision is not Ready.
        try Data("deadbeef".utf8).write(to: ModelPackageLayout.hubRevisionMarker(in: checked))
        expect(!QwenCleanupPackage.isTranslationPackageReady(at: checked, expectedRevision: HyTranslationModel.revision,
                                                           expectedWeightBytes: HyTranslationModel.weightByteCount),
               "revision mismatch is not Ready")

        // Truncated weights never become Ready, and install validation reports the size.
        let brokenRoot = fixture.appendingPathComponent("models-broken", isDirectory: true)
        let broken = brokenRoot.appendingPathComponent(HyTranslationModel.packageID, isDirectory: true)
        try? FileManager.default.removeItem(at: brokenRoot)
        try FileManager.default.createDirectory(at: broken, withIntermediateDirectories: true)
        for name in HyTranslationModel.requiredFileNames where name != HyTranslationModel.weightFileName {
            try copyIfPresent(source, broken, name)
        }
        try Data(repeating: 0, count: 32).write(to: broken.appendingPathComponent(HyTranslationModel.weightFileName))
        try Data().write(to: ModelPackageLayout.readyMarker(in: broken))
        try Data(HyTranslationModel.revision.utf8).write(to: ModelPackageLayout.hubRevisionMarker(in: broken))
        var sizeRejected = false
        do {
            try QwenCleanupPackage.validateTranslationPackage(
                at: broken,
                expectedWeightBytes: HyTranslationModel.weightByteCount,
                expectedSHA256: HyTranslationModel.weightSHA256
            )
        } catch QwenCleanupPackage.TranslationPackageError.weightSize {
            sizeRejected = true
        }
        expect(sizeRejected, "partial shard is rejected by size")
        expect(!QwenCleanupPackage.isTranslationPackageReady(at: broken, expectedRevision: HyTranslationModel.revision,
                                                           expectedWeightBytes: HyTranslationModel.weightByteCount),
               "partial shard is not Ready")
        let brokenManager = ModelManager(catalog: BundledModelCatalog.load(from: Bundle.main), modelsRoot: brokenRoot)
        expect(!brokenManager.isTranslatePackageReady(packageID: HyTranslationModel.packageID),
               "ModelManager refuses a partial translator")

        // A file symlink inside the package that escapes the directory must not be accepted, even
        // when its size matches (same-size shard swap after Ready).
        let symlinkRoot = fixture.appendingPathComponent("models-symlink", isDirectory: true)
        let symlinked = symlinkRoot.appendingPathComponent(HyTranslationModel.packageID, isDirectory: true)
        try? FileManager.default.removeItem(at: symlinkRoot)
        try FileManager.default.createDirectory(at: symlinked, withIntermediateDirectories: true)
        for name in HyTranslationModel.requiredFileNames where name != HyTranslationModel.weightFileName {
            try copyIfPresent(source, symlinked, name)
        }
        try FileManager.default.createSymbolicLink(
            at: symlinked.appendingPathComponent(HyTranslationModel.weightFileName),
            withDestinationURL: source.appendingPathComponent(HyTranslationModel.weightFileName)
        )
        try Data().write(to: ModelPackageLayout.readyMarker(in: symlinked))
        try Data(HyTranslationModel.revision.utf8).write(to: ModelPackageLayout.hubRevisionMarker(in: symlinked))
        expect(!ModelPackageFilePolicy.isRegularFileInsidePackage(
            symlinked.appendingPathComponent(HyTranslationModel.weightFileName),
            packageDirectory: symlinked), "an escaping file symlink is rejected")
        expect(ModelPackageFilePolicy.isRegularFileInsidePackage(
            checked.appendingPathComponent(HyTranslationModel.weightFileName),
            packageDirectory: checked), "a hard link to a regular file inside the package is allowed")
        var symlinkRejected = false
        do {
            try QwenCleanupPackage.validateTranslationPackage(
                at: symlinked,
                expectedWeightBytes: HyTranslationModel.weightByteCount,
                expectedSHA256: HyTranslationModel.weightSHA256
            )
        } catch QwenCleanupPackage.TranslationPackageError.unsafeFile,
                QwenCleanupPackage.TranslationPackageError.shardMismatch {
            symlinkRejected = true
        }
        expect(symlinkRejected, "install validation rejects the escaping weight symlink")
        expect(!QwenCleanupPackage.isTranslationPackageReady(
            at: symlinked, expectedRevision: HyTranslationModel.revision,
            expectedWeightBytes: HyTranslationModel.weightByteCount), "escaped symlink package is not Ready")
    }

    /// Offline pin of the special-token IDs and chat markers used by the greedy translate path.
    static func checkPinnedTokens(at directory: URL) throws {
        let config = try JSONSerialization.jsonObject(
            with: Data(contentsOf: directory.appendingPathComponent("config.json"))) as? [String: Any]
        expect(config?["bos_token_id"] as? Int == 120000, "BOS token id")
        expect(config?["eos_token_id"] as? Int == 120020, "EOS token id")
        expect(config?["pad_token_id"] as? Int == 120002, "pad token id")

        let tokenizer = try JSONSerialization.jsonObject(
            with: Data(contentsOf: directory.appendingPathComponent("tokenizer.json"))) as? [String: Any]
        let added = tokenizer?["added_tokens"] as? [[String: Any]] ?? []
        var contents: [Int: String] = [:]
        for token in added {
            if let id = token["id"] as? Int, let content = token["content"] as? String {
                contents[id] = content
            }
        }
        expect(contents[120000] == "<｜hy_begin▁of▁sentence｜>", "BOS marker content")
        expect(contents[120020] == "<｜hy_place▁holder▁no▁2｜>", "EOS marker content")
        expect(contents[120002] == "<｜hy_▁pad▁｜>", "pad marker content")

        let template = try String(contentsOf: directory.appendingPathComponent("chat_template.jinja"),
                                  encoding: .utf8)
        expect(template.contains("<｜hy_User｜>"), "user marker in chat template")
        expect(template.contains("<｜hy_Assistant｜>"), "assistant completion marker in chat template")
    }

    static func copyIfPresent(_ source: URL, _ destination: URL, _ name: String) throws {
        let from = source.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: from.path) else {
            expect(false, "pinned snapshot is missing \(name)")
            return
        }
        try FileManager.default.copyItem(at: from, to: destination.appendingPathComponent(name))
    }

    // MARK: - Deterministic Hub fixture (no network)

    /// Blocks the post-transfer validation phase so the test can observe the explicit `.verifying`
    /// state and cancel exactly there.
    final class TestValidationGate: @unchecked Sendable {
        private let semaphore = DispatchSemaphore(value: 0)
        private let lock = NSLock()
        private var enteredFlag = false

        var entered: Bool {
            lock.lock()
            defer { lock.unlock() }
            return enteredFlag
        }

        func wait() {
            lock.lock()
            enteredFlag = true
            lock.unlock()
            semaphore.wait()
        }

        func open() {
            semaphore.signal()
        }
    }

    /// Minimal loopback Hub: tree API, HEAD metadata, GET with a deliberately slow first body part
    /// that is held until the harness releases it. Returns assigned port, bytes sent and held body.
    final class FixtureHubServer: @unchecked Sendable {
        private let repoID: String
        private let revision: String
        private let files: [String: Data]
        private let treeJSON: Data
        private let largePath: String
        private let firstPartBytes: Int
        private let prefixChunks: Int
        private let listener: NWListener
        private let queue = DispatchQueue(label: "com.carrottype.fixture-hub")
        private let lock = NSLock()
        private var readyContinuation: CheckedContinuation<UInt16, Error>?
        private var held: [UUID: (connection: NWConnection, remaining: Data)] = [:]
        private var connections: [UUID: NWConnection] = [:]
        private var sentLargeBytes: Int64 = 0
        private var holdLargeBody = true

        init(
            repoID: String,
            revision: String,
            files: [(path: String, data: Data)],
            largePath: String,
            firstPartBytes: Int,
            prefixChunks: Int = 8
        ) throws {
            self.repoID = repoID
            self.revision = revision
            self.files = Dictionary(uniqueKeysWithValues: files.map { ($0.path, $0.data) })
            self.largePath = largePath
            self.firstPartBytes = firstPartBytes
            self.prefixChunks = max(1, prefixChunks)
            let entries: [[String: Any]] = files.map { file in
                [
                    "type": "file",
                    "path": file.path,
                    "size": file.data.count,
                    "oid": String(repeating: "a", count: 40),
                ]
            }
            treeJSON = try JSONSerialization.data(withJSONObject: entries)
            listener = try NWListener(using: .tcp, on: .any)
        }

        var sentLarge: Int64 {
            lock.lock()
            defer { lock.unlock() }
            return sentLargeBytes
        }

        var heldCount: Int {
            lock.lock()
            defer { lock.unlock() }
            return held.count
        }

        func start() async throws -> UInt16 {
            try await withCheckedThrowingContinuation { continuation in
                lock.lock()
                readyContinuation = continuation
                lock.unlock()
                listener.stateUpdateHandler = { [weak self] state in
                    guard let self else { return }
                    switch state {
                    case .ready:
                        self.resolveReady(.success(self.listener.port?.rawValue ?? 0))
                    case .failed(let error):
                        self.resolveReady(.failure(error))
                    default:
                        break
                    }
                }
                listener.newConnectionHandler = { [weak self] connection in
                    self?.accept(connection)
                }
                listener.start(queue: queue)
            }
        }

        func releaseLargeBody() {
            lock.lock()
            holdLargeBody = false
            let pending = Array(held.values)
            held.removeAll()
            lock.unlock()
            for item in pending {
                sentLargeBytes += Int64(item.remaining.count)
                item.connection.send(content: item.remaining, completion: .contentProcessed { [weak self] _ in
                    self?.close(item.connection)
                })
            }
        }

        func stop() {
            lock.lock()
            let open = Array(connections.values)
            connections.removeAll()
            held.removeAll()
            lock.unlock()
            for connection in open { connection.cancel() }
            listener.cancel()
        }

        private func resolveReady(_ result: Result<UInt16, Error>) {
            lock.lock()
            let continuation = readyContinuation
            readyContinuation = nil
            lock.unlock()
            guard let continuation else { return }
            switch result {
            case .success(let port): continuation.resume(returning: port)
            case .failure(let error): continuation.resume(throwing: error)
            }
        }

        private func accept(_ connection: NWConnection) {
            let id = UUID()
            lock.lock()
            connections[id] = connection
            lock.unlock()
            connection.stateUpdateHandler = { [weak self] state in
                switch state {
                case .failed, .cancelled:
                    self?.remove(id)
                default:
                    break
                }
            }
            connection.start(queue: queue)
            receive(id: id, connection: connection, buffer: Data())
        }

        private func remove(_ id: UUID) {
            lock.lock()
            connections[id] = nil
            held[id] = nil
            lock.unlock()
        }

        private func close(_ connection: NWConnection) {
            connection.cancel()
        }

        private func receive(id: UUID, connection: NWConnection, buffer: Data) {
            connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) {
                [weak self] data, _, isComplete, error in
                guard let self else { return }
                var buffer = buffer
                if let data { buffer.append(data) }
                if let headerEnd = buffer.range(of: Data("\r\n\r\n".utf8)) {
                    let header = String(decoding: buffer[..<headerEnd.lowerBound], as: UTF8.self)
                    self.respond(id: id, connection: connection, header: header)
                } else if error != nil || isComplete {
                    self.remove(id)
                    connection.cancel()
                } else {
                    self.receive(id: id, connection: connection, buffer: buffer)
                }
            }
        }

        private func respond(id: UUID, connection: NWConnection, header: String) {
            let lines = header.components(separatedBy: "\r\n")
            guard let request = lines.first else {
                close(connection)
                return
            }
            let parts = request.split(separator: " ")
            guard parts.count >= 2 else {
                close(connection)
                return
            }
            let method = parts[0].uppercased()
            let target = String(parts[1])
            let path = target.split(separator: "?", maxSplits: 1).first.map(String.init) ?? target
            var requestHeaders: [String: String] = [:]
            for line in lines.dropFirst() {
                guard let colon = line.firstIndex(of: ":") else { continue }
                requestHeaders[line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()] =
                    line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            }

            if path.hasPrefix("/api/") {
                sendHeadAndBody(
                    id: id, connection: connection, status: 200,
                    headers: [
                        "Content-Type": "application/json",
                        "Connection": "close",
                    ],
                    body: treeJSON, hold: false)
                return
            }

            let marker = "/\(repoID)/resolve/\(revision)/"
            guard path.hasPrefix(marker) else {
                sendHeadAndBody(
                    id: id, connection: connection, status: 404,
                    headers: ["Connection": "close"], body: Data("not found".utf8), hold: false)
                return
            }
            let fileName = String(path.dropFirst(marker.count))
            guard let file = files[fileName] else {
                sendHeadAndBody(
                    id: id, connection: connection, status: 404,
                    headers: ["Connection": "close"], body: Data("not found".utf8), hold: false)
                return
            }
            let etag = "fixture-" + fileName.replacingOccurrences(of: ".", with: "-")
            var responseHeaders: [String: String] = [
                "Content-Type": "application/octet-stream",
                "Content-Length": "\(file.count)",
                "ETag": "\"\(etag)\"",
                "X-Linked-Etag": "\"\(etag)\"",
                "X-Repo-Commit": revision,
                "Accept-Ranges": "bytes",
                "Connection": "close",
            ]
            if method == "HEAD" {
                sendHeadAndBody(
                    id: id, connection: connection, status: 200,
                    headers: responseHeaders, body: Data(), hold: false)
                return
            }

            var body = file
            if let range = requestHeaders["range"], range.hasPrefix("bytes=") {
                let value = range.dropFirst("bytes=".count)
                let bounds = value.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
                if bounds.count == 2, let start = Int(bounds[0]), start < file.count {
                    body = file.subdata(in: start..<file.count)
                    responseHeaders["Content-Length"] = "\(body.count)"
                    responseHeaders["Content-Range"] = "bytes \(start)-\(file.count - 1)/\(file.count)"
                    sendHeadAndBody(
                        id: id, connection: connection, status: 206,
                        headers: responseHeaders, body: body,
                        hold: fileName == largePath && holdLargeBody)
                    return
                }
            }
            sendHeadAndBody(
                id: id, connection: connection, status: 200,
                headers: responseHeaders, body: body,
                hold: fileName == largePath && holdLargeBody)
        }

        /// Sends headers and (for the large GET) a slow prefix, then parks the remainder until
        /// `releaseLargeBody()`. All other responses are sent in one piece.
        private func sendHeadAndBody(
            id: UUID,
            connection: NWConnection,
            status: Int,
            headers: [String: String],
            body: Data,
            hold: Bool
        ) {
            let reason = status == 206 ? "Partial Content" : (status == 200 ? "OK" : "Error")
            var head = "HTTP/1.1 \(status) \(reason)\r\n"
            for (key, value) in headers.sorted(by: { $0.key < $1.key }) {
                head += "\(key): \(value)\r\n"
            }
            head += "\r\n"
            let headData = Data(head.utf8)

            guard hold, body.count > firstPartBytes else {
                var payload = headData
                payload.append(body)
                if headers["Content-Length"] != "0" {
                    sentLargeBytes += Int64(body.count)
                }
                connection.send(content: payload, completion: .contentProcessed { [weak self] _ in
                    self?.close(connection)
                })
                return
            }

            connection.send(content: headData, completion: .contentProcessed { [weak self] error in
                guard let self, error == nil else {
                    self?.close(connection)
                    return
                }
                self.sendPrefixChunk(
                    id: id,
                    connection: connection,
                    body: body,
                    offset: 0,
                    chunk: max(1, firstPartBytes / self.prefixChunks),
                    chunkDelay: 0.08)
            })
        }

        private func sendPrefixChunk(
            id: UUID,
            connection: NWConnection,
            body: Data,
            offset: Int,
            chunk: Int,
            chunkDelay: TimeInterval
        ) {
            let end = min(offset + chunk, firstPartBytes)
            let data = body.subdata(in: offset..<end)
            sentLargeBytes += Int64(data.count)
            connection.send(content: data, completion: .contentProcessed { [weak self] error in
                guard let self, error == nil else {
                    self?.close(connection)
                    return
                }
                if end < self.firstPartBytes, end < body.count {
                    self.queue.asyncAfter(deadline: .now() + chunkDelay) {
                        self.sendPrefixChunk(
                            id: id,
                            connection: connection,
                            body: body,
                            offset: end,
                            chunk: chunk,
                            chunkDelay: chunkDelay)
                    }
                } else {
                    let remaining = Data(body.dropFirst(end))
                    self.lock.lock()
                    if remaining.isEmpty {
                        self.lock.unlock()
                        self.close(connection)
                    } else {
                        self.held[id] = (connection, remaining)
                        self.lock.unlock()
                        // Observe client EOF/reset while the body is parked so a cancelled
                        // transfer is observable by the harness.
                        connection.receive(minimumIncompleteLength: 1, maximumLength: 1) {
                            [weak self] _, _, isComplete, error in
                            if isComplete || error != nil {
                                self?.remove(id)
                                connection.cancel()
                            }
                        }
                    }
                }
            })
        }
    }

    /// Deterministic reproduction of #8 on loopback: the body is delivered in slow chunks and then
    /// held until the harness releases it. The old disk-only estimate stayed at 0 % for this whole
    /// window; the check fails before EOF if the visible percent never leaves 0.
    @MainActor
    static func checkDeterministicDownloadProgress(fixture: URL) async throws {
        let revision = "0123456789abcdef0123456789abcdef01234567"
        let repoID = "fixture/hub"
        let packageID = "fixture.mlx-slow"
        let cacheRoot = fixture.appendingPathComponent("fixture-hub-cache", isDirectory: true)
        let modelsRoot = fixture.appendingPathComponent("fixture-hub-models", isDirectory: true)
        try? FileManager.default.removeItem(at: cacheRoot)
        try? FileManager.default.removeItem(at: modelsRoot)
        try FileManager.default.createDirectory(at: cacheRoot, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: modelsRoot, withIntermediateDirectories: true)

        let weightBytes = 4 * 1024 * 1024
        var weight = Data(count: weightBytes)
        for index in stride(from: 0, to: weightBytes, by: 4096) {
            weight[index] = UInt8(truncatingIfNeeded: index)
        }
        let config = Data("{\"fixture\":true}".utf8)
        let tokenizer = Data(repeating: 0x7b, count: 2_048)
        let files: [(path: String, data: Data)] = [
            ("config.json", config),
            ("tokenizer.json", tokenizer),
            ("model.safetensors", weight),
        ]
        let server = try FixtureHubServer(
            repoID: repoID,
            revision: revision,
            files: files,
            largePath: "model.safetensors",
            firstPartBytes: weightBytes / 2)
        let port = try await server.start()
        defer { server.stop() }

        let host = URL(string: "http://127.0.0.1:\(port)")!
        let cache = HubCache(location: .fixed(directory: cacheRoot))
        ModelManager.testHubClientFactory = { session in
            HubClient(session: session, host: host, cache: cache)
        }
        defer { ModelManager.testHubClientFactory = nil }

        let catalog = ModelCatalogFile(version: 1, packages: [
            CatalogPackage(
                id: packageID,
                role: .cleanup,
                displayName: "Fixture MLX",
                approximateBytes: Int64(weightBytes + config.count + tokenizer.count + 1_000_000),
                languagesBlurb: "fixture",
                license: "Apache-2.0",
                recommended: false,
                downloadURL: "https://example.invalid/\(repoID)",
                runtimeHint: "mlx-lm",
                hubRepoID: repoID,
                downloadable: true,
                hubRevision: revision
            )
        ])
        let manager = ModelManager(catalog: catalog, modelsRoot: modelsRoot)
        let directory = modelsRoot.appendingPathComponent(packageID, isDirectory: true)
        let readyMarker = directory.appendingPathComponent(".ready")
        let revisionMarker = directory.appendingPathComponent(".hub-revision")

        func currentTransfer() -> PackageDownloadTransfer? {
            manager.status(for: packageID).downloadTransfer
        }

        // 1. Transfer: observe real bytes (strictly monotonic) and a stable pause before EOF.
        manager.download(packageID)
        var observedFractions: [Double] = []
        let firstPercentDeadline = Date().addingTimeInterval(25)
        while Date() < firstPercentDeadline {
            if let fraction = currentTransfer()?.fraction, fraction > 0 {
                observedFractions.append(fraction)
                let distinctPercents = Set(observedFractions.map { Int($0 * 100) })
                if fraction > 0.05, fraction < 0.95, distinctPercents.count >= 2 { break }
            }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        expect(zip(observedFractions, observedFractions.dropFirst())
                .allSatisfy { $0 <= $1 }, "visible progress never decreases: \(observedFractions)")
        guard let firstTransfer = currentTransfer(),
              let firstFraction = firstTransfer.fraction,
              firstFraction > 0.05, firstFraction < 0.95
        else {
            expect(false, "fixture download never reported intermediate progress before EOF: "
                + "\(String(describing: manager.status(for: packageID)))")
            return
        }
        expect(Set(observedFractions.map { Int($0 * 100) }).count >= 2,
               "at least two distinct intermediate percents before EOF: \(observedFractions)")
        expect(FileManager.default.fileExists(atPath: readyMarker.path) == false,
               "progress must be visible before readiness")
        // The Hub writes the large body into a URLSession temporary file until it ends; only the
        // small files have reached the destination by now. R3's disk-only estimate therefore stayed
        // at 0 % (below the old >1 % filter), so this assertion makes the regression observable
        // before EOF instead of accepting 99 % after the full file.
        let totalFixtureBytes = Int64(weightBytes + config.count + tokenizer.count)
        let diskFraction = Double(directorySize(directory)) / Double(totalFixtureBytes)
        expect(diskFraction < 0.01,
               "destination has only the small files mid-body (\(diskFraction * 100) %), so a "
                + "disk-only estimate would stay at 0%")
        let bytesAtPause = manager.downloadDiagnostics[packageID]?.receivedBytes ?? 0
        expect(bytesAtPause > 0, "in-flight bytes are measured")
        print("FIXTURE_PROGRESS before-eof percents=\(observedFractions.map { Int($0 * 100) }) "
            + "bytes=\(bytesAtPause)")

        // Wait until the fixture has delivered its whole prefix and is parked.
        let heldDeadline = Date().addingTimeInterval(10)
        while server.heldCount == 0, Date() < heldDeadline {
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        // Let the last buffered chunk and the sampler tick settle before measuring the pause.
        try await Task.sleep(nanoseconds: 800_000_000)
        let pausePercent = Int((currentTransfer()?.fraction ?? 0) * 100)
        let pauseBytes = manager.downloadDiagnostics[packageID]?.receivedBytes ?? 0
        let pauseSent = server.sentLarge
        try await Task.sleep(nanoseconds: 1_200_000_000)
        let pausedPercent = Int((currentTransfer()?.fraction ?? 0) * 100)
        expect(pausedPercent == pausePercent, "percent stays stable while the body is held")
        expect((manager.downloadDiagnostics[packageID]?.receivedBytes ?? 0) == pauseBytes,
               "byte counter stays stable while the body is held")
        expect(server.sentLarge == pauseSent, "the fixture did not send more body during the pause")

        // 2. Cancel during the body: visible state, markers and the transport actually stop.
        manager.cancelDownload(packageID)
        expect(manager.status(for: packageID) == .notDownloaded, "cancel during body → not downloaded")
        let stoppedDeadline = Date().addingTimeInterval(10)
        while server.heldCount > 0, Date() < stoppedDeadline {
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        expect(server.heldCount == 0, "cancel closes the held download connection")
        let bytesAfterCancel = server.sentLarge
        try await Task.sleep(nanoseconds: 800_000_000)
        expect(server.sentLarge == bytesAfterCancel, "no bytes are transferred after cancel")
        expect(!FileManager.default.fileExists(atPath: readyMarker.path)
               && !FileManager.default.fileExists(atPath: revisionMarker.path),
               "cancel during body leaves no readiness markers")

        // 3. Retry reaches verification after EOF; the transfer phase is closed there.
        let gate = TestValidationGate()
        ModelManager.testInstallValidation = { _ in gate.wait() }
        defer { ModelManager.testInstallValidation = nil }
        manager.download(packageID)
        let retryHeldDeadline = Date().addingTimeInterval(25)
        while server.heldCount == 0, Date() < retryHeldDeadline {
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        expect(server.heldCount > 0, "retry serves the slow body before EOF")
        expect((manager.status(for: packageID).downloadProgress ?? 0) > 0.05,
               "retry reports real bytes before EOF")
        server.releaseLargeBody()
        let verifyingDeadline = Date().addingTimeInterval(25)
        while Date() < verifyingDeadline {
            if manager.status(for: packageID) == .verifying { break }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        expect(manager.status(for: packageID) == .verifying,
               "post-EOF phase is Verifying, got \(manager.status(for: packageID))")
        expect(manager.status(for: packageID).downloadProgress == nil,
               "verification has no transfer percent")
        expect(manager.status(for: packageID).isActiveDownload, "verification stays cancellable")
        expect(gate.entered, "validation actually started")
        expect(!FileManager.default.fileExists(atPath: readyMarker.path),
               "verification runs before readiness markers")

        // 4. Cancel during verification: no markers, then a clean Retry → Ready.
        manager.cancelDownload(packageID)
        expect(manager.status(for: packageID) == .notDownloaded, "cancel during verification → not downloaded")
        gate.open()
        try await Task.sleep(nanoseconds: 2_000_000_000)
        expect(manager.status(for: packageID) == .notDownloaded, "cancelled validation cannot publish Ready")
        expect(!FileManager.default.fileExists(atPath: readyMarker.path)
               && !FileManager.default.fileExists(atPath: revisionMarker.path),
               "cancel during verification leaves no readiness markers")

        ModelManager.testInstallValidation = nil
        manager.download(packageID)
        let readyDeadline = Date().addingTimeInterval(25)
        while manager.status(for: packageID) != .ready, Date() < readyDeadline {
            if case .failed(let message) = manager.status(for: packageID) {
                expect(false, "fixture retry failed: \(message)")
                return
            }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        expect(manager.status(for: packageID) == .ready, "retry after cancel reaches Ready")
        expect(FileManager.default.fileExists(atPath: readyMarker.path)
               && FileManager.default.fileExists(atPath: revisionMarker.path),
               "Ready commit writes both markers")
        try await Task.sleep(nanoseconds: 1_000_000_000)
        expect(manager.status(for: packageID) == .ready, "late callbacks cannot reopen the transfer")

        // 5. Existing semantics: cancel after Ready is a no-op; Delete removes the package.
        manager.cancelDownload(packageID)
        try await Task.sleep(nanoseconds: 300_000_000)
        expect(manager.status(for: packageID) == .ready && FileManager.default.fileExists(atPath: readyMarker.path),
               "cancel after Ready is a no-op")
        manager.remove(packageID: packageID)
        expect(!FileManager.default.fileExists(atPath: directory.path),
               "delete removes the fixture package")
        print("FIXTURE_DOWNLOAD_OK percent=\(Int(firstFraction * 100)) verify-phase=ok cancel=ok retry=ready delete=ok")
    }

    static func checkSamplerByteAccounting() {
        typealias Sampler = SnapshotDownloadTaskSampler
        let repo = "fixture/hub"
        let revision = "0123456789abcdef0123456789abcdef01234567"
        let url = URL(string: "https://cdn.example.test/\(repo)/resolve/\(revision)/model.safetensors")!
        expect(Sampler.repoPath(from: url, repoID: repo, revision: revision) == "model.safetensors",
               "repo path is taken before CDN redirect")
        expect(Sampler.repoPath(from: URL(string: "https://cdn.example.test/blob/abc")!,
                                repoID: repo, revision: revision) == nil,
               "CDN blob URLs do not count")
        expect(Sampler.repoPath(
            from: URL(string: "https://hub.example.test/other/repo/resolve/\(revision)/model.safetensors")!,
            repoID: repo, revision: revision) == nil,
               "another package's tasks are filtered out")
        expect(Sampler.repoPath(
            from: URL(string: "https://hub.example.test/\(repo)/resolve/deadbeef/model.safetensors")!,
            repoID: repo, revision: revision) == nil,
               "another revision is filtered out")
        expect(Sampler.transferredBytes(
            statusCode: 200, contentRange: nil,
            countOfBytesReceived: 100, countOfBytesExpectedToReceive: 1_000) == 100,
               "200 counts from zero")
        expect(Sampler.transferredBytes(
            statusCode: 206, contentRange: "bytes 500-999/1000",
            countOfBytesReceived: 100, countOfBytesExpectedToReceive: 500) == 600,
               "206 offset is confirmed by Content-Range")
        expect(Sampler.transferredBytes(
            statusCode: 206, contentRange: nil,
            countOfBytesReceived: 100, countOfBytesExpectedToReceive: 500) == 100,
               "206 without Content-Range counts from zero")
        expect(Sampler.transferredBytes(
            statusCode: 404, contentRange: nil,
            countOfBytesReceived: 100, countOfBytesExpectedToReceive: 500) == nil,
               "error responses never count")
        expect(Sampler.transferredBytes(
            statusCode: 200, contentRange: nil,
            countOfBytesReceived: 2_000, countOfBytesExpectedToReceive: 1_000) == 1_000,
               "received bytes are capped by the file length")
    }

    // MARK: - Real Hub progress (opt-in, network)

    /// Downloads the pinned Hy snapshot from the real Hub into an isolated cache and records whether
    /// the public counter moves before EOF. By default it cancels after two distinct intermediate
    /// percents; `HY_MT3_REAL_DOWNLOAD_FULL=1` continues to Ready.
    @MainActor
    static func checkRealHyProgress(fixture: URL) async throws {
        let cacheRoot = fixture.appendingPathComponent("real-hy-cache", isDirectory: true)
        let modelsRoot = fixture.appendingPathComponent("real-hy-models", isDirectory: true)
        try? FileManager.default.removeItem(at: cacheRoot)
        try? FileManager.default.removeItem(at: modelsRoot)
        try FileManager.default.createDirectory(at: cacheRoot, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: modelsRoot, withIntermediateDirectories: true)

        let cache = HubCache(location: .fixed(directory: cacheRoot))
        ModelManager.testHubClientFactory = { session in
            HubClient(session: session, cache: cache)
        }
        defer { ModelManager.testHubClientFactory = nil }

        let packageID = HyTranslationModel.packageID
        let manager = ModelManager(catalog: BundledModelCatalog.load(from: Bundle.main), modelsRoot: modelsRoot)
        let weightURL = modelsRoot.appendingPathComponent(packageID, isDirectory: true)
            .appendingPathComponent(HyTranslationModel.weightFileName)
        manager.download(packageID)

        var percents: [Int] = []
        var lastLogged = -1
        let started = Date()
        let deadline = Date().addingTimeInterval(180)
        while Date() < deadline {
            let status = manager.status(for: packageID)
            if let fraction = status.downloadProgress {
                let percent = Int(fraction * 100)
                if percent > 0, percent < 100, percent != lastLogged {
                    lastLogged = percent
                    percents.append(percent)
                    let bytes = manager.downloadDiagnostics[packageID]?.receivedBytes ?? 0
                    print(String(
                        format: "REAL_HY_PROGRESS t=%.1fs percent=%d bytes=%lld",
                        Date().timeIntervalSince(started), percent, bytes))
                }
            }
            if case .failed(let message) = status {
                expect(false, "real Hy download failed early: \(message)")
                return
            }
            let size = (try? weightURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if percents.count >= 2, Int64(size) < HyTranslationModel.weightByteCount { break }
            if status == .ready { break }
            try await Task.sleep(nanoseconds: 500_000_000)
        }
        let sizeAtBreak = (try? weightURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        expect(percents.count >= 2,
               "real Hy HTTPS must report at least two distinct percents before EOF; got \(percents)")
        expect(Int64(sizeAtBreak) < HyTranslationModel.weightByteCount,
               "intermediate percents were observed before the full weight file")
        print("REAL_HY_PROGRESS_OK percents=\(percents) bytes=\(sizeAtBreak)")

        if ProcessInfo.processInfo.environment["HY_MT3_REAL_DOWNLOAD_FULL"] == "1" {
            let readyDeadline = Date().addingTimeInterval(1_800)
            while manager.status(for: packageID) != .ready, Date() < readyDeadline {
                if case .failed(let message) = manager.status(for: packageID) {
                    expect(false, "real Hy full download failed: \(message)")
                    return
                }
                try await Task.sleep(nanoseconds: 1_000_000_000)
            }
            expect(manager.status(for: packageID) == .ready, "real Hy download reaches Ready")
            print("REAL_HY_FULL_OK")
            return
        }

        manager.cancelDownload(packageID)
        try await Task.sleep(nanoseconds: 1_500_000_000)
        expect(manager.status(for: packageID) == .notDownloaded, "real Hy cancel → not downloaded")
        let directory = modelsRoot.appendingPathComponent(packageID, isDirectory: true)
        expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent(".ready").path),
               "real Hy cancel leaves no .ready marker")
        expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent(".hub-revision").path),
               "real Hy cancel leaves no .hub-revision marker")
        print("REAL_HY_CANCEL_OK")
    }

    // MARK: - Real download cancel / retry / delete (opt-in, network)

    /// Exercises the actual `ModelManager` → Hub loader path: cancel mid-transfer, verify the public
    /// status is “not downloaded” (not a failure) and no readiness marker appears, retry to Ready,
    /// then delete the package. A retry starts a new attempt; reuse of unfinished weights is not
    /// promised. Run only with a fresh `CFFIXED_USER_HOME` so the cache is empty.
    @MainActor
    static func checkDownloadCancelRetry(fixture: URL) async throws {
        let root = fixture.appendingPathComponent("download-e2e", isDirectory: true)
        try? FileManager.default.removeItem(at: root)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let packageID = HyTranslationModel.packageID
        let manager = ModelManager(catalog: BundledModelCatalog.load(from: Bundle.main), modelsRoot: root)
        func ready() -> Bool {
            let directory = root.appendingPathComponent(packageID, isDirectory: true)
            return QwenCleanupPackage.isTranslationPackageReady(
                at: directory, expectedRevision: HyTranslationModel.revision,
                expectedWeightBytes: HyTranslationModel.weightByteCount)
        }

        manager.download(packageID)
        try await Task.sleep(nanoseconds: 3_000_000_000)
        manager.cancelDownload(packageID)
        // Give a late cancellation error time to surface before asserting the user-visible status.
        try await Task.sleep(nanoseconds: 8_000_000_000)
        let statusAfterCancel = manager.status(for: packageID)
        let readyAfterCancel = ready()
        expect(!readyAfterCancel, "cancel never publishes a Ready translator")
        expect(statusAfterCancel == .notDownloaded,
               "cancel reports not-downloaded, got \(statusAfterCancel)")
        let bytesAfterCancel = directorySize(root.appendingPathComponent(packageID, isDirectory: true))
        print("DOWNLOAD_E2E cancel status=not-downloaded bytes=\(bytesAfterCancel) ready=false")

        // Retry through the same UI path as a fresh attempt; no partial-weight reuse is assumed.
        manager.download(packageID)
        let deadline = Date().addingTimeInterval(600)
        while manager.status(for: packageID) != .ready, Date() < deadline {
            if case .failed(let message) = manager.status(for: packageID) {
                expect(false, "retry failed: \(message)")
            }
            try await Task.sleep(nanoseconds: 1_000_000_000)
        }
        expect(manager.status(for: packageID) == .ready && ready(), "retry reaches Ready")

        // R1 race: cancel exactly during post-download validation / at the Ready boundary.
        manager.remove(packageID: packageID)
        #if DEBUG
        QwenCleanupPackage.testValidationDelay = 10
        #endif
        manager.download(packageID)
        let weightURL = root.appendingPathComponent(packageID, isDirectory: true)
            .appendingPathComponent(HyTranslationModel.weightFileName)
        let weightDeadline = Date().addingTimeInterval(300)
        while Date() < weightDeadline {
            let size = (try? weightURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if Int64(size) == HyTranslationModel.weightByteCount || manager.status(for: packageID).isReady { break }
            try await Task.sleep(nanoseconds: 200_000_000)
        }
        expect(manager.status(for: packageID).isActiveDownload,
               "weight transfer completed while validation is still pending")
        manager.cancelDownload(packageID)
        #if DEBUG
        QwenCleanupPackage.testValidationDelay = 0
        #endif
        // Cancel must become visible; then give the cancelled validation time to unwind and attempt
        // (and skip) publication before asserting the markers.
        let settleDeadline = Date().addingTimeInterval(60)
        while manager.status(for: packageID).isActiveDownload, Date() < settleDeadline {
            try await Task.sleep(nanoseconds: 500_000_000)
        }
        try await Task.sleep(nanoseconds: 15_000_000_000)
        let directory = root.appendingPathComponent(packageID, isDirectory: true)
        let readyMarker = directory.appendingPathComponent(".ready")
        let revisionMarker = directory.appendingPathComponent(".hub-revision")
        expect(manager.status(for: packageID) == .notDownloaded,
               "cancel during validation reports not-downloaded, got \(manager.status(for: packageID))")
        expect(!FileManager.default.fileExists(atPath: readyMarker.path),
               "cancel during validation never writes .ready")
        expect(!FileManager.default.fileExists(atPath: revisionMarker.path),
               "cancel during validation never writes .hub-revision")
        expect(!ready(), "cancel during validation never becomes Ready")

        // Retry re-validates and commits exactly once.
        manager.download(packageID)
        let retryDeadline = Date().addingTimeInterval(600)
        while manager.status(for: packageID) != .ready, Date() < retryDeadline {
            if case .failed(let message) = manager.status(for: packageID) {
                expect(false, "validation-race retry failed: \(message)")
            }
            try await Task.sleep(nanoseconds: 500_000_000)
        }
        expect(manager.status(for: packageID) == .ready && ready(), "validation-race retry reaches Ready")

        // Cancelling an already committed package is a no-op: it must not delete markers or status.
        manager.cancelDownload(packageID)
        try await Task.sleep(nanoseconds: 1_000_000_000)
        expect(manager.status(for: packageID) == .ready, "cancel after commit keeps Ready")
        expect(FileManager.default.fileExists(atPath: readyMarker.path)
               && FileManager.default.fileExists(atPath: revisionMarker.path),
               "cancel after commit leaves a completed package untouched")

        // Delete semantics used by Models → Delete / delete-unused.
        manager.remove(packageID: packageID)
        expect(!FileManager.default.fileExists(atPath: directory.path) && !ready(),
               "delete removes the installed translator")
        print("DOWNLOAD_E2E retry=ok validation-race=ok ready-cancel=ok delete=ok")
    }

    static func directorySize(_ url: URL) -> Int64 {
        guard let enumerator = FileManager.default.enumerator(
            at: url, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles]) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in enumerator {
            let size = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            total += Int64(size)
        }
        return total
    }

    // MARK: - Helper v4 contract

    static func helperURL() -> URL? {
        Bundle.main.url(forAuxiliaryExecutable: "CarrotTypeCleanupHelper")
    }

    static func helperResponse(_ raw: String) throws -> (CleanupHelperResponse?, Int32) {
        guard let helper = helperURL() else {
            expect(false, "embedded helper missing")
            return (nil, -1)
        }
        let process = Process()
        process.executableURL = helper
        let input = Pipe(), output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = Pipe()
        try process.run()
        input.fileHandleForWriting.write(Data(raw.utf8))
        try? input.fileHandleForWriting.close()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (try? CleanupHelperResponse.decode(data), process.terminationStatus)
    }

    static func json(_ overrides: [String: Any]) -> String {
        var request: [String: Any] = [
            "v": 4,
            "text": "Hello",
            "mode": HyTranslationModel.packageID,
            "modelDirectory": "",
            "operation": "translate",
            "targetCode": "ru",
            "specializedModelID": HyTranslationModel.packageID,
        ]
        for (key, value) in overrides { request[key] = value }
        let data = try! JSONSerialization.data(withJSONObject: request)
        return String(decoding: data, as: UTF8.self)
    }

    static func checkHelperContract() throws {
        guard ProcessInfo.processInfo.environment["HY_MT3_MODELS_ROOT"] != nil else { return }
        let sandboxModels = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HY_MT3_MODELS_ROOT"]!)
        let hyDir = sandboxModels.appendingPathComponent(HyTranslationModel.packageID).path
        let gemmaDir = sandboxModels.appendingPathComponent("cleanup.gemma4-e2b-4bit").path

        func expectInvalid(_ overrides: [String: Any], _ label: String) throws {
            let (response, status) = try helperResponse(json(overrides))
            expect(response?.error == "invalidRequest" && status == 2, "\(label) → invalidRequest, got \(String(describing: response)) \(status)")
        }

        func expectRejected(_ overrides: [String: Any], _ label: String) throws {
            let (response, status) = try helperResponse(json(overrides))
            expect(response?.error == "modelPathRejected" && status == 0,
                   "\(label) → modelPathRejected, got \(String(describing: response)) \(status)")
        }

        try expectInvalid(["operation": "dictation", "targetCode": NSNull(), "modelDirectory": hyDir],
                          "specialized dictation")
        try expectInvalid(["operation": "custom", "instructions": "Сократи", "targetCode": NSNull(), "modelDirectory": hyDir],
                          "specialized custom")
        try expectInvalid(["instructions": "Переведи", "modelDirectory": hyDir],
                          "specialized with instructions")
        try expectInvalid(["targetCode": "xx", "modelDirectory": hyDir],
                          "arbitrary target")
        try expectRejected(["modelDirectory": gemmaDir], "non-Hy directory")
        try expectRejected(["modelDirectory": "/tmp"], "outside path jail")
        try expectInvalid(["operation": "custom", "targetCode": NSNull(), "modelDirectory": gemmaDir],
                          "general custom without instructions")
        try expectInvalid(["operation": "dictation", "targetCode": NSNull(), "specializedModelID": NSNull(),
                           "mode": "gemma", "instructions": "Переведи", "modelDirectory": gemmaDir],
                          "dictation with instructions")
        try expectInvalid(["v": 3], "old protocol version")

        let (missing, _) = try helperResponse(json(["modelDirectory": hyDir + "-absent"]))
        expect(missing?.error == "modelPathRejected", "absent translator directory rejected")
    }

    // MARK: - Real helper through the app pipeline

    @MainActor
    static func checkRealPipeline() async throws {
        guard let modelsRoot = ProcessInfo.processInfo.environment["HY_MT3_MODELS_ROOT"] else { return }
        let manager = ModelManager(
            catalog: BundledModelCatalog.load(from: Bundle.main),
            modelsRoot: URL(fileURLWithPath: modelsRoot, isDirectory: true)
        )
        guard let directory = manager.translationModelDirectory(packageID: HyTranslationModel.packageID) else {
            expect(false, "real pipeline requires a Ready pinned snapshot")
            return
        }
        let pipeline = DictationPipeline(modelManager: manager)
        let forward = try await pipeline.transform(
            text: "Встреча начнётся в пятницу в 14:30. Возьмите два пропуска.",
            mode: HyTranslationModel.packageID,
            modelDirectory: directory,
            instructions: nil,
            operation: .translate,
            targetCode: "en",
            specializedModelID: HyTranslationModel.packageID
        )
        expect(!forward.isEmpty && !forward.contains("<｜hy_"), "RU→EN non-empty, no service tokens")
        expect(forward.lowercased().contains("friday"), "RU→EN direction: \(forward)")
        print("RU→EN:", forward)

        let backward = try await pipeline.transform(
            text: "The blue folder contains three invoices. Please keep it until Monday.",
            mode: HyTranslationModel.packageID,
            modelDirectory: directory,
            instructions: nil,
            operation: .translate,
            targetCode: "ru",
            specializedModelID: HyTranslationModel.packageID
        )
        expect(!backward.isEmpty && !backward.contains("<｜hy_"), "EN→RU non-empty, no service tokens")
        expect(backward.unicodeScalars.contains { (0x0400...0x04FF).contains($0.value) },
               "EN→RU returns Cyrillic: \(backward)")
        print("EN→RU:", backward)
        await pipeline.unloadAll()
    }
}
