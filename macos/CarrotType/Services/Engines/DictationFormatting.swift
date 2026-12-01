import Foundation

protocol CleanupEngine: Sendable {
    func cleanup(text: String, mode: CleanupMode, modelDirectory: URL?, instructions: String?) async throws -> String
    func formatDictation(text: String, mode: CleanupMode, modelDirectory: URL?, rules: DictationRules) async throws -> String
    func unload() async
}

extension CleanupEngine {
    func formatDictation(text: String, mode: CleanupMode, modelDirectory: URL?, rules: DictationRules) async throws -> String {
        try await cleanup(text: text, mode: mode, modelDirectory: modelDirectory, instructions: nil)
    }
}

typealias FormattingFallbackReason = DictationModelFailure

enum FormattingStyleOutcome: String, Equatable { case notRequested, generated, unchanged, unavailable, failed }

struct FormattingOutcome: Equatable {
    let requestedMode: CleanupMode
    let actualMode: CleanupMode
    let fallbackReason: FormattingFallbackReason?
    var exactRulesApplied = false
    var style: FormattingStyleOutcome = .notRequested

    var usedFallback: Bool { fallbackReason != nil }
}

struct FormattedDictation {
    let text: String
    let formatting: FormattingOutcome
}

/// Shared production formatting path; error details never become part of the result/UI.
enum DictationFormatting {
    private static func wording(_ text: String) -> [String] {
        text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
    }

    static func perform(
        text: String, mode: CleanupMode, directory: URL?,
        engine: any CleanupEngine, lightEngine: any CleanupEngine, rules: DictationRules = DictationRules()
    ) async throws -> FormattedDictation {
        try Task.checkCancellation()
        let rules = rules.normalized
        let removed = ExactDictationRules.removeWords(text, rules: rules)
        // Personal triggers are located before base cleanup/model work and represented by
        // session-only technical tokens. The literal replacement value never enters that work.
        let matches = ExactDictationRules.replacementMatches(in: removed, rules: rules)
        let marking = ExactDictationRules.markingReplacements(in: removed, matches: matches)
        let markedSource = marking?.text ?? removed
        // Exact number conversion runs before cleanup so every mode and trial sees digits, and
        // replacement tokens stay protected by the same prose boundaries.
        let source = rules.numbersAsDigits ? SpokenNumbersToDigits.apply(markedSource) : markedSource

        func lightFallback() async throws -> (text: String, actual: CleanupMode) {
            let candidate = try await lightEngine.cleanup(
                text: source, mode: .light, modelDirectory: nil, instructions: nil)
            try Task.checkCancellation()
            if let marking {
                return ExactDictationRules.verifies(candidate, marking: marking)
                    ? (candidate, .light) : (source, .off)
            }
            return (candidate, .light)
        }

        func completed(_ cleaned: String, actual: CleanupMode, reason: FormattingFallbackReason?) -> FormattedDictation {
            var style = FormattingStyleOutcome.notRequested
            // Both sides keep the same tokens, so a replacement itself is never mistaken for a rewrite.
            if rules.businessStyle && !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if !mode.usesMLXHelper { style = .unavailable }
                else if reason != nil { style = .failed }
                else if wording(cleaned) == wording(source) { style = .unchanged }
                else { style = .generated }
            }
            var exact = ExactDictationRules.apply(cleaned, rules: rules)
            if rules.numbersAsDigits { exact = SpokenNumbersToDigits.apply(exact) }
            let final: String
            if let marking {
                // Exact prose controls must not remove/alter tokens; if they somehow do, keep the
                // verified pre-exact form rather than leaking markers or dropping a replacement.
                let safe = ExactDictationRules.verifies(exact, marking: marking) ? exact : cleaned
                final = ExactDictationRules.restoring(safe, marking: marking)
            } else {
                final = exact
            }
            return FormattedDictation(text: final, formatting: FormattingOutcome(
                requestedMode: mode, actualMode: actual, fallbackReason: reason,
                exactRulesApplied: ExactDictationRules.enabled(rules), style: style))
        }
        // Explicit deletion may consume all speech. Never ask a model to invent a replacement.
        if source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return completed("", actual: .off, reason: nil)
        }
        var reason: FormattingFallbackReason?
        if mode.usesMLXHelper && directory == nil {
            reason = .modelUnavailable
        } else {
            do {
                let cleaned = try await engine.formatDictation(
                    text: source, mode: mode, modelDirectory: directory,
                    rules: rules.withoutPersonalReplacements)
                try Task.checkCancellation()
                if let marking, !ExactDictationRules.verifies(cleaned, marking: marking) {
                    // Token corruption/reordering/relocation: discard the whole model result.
                    reason = .rejected
                    let fallback = try await lightFallback()
                    return completed(fallback.text, actual: fallback.actual, reason: reason)
                }
                return completed(cleaned, actual: mode, reason: nil)
            } catch is CancellationError {
                throw CancellationError()
            } catch let failure as DictationModelFailure {
                reason = failure
            } catch {
                reason = .generationFailed
            }
        }
        try Task.checkCancellation()
        let fallback = try await lightFallback()
        return completed(fallback.text, actual: fallback.actual, reason: reason)
    }
}
