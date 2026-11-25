import SwiftUI

struct FormattingRulesSection: View {
    @ObservedObject var appState: AppState
    let locale: Locale
    @State private var showTrial = false
    @State private var trialInput = ""
    @State private var showReplacements = false
    @State private var replacementDraftID: String?
    @State private var isAddingReplacement = false
    @State private var replacementTrigger = ""
    @State private var replacementValue = ""
    @State private var replacementIssue: DictationReplacementIssue?
    @State private var removedWordInput = ""
    @State private var removedWordIssue: RemovedWordsIssue?
    @FocusState private var draftFocus: DraftField?
    @FocusState private var removedWordFocused: Bool

    private enum DraftField: Hashable { case trigger, result }
    private var usesModel: Bool { appState.modelManager.cleanupMode.usesMLXHelper }
    private var isEditingReplacement: Bool { isAddingReplacement || replacementDraftID != nil }
    private func t(_ key: String) -> String { L10n.t(key, locale: locale) }

    var body: some View {
        Section {
            removedWordsEditor
            replacementsSection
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
        footer: { Text(t("rules.next_session")).font(.caption) }
        .onDisappear { appState.clearFormattingTrial() }
    }

    // MARK: - Removed words

    private var removedWords: [String] { ExactDictationRules.words(appState.dictationRules) }

    private var removedWordsEditor: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(t("rules.exact_hint")).font(.caption).foregroundStyle(.secondary)
            Text(t("rules.removed_words"))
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
                if appState.dictationRules.replacements.isEmpty && !isEditingReplacement {
                    Text(t("rules.replacements_empty")).font(.caption).foregroundStyle(.secondary)
                }
                ForEach(appState.dictationRules.replacements) { pair in
                    if replacementDraftID == pair.id {
                        replacementEditor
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
                if isAddingReplacement {
                    replacementEditor
                } else if !isEditingReplacement {
                    Button(t("rules.replacements_add")) { beginAdding() }
                        .disabled(appState.dictationRules.replacements.count >= DictationReplacementRules.maxPairs)
                }
                if let replacementIssue {
                    Text(issueText(replacementIssue)).font(.caption).foregroundStyle(.red)
                }
                Text(t("rules.replacements_literal")).font(.caption).foregroundStyle(.secondary)
                Text(t("rules.replacements_example")).font(.caption).foregroundStyle(.secondary)
            }
            .padding(.top, 4)
        } label: {
            Text(String(format: t("rules.replacements_title"), appState.dictationRules.replacements.count))
        }
        .disclosureGroupStyle(FullRowDisclosureGroupStyle(locale: locale))
        .onChange(of: showReplacements) { _, expanded in
            if !expanded { cancelReplacementEdit() }
        }
    }

    private var replacementEditor: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(t("rules.replacements_trigger")).font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(t("rules.replacements_result")).font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 8) {
                TextField(t("rules.replacements_trigger"), text: $replacementTrigger)
                    .focused($draftFocus, equals: .trigger)
                    .accessibilityLabel(t("rules.replacements_trigger"))
                    .onSubmit { saveReplacement() }
                    .onChange(of: replacementTrigger) { _, _ in replacementIssue = nil }
                TextField(t("rules.replacements_result"), text: $replacementValue)
                    .focused($draftFocus, equals: .result)
                    .accessibilityLabel(t("rules.replacements_result"))
                    .onSubmit { saveReplacement() }
                    .onChange(of: replacementValue) { _, _ in replacementIssue = nil }
            }
            HStack(spacing: 8) {
                Text("\(replacementTrigger.count)/\(DictationReplacementRules.maxTriggerGraphemes)")
                    .font(.caption).foregroundStyle(.secondary)
                Text("\(replacementValue.count)/\(DictationReplacementRules.maxReplacementGraphemes)")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(t("rules.replacements_save")) { saveReplacement() }
                    .keyboardShortcut(.defaultAction)
                Button(t("rules.replacements_cancel")) { cancelReplacementEdit() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .id(replacementDraftID ?? "new-replacement")
        .onAppear { draftFocus = .trigger }
        .onExitCommand { cancelReplacementEdit() }
    }

    private func beginAdding() {
        guard appState.dictationRules.replacements.count < DictationReplacementRules.maxPairs else {
            replacementIssue = .limit
            return
        }
        replacementDraftID = nil
        isAddingReplacement = true
        replacementTrigger = ""
        replacementValue = ""
        replacementIssue = nil
        draftFocus = .trigger
    }

    private func beginEditing(_ pair: DictationReplacement) {
        replacementDraftID = pair.id
        isAddingReplacement = false
        replacementTrigger = pair.trigger
        replacementValue = pair.replacement
        replacementIssue = nil
        draftFocus = .trigger
    }

    private func cancelReplacementEdit() {
        replacementDraftID = nil
        isAddingReplacement = false
        replacementTrigger = ""
        replacementValue = ""
        replacementIssue = nil
        draftFocus = nil
    }

    private func saveReplacement() {
        guard isEditingReplacement else { return }
        let trigger = DictationReplacementRules.trimmingHorizontalEdges(replacementTrigger)
        let replacement = DictationReplacementRules.trimmingHorizontalEdges(replacementValue)
        if let issue = DictationReplacementRules.validate(
            trigger: trigger, replacement: replacement,
            existing: appState.dictationRules.replacements, editingID: replacementDraftID
        ) {
            replacementIssue = issue
            return
        }
        var rules = appState.dictationRules
        if let id = replacementDraftID,
           let index = rules.replacements.firstIndex(where: { $0.id == id }) {
            rules.replacements[index].trigger = trigger
            rules.replacements[index].replacement = replacement
        } else {
            rules.replacements.append(DictationReplacement(trigger: trigger, replacement: replacement))
        }
        appState.dictationRules = rules
        cancelReplacementEdit()
    }

    private func delete(_ pair: DictationReplacement) {
        var rules = appState.dictationRules
        rules.replacements.removeAll { $0.id == pair.id }
        appState.dictationRules = rules
        if replacementDraftID == pair.id { cancelReplacementEdit() }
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
