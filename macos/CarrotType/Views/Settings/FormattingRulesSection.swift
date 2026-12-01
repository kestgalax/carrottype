import SwiftUI

struct FormattingRulesSection: View {
    @ObservedObject var appState: AppState
    let locale: Locale
    @State private var showTrial = false
    @State private var trialInput = ""
    @State private var showRemovedWords = false
    @State private var showReplacements = false
    @State private var removedWordInput = ""
    @State private var removedWordIssue: RemovedWordsIssue?
    @State private var newTrigger = ""
    @State private var newReplacement = ""
    @State private var newPairIssue: DictationReplacementIssue?
    @State private var editingPairID: String?
    @State private var editTrigger = ""
    @State private var editReplacement = ""
    @State private var editPairIssue: DictationReplacementIssue?
    @FocusState private var removedWordFocused: Bool
    @FocusState private var newPairFocus: PairField?
    @FocusState private var editPairFocus: PairField?

    private enum PairField: Hashable { case trigger, replacement }
    private var usesModel: Bool { appState.modelManager.cleanupMode.usesMLXHelper }
    private var isEditingPair: Bool { editingPairID != nil }
    private func t(_ key: String) -> String { L10n.t(key, locale: locale) }

    /// Production always starts collapsed. Fixture/screenshot callers may render both open.
    init(appState: AppState, locale: Locale, initiallyExpanded: Bool = false) {
        self.appState = appState
        self.locale = locale
        _showRemovedWords = State(initialValue: initiallyExpanded)
        _showReplacements = State(initialValue: initiallyExpanded)
    }

