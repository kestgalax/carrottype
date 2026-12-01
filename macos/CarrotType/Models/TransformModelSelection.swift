import Foundation

/// A transform model is either one of the general cleanup modes or an explicitly chosen
/// Translate-only package (ADR-012 amendment, 2026-11-25).
enum TransformModelChoice: Hashable, Identifiable {
    case general(CleanupMode)
    case specialized(String)

    var id: String {
        switch self {
        case .general(let mode): return "general:\(mode.rawValue)"
        case .specialized(let packageID): return "specialized:\(packageID)"
        }
    }

    var generalMode: CleanupMode? {
        if case .general(let mode) = self { return mode }
        return nil
    }

    var specializedPackageID: String? {
        if case .specialized(let packageID) = self { return packageID }
        return nil
    }

    var isSpecialized: Bool { specializedPackageID != nil }
}

/// One resolution policy for Settings explanations and actual transform execution.
///
/// Two questions are kept separate on purpose:
/// - **explicit availability** — what a Translate picker may offer (general Ready modes plus
///   explicitly selected Translate-only packages);
/// - **fallback order** — what runs when the saved choice is missing. It considers only Ready
///   general Smart/Gemma modes, so a Translate-only package is never substituted automatically.
enum TransformModelSelection {
    struct Resolution: Equatable {
        let requested: TransformModelChoice
        let effective: TransformModelChoice?

        var didFallback: Bool {
            guard let effective else { return false }
            return effective != requested
        }

        /// Only fallback to a general mode is allowed; a specialized request never resolves to another
        /// specialized package and a general request never resolves to a specialized package.
        var generalMode: CleanupMode? { effective?.generalMode }
        var specializedPackageID: String? { effective?.specializedPackageID }
    }

    /// Explicit choices offered by the picker for this binding kind.
    static func explicitChoices(
        kind: TransformKind,
        requested: TransformModelChoice,
        readyGeneral: [CleanupMode],
        readySpecialized: [String]
    ) -> [TransformModelChoice] {
        let usable = readyGeneral.filter(\.usesMLXHelper)
        var choices = usable.map { TransformModelChoice.general($0) }
        if kind == .translate {
            choices += readySpecialized.map { TransformModelChoice.specialized($0) }
        }
        // Keep a saved but currently unavailable choice visible so it can be explained/reselected.
        if !choices.contains(requested), kind == .translate || !requested.isSpecialized {
            choices.append(requested)
        }
        return choices
    }

    static func resolve(
        kind: TransformKind,
        requested: TransformModelChoice,
        companion: CleanupMode,
        readyGeneral: [CleanupMode],
        readySpecialized: [String]
    ) -> Resolution {
        let usableGeneral = readyGeneral.filter(\.usesMLXHelper)
        let specializedAvailable = kind == .translate
            && requested.specializedPackageID.map { readySpecialized.contains($0) } == true
        let generalAvailable = requested.generalMode.map { usableGeneral.contains($0) } == true

        if specializedAvailable || generalAvailable {
            return Resolution(requested: requested, effective: requested)
        }

        // Missing model: keep the previous behavior among general modes only. A missing explicit
        // Translate-only choice prefers the binding's saved companion mode (the general model the
        // user had before choosing Hy), then the usual Smart/Gemma order. Never pick a specialized
        // package here, even when it is the only Ready package.
        var fallbackOrder = usableGeneral
        if usableGeneral.contains(companion) {
            fallbackOrder.removeAll { $0 == companion }
            fallbackOrder.insert(companion, at: 0)
        }
        return Resolution(
            requested: requested,
            effective: fallbackOrder.first.map { TransformModelChoice.general($0) }
        )
    }

    /// A fallback may rewrite the saved companion only when the user's requested choice was itself a
    /// general mode. While an explicit Translate-only choice remains saved, a temporary fallback must
    /// leave both `cleanupMode` and `specializedModelID` untouched (review M1).
    static func shouldAdoptGeneralFallback(
        requested: TransformModelChoice,
        effective: TransformModelChoice,
        currentCompanion: CleanupMode
    ) -> Bool {
        guard let general = effective.generalMode else { return false }
        return requested.generalMode != nil && general != currentCompanion
    }
}
