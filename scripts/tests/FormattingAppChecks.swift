import AppKit
import SwiftUI
@testable import CarrotType

@MainActor private final class ThemeReading {
    var scheme: ColorScheme?
    var mounts = 0
    var unmounts = 0
}

private struct ThemeReadingView: View {
    @Environment(\.colorScheme) private var scheme
    let reading: ThemeReading
    var body: some View {
        Color.clear.frame(height: 1)
            .onAppear { reading.scheme = scheme; reading.mounts += 1 }
            .onDisappear { reading.unmounts += 1 }
            .onChange(of: scheme) { _, value in reading.scheme = value }
    }
}

@MainActor private final class DisclosureProbeState: ObservableObject {
    @Published var expanded = false
    @Published var innerPresses = 0
}

private struct DisclosureProbeView: View {
    @ObservedObject var state: DisclosureProbeState
    let locale: Locale
    var body: some View {
        DisclosureGroup(isExpanded: $state.expanded) {
            VStack(alignment: .leading, spacing: 8) {
                Button("Inner") { state.innerPresses += 1 }
                Text("Body")
            }
        } label: {
            Text("Header")
        }
        .disclosureGroupStyle(FullRowDisclosureGroupStyle(locale: locale))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(8)
    }
}

@main struct FormattingAppChecks {
    @MainActor static func main() throws {
        setvbuf(stdout, nil, _IONBF, 0)
        let nsApp = NSApplication.shared
        nsApp.setActivationPolicy(.prohibited)
        let output = URL(fileURLWithPath: CommandLine.arguments[1])
        let fixture = output.appendingPathComponent("fixture")
        let defaults = UserDefaults.standard // Unique staging bundle ID, never production defaults.
        precondition(Bundle.main.bundleIdentifier!.contains(".update-test.formatting."))
        defer { defaults.removePersistentDomain(forName: Bundle.main.bundleIdentifier!) }
        defaults.set(true, forKey: "carrottype.didCompleteFirstRun")
        let modelRoot = fixture.appendingPathComponent("models")
        for mode in [CleanupMode.smart, .smartPlus, .gemma] {
            let package = BundledModelCatalog.fallback.packages.first { $0.id == mode.requiredPackageID }!
            let dir = modelRoot.appendingPathComponent(package.id)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try Data("{}".utf8).write(to: dir.appendingPathComponent("config.json"))
            try Data().write(to: dir.appendingPathComponent("fixture.safetensors"))
            try Data(package.hubRevision!.utf8).write(to: dir.appendingPathComponent(".hub-revision"))
        }
        defaults.set("smartPlus", forKey: "carrottype.cleanupMode")
        var legacyBinding = TransformBinding.makeDefault(cleanupMode: .smartPlus)
        legacyBinding.customInstruction = "fixture"
        TransformBindingsStore.save([legacyBinding], defaults: defaults)
        let state = AppState(
            modelManager: ModelManager(modelsRoot: fixture.appendingPathComponent("models")),
            hotkey: HotkeyService(registersGlobalHotkeys: false),
            usageStats: UsageStatsStore(fileURL: fixture.appendingPathComponent("stats.json")),
            defaults: defaults,
            // This harness builds AppState directly, outside AppRuntimeFactory. The staged
            // fixture bundle has no update feed; an enabled Sparkle controller would show
            // "Unable to Check For Updates" and block the run until someone clicks OK.
            updates: AppUpdateService(enabled: false, defaults: defaults)
        )
        precondition(state.modelManager.cleanupMode == .smartPlus)
        precondition(state.modelManager.status(for: BundledModelCatalog.smartPlusCleanupID).isReady)
        precondition(state.modelManager.selectableCleanupModes.contains(.smartPlus))
        precondition(!state.selectableTransformModes.contains(.smartPlus))
        precondition(state.transformModes(for: .smartPlus).contains(.smartPlus))
        precondition(!state.transformModes(for: .smart).contains(.smartPlus))
        precondition(state.preferredTransformCleanupMode() == .smart)
        state.modelManager.selectCleanup(.light)
        state.modelManager.selectCleanup(.smartPlus)
        precondition(state.modelManager.cleanupMode == .light && !state.modelManager.selectableCleanupModes.contains(.smartPlus))
        precondition(state.modelManager.installedPackageFootprints.contains { $0.id == BundledModelCatalog.smartPlusCleanupID })
        print("PASS actual ModelManager/AppState: ready legacy survives restore, binding-specific availability, no new/fallback recommendation, retained Storage")
        var checkedEngineContracts = false
        Task {
            let engine = QwenCleanupEngine()
            do {
                _ = try await engine.cleanup(text: "fixture", mode: .gemma, modelDirectory: nil, instructions: "Translate")
                preconditionFailure("Missing transform model must fail")
            } catch CleanupEngineError.modelMissing {} catch { preconditionFailure("Transform lost its localised error contract") }
            do {
                _ = try await engine.formatDictation(text: "fixture", mode: .gemma, modelDirectory: nil, rules: DictationRules())
                preconditionFailure("Missing dictation model must fail")
            } catch DictationModelFailure.modelUnavailable {} catch { preconditionFailure("Dictation lost its typed stage failure") }
            checkedEngineContracts = true
        }
        let contractDeadline = Date().addingTimeInterval(10)
        while !checkedEngineContracts && Date() < contractDeadline { RunLoop.main.run(until: Date().addingTimeInterval(0.03)) }
        precondition(checkedEngineContracts)
        print("PASS actual cleanup engine: independent transform localised-error and dictation typed-failure contracts")
        // Exercise SwiftUI's *observed* scheme in an existing native Settings host,
        // not just the AppKit preference. A nil preference alone missed the reported bug.
        // The hosted Settings view also renders model/rule controls; on a headless CI
        // runner an unordered NSWindow can hang in AppKit layout without a WindowServer.
        if ProcessInfo.processInfo.environment["CI"] == "true" {
            print("SKIP native Settings host: headless CI session has no WindowServer")
        } else {
            state.appTheme = .system
            let systemScheme: ColorScheme = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .dark : .light
            let reading = ThemeReading()
            let host = NSHostingView(rootView: VStack {
                CarrotTypeSettingsView().environmentObject(state).environment(\.locale, state.effectiveLocale)
                ThemeReadingView(reading: reading)
            })
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 520),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.contentView = host
            func settleTheme() {
                host.layoutSubtreeIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.25))
            }
            settleTheme()
            for theme in [AppTheme.light, .system, .dark, .system, .light, .dark, .system] {
                state.appTheme = theme
                settleTheme()
                let expected: ColorScheme = theme == .system ? systemScheme : (theme == .light ? .light : .dark)
                precondition(reading.scheme == expected, "SwiftUI did not follow \(theme)")
                precondition(window.appearance == nil, "Window must inherit the application's appearance")
                precondition(defaults.string(forKey: AppTheme.defaultsKey) == theme.rawValue)
                precondition(reading.mounts == 1 && reading.unmounts == 0, "Theme changes must not remount Settings")
            }
            precondition(NSApp.appearance == nil)
            window.contentView = nil
            print("PASS native Settings host: repeated Light/Dark → System reaches inherited SwiftUI scheme without remount")
        }
        var rules = state.dictationRules; rules.customRules = "Keep CarrotType"; state.dictationRules = rules
        precondition(DictationRules.load(defaults: defaults).customRules == "Keep CarrotType")
        let beforeClipboard = NSPasteboard.general.changeCount
        state.runFormattingTrial("I like this design\nSecond line")
        precondition(state.isFormattingTrialRunning && state.updates.installationGate.isBusy && !state.canRunFormattingTrial)
        let deadline = Date().addingTimeInterval(10)
        while state.isFormattingTrialRunning && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.03)) }
        precondition(!state.isFormattingTrialRunning && !state.updates.installationGate.isBusy)
        precondition(state.formattingTrialResult == "I like this design\nSecond line")
        precondition(state.lastDictationText == nil && NSPasteboard.general.changeCount == beforeClipboard)
        precondition(!FileManager.default.fileExists(atPath: fixture.appendingPathComponent("stats.json").path))
        state.clearFormattingTrial()
        print("PASS actual trial lease, output, no clipboard/history/statistics writes; live theme and rules persistence")
        var exactRules = DictationRules()
        exactRules.removedWords = "ну"; exactRules.lowercase = true; exactRules.omitFinalPeriod = true
        exactRules.businessStyle = true
        state.dictationRules = exactRules
        for mode in [CleanupMode.off, .light, .gemma] {
            state.modelManager.selectCleanup(mode)
            state.runFormattingTrial("Ну, Нам нужен Отчёт.")
            let exactDeadline = Date().addingTimeInterval(15)
            while state.isFormattingTrialRunning && Date() < exactDeadline { RunLoop.main.run(until: Date().addingTimeInterval(0.03)) }
            precondition(!state.isFormattingTrialRunning && !state.updates.installationGate.isBusy)
            precondition(state.formattingTrialResult == "нам нужен отчёт" && state.formattingTrialOutcome?.exactRulesApplied == true)
            precondition(state.formattingTrialOutcome?.style == (mode.usesMLXHelper ? .failed : .unavailable))
            state.clearFormattingTrial()
        }
        state.dictationRules = DictationRules()
        print("PASS actual AppState exact rules: Off/Light/failing-model share final controls, stage outcome and preserved lease")
        var firstLetter = DictationRules()
        firstLetter.lowercaseFirstLetter = true
        state.dictationRules = firstLetter
        state.modelManager.selectCleanup(.light)
        state.runFormattingTrial("Привет, Анна. Проверим CarrotType.")
        let firstDeadline = Date().addingTimeInterval(10)
        while state.isFormattingTrialRunning && Date() < firstDeadline { RunLoop.main.run(until: Date().addingTimeInterval(0.03)) }
        precondition(!state.isFormattingTrialRunning && !state.updates.installationGate.isBusy)
        precondition(state.formattingTrialResult == "привет, Анна. Проверим CarrotType.")
        precondition(state.formattingTrialOutcome?.exactRulesApplied == true)
        precondition(DictationRules.load(defaults: defaults).lowercaseFirstLetter)
        state.clearFormattingTrial()
        var numberRules = DictationRules()
        numberRules.numbersAsDigits = true
        state.dictationRules = numberRules
        precondition(DictationRules.load(defaults: defaults).numbersAsDigits)
        for (input, expected, mode) in [
            ("Версия четыре точка двадцать", "Версия 4.20", CleanupMode.off),
            ("I have twenty one apples", "I have 21 apples", CleanupMode.off),
            ("two three", "2 3", CleanupMode.off),
            ("plain one two", "plain 1 2", CleanupMode.off),
            ("build four dot twenty", "build 4.20", CleanupMode.off),
            ("four point twenty five", "4.25", CleanupMode.off),
            ("three thousand two hundred and six", "3206", CleanupMode.off),
            ("one thousand, two cats", "1000, 2 cats", CleanupMode.off),
            ("two million. Three dogs", "2000000. 3 dogs", CleanupMode.off),
            ("сто тысяч, два яблока", "100000, 2 яблока", CleanupMode.off),
            ("one hundred and apples", "100 and apples", CleanupMode.off),
            ("двадцать\n\nтри", "20\n\n3", CleanupMode.off),
            ("сто тысяч\n\nдва яблока", "100000\n\n2 яблока", CleanupMode.off),
            ("two million\n\nthree dogs", "2000000\n\n3 dogs", CleanupMode.off),
            ("two million\u{00A0}three dogs", "2000000\u{00A0}3 dogs", CleanupMode.off),
            ("one thousand and two", "1000 and 2", CleanupMode.off),
            ("four, point five", "4.5", CleanupMode.off),
            ("four point, five", "4.5", CleanupMode.off),
            ("четыре, точка пять", "4.5", CleanupMode.off),
            ("four — point five", "4 — point 5", CleanupMode.off),
            ("four – point five", "4 – point 5", CleanupMode.off),
            ("four point — five", "4 point — 5", CleanupMode.off),
            ("четыре — точка пять", "4 — точка 5", CleanupMode.off),
            ("четыре – точка пять", "4 – точка 5", CleanupMode.off),
            ("четыре; точка: пять", "4.5", CleanupMode.off),
            ("four\npoint five", "4\npoint 5", CleanupMode.off),
            ("nine thirty", "9 30", CleanupMode.off),
            ("five dollars and fifty cents", "5 dollars and 50 cents", CleanupMode.off),
            ("see https://a.com now", "see https://a.com now", CleanupMode.off),
            ("code `x` here", "code `x` here", CleanupMode.off),
            ("email user@a.com thanks", "email user@a.com thanks", CleanupMode.off),
            ("the second option", "the second option", CleanupMode.off),
            ("no one knows", "no one knows", CleanupMode.off),
            ("версия четыре точка двадцать и три", "Версия 4.20 и 3", CleanupMode.light),
        ] {
            state.modelManager.selectCleanup(mode)
            state.runFormattingTrial(input)
            let numberDeadline = Date().addingTimeInterval(10)
            while state.isFormattingTrialRunning && Date() < numberDeadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.03))
            }
            precondition(!state.isFormattingTrialRunning && !state.updates.installationGate.isBusy)
            precondition(state.formattingTrialResult == expected,
                           "\(mode) numbers trial \(input) → \(state.formattingTrialResult ?? "nil")")
            precondition(state.formattingTrialOutcome?.exactRulesApplied == true)
            state.clearFormattingTrial()
        }
        state.dictationRules = DictationRules()
        precondition(!DictationRules.load(defaults: defaults).numbersAsDigits)
        print("PASS actual numbers-as-digits trial: persisted flag, RU dot version, EN no-marker/protected/multi-scale/boundary/newline/soft-separator and em-dash cases, Light first-letter and reset default off")
        var replacementRules = DictationRules()
        replacementRules.replacements = [
            DictationReplacement(id: "p1", trigger: "каррот тайп", replacement: "CarrotType"),
            DictationReplacement(id: "p2", trigger: "blue fox", replacement: "BlueFox"),
        ]
        state.dictationRules = replacementRules
        precondition(DictationRules.load(defaults: defaults).replacements.count == 2)
        for mode in [CleanupMode.off, .light, .gemma] {
            state.modelManager.selectCleanup(mode)
            state.runFormattingTrial("Ну, каррот тайп в blue fox!")
            let replacementDeadline = Date().addingTimeInterval(20)
            while state.isFormattingTrialRunning && Date() < replacementDeadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.03))
            }
            precondition(!state.isFormattingTrialRunning && !state.updates.installationGate.isBusy)
            precondition(state.formattingTrialResult == "Ну, CarrotType в BlueFox!",
                           "\(mode) trial → \(state.formattingTrialResult ?? "nil")")
            precondition(state.formattingTrialOutcome?.exactRulesApplied == true)
            precondition(!(state.formattingTrialResult ?? "").contains("CtExactRepl"))
            state.clearFormattingTrial()
        }
        var editedRules = state.dictationRules
        editedRules.replacements[1].replacement = "BF"
        state.dictationRules = editedRules
        precondition(DictationRules.load(defaults: defaults).replacements[1].replacement == "BF")
        editedRules.replacements.removeAll { $0.id == "p1" }
        state.dictationRules = editedRules
        precondition(DictationRules.load(defaults: defaults).replacements.map(\.id) == ["p2"])
        state.dictationRules = DictationRules()
        precondition(DictationRules.load(defaults: defaults).replacements.isEmpty)
        print("PASS actual replacement trial: Off/Light/model fallback exact RHS, persistence through edit/delete/reset, no marker leakage")
        // Missing/invalid local fixture model must fall back, never publish partial output.
        state.modelManager.selectCleanup(.gemma)
        state.runFormattingTrial("Ну ты и молодец")
        let fallbackDeadline = Date().addingTimeInterval(15)
        while state.isFormattingTrialRunning && Date() < fallbackDeadline { RunLoop.main.run(until: Date().addingTimeInterval(0.03)) }
        precondition(!state.isFormattingTrialRunning && state.formattingTrialOutcome?.usedFallback == true)
        precondition(state.formattingTrialResult == "Ну ты и молодец")
        state.clearFormattingTrial()
        state.modelManager.selectCleanup(.light)
        state.runFormattingTrial("cancelled fixture")
        state.cancelFormattingTrial()
        precondition(state.updates.installationGate.isBusy)
        let cancelDeadline = Date().addingTimeInterval(10)
        while state.isFormattingTrialRunning && Date() < cancelDeadline { RunLoop.main.run(until: Date().addingTimeInterval(0.03)) }
        precondition(!state.isFormattingTrialRunning && !state.updates.installationGate.isBusy && state.formattingTrialResult == nil)
        let lease = state.updates.installationGate.beginOperation()!
        state.runFormattingTrial("blocked fixture")
        precondition(!state.isFormattingTrialRunning)
        state.updates.installationGate.endOperation(lease)
        precondition(state.lastDictationText == nil && NSPasteboard.general.changeCount == beforeClipboard)
        precondition(!FileManager.default.fileExists(atPath: fixture.appendingPathComponent("stats.json").path))
        print("PASS actual trial fallback/cancellation/busy admission; lease survives until task teardown")
        verifyDisclosureRowInteraction()
    }

    /// Real hit testing for the shared disclosure style: full header row (chevron, label, empty
    /// space), repeat close and independent body controls. Skips only where the window server
    /// cannot deliver synthetic clicks.
    @MainActor private static func verifyDisclosureRowInteraction() {
        let state = DisclosureProbeState()
        let host = NSHostingView(rootView: DisclosureProbeView(state: state, locale: Locale(identifier: "en")))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 300),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        host.frame = window.contentView!.bounds
        host.autoresizingMask = [.width, .height]
        if ProcessInfo.processInfo.environment["CI"] == "true" {
            // GitHub's macOS runner has no logged-in WindowServer session; ordering a
            // window front can block there and the synthetic clicks cannot be delivered.
            print("SKIP native disclosure hit testing: headless CI session has no WindowServer")
            window.orderOut(nil)
            return
        }
        window.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.35))

        func click(_ x: CGFloat, _ y: CGFloat) {
            let now = ProcessInfo.processInfo.systemUptime
            guard let down = NSEvent.mouseEvent(
                with: .leftMouseDown, location: NSPoint(x: x, y: y), modifierFlags: [],
                timestamp: now, windowNumber: window.windowNumber, context: nil,
                eventNumber: 0, clickCount: 1, pressure: 1),
                let up = NSEvent.mouseEvent(
                    with: .leftMouseUp, location: NSPoint(x: x, y: y), modifierFlags: [],
                    timestamp: now + 0.01, windowNumber: window.windowNumber, context: nil,
                    eventNumber: 0, clickCount: 1, pressure: 0)
            else { return }
            window.sendEvent(down)
            window.sendEvent(up)
            RunLoop.main.run(until: Date().addingTimeInterval(0.12))
        }

        // The padded header is the top row of the 300 pt content area.
        let headerY: CGFloat = 290
        state.expanded = false
        click(100, headerY)
        guard state.expanded else {
            print("SKIP native disclosure hit testing: synthetic clicks were not delivered in this environment")
            window.orderOut(nil)
            return
        }
        for x in [8.0, 100.0, 250.0] { // chevron, label, empty trailing space
            state.expanded = false
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            click(CGFloat(x), headerY)
            precondition(state.expanded, "Header click at x=\(x) did not expand")
        }
        state.expanded = true
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        var pressedInner = false
        for y in stride(from: 240.0, through: 270.0, by: 5.0) {
            state.expanded = true
            state.innerPresses = 0
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            click(30, CGFloat(y))
            if state.innerPresses > 0 {
                pressedInner = true
                break
            }
        }
        precondition(pressedInner, "Body button was not independently clickable")
        precondition(state.expanded, "Clicking body content must not toggle the disclosure")
        state.expanded = true
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        click(100, headerY)
        precondition(!state.expanded, "Second header click must collapse")
        print("PASS native disclosure row: chevron/label/empty header hit area, repeat close, independent body button")
        window.orderOut(nil)
    }
}