    var body: some View {
        Section {
            removedWordsSection
            replacementsSection
            Toggle(t("rules.numbers_digits"), isOn: $appState.dictationRules.numbersAsDigits)
            Text(t("rules.numbers_digits_hint")).font(.caption).foregroundStyle(.secondary)
            Toggle(t("rules.lowercase"), isOn: $appState.dictationRules.lowercase)
            Toggle(t("rules.first_lowercase"), isOn: $appState.dictationRules.lowercaseFirstLetter)
                .disabled(appState.dictationRules.lowercase)
            Text(t(appState.dictationRules.lowercase ? "rules.first_lowercase_covered" : "rules.first_lowercase_hint"))
                .font(.caption).foregroundStyle(.secondary)
            Toggle(t("rules.final_period"), isOn: $appState.dictationRules.omitFinalPeriod)
            Text(t("rules.punctuation_hint")).font(.caption).foregroundStyle(.secondary)
            if usesModel {
                Text(t("rules.model_title")).font(.headline)
                Toggle(t("rules.business"), isOn: $appState.dictationRules.businessStyle)
                Text(t("rules.business_hint")).font(.caption).foregroundStyle(.secondary)
                Text(t("rules.intent")).font(.caption).foregroundStyle(.secondary)
                Toggle(t("rules.fillers"), isOn: $appState.dictationRules.removeFillers)
                Toggle(t("rules.repetitions"), isOn: $appState.dictationRules.removeRepetitions)
                Toggle(t("rules.corrections"), isOn: $appState.dictationRules.applySelfCorrections)
                Picker(t("rules.layout"), selection: $appState.dictationRules.paragraphs) {
                    Text(t("rules.preserve")).tag(false)
                    Text(t("rules.paragraphs")).tag(true)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(t("rules.custom"))
                    TextEditor(text: $appState.dictationRules.customRules)
                        .scrollIndicators(.automatic)
                        .font(.body).frame(height: 64)
                        .accessibilityLabel(t("rules.custom"))
                    Text(t("rules.examples")).font(.caption).foregroundStyle(.secondary)
                    Text("\(appState.dictationRules.customRules.count)/\(DictationRules.customLimit)")
                        .font(.caption).foregroundStyle(.secondary)
                }
                DisclosureGroup(t("rules.summary")) {
                    Text(t("rules.intent"))
                    ForEach(summary, id: \.self) { Text($0).font(.caption).foregroundStyle(.secondary) }
                    if !appState.dictationRules.customRules.isEmpty {
                        Text(appState.dictationRules.customRules).textSelection(.enabled)
                    }
                }
                .disclosureGroupStyle(FullRowDisclosureGroupStyle(locale: locale))
            } else {
                Text(t("rules.no_model")).font(.caption).foregroundStyle(.secondary)
            }
            Button(t("rules.reset")) { appState.dictationRules = DictationRules() }
            DisclosureGroup(t("rules.trial"), isExpanded: $showTrial) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(t("rules.trial_hint")).font(.caption).foregroundStyle(.secondary)
                    TextEditor(text: $trialInput).frame(height: 78)
                        .scrollIndicators(.automatic)
                        .accessibilityLabel(t("rules.trial_input"))
                        .disabled(appState.isFormattingTrialRunning)
                        .onChange(of: trialInput) { _, value in
                            if value.count > 6000 { trialInput = String(value.prefix(6000)) }
                            appState.clearFormattingTrial()
                        }
                    HStack {
                        Button(t("rules.try")) { appState.runFormattingTrial(trialInput) }
                            .disabled(!appState.canRunFormattingTrial || trialInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        if appState.isFormattingTrialRunning {
                            ProgressView().controlSize(.small)
                            Button(t("rules.cancel")) { appState.cancelFormattingTrial() }
                        }
                    }
                    if let error = appState.formattingTrialError { Text(error).foregroundStyle(.red) }
                    if let result = appState.formattingTrialResult {
                        Text(t("rules.result") + (appState.formattingTrialOutcome.map { " · " + $0.actualMode.title(locale: locale) } ?? ""))
                            .font(.caption).foregroundStyle(.secondary)
                        Text(result.isEmpty ? t("rules.empty") : result)
                            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                        if let outcome = appState.formattingTrialOutcome {
                            FormattingOutcomeView(outcome: outcome, locale: locale)
                        }
                    }
                }
            }
            .disclosureGroupStyle(FullRowDisclosureGroupStyle(locale: locale))
        } header: { Text(t("rules.title")) }
        footer: {
            VStack(alignment: .leading, spacing: 2) {
                Text(t("rules.exact_hint")).font(.caption).foregroundStyle(.secondary)
                Text(t("rules.next_session")).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onDisappear { appState.clearFormattingTrial() }
    }

    // MARK: - Removed words

    private var removedWords: [String] { ExactDictationRules.words(appState.dictationRules) }

    private var removedWordsSection: some View {
        DisclosureGroup(isExpanded: $showRemovedWords) {
            removedWordsEditor
                .padding(.top, 4)
        } label: {
            Text(String(format: t("rules.removed_words_title"), removedWords.count))
        }
        .disclosureGroupStyle(FullRowDisclosureGroupStyle(locale: locale))
    }

    private var removedWordsEditor: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                ZStack(alignment: .leading) {
                    if removedWordInput.isEmpty {
                        Text(t("rules.removed_words_placeholder"))
                            .foregroundStyle(.secondary)
                            .padding(.leading, 6)
                            .allowsHitTesting(false)
                    }
                    TextField("", text: $removedWordInput)
                        .textFieldStyle(.roundedBorder)
                        .labelsHidden()
                        .focused($removedWordFocused)
                        .onSubmit { addRemovedWord() }
                        .onChange(of: removedWordInput) { _, _ in removedWordIssue = nil }
                        .accessibilityLabel(t("rules.removed_words_field"))
                }
                Button {
                    addRemovedWord()
                } label: {
                    Label(t("rules.removed_words_add"), systemImage: "plus")
                }
                .buttonStyle(.bordered)
                .disabled(removedWordInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                          || removedWords.count >= RemovedWordsEditing.maxWords)
                .accessibilityLabel(t("rules.removed_words_add_accessibility"))
            }
            Text(t("rules.words_hint")).font(.caption).foregroundStyle(.secondary)
            if let removedWordIssue {
                Text(removedWordIssueText(removedWordIssue)).font(.caption).foregroundStyle(.red)
            }
            if !removedWords.isEmpty {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 96), spacing: 6, alignment: .leading)],
                    alignment: .leading, spacing: 6
                ) {
                    ForEach(removedWords, id: \.self) { word in
                        HStack(spacing: 4) {
                            Text(word).lineLimit(1)
                            Button {
                                removeRemovedWord(word)
                            } label: {
                                Image(systemName: "xmark")
                                    .imageScale(.small)
                            }
                            .buttonStyle(.borderless)
                            .controlSize(.small)
                            .accessibilityLabel(String(format: t("rules.removed_words_delete"), word))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.quaternary, in: Capsule())
                    }
                }
            }
        }
    }

    private func addRemovedWord() {
        guard !removedWordInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        switch RemovedWordsEditing.adding(removedWordInput, to: appState.dictationRules.removedWords) {
        case .success(let updated):
            setRemovedWords(updated)
            removedWordInput = ""
            removedWordIssue = nil
            removedWordFocused = true
        case .failure(let issue):
            removedWordIssue = issue
        }
    }

    private func removeRemovedWord(_ word: String) {
        setRemovedWords(RemovedWordsEditing.removing(word, from: appState.dictationRules.removedWords))
    }

    private func setRemovedWords(_ raw: String) {
        var rules = appState.dictationRules
        rules.removedWords = raw
        appState.dictationRules = rules
    }

    private func removedWordIssueText(_ issue: RemovedWordsIssue) -> String {
        switch issue {
        case .invalid: return t("rules.removed_words_err_invalid")
        case .duplicate: return t("rules.removed_words_err_duplicate")
        case .limit: return String(format: t("rules.removed_words_err_limit"), RemovedWordsEditing.maxWords)
        case .length: return String(format: t("rules.removed_words_err_length"), RemovedWordsEditing.maxCharacters)
        }
    }

    // MARK: - Personal replacements

    private var replacementsSection: some View {
        DisclosureGroup(isExpanded: $showReplacements) {
            VStack(alignment: .leading, spacing: 8) {
                Text(t("rules.replacements_hint")).font(.caption).foregroundStyle(.secondary)
                if !isEditingPair {
                    newPairEditor
                }
                if appState.dictationRules.replacements.isEmpty && !isEditingPair {
                    Text(t("rules.replacements_empty")).font(.caption).foregroundStyle(.secondary)
                }
                ForEach(appState.dictationRules.replacements) { pair in
                    if editingPairID == pair.id {
                        editPairEditor(pair)
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(pair.trigger).lineLimit(1).truncationMode(.middle)
                            Text("→").foregroundStyle(.secondary)
                            Text(pair.replacement).lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 8)
                            Button(t("rules.replacements_edit")) { beginEditing(pair) }
                                .buttonStyle(.borderless)
                            Button(t("rules.replacements_delete"), role: .destructive) { delete(pair) }
                                .buttonStyle(.borderless)
                        }
                    }
                }
                Text(t("rules.replacements_literal")).font(.caption).foregroundStyle(.secondary)
                Text(t("rules.replacements_example")).font(.caption).foregroundStyle(.secondary)
            }
            .padding(.top, 4)
        } label: {
            Text(String(format: t("rules.replacements_title"), appState.dictationRules.replacements.count))
        }
        .disclosureGroupStyle(FullRowDisclosureGroupStyle(locale: locale))
    }

    private var newPairEditor: some View {
        VStack(alignment: .leading, spacing: 6) {
            pairFieldHeaders
            HStack(spacing: 8) {
                TextField(t("rules.replacements_trigger"), text: $newTrigger)
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
                    .focused($newPairFocus, equals: .trigger)
                    .accessibilityLabel(t("rules.replacements_trigger"))
                    .onSubmit { addPair() }
                    .onChange(of: newTrigger) { _, _ in newPairIssue = nil }
                TextField(t("rules.replacements_result"), text: $newReplacement)
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
                    .focused($newPairFocus, equals: .replacement)
                    .accessibilityLabel(t("rules.replacements_result"))
                    .onSubmit { addPair() }
                    .onChange(of: newReplacement) { _, _ in newPairIssue = nil }
            }
            HStack(spacing: 8) {
                pairCounters(trigger: newTrigger, replacement: newReplacement)
                Spacer()
                Button {
                    addPair()
                } label: {
                    Label(t("rules.replacements_add"), systemImage: "plus")
                }
                .buttonStyle(.bordered)
                .disabled(newTrigger.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                          || newReplacement.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel(t("rules.replacements_add_accessibility"))
            }
            if let newPairIssue {
                Text(issueText(newPairIssue)).font(.caption).foregroundStyle(.red)
            }
        }
    }

    private func editPairEditor(_ pair: DictationReplacement) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            pairFieldHeaders
            HStack(spacing: 8) {
                TextField(t("rules.replacements_trigger"), text: $editTrigger)
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
                    .focused($editPairFocus, equals: .trigger)
                    .accessibilityLabel(t("rules.replacements_trigger"))
                    .onSubmit { saveEdit() }
                    .onChange(of: editTrigger) { _, _ in editPairIssue = nil }
                TextField(t("rules.replacements_result"), text: $editReplacement)
                    .textFieldStyle(.roundedBorder)
                    .labelsHidden()
                    .focused($editPairFocus, equals: .replacement)
                    .accessibilityLabel(t("rules.replacements_result"))
                    .onSubmit { saveEdit() }
                    .onChange(of: editReplacement) { _, _ in editPairIssue = nil }
            }
            HStack(spacing: 8) {
                pairCounters(trigger: editTrigger, replacement: editReplacement)
                Spacer()
                Button(t("rules.replacements_save")) { saveEdit() }
                    .keyboardShortcut(.defaultAction)
                Button(t("rules.replacements_cancel")) { cancelEdit() }
                    .keyboardShortcut(.cancelAction)
            }
            if let editPairIssue {
                Text(issueText(editPairIssue)).font(.caption).foregroundStyle(.red)
            }
        }
        .id(pair.id)
        .onAppear { editPairFocus = .trigger }
        .onExitCommand { cancelEdit() }
    }

    private var pairFieldHeaders: some View {
        HStack(spacing: 8) {
            Text(t("rules.replacements_trigger")).font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(t("rules.replacements_result")).font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func pairCounters(trigger: String, replacement: String) -> some View {
        HStack(spacing: 8) {
            Text("\(trigger.count)/\(DictationReplacementRules.maxTriggerGraphemes)")
            Text("\(replacement.count)/\(DictationReplacementRules.maxReplacementGraphemes)")
        }
        .font(.caption).foregroundStyle(.secondary)
    }

    private func addPair() {
        guard !isEditingPair else { return }
        let trigger = DictationReplacementRules.trimmingHorizontalEdges(newTrigger)
        let replacement = DictationReplacementRules.trimmingHorizontalEdges(newReplacement)
        if let issue = DictationReplacementRules.validate(
            trigger: trigger, replacement: replacement,
            existing: appState.dictationRules.replacements, editingID: nil
        ) {
            newPairIssue = issue
            return
        }
        var rules = appState.dictationRules
        rules.replacements.append(DictationReplacement(trigger: trigger, replacement: replacement))
        appState.dictationRules = rules
        newTrigger = ""
        newReplacement = ""
        newPairIssue = nil
        newPairFocus = .trigger
    }

    private func beginEditing(_ pair: DictationReplacement) {
        editingPairID = pair.id
        editTrigger = pair.trigger
        editReplacement = pair.replacement
        editPairIssue = nil
        editPairFocus = .trigger
    }

    private func cancelEdit() {
        editingPairID = nil
        editTrigger = ""
        editReplacement = ""
        editPairIssue = nil
        editPairFocus = nil
    }

    private func saveEdit() {
        guard let id = editingPairID else { return }
        let trigger = DictationReplacementRules.trimmingHorizontalEdges(editTrigger)
        let replacement = DictationReplacementRules.trimmingHorizontalEdges(editReplacement)
        if let issue = DictationReplacementRules.validate(
            trigger: trigger, replacement: replacement,
            existing: appState.dictationRules.replacements, editingID: id
        ) {
            editPairIssue = issue
            return
        }
        var rules = appState.dictationRules
        guard let index = rules.replacements.firstIndex(where: { $0.id == id }) else { return }
        rules.replacements[index].trigger = trigger
        rules.replacements[index].replacement = replacement
        appState.dictationRules = rules
        cancelEdit()
    }

    private func delete(_ pair: DictationReplacement) {
        var rules = appState.dictationRules
        rules.replacements.removeAll { $0.id == pair.id }
        appState.dictationRules = rules
        if editingPairID == pair.id { cancelEdit() }
    }

    private func issueText(_ issue: DictationReplacementIssue) -> String {
        switch issue {
        case .emptyTrigger: return t("rules.replacements_err_empty_trigger")
        case .emptyReplacement: return t("rules.replacements_err_empty_result")
        case .controlCharacters: return t("rules.replacements_err_control")
        case .triggerTooLong:
            return String(format: t("rules.replacements_err_trigger_long"), DictationReplacementRules.maxTriggerGraphemes)
        case .replacementTooLong:
            return String(format: t("rules.replacements_err_result_long"), DictationReplacementRules.maxReplacementGraphemes)
        case .triggerEdge: return t("rules.replacements_err_edge")
        case .protectedOnly: return t("rules.replacements_err_protected")
        case .identical: return t("rules.replacements_err_identical")
        case .duplicate: return t("rules.replacements_err_duplicate")
        case .limit:
            return String(format: t("rules.replacements_err_limit"), DictationReplacementRules.maxPairs)
        }
    }

    private var summary: [String] {
        let r = appState.dictationRules
        return [("rules.fillers", r.removeFillers), ("rules.repetitions", r.removeRepetitions),
                ("rules.corrections", r.applySelfCorrections)].map { t($0.0) + ": " + t($0.1 ? "rules.on" : "rules.off") }
            + [t(r.paragraphs ? "rules.paragraphs" : "rules.preserve")]
    }
}
