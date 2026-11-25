import SwiftUI

/// Shown only in the manually shared Test build. It makes the isolated copy visible, shows the
/// exact app path used for TCC, and offers one explicit, non-persisted probe chord.
struct ManualTestIsolationSection: View {
    @ObservedObject var appState: AppState
    @ObservedObject var hotkey: HotkeyService

    private var locale: Locale { appState.effectiveLocale }
    private var isRussian: Bool { locale.identifier.lowercased().hasPrefix("ru") }

    private func t(_ ru: String, _ en: String) -> String { isRussian ? ru : en }

    var body: some View {
        Section {
            LabeledContent(t("Копия", "Copy")) {
                Text(appState.displayName)
                    .foregroundStyle(.secondary)
            }
            LabeledContent(t("Путь для разрешений", "Permissions path")) {
                Text(appState.permissions.runningAppPath)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .foregroundStyle(.secondary)
            }
            LabeledContent(t("Данные", "Data")) {
                Text(appState.profile?.supportRoot.path ?? "—")
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .foregroundStyle(.secondary)
            }
            Text(t(
                "Рабочие сочетания, вход при старте и обновления отключены. Пробная диктовка запускается кнопкой Setup trial.",
                "Working hotkeys, login item and updates are disabled. Use the Setup trial button for dictation."
            ))
            .font(.caption)
            .foregroundStyle(.secondary)

            if appState.transformBindings.isEmpty {
                Text(t(
                    "Для глобальной проверки перевода сначала добавьте действие в «Текст».",
                    "Add a Text action first to test translation globally."
                ))
                .font(.caption)
                .foregroundStyle(.orange)
            } else {
                HStack {
                    Button(hotkey.isRecording && hotkey.captureTarget == .manualTestProbe
                           ? t("Нажмите сочетание…", "Press a chord…")
                           : t("Назначить пробное сочетание", "Assign probe chord")) {
                        if hotkey.isRecording {
                            hotkey.cancelRecording()
                        } else {
                            hotkey.startRecording(for: .manualTestProbe)
                        }
                    }
                    .disabled(!(appState.profile?.allowsTestHotkey ?? true))

                    if let chord = hotkey.testChord, hotkey.isTestHotkeyRegistered {
                        Text(chord.displayString)
                            .font(.callout.monospaced())
                            .foregroundStyle(.secondary)
                        Button(t("Снять", "Remove")) {
                            appState.clearManualTestHotkey()
                        }
                    }
                }
                if hotkey.lastCaptureConflict && hotkey.lastConflictTarget == .manualTestProbe {
                    Text(t(
                        "Система уже заняла это сочетание. Выберите другое; чужая регистрация не изменена.",
                        "The system already owns this chord. Choose another; the other registration was not touched."
                    ))
                    .font(.caption)
                    .foregroundStyle(.orange)
                }
                Text(t(
                    "Сочетание действует только до выхода и срабатывает для первого действия. Оно не сохраняется.",
                    "The chord lives until quit, triggers the first action, and is never saved."
                ))
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        } header: {
            Text(t("Изолированная тестовая сборка", "Isolated test build"))
        }
    }
}
