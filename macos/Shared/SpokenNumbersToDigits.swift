import Foundation

/// Deterministic spoken-number conversion for the opt-in `numbersAsDigits` exact rule.
///
/// Scope is intentionally narrow: cardinals plus an explicit spoken dot marker between parts
/// (`точка`, `dot`, `point`). Adjacent number words without a marker are converted separately,
/// never merged into a dotted version. Protected prose (URL/email/code/technical identifiers)
/// is handled by `ExactDictationRules.mapProse` before this layer sees it.
///
/// The same conservative parser handles RU and EN so the shipped app behaves exactly like the
/// checks. FluidAudio's NeMo ITN is intentionally not used: it also rewrites times, currency,
/// ordinals and adjacent cardinals, which is outside this rule's v1 scope.
enum SpokenNumbersToDigits {
    static func apply(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        return ExactDictationRules.mapProse(text) { convertTokens($0) }
    }

    // MARK: - Tokens

    private struct Token {
        let text: String
        let isWord: Bool
    }

    private struct Word {
        let lower: String
        let tokenIndex: Int
        /// Non-word text between the previous word and this one.
        let separatorBefore: String
    }

    private struct Replacement {
        let range: ClosedRange<Int>
        let text: String
    }

    private static func tokens(in text: String) -> [Token] {
        var result: [Token] = []
        var buffer = ""
        var bufferIsWord: Bool?
        for character in text {
            let isWord = character.isLetter
            if bufferIsWord == isWord {
                buffer.append(character)
            } else {
                if let bufferIsWord { result.append(Token(text: buffer, isWord: bufferIsWord)) }
                buffer = String(character)
                bufferIsWord = isWord
            }
        }
        if let bufferIsWord { result.append(Token(text: buffer, isWord: bufferIsWord)) }
        return result
    }

    private static func words(in tokens: [Token]) -> [Word] {
        var result: [Word] = []
        var separator = ""
        for (index, token) in tokens.enumerated() {
            if token.isWord {
                result.append(Word(lower: token.text.lowercased(),
                                   tokenIndex: index,
                                   separatorBefore: separator))
                separator = ""
            } else {
                separator += token.text
            }
        }
        return result
    }

    private static func convertTokens(_ text: String) -> String {
        let tokens = tokens(in: text)
        let words = words(in: tokens)
        guard !words.isEmpty else { return text }

        var replacements: [Replacement] = []
        var index = 0
        while index < words.count {
            if let chain = parseChain(words, at: index) {
                replacements.append(Replacement(
                    range: words[index].tokenIndex...words[chain.next - 1].tokenIndex,
                    text: chain.text))
                index = chain.next
            } else {
                index += 1
            }
        }
        guard !replacements.isEmpty else { return text }

        var output = ""
        var cursor = 0
        for replacement in replacements {
            if cursor < replacement.range.lowerBound {
                output += tokens[cursor..<replacement.range.lowerBound].map(\.text).joined()
            }
            output += replacement.text
            cursor = replacement.range.upperBound + 1
        }
        if cursor < tokens.count {
            output += tokens[cursor...].map(\.text).joined()
        }
        return output
    }

    // MARK: - Dotted chains

    private static let dotMarkers: Set<String> = ["точка", "dot", "point"]

    private static func parseChain(_ words: [Word], at index: Int) -> (text: String, next: Int)? {
        guard let first = parseNumber(words, at: index) else { return nil }
        var parts = [String(first.value)]
        var next = first.next
        while next < words.count {
            let marker = words[next]
            guard dotMarkers.contains(marker.lower),
                  isChainSeparator(marker.separatorBefore),
                  next + 1 < words.count,
                  isChainSeparator(words[next + 1].separatorBefore),
                  let part = parseDottedComponent(words, at: next + 1) else { break }
            parts.append(part.digits)
            next = part.next
        }
        return (parts.joined(separator: "."), next)
    }

    /// After an explicit dot, adjacent number words form one digit component: `ноль пять` → `05`,
    /// `двадцать ноль пять` → `2005`. Without a dot they stay separate (`два три` → `2 3`).
    private static func parseDottedComponent(_ words: [Word], at index: Int) -> (digits: String, next: Int)? {
        guard let first = parseNumber(words, at: index) else { return nil }
        var digits = String(first.value)
        var next = first.next
        while next < words.count, isCompoundSeparator(words[next].separatorBefore),
              let part = parseNumber(words, at: next) {
            digits += String(part.value)
            next = part.next
        }
        return (digits, next)
    }

