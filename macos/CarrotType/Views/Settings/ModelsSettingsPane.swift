import SwiftUI

struct ModelsSettingsPane: View {
    @ObservedObject var appState: AppState
    @ObservedObject var models: ModelManager

    private var locale: Locale { appState.effectiveLocale }

    var body: some View {
        Form {
            sttSection
            cleanupSection
            if !models.translateOnlyPackages.isEmpty {
                translationSection
            }
        }
        .formStyle(.grouped)
        .scrollIndicators(.never)
    }

    /// Optional Translate-only packages (ADR-012 amendment). Never a dictation/formatting mode:
    /// there is no “Make active”; the user assigns it explicitly to a Translate binding.
    private var translationSection: some View {
        Section {
            ForEach(models.translateOnlyPackages) { package in
                translationPackageRow(package)
                    .id("\(package.id)-\(progressTick(for: package.id))")
            }
        } header: {
            Text(L10n.t("translate.section", locale: locale))
        } footer: {
            Text(L10n.t("translate.footer", locale: locale))
        }
    }

    @ViewBuilder
    private func translationPackageRow(_ package: CatalogPackage) -> some View {
        let status = models.status(for: package.id)
        VStack(alignment: .leading, spacing: 6) {
            LabeledContent(package.displayName) {
                Text(SettingsPackageStatusControls.statusLabel(status, locale: locale))
                    .foregroundStyle(.secondary)
            }
            Text("\(package.approximateSizeLabel) · \(package.license)")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(package.localizedBlurb(locale: locale))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Label(L10n.t("transform.model_recommended_translate", locale: locale), systemImage: "star")
                .font(.caption)
                .foregroundStyle(.secondary)
            if status.isReady {
                HStack {
                    DeleteModelPackageButton(appState: appState, packageID: package.id, locale: locale)
                }
            } else {
                SettingsPackageStatusControls(
                    appState: appState,
                    models: models,
                    id: package.id,
                    locale: locale,
                    prominentDownload: false
                )
            }
        }
    }

    private var sttSection: some View {
        Section {
            ForEach(models.sttPackages) { package in
                sttPackageRows(package)
            }
        } header: {
            Text(L10n.t("stt.section", locale: locale))
        } footer: {
            Text(L10n.t("stt.footer", locale: locale))
        }
    }

    @ViewBuilder
    private func sttPackageRows(_ package: CatalogPackage) -> some View {
        let status = models.status(for: package.id)
        VStack(alignment: .leading, spacing: 6) {
            LabeledContent(package.displayName) {
                Text(
                    SettingsPackageStatusControls.statusLabel(
                        models.status(for: package.id),
                        locale: locale
                    )
                )
                .foregroundStyle(.secondary)
            }
            Text("\(package.approximateSizeLabel) · \(package.license)")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(package.localizedBlurb(locale: locale))
                .font(.caption)
                .foregroundStyle(.secondary)
            if status.isReady {
                HStack {
                    DeleteModelPackageButton(appState: appState, packageID: package.id, locale: locale)
                }
            } else {
                SettingsPackageStatusControls(
                    appState: appState,
                    models: models,
                    id: package.id,
                    locale: locale,
                    prominentDownload: true
                )
            }
        }
    }

