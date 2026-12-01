import SwiftUI

/// Shown only in the manually shared Test build. It makes the isolated copy visible, shows the
/// exact app path used for TCC, and explains that the copy uses its own normal shortcuts.
struct ManualTestIsolationSection: View {
    @ObservedObject var appState: AppState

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
                "Перед пробой закройте рабочий CarrotType: он занимает те же сочетания. Эта копия читает только свои настройки, модели и данные; диктовка и действия вызываются обычными сочетаниями из её настроек.",
                "Quit the working CarrotType before testing: it owns the same chords. This copy reads only its own settings, models and data; use its configured shortcuts for dictation and actions."
            ))
            .font(.caption)
            .foregroundStyle(.secondary)

            if appState.transformBindings.isEmpty {
                Text(t(
                    "Для проверки преобразования добавьте действие в «Текст».",
                    "Add a Text action to test a transform."
                ))
                .font(.caption)
                .foregroundStyle(.orange)
            }

            Text(t(
                "Вход при старте и обновления отключены.",
                "Launch at login and updates are disabled."
            ))
            .font(.caption)
            .foregroundStyle(.secondary)
        } header: {
            Text(t("Изолированная тестовая сборка", "Isolated test build"))
        }
    }
}