    /// A dot marker may be bridged by an ordinary space, a hyphen or the soft separators `,;:`.
    /// Soft punctuation is consumed when the chain succeeds (`four, point five` → `4.5`).
    /// Newlines, tabs, NBSP, sentence punctuation and em/en dashes are boundaries, not bridges.
    private static func isChainSeparator(_ value: String) -> Bool {
        value.allSatisfy { character in
            character == " " || character == "-" || character == "‐" || character == "‑"
                || ",;:".contains(character)
        }
    }

    /// Words inside one number may be separated by an ordinary space or a hyphen only. Newlines,
    /// tabs and other punctuation end the number, so `двадцать\n\nтри` and `четыре, двадцать`
    /// stay separate values.
    private static func isCompoundSeparator(_ value: String) -> Bool {
        value.allSatisfy { $0 == " " || $0 == "-" || $0 == "‑" || $0 == "‐" }
    }

    private static func canContinue(_ words: [Word], at index: Int, after start: Int) -> Bool {
        index < words.count && (index == start || isCompoundSeparator(words[index].separatorBefore))
    }

    // MARK: - Parsing

    private static func parseNumber(_ words: [Word], at index: Int) -> (value: Int, next: Int)? {
        parseRussian(words, at: index) ?? parseEnglish(words, at: index)
    }

    private static func parseRussian(_ words: [Word], at index: Int) -> (value: Int, next: Int)? {
        parseScaled(words, at: index, scale: russianScale) { words, start in
            russianBelowThousand(words, at: start)
        }
    }

    private static func russianBelowThousand(_ words: [Word], at index: Int) -> (value: Int, next: Int)? {
        guard index < words.count else { return nil }
        var total = 0
        var cursor = index

        if let hundreds = russianHundreds[words[cursor].lower] {
            total += hundreds
            cursor += 1
        } else if let unit = russianUnits[words[cursor].lower], unit == 0 {
            return (0, cursor + 1)
        }

        if canContinue(words, at: cursor, after: index) {
            if let teen = russianTeens[words[cursor].lower] {
                return (total + teen, cursor + 1)
            }
            if let tens = russianTens[words[cursor].lower] {
                total += tens
                cursor += 1
                if canContinue(words, at: cursor, after: index),
                   let unit = russianUnits[words[cursor].lower], (1...9).contains(unit) {
                    total += unit
                    cursor += 1
                }
                return (total, cursor)
            }
            if let unit = russianUnits[words[cursor].lower], (1...9).contains(unit) {
                total += unit
                cursor += 1
            }
        }
        return cursor > index ? (total, cursor) : nil
    }

    private static func parseEnglish(_ words: [Word], at index: Int) -> (value: Int, next: Int)? {
        guard index < words.count, !isEnglishPronoun(words, at: index) else { return nil }
        return parseScaled(words, at: index, scale: englishScale) { words, start in
            englishBelowThousand(words, at: start)
        }
    }

    /// Multi-scale cardinals (`два миллиона триста тысяч`, `one million two hundred thousand`):
    /// each group below 1000 may be followed by a strictly smaller scale.
    private static func parseScaled(
        _ words: [Word], at index: Int, scale: [String: Int],
        group: ([Word], Int) -> (value: Int, next: Int)?
    ) -> (value: Int, next: Int)? {
        var total = 0
        var cursor = index
        var consumed = false
        var lastScale = Int.max
        while true {
            guard cursor < words.count else { return consumed ? (total, cursor) : nil }
            // A fragment after a scale may continue only across a space/hyphen. A comma or
            // sentence boundary starts a new value: `one thousand, two cats` ≠ 1002 cats.
            if cursor != index, !isCompoundSeparator(words[cursor].separatorBefore) {
                return consumed ? (total, cursor) : nil
            }
            var groupValue: Int?
            var groupEnd = cursor
            if let part = group(words, cursor) {
                groupValue = part.value
                groupEnd = part.next
            }
            if canContinue(words, at: groupEnd, after: index),
               let multiplier = scale[words[groupEnd].lower], multiplier < lastScale {
                let scaled = (groupValue ?? 1).multipliedReportingOverflow(by: multiplier)
                guard !scaled.overflow else { return nil }
                total += scaled.partialValue
                cursor = groupEnd + 1
                lastScale = multiplier
                consumed = true
                continue
            }
            if let groupValue {
                total += groupValue
                cursor = groupEnd
                consumed = true
            }
            return consumed ? (total, cursor) : nil
        }
    }

    /// `one of them`, `no one knows` and `one another` use "one" as a pronoun, not a cardinal.
    private static func isEnglishPronoun(_ words: [Word], at index: Int) -> Bool {
        guard words[index].lower == "one" else { return false }
        if index > 0, isCompoundSeparator(words[index].separatorBefore),
           ["no", "any", "every", "each"].contains(words[index - 1].lower) {
            return true
        }
        guard index + 1 < words.count, isCompoundSeparator(words[index + 1].separatorBefore) else {
            return false
        }
        return ["of", "another"].contains(words[index + 1].lower)
    }