    private var cleanupSection: some View {
        Section {
            Picker(L10n.t("format.mode", locale: locale), selection: cleanupBinding) {
                ForEach(models.selectableCleanupModes) { mode in
                    Text(mode.title(locale: locale)).tag(mode)
                }
            }

            ForEach(CleanupMode.allCases) { mode in
                if let packageID = mode.requiredPackageID, mode != .smartPlus || models.status(for: packageID).isReady || models.cleanupMode == mode {
                    cleanupPackageRow(mode: mode, packageID: packageID)
                        // Force refresh on progress ticks (same visual path as STT ProgressView).
                        .id("\(packageID)-\(progressTick(for: packageID))")
                } else if mode == .light {
                    LabeledContent(mode.title(locale: locale)) {
                        Text(L10n.t("format.built_in", locale: locale))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        } header: {
            Text(L10n.t("format.section", locale: locale))
        } footer: {
            Text(
                L10n.t("format.footer", locale: locale)
                    + "\n"
                    + L10n.t("transform.models_hint", locale: locale)
            )
        }
    }

    private var cleanupBinding: Binding<CleanupMode> {
        Binding(
            get: { models.cleanupMode },
            set: { mode in
                models.selectCleanup(mode)
            }
        )
    }

    /// Discrete progress key so cleanup rows redraw like STT while downloading.
    private func progressTick(for packageID: String) -> Int {
        if let progress = models.status(for: packageID).downloadProgress {
            return Int(progress * 100)
        }
        return models.status(for: packageID).isReady ? 1000 : -1
    }

    @ViewBuilder
    private func cleanupPackageRow(mode: CleanupMode, packageID: String) -> some View {
        let status = models.status(for: packageID)
        let package = models.package(id: packageID)
        VStack(alignment: .leading, spacing: 6) {
            LabeledContent(package?.displayName ?? mode.title(locale: locale)) {
                Text(SettingsPackageStatusControls.statusLabel(status, locale: locale))
                    .foregroundStyle(.secondary)
            }
            if let package {
                Text("\(package.approximateSizeLabel) · \(package.license)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(mode == .smartPlus ? L10n.t("format.legacy_hint", locale: locale) : package.localizedBlurb(locale: locale))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if status.isReady {
                HStack {
                    if models.cleanupMode != mode && mode != .smartPlus {
                        Button(L10n.t("format.make_active", locale: locale)) {
                            models.selectCleanup(mode)
                        }
                    }
                    DeleteModelPackageButton(appState: appState, packageID: packageID, locale: locale)
                }
            } else {
                SettingsPackageStatusControls(
                    appState: appState,
                    models: models,
                    id: packageID,
                    locale: locale,
                    prominentDownload: false
                )
            }
        }
    }
}

struct SettingsPackageStatusControls: View {
    @ObservedObject var appState: AppState
    @ObservedObject var models: ModelManager
    let id: String
    let locale: Locale
    let prominentDownload: Bool
    var prepareLabel: Bool = false

    /// Live status from ModelManager — do not pass a stale snapshot (progress would freeze).
    private var status: PackageInstallStatus { models.status(for: id) }

    private var downloadTitle: String {
        L10n.t(prepareLabel ? "package.prepare" : "package.download", locale: locale)
    }

    var body: some View {
        if case .downloading(let transfer) = status {
            // Shared progress controls for Ultra and cleanup packages.
            if let progress = transfer.fraction {
                ProgressView(value: progress)
                Text(String(format: L10n.t(prepareLabel ? "package.preparing" : "package.downloading", locale: locale), Int(progress * 100)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                // No honest denominator: show transferred bytes instead of inventing a percent.
                ProgressView()
                Text(String(
                    format: L10n.t("package.downloading_bytes", locale: locale),
                    ByteCountFormatter.string(fromByteCount: transfer.receivedBytes, countStyle: .file)
                ))
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        } else if case .verifying = status {
            ProgressView()
            Text(L10n.t("package.verifying", locale: locale))
                .font(.caption)
                .foregroundStyle(.secondary)
        }

        HStack {
            switch status {
            case .notDownloaded:
                if prominentDownload {
                    Button(downloadTitle) {
                        models.download(id)
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Button(downloadTitle) {
                        models.download(id)
                    }
                }
            case .downloading, .verifying:
                Button(L10n.t("package.cancel", locale: locale)) {
                    models.cancelDownload(id)
                }
            case .ready:
                Label(L10n.t("package.ready", locale: locale), systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                DeleteModelPackageButton(appState: appState, packageID: id, locale: locale)
            case .failed:
                Button(L10n.t("package.retry", locale: locale)) {
                    models.download(id)
                }
                .buttonStyle(.borderedProminent)
            case .unavailable(let reason):
                Text(reason)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    static func statusLabel(
        _ status: PackageInstallStatus,
        locale: Locale,
        prepareLabel: Bool = false
    ) -> String {
        switch status {
        case .notDownloaded:
            return L10n.t(prepareLabel ? "package.not_prepared" : "package.not_downloaded", locale: locale)
        case .downloading(let transfer):
            if let progress = transfer.fraction {
                return String(
                    format: L10n.t(prepareLabel ? "package.preparing" : "package.downloading", locale: locale),
                    Int(progress * 100)
                )
            }
            return String(
                format: L10n.t("package.downloading_bytes", locale: locale),
                ByteCountFormatter.string(fromByteCount: transfer.receivedBytes, countStyle: .file)
            )
        case .verifying:
            return L10n.t("package.verifying", locale: locale)
        case .ready:
            return L10n.t("package.status.ready", locale: locale)
        case .failed(let message):
            if prepareLabel {
                return L10n.t("package.apple_unavailable", locale: locale)
            }
            return String(format: L10n.t("package.failed", locale: locale), message)
        case .unavailable:
            return L10n.t("package.soon", locale: locale)
        }
    }
}

/// Confirmation precedes the existing maintenance gate; Cancel performs no deletion/unload.
private struct DeleteModelPackageButton: View {
    @ObservedObject var appState: AppState
    let packageID: String
    let locale: Locale
    @State private var isConfirming = false

    private var package: CatalogPackage? { appState.modelManager.package(id: packageID) }

    var body: some View {
        Button(L10n.t("package.delete", locale: locale), role: .destructive) { isConfirming = true }
            .confirmationDialog(
                String(format: L10n.t("package.delete_confirm_title", locale: locale), package?.displayName ?? packageID),
                isPresented: $isConfirming, titleVisibility: .visible
            ) {
                Button(L10n.t("package.delete", locale: locale), role: .destructive) {
                    appState.deleteModelPackage(packageID)
                }
                Button(L10n.t("package.cancel", locale: locale), role: .cancel) {}
            } message: {
                Text(String(format: L10n.t("package.delete_confirm_body", locale: locale), package?.approximateSizeLabel ?? "—")
                     + "\n\n" + L10n.t(package?.role == .stt ? "package.delete_stt_effect" : "package.delete_cleanup_effect", locale: locale))
            }
    }
}