    private static func englishBelowThousand(_ words: [Word], at index: Int) -> (value: Int, next: Int)? {
        guard index < words.count else { return nil }
        let lower = words[index].lower

        if lower == "hundred" {
            let remainder = englishHundredRemainder(words, at: index + 1, after: index)
            return (100 + remainder.value, remainder.next)
        }

        guard let value = englishBelowTwenty[lower] else {
            if let tens = englishTens[lower] {
                var total = tens
                var cursor = index + 1
                if canContinue(words, at: cursor, after: index),
                   let unit = englishBelowTwenty[words[cursor].lower], (1...9).contains(unit) {
                    total += unit
                    cursor += 1
                }
                return (total, cursor)
            }
            return nil
        }

        if canContinue(words, at: index + 1, after: index),
           words[index + 1].lower == "hundred" {
            let remainder = englishHundredRemainder(words, at: index + 2, after: index)
            return (value * 100 + remainder.value, remainder.next)
        }
        return (value, index + 1)
    }

    /// The tail after `hundred`. `and` is consumed only when a valid number follows it, so
    /// `one hundred and apples` keeps its `and` instead of silently dropping it.
    private static func englishHundredRemainder(
        _ words: [Word], at index: Int, after start: Int
    ) -> (value: Int, next: Int) {
        var cursor = index
        if canContinue(words, at: cursor, after: start), words[cursor].lower == "and" {
            let afterAnd = cursor + 1
            guard canContinue(words, at: afterAnd, after: start),
                  let part = englishBelowHundred(words, at: afterAnd) else {
                return (0, cursor)
            }
            return (part.value, part.next)
        }
        if canContinue(words, at: cursor, after: start),
           let part = englishBelowHundred(words, at: cursor) {
            return (part.value, part.next)
        }
        return (0, cursor)
    }

    private static func englishBelowHundred(_ words: [Word], at index: Int) -> (value: Int, next: Int)? {
        guard index < words.count else { return nil }
        let lower = words[index].lower
        if let value = englishBelowTwenty[lower] {
            return (value, index + 1)
        }
        guard let tens = englishTens[lower] else { return nil }
        var total = tens
        var cursor = index + 1
        if canContinue(words, at: cursor, after: index),
           let unit = englishBelowTwenty[words[cursor].lower], (1...9).contains(unit) {
            total += unit
            cursor += 1
        }
        return (total, cursor)
    }

    // MARK: - Lexicons

    private static let russianUnits: [String: Int] = [
        "ноль": 0, "нуль": 0,
        "один": 1, "одна": 1, "одно": 1,
        "два": 2, "две": 2, "три": 3, "четыре": 4, "пять": 5,
        "шесть": 6, "семь": 7, "восемь": 8, "девять": 9,
    ]

    private static let russianTeens: [String: Int] = [
        "десять": 10, "одиннадцать": 11, "двенадцать": 12, "тринадцать": 13,
        "четырнадцать": 14, "пятнадцать": 15, "шестнадцать": 16,
        "семнадцать": 17, "восемнадцать": 18, "девятнадцать": 19,
    ]

    private static let russianTens: [String: Int] = [
        "двадцать": 20, "тридцать": 30, "сорок": 40, "пятьдесят": 50,
        "шестьдесят": 60, "семьдесят": 70, "восемьдесят": 80, "девяносто": 90,
    ]

    private static let russianHundreds: [String: Int] = [
        "сто": 100, "двести": 200, "триста": 300, "четыреста": 400,
        "пятьсот": 500, "шестьсот": 600, "семьсот": 700, "восемьсот": 800,
        "девятьсот": 900,
    ]

    private static let russianScale: [String: Int] = [
        "тысяча": 1_000, "тысячи": 1_000, "тысяч": 1_000,
        "миллион": 1_000_000, "миллиона": 1_000_000, "миллионов": 1_000_000,
        "миллиард": 1_000_000_000, "миллиарда": 1_000_000_000, "миллиардов": 1_000_000_000,
    ]

    private static let englishBelowTwenty: [String: Int] = [
        "zero": 0, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5,
        "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10,
        "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14,
        "fifteen": 15, "sixteen": 16, "seventeen": 17, "eighteen": 18,
        "nineteen": 19,
    ]

    private static let englishTens: [String: Int] = [
        "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50,
        "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90,
    ]

    private static let englishScale: [String: Int] = [
        "thousand": 1_000, "million": 1_000_000, "billion": 1_000_000_000,
    ]
}
