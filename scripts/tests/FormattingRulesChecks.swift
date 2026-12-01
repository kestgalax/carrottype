import Foundation

actor RuleEngine: CleanupEngine {
    var received: DictationRules?
    var source: String?
    let replacement: String?
    init(_ replacement: String? = nil) { self.replacement = replacement }
    func cleanup(text: String, mode: CleanupMode, modelDirectory: URL?, instructions: String?) async throws -> String {
        preconditionFailure("Dictation must use its distinct rules path")
    }
    func formatDictation(text: String, mode: CleanupMode, modelDirectory: URL?, rules: DictationRules) async throws -> String {
        received = rules
        source = text
        return replacement ?? text
    }
    func unload() async {}
}

actor TypedFailureEngine: CleanupEngine {
    let failure: DictationModelFailure
    init(_ failure: DictationModelFailure) { self.failure = failure }
    func cleanup(text: String, mode: CleanupMode, modelDirectory: URL?, instructions: String?) async throws -> String { throw failure }
    func unload() async {}
}

@main struct FormattingRulesChecks {
    static func main() async throws {
        let name = "carrottype.rules-check.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        precondition(DictationRules.load(defaults: defaults) == DictationRules())
        let legacy = Data(#"{"removeFillers":false,"removeRepetitions":false,"applySelfCorrections":true,"paragraphs":true,"customRules":"keep my rules"}"#.utf8)
        defaults.set(legacy, forKey: DictationRules.defaultsKey)
        let migrated = DictationRules.load(defaults: defaults)
        precondition(!migrated.removeFillers && migrated.paragraphs && migrated.customRules == "keep my rules")
        precondition(!migrated.lowercase && !migrated.lowercaseFirstLetter && !migrated.omitFinalPeriod && migrated.removedWords.isEmpty && !migrated.businessStyle)
        defaults.removeObject(forKey: DictationRules.defaultsKey)
        defaults.set(Data("invalid".utf8), forKey: DictationRules.defaultsKey)
        precondition(DictationRules.load(defaults: defaults) == DictationRules())
        var rules = DictationRules()
        rules.customRules = String(repeating: "🌱", count: 1200)
        rules.removeFillers = false; rules.paragraphs = true
        rules.save(defaults: defaults)
        precondition(DictationRules.load(defaults: defaults).customRules.count == 1000)
        let prompt = DictationPrompt.instructions(rules)
        precondition(prompt.contains("Сохраняй слова-паразиты") && prompt.contains("смысловые абзацы"))
        precondition(prompt.contains("не отвечай") && prompt.contains("Не переводи"))
        precondition(prompt.components(separatedBy: "🌱").count == 1001)
        let snapshot = rules
        rules.customRules = "next session"
        precondition(snapshot.customRules != rules.customRules)
        let engine = RuleEngine()
        _ = try await DictationFormatting.perform(text: "fixture", mode: .gemma,
            directory: URL(fileURLWithPath: "/fixture"), engine: engine, lightEngine: LightCleanupEngine(), rules: rules)
        let received = await engine.received
        precondition(received == rules)
        print("PASS rules: defaults/corruption, Unicode limit, persistence, prompt constraints, captured value and actual engine dispatch")

        precondition(ExactDictationRules.normalizedWord(" Ну ") == "ну")
        precondition(ExactDictationRules.normalizedWord("ну-ка") == "ну-ка")
        precondition(ExactDictationRules.normalizedWord("o’clock") == "o’clock")
        precondition(ExactDictationRules.normalizedWord("ну эм") == nil)
        precondition(ExactDictationRules.normalizedWord("слово!") == nil)
        var legacyRemovedWords = DictationRules()
        legacyRemovedWords.removedWords = "Ну, ЭМ\nну  ,  "
        precondition(ExactDictationRules.words(legacyRemovedWords) == ["ну", "эм"])
        legacyRemovedWords.save(defaults: defaults)
        precondition(DictationRules.load(defaults: defaults).removedWords == "Ну, ЭМ\nну  ,  ")
        switch RemovedWordsEditing.adding(" Ну ", to: "") {
        case .success(let raw): precondition(raw == "ну")
        case .failure: preconditionFailure("A single whole word must be addable")
        }
        precondition(RemovedWordsEditing.adding("НУ", to: "ну") == .failure(.duplicate))
        precondition(RemovedWordsEditing.adding("ну эм", to: "") == .failure(.invalid))
        precondition(RemovedWordsEditing.adding("слово!", to: "") == .failure(.invalid))
        precondition(RemovedWordsEditing.adding(String(repeating: "а", count: 499), to: "ну") == .failure(.length))
        precondition(RemovedWordsEditing.removing("ну", from: "Ну, эм, ну") == "эм")
        precondition(RemovedWordsEditing.removing("нет", from: "Ну, эм") == "ну, эм")
        let thirtyTwo = "абвгдеёжзийклмнопрстуфхцчшщъыьэюя".map(String.init).prefix(32)
        precondition(RemovedWordsEditing.adding("яя", to: thirtyTwo.joined(separator: ", ")) == .failure(.limit))
        var exact = DictationRules()
        exact.removedWords = "ну, UM\nну"
        exact.lowercase = true; exact.omitFinalPeriod = true
        exact.save(defaults: defaults)
        precondition(DictationRules.load(defaults: defaults) == exact)
        var priorExactPayload = try JSONSerialization.jsonObject(with: JSONEncoder().encode(exact)) as! [String: Any]
        priorExactPayload.removeValue(forKey: "lowercaseFirstLetter")
        let priorExact = try JSONDecoder().decode(DictationRules.self, from: JSONSerialization.data(withJSONObject: priorExactPayload))
        precondition(priorExact == exact) // Earlier 0.8 exact preferences survive the added key.
        let exactCases: [(String, String)] = [
            ("Ну, Нам нужен Отчёт. Это Последняя Фраза.", "нам нужен отчёт. это последняя фраза"),
            ("НУ нужен ну отчёт!", "нужен отчёт!"),
            ("Ну, Мы не готовы?", "мы не готовы?"),
            ("Ну-ка, Проверь!", "ну-ка, проверь!"),
            ("Um, Hello Jane. Are You Ready?", "hello jane. are you ready?"),
            ("Первая Строка.\nВторая Строка.", "первая строка.\nвторая строка"),
            ("Ну, «Нам нужен Отчёт.»", "«нам нужен отчёт»"),
            ("Ну, Ждём...", "ждём..."),
            ("Версия 1.2.", "версия 1.2"),
            ("Число 1.2", "число 1.2"),
            ("Привет.Мир.", "привет.мир"),
            ("Адрес: ул.", "адрес: ул."),
            ("Mr. Smith.", "mr. smith"),
            ("НУ", ""),
            ("Ну.", ""),
            ("Ну?", ""),
            ("Ну, Ссылка https://EXAMPLE.com/Nu?Token=AbC", "ссылка https://EXAMPLE.com/Nu?Token=AbC"),
            ("Ну, Почта User@Example.COM", "почта User@Example.COM"),
            ("Ну, Код `let Nu = \"ABC\"`.", "код `let Nu = \"ABC\"`"),
            ("Ну, Путь File.Name и some_ID.", "путь File.Name и some_ID"),
            ("```swift\nlet Nu = \"ABC\"\n```", "```swift\nlet Nu = \"ABC\"\n```"),
        ]
        for (input, expected) in exactCases {
            let actual = ExactDictationRules.apply(input, rules: exact)
            precondition(actual == expected, "Exact mismatch: \(input) → \(actual), expected \(expected)")
            precondition(ExactDictationRules.apply(actual, rules: exact) == actual, "Must be idempotent")
        }
        precondition(ExactDictationRules.apply("Raw  Text.", rules: DictationRules()) == "Raw  Text.")
        var firstOnly = DictationRules()
        firstOnly.lowercaseFirstLetter = true
        firstOnly.save(defaults: defaults)
        precondition(DictationRules.load(defaults: defaults) == firstOnly)
        for (source, expected) in [
            ("Привет, Анна. Проверим CarrotType.", "привет, Анна. Проверим CarrotType."),
            ("  «Привет, Анна!»\nСледующая Строка.", "  «привет, Анна!»\nСледующая Строка."),
            ("…Hello Jane. Next Sentence!", "…hello Jane. Next Sentence!"),
            ("123 — Привет, Анна.", "123 — привет, Анна."),
            ("🌱 Привет, Анна.", "🌱 привет, Анна."),
            ("Уже строчная.", "уже строчная."),
            ("привет, Анна.", "привет, Анна."),
            ("", ""), ("123…", "123…"),
            ("https://EXAMPLE.com/Path Затем Текст.", "https://EXAMPLE.com/Path Затем Текст."),
            ("User@Example.COM Затем Текст.", "User@Example.COM Затем Текст."),
            ("File.Name Затем Текст.", "File.Name Затем Текст."),
            ("`let X = 1` Затем Текст.", "`let X = 1` Затем Текст."),
            ("`123` Затем Текст.", "`123` Затем Текст."),
            ("```swift\nlet X = 1\n```\nТекст.", "```swift\nlet X = 1\n```\nТекст.")
        ] {
            let actual = ExactDictationRules.apply(source, rules: firstOnly)
            precondition(actual == expected, "First-letter mismatch: \(source) → \(actual)")
            precondition(ExactDictationRules.apply(actual, rules: firstOnly) == actual)
        }
        for mode in [CleanupMode.off, .light, .gemma] {
            let result = try await DictationFormatting.perform(text: "Привет, Анна. Проверим CarrotType.", mode: mode,
                directory: nil, engine: LightCleanupEngine(), lightEngine: LightCleanupEngine(), rules: firstOnly)
            precondition(result.text == "привет, Анна. Проверим CarrotType." && result.formatting.exactRulesApplied)
        }
        let firstAfterModel = try await DictationFormatting.perform(text: "привет Анна", mode: .gemma,
            directory: URL(fileURLWithPath: "/fixture"), engine: RuleEngine("Привет, Анна. Проверим CarrotType."),
            lightEngine: LightCleanupEngine(), rules: firstOnly)
        precondition(firstAfterModel.text == "привет, Анна. Проверим CarrotType.")
        firstOnly.removedWords = "ну"; firstOnly.omitFinalPeriod = true
        precondition(ExactDictationRules.apply("Ну, Привет, Анна. Проверим CarrotType.", rules: firstOnly) == "привет, Анна. Проверим CarrotType")
        firstOnly.lowercase = true
        precondition(ExactDictationRules.apply("Привет, Анна. Проверим CarrotType.", rules: firstOnly) == "привет, анна. проверим carrottype")
        print("PASS first-letter rule: persistence/default migration, RU/EN/quotes/emoji/newlines/protected starts, idempotence, Off/Light/fallback, combined rules and full-lowercase precedence")
        for mode in [CleanupMode.off, .light, .gemma] {
            let result = try await DictationFormatting.perform(text: "Ну, Нужен Отчёт.", mode: mode,
                directory: nil, engine: LightCleanupEngine(), lightEngine: LightCleanupEngine(), rules: exact)
            precondition(result.text == "нужен отчёт" && result.formatting.exactRulesApplied)
            precondition(result.formatting.usedFallback == mode.usesMLXHelper)
        }
        for failure in [DictationModelFailure.contextLimit, .timedOut, .incomplete, .rejected, .generationFailed] {
            let result = try await DictationFormatting.perform(text: "Ну, Нужен Отчёт.", mode: .gemma,
                directory: URL(fileURLWithPath: "/fixture"), engine: TypedFailureEngine(failure), lightEngine: LightCleanupEngine(), rules: exact)
            precondition(result.text == "нужен отчёт" && result.formatting.fallbackReason == failure)
        }
        let empty = try await DictationFormatting.perform(text: "Ну", mode: .gemma, directory: nil,
            engine: engine, lightEngine: LightCleanupEngine(), rules: exact)
        precondition(empty.text.isEmpty && !empty.formatting.usedFallback)
        exact.businessStyle = true
        precondition(DictationPrompt.instructions(exact).contains("professional business tone"))
        let styled = try await DictationFormatting.perform(text: "Ну, Отчёт.", mode: .gemma,
            directory: URL(fileURLWithPath: "/fixture"), engine: engine, lightEngine: LightCleanupEngine(), rules: exact)
        let filteredSource = await engine.source
        precondition(filteredSource == "Отчёт." && styled.text == "отчёт" && styled.formatting.style == .unchanged)
        let punctuationOnly = try await DictationFormatting.perform(text: "Проверь отчёт", mode: .gemma,
            directory: URL(fileURLWithPath: "/fixture"), engine: RuleEngine("Проверь отчёт."), lightEngine: LightCleanupEngine(), rules: exact)
        precondition(punctuationOnly.formatting.style == .unchanged)
        let failedStyle = try await DictationFormatting.perform(text: "Ну, Отчёт.", mode: .gemma, directory: nil,
            engine: engine, lightEngine: LightCleanupEngine(), rules: exact)
        precondition(failedStyle.formatting.style == .failed && failedStyle.text == "отчёт")
        print("PASS exact rules: legacy migration, whole words, prose casing, protected literals, terminal punctuation, idempotence, Off/Light/model/fallback/empty and separate style status")

        // Opt-in spoken numbers: exact, deterministic and conservative around dots.
        var numbers = DictationRules()
        precondition(!numbers.numbersAsDigits)
        precondition(ExactDictationRules.apply("Версия четыре точка двадцать", rules: numbers) == "Версия четыре точка двадцать")
        numbers.numbersAsDigits = true
        numbers.save(defaults: defaults)
        precondition(DictationRules.load(defaults: defaults).numbersAsDigits)
        let numberCases: [(String, String)] = [
            ("двадцать один", "21"),
            ("Версия четыре точка двадцать", "Версия 4.20"),
            ("версия четыре точка двадцать точка ноль точка пятьдесят девять точка один", "версия 4.20.0.59.1"),
            ("сто двадцать три", "123"),
            ("две тысячи двадцать шесть", "2026"),
            ("два миллиона триста тысяч", "2300000"),
            ("один миллион двести тридцать четыре тысячи пятьсот шестьдесят семь", "1234567"),
            ("два три", "2 3"),
            ("четыре, двадцать", "4, 20"),
            ("четыре точка двадцать три", "4.23"),
            ("четыре точка ноль пять", "4.05"),
            ("четыре точка двадцать ноль пять", "4.2005"),
            ("ноль", "0"),
            ("один раз", "1 раз"),
            ("twenty one", "21"),
            ("One Hundred Twenty Three", "123"),
            ("two three", "2 3"),
            ("plain one two", "plain 1 2"),
            ("version four point twenty", "version 4.20"),
            ("build four dot twenty", "build 4.20"),
            ("four point twenty five", "4.25"),
            ("four point zero five", "4.05"),
            ("three thousand two hundred and six", "3206"),
            ("one thousand two cats", "1002 cats"),
            ("one thousand, two cats", "1000, 2 cats"),
            ("two million. Three dogs", "2000000. 3 dogs"),
            ("сто тысяч, два яблока", "100000, 2 яблока"),
            ("двадцать\n\nтри", "20\n\n3"),
            ("двадцать\tтри", "20\t3"),
            ("сто тысяч\n\nдва яблока", "100000\n\n2 яблока"),
            ("два миллиона\n\nтри собаки", "2000000\n\n3 собаки"),
            ("two million\n\nthree dogs", "2000000\n\n3 dogs"),
            ("one thousand\n\n two cats", "1000\n\n 2 cats"),
            ("сто тысяч.\n\nдва яблока", "100000.\n\n2 яблока"),
            ("one hundred and six", "106"),
            ("one hundred and apples", "100 and apples"),
            ("one thousand and two", "1000 and 2"),
            ("four, point five", "4.5"),
            ("four point, five", "4.5"),
            ("four; point: five", "4.5"),
            ("version four, point twenty, point five", "version 4.20.5"),
            ("четыре, точка двадцать; точка пять", "4.20.5"),
            ("four\npoint five", "4\npoint 5"),
            ("four point\nfive", "4 point\n5"),
            ("four\tpoint five", "4\tpoint 5"),
            ("four point\tfive", "4 point\t5"),
            ("four. point five", "4. point 5"),
            ("four point. five", "4 point. 5"),
            ("four — point five", "4 — point 5"),
            ("four – point five", "4 – point 5"),
            ("four point — five", "4 point — 5"),
            ("four point – five", "4 point – 5"),
            ("четыре — точка пять", "4 — точка 5"),
            ("четыре – точка пять", "4 – точка 5"),
            ("четыре; точка: пять", "4.5"),
            ("two million\u{00A0}three dogs", "2000000\u{00A0}3 dogs"),
            ("сто тысяч\u{00A0}два яблока", "100000\u{00A0}2 яблока"),
            ("one million two hundred thousand", "1200000"),
            ("one million two hundred thirty four thousand five hundred sixty seven", "1234567"),
            ("the second option", "the second option"),
            ("one of them", "one of them"),
            ("no one knows", "no one knows"),
            ("nine thirty", "9 30"),
            ("five dollars and fifty cents", "5 dollars and 50 cents"),
            ("already 1.2 stays", "already 1.2 stays"),
            ("`четыре точка двадцать`", "`четыре точка двадцать`"),
            ("https://example.com/четыре-точка-двадцать и два", "https://example.com/четыре-точка-двадцать и 2"),
            ("Код `двадцать один` и двадцать один", "Код `двадцать один` и 21"),
            ("почта user@example.com и два", "почта user@example.com и 2"),
            ("файл File.Numbers и пять", "файл File.Numbers и 5"),
            ("see https://a.com now", "see https://a.com now"),
            ("code `x` here", "code `x` here"),
            ("email user@a.com thanks", "email user@a.com thanks"),
            ("четыре точка", "4 точка"),
            ("точка двадцать", "точка 20"),
            ("четыре. Точка двадцать", "4. Точка 20"),
            ("4.20", "4.20"),
            ("Версия\nчетыре точка двадцать", "Версия\n4.20"),
        ]
        func numberFormatting(_ input: String) -> String {
            let exact = ExactDictationRules.apply(input, rules: numbers)
            return numbers.numbersAsDigits ? SpokenNumbersToDigits.apply(exact) : exact
        }
        for (input, expected) in numberCases {
            let actual = numberFormatting(input)
            precondition(actual == expected, "Numbers mismatch: \(input) → \(actual), expected \(expected)")
            let twice = numberFormatting(actual)
            precondition(twice == actual, "Numbers must be idempotent: \(input) → \(actual) → \(twice)")
        }
        for (input, expected) in [
            ("one thousand, two cats", "1000, 2 cats"),
            ("two million. Three dogs", "2000000. 3 dogs"),
            ("сто тысяч, два яблока", "100000, 2 яблока"),
            ("one hundred and apples", "100 and apples"),
            ("двадцать\n\nтри", "20\n\n3"),
            ("двадцать\tтри", "20\t3"),
            ("сто тысяч\n\nдва яблока", "100000\n\n2 яблока"),
            ("two million\n\nthree dogs", "2000000\n\n3 dogs"),
            ("сто тысяч.\n\nдва яблока", "100000.\n\n2 яблока"),
            ("one thousand and two", "1000 and 2"),
            ("four, point five", "4.5"),
            ("four point, five", "4.5"),
            ("четыре, точка пять", "4.5"),
            ("four — point five", "4 — point 5"),
            ("four – point five", "4 – point 5"),
            ("four point — five", "4 point — 5"),
            ("четыре — точка пять", "4 — точка 5"),
            ("четыре; точка: пять", "4.5"),
            ("two million\u{00A0}three dogs", "2000000\u{00A0}3 dogs"),
        ] {
            let result = try await DictationFormatting.perform(text: input, mode: .off, directory: nil,
                engine: LightCleanupEngine(), lightEngine: LightCleanupEngine(), rules: numbers)
            precondition(result.text == expected,
                         "Pipeline numbers mismatch: \(input) → \(result.text), expected \(expected)")
        }
        for mode in [CleanupMode.off, .light] {
            let expected = mode == .off ? "версия четыре точка двадцать" : "Версия четыре точка двадцать"
            let off = try await DictationFormatting.perform(text: "версия четыре точка двадцать", mode: mode,
                directory: nil, engine: LightCleanupEngine(), lightEngine: LightCleanupEngine())
            precondition(off.text == expected && !off.formatting.exactRulesApplied,
                         "off \(mode) → \(off.text) exact=\(off.formatting.exactRulesApplied)")
            let onExpected = mode == .off ? "версия 4.20" : "Версия 4.20"
            let on = try await DictationFormatting.perform(text: "версия четыре точка двадцать", mode: mode,
                directory: nil, engine: LightCleanupEngine(), lightEngine: LightCleanupEngine(), rules: numbers)
            precondition(on.text == onExpected && on.formatting.exactRulesApplied, "\(mode) \(on.text)")
        }
        let numberEngine = RuleEngine()
        let modelNumbers = try await DictationFormatting.perform(text: "четыре точка двадцать", mode: .gemma,
            directory: URL(fileURLWithPath: "/fixture"), engine: numberEngine,
            lightEngine: LightCleanupEngine(), rules: numbers)
        let modelNumberSource = await numberEngine.source
        precondition(modelNumberSource == "4.20" && modelNumbers.text == "4.20")
        let lateEngine = RuleEngine("двадцать\n\nтри")
        let lateNumbers = try await DictationFormatting.perform(text: "исходник", mode: .gemma,
            directory: URL(fileURLWithPath: "/fixture"), engine: lateEngine,
            lightEngine: LightCleanupEngine(), rules: numbers)
        precondition(lateNumbers.text == "20\n\n3", "late numbers: \(lateNumbers.text)")
        var numbersAndPairs = DictationRules()
        numbersAndPairs.numbersAsDigits = true
        numbersAndPairs.replacements = [DictationReplacement(id: "pair", trigger: "два ноля", replacement: "00")]
        let pairNumbers = try await DictationFormatting.perform(text: "два ноля и три", mode: .off, directory: nil,
            engine: LightCleanupEngine(), lightEngine: LightCleanupEngine(), rules: numbersAndPairs)
        precondition(pairNumbers.text == "00 и 3", pairNumbers.text)
        var priorNumbersPayload = try JSONSerialization.jsonObject(with: JSONEncoder().encode(numbers)) as! [String: Any]
        priorNumbersPayload.removeValue(forKey: "numbersAsDigits")
        priorNumbersPayload.removeValue(forKey: "replacements")
        let priorNumbers = try JSONDecoder().decode(DictationRules.self,
            from: JSONSerialization.data(withJSONObject: priorNumbersPayload))
        precondition(!priorNumbers.numbersAsDigits && priorNumbers.numbersAsDigits == DictationRules().numbersAsDigits)
        print("PASS numbers as digits: default off, RU/EN cardinals/scales, explicit dot chains, adjacent values stay separate, protected prose, idempotence, Off/Light/model ordering, pair protection and legacy default")

        // Personal replacements: persistence, validation, matching, exact RHS and marker safety.
        let replacementsJSON: [String: Any] = [
            "removeFillers": false, "paragraphs": true, "customRules": "keep mine", "removedWords": "ну",
            "replacements": [
                ["id": "one", "trigger": " blue  fox ", "replacement": " BlueFox "],
                ["id": "one", "trigger": "blue\tfox", "replacement": "Duplicate id/key"],
                ["id": "two", "trigger": "каррот тайп", "replacement": "CarrotType"],
                ["id": "three", "trigger": "bad\nline", "replacement": "X"],
                ["id": "four", "trigger": "-bad", "replacement": "X"],
                ["id": "five", "trigger": "ok", "replacement": 4],
                ["id": "six"],
                ["id": "seven", "trigger": "same", "replacement": "same"],
            ],
        ]
        defaults.set(try JSONSerialization.data(withJSONObject: replacementsJSON), forKey: DictationRules.defaultsKey)
        let rawStoredRules = defaults.data(forKey: DictationRules.defaultsKey)
        let loadedReplacements = DictationRules.load(defaults: defaults)
        precondition(defaults.data(forKey: DictationRules.defaultsKey) == rawStoredRules) // Load never rewrites the profile.
        precondition(!loadedReplacements.removeFillers && loadedReplacements.paragraphs)
        precondition(loadedReplacements.customRules == "keep mine" && loadedReplacements.removedWords == "ну")
        precondition(loadedReplacements.replacements.map(\.trigger) == ["blue  fox", "каррот тайп"])
        precondition(loadedReplacements.replacements.map(\.replacement) == ["BlueFox", "CarrotType"])
        precondition(Set(loadedReplacements.replacements.map(\.id)).count == 2)
        var wrongReplacementType: [String: Any] = replacementsJSON
        wrongReplacementType["replacements"] = "not-an-array"
        defaults.set(try JSONSerialization.data(withJSONObject: wrongReplacementType), forKey: DictationRules.defaultsKey)
        let wrongType = DictationRules.load(defaults: defaults)
        precondition(wrongType.replacements.isEmpty && !wrongType.removeFillers && wrongType.customRules == "keep mine")
        precondition(DictationReplacementRules.validate(trigger: "same", replacement: "same",
            existing: [], editingID: nil) == .identical)
        precondition(DictationReplacementRules.validate(trigger: "blue fox", replacement: "Blue Fox",
            existing: [], editingID: nil) == nil) // Case-only correction is allowed.
        precondition(DictationReplacementRules.validate(trigger: "blue\tfox", replacement: "Other",
            existing: [DictationReplacement(id: "a", trigger: "Blue  Fox", replacement: "X")],
            editingID: nil) == .duplicate)
        precondition(DictationReplacementRules.validate(trigger: "‑bad", replacement: "X",
            existing: [], editingID: nil) == .triggerEdge)
        precondition(DictationReplacementRules.validate(trigger: "bad\nline", replacement: "X",
            existing: [], editingID: nil) == .controlCharacters)
        precondition(DictationReplacementRules.validate(trigger: "bad", replacement: "a\tb",
            existing: [], editingID: nil) == .controlCharacters)
        precondition(DictationReplacementRules.validate(
            trigger: String(repeating: "a", count: DictationReplacementRules.maxTriggerGraphemes),
            replacement: "x", existing: [], editingID: nil) == nil)
        precondition(DictationReplacementRules.validate(
            trigger: String(repeating: "a", count: DictationReplacementRules.maxTriggerGraphemes + 1),
            replacement: "x", existing: [], editingID: nil) == .triggerTooLong)
        precondition(DictationReplacementRules.validate(
            trigger: "ok", replacement: String(repeating: "ж", count: DictationReplacementRules.maxReplacementGraphemes + 1),
            existing: [], editingID: nil) == .replacementTooLong)
        let fullList = (0..<DictationReplacementRules.maxPairs).map {
            DictationReplacement(id: "id-\($0)", trigger: "фраза\($0)", replacement: "value\($0)")
        }
        precondition(DictationReplacementRules.validate(trigger: "новая", replacement: "new",
            existing: fullList, editingID: nil) == .limit)
        precondition(DictationReplacementRules.validate(trigger: "новая", replacement: "new",
            existing: fullList, editingID: "id-0") == nil)
        precondition(DictationReplacementRules.sanitized(fullList + fullList).count == DictationReplacementRules.maxPairs)
        print("PASS replacement persistence/limits: legacy fields preserved, lossy rows, first duplicate wins, unique ids, edges/control/identical/case-only/limit")

        var pairs = DictationRules()
        pairs.replacements = [
            DictationReplacement(id: "p1", trigger: "каррот тайп", replacement: "CarrotType"),
            DictationReplacement(id: "p2", trigger: "каррот тайп про", replacement: "CarrotType Pro"),
            DictationReplacement(id: "p3", trigger: "blue fox", replacement: "BlueFox"),
            DictationReplacement(id: "p4", trigger: "BlueFox", replacement: "BF"),
            DictationReplacement(id: "p5", trigger: "кафé", replacement: "Café"),
        ]
        let acceptance: [(String, String)] = [
            ("Открой «КАРРОТ ТАЙП» in blue fox!", "Открой «CarrotType» in BlueFox!"),
            ("каррот тайп про, каррот тайп.", "CarrotType Pro, CarrotType."),
            ("blue fox и BlueFox", "BlueFox и BF"),
            ("Каррот тайпа / суперкаррот тайп / каррот тайп2", "Каррот тайпа / суперкаррот тайп / каррот тайп2"),
            ("Blue-fox / blue, fox / blue fox’s / blue fox_1", "Blue-fox / blue, fox / blue fox’s / blue fox_1"),
            ("Blue\nfox / blue fox‑kit", "Blue\nfox / blue fox‑kit"),
            ("blue fox—blue fox", "BlueFox—BlueFox"),
            ("кафe\u{0301} и café", "Café и café"),
            ("`blue fox` и blue fox", "`blue fox` и BlueFox"),
            ("Я буквально сказал «каррот тайп».", "Я буквально сказал «CarrotType»."),
            ("😀blue fox😀", "😀BlueFox😀"),
        ]
        for mode in [CleanupMode.off, .gemma] {
            for (input, expected) in acceptance {
                let result = try await DictationFormatting.perform(text: input, mode: mode,
                    directory: mode.usesMLXHelper ? URL(fileURLWithPath: "/fixture") : nil,
                    engine: RuleEngine(), lightEngine: LightCleanupEngine(), rules: pairs)
                precondition(result.text == expected, "\(mode) \(input) → \(result.text), expected \(expected)")
                precondition(result.formatting.exactRulesApplied)
                precondition(!result.text.contains("CtExactRepl"))
            }
        }
        for (input, expected) in acceptance.prefix(3) + acceptance.suffix(3) {
            let result = try await DictationFormatting.perform(text: input, mode: .light,
                directory: nil, engine: LightCleanupEngine(), lightEngine: LightCleanupEngine(), rules: pairs)
            precondition(result.text == expected, "Light \(input) → \(result.text), expected \(expected)")
        }
        let capturedRules = pairs
        var nextSessionRules = pairs
        nextSessionRules.replacements[0].replacement = "NextSession"
        precondition(capturedRules.replacements[0].replacement == "CarrotType") // Session snapshots stay value copies.
        print("PASS replacement acceptance: mixed RU/EN, case-insensitive graphemes, literal punctuation, declension/word boundaries, newline/hyphen/apostrophe, em dash, protected code, literal use, Off/Light/model")

        var technical = DictationRules()
        technical.replacements = [DictationReplacement(id: "fox", trigger: "fox", replacement: "F")]
        let technicalCases: [(String, String)] = [
            ("Код `fox` и fox.", "Код `fox` и F."),
            ("Ссылка https://example.com/fox и fox", "Ссылка https://example.com/fox и F"),
            ("Почта fox@example.com и fox", "Почта fox@example.com и F"),
            ("Путь foo.fox и fox", "Путь foo.fox и F"),
            ("```\nfox\n``` и fox", "```\nfox\n``` и F"),
            ("fox, fox; fox! fox?", "F, F; F! F?"),
        ]
        for (input, expected) in technicalCases {
            for mode in [CleanupMode.off, .gemma] {
                let result = try await DictationFormatting.perform(text: input, mode: mode,
                    directory: mode.usesMLXHelper ? URL(fileURLWithPath: "/fixture") : nil,
                    engine: RuleEngine(), lightEngine: LightCleanupEngine(), rules: technical)
                precondition(result.text == expected, "\(mode) protected \(input) → \(result.text)")
            }
        }
        var dotted = DictationRules()
        dotted.replacements = [
            DictationReplacement(id: "dot", trigger: "foo.bar", replacement: "Baz"),
            DictationReplacement(id: "underscore", trigger: "foo_bar", replacement: "Underscore"),
            DictationReplacement(id: "slash", trigger: "foo/bar", replacement: "Slash"),
            DictationReplacement(id: "type", trigger: "Carrot.Type", replacement: "CT"),
            DictationReplacement(id: "cyr-dot", trigger: "эй.пи", replacement: "API"),
            DictationReplacement(id: "phrase", trigger: "foo.bar baz", replacement: "Phrase"),
        ]
        let dottedCases: [(String, String)] = [
            ("see foo.bar here", "see Baz here"),
            ("foo.bar.", "Baz."),
            ("foo.bar—foo.bar", "Baz—Baz"),
            ("see foo_bar here", "see Underscore here"),
            ("see foo/bar here", "see Slash here"),
            ("see Carrot.Type here", "see CT here"),
            ("see эй.пи here", "see API here"),
            ("see foo.bar baz here", "see Phrase here"),
            ("see foo.bar. next", "see Baz. next"),
            ("view https://example.com/foo.bar now", "view https://example.com/foo.bar now"),
            ("mail user@foo.bar now", "mail user@foo.bar now"),
            ("`foo.bar`", "`foo.bar`"),
            ("```\nfoo.bar\n```", "```\nfoo.bar\n```"),
            ("xfoo.bar", "xfoo.bar"),
            ("foo.bar.baz", "foo.bar.baz"),
            ("foo.bar2", "foo.bar2"),
        ]
        for (input, expected) in dottedCases {
            for mode in [CleanupMode.off, .gemma] {
                let result = try await DictationFormatting.perform(text: input, mode: mode,
                    directory: mode.usesMLXHelper ? URL(fileURLWithPath: "/fixture") : nil,
                    engine: RuleEngine(), lightEngine: LightCleanupEngine(), rules: dotted)
                precondition(result.text == expected, "\(mode) dotted \(input) → \(result.text), expected \(expected)")
                precondition(!result.text.contains("CtExactRepl"))
            }
        }
        precondition(DictationReplacementRules.validate(trigger: "foo.bar", replacement: "Baz",
            existing: [], editingID: nil) == nil)
        precondition(DictationReplacementRules.validate(trigger: "https://example.com/foo.bar", replacement: "X",
            existing: [], editingID: nil) == .protectedOnly)
        precondition(DictationReplacementRules.validate(trigger: "write user@example.com now", replacement: "X",
            existing: [], editingID: nil) == .protectedOnly)
        precondition(DictationReplacementRules.validate(trigger: "see `code` here", replacement: "X",
            existing: [], editingID: nil) == .protectedOnly)
        print("PASS replacement technical forms: standalone/longer-trigger identifiers match by exact or contained technical span; URL/email/code/longer identifiers stay protected; unsupported URL/email/code triggers fail validation visibly")

        var scriptPairs = DictationRules()
        scriptPairs.replacements = [
            DictationReplacement(id: "yo", trigger: "ёлка", replacement: "Yolka"),
            DictationReplacement(id: "sok", trigger: "сок", replacement: "Juice"),
            DictationReplacement(id: "latin", trigger: "cok", replacement: "Cok"),
        ]
        for (input, expected) in [
            ("ёлка и сок", "Yolka и Juice"),
            ("елка и сок", "елка и Juice"),
            ("ёлка и cок", "Yolka и cок"),
            ("cok и сок", "Cok и Juice"),
        ] {
            let result = try await DictationFormatting.perform(text: input, mode: .off, directory: nil,
                engine: LightCleanupEngine(), lightEngine: LightCleanupEngine(), rules: scriptPairs)
            precondition(result.text == expected, "script \(input) → \(result.text), expected \(expected)")
        }
        print("PASS replacement case folding: е≠ё and Cyrillic/Latin confusables stay distinct")

        var literalValue = DictationRules()
        literalValue.replacements = [DictationReplacement(id: "dollar", trigger: "dollar", replacement: "$1.Path\\x")]
        let literal = try await DictationFormatting.perform(text: "dollar.", mode: .off, directory: nil,
            engine: LightCleanupEngine(), lightEngine: LightCleanupEngine(), rules: literalValue)
        precondition(literal.text == "$1.Path\\x.")
        print("PASS replacement protection: inline/fenced code, URL, email, technical token, punctuation outside kept, literal $/dot/backslash RHS")

        var overlap = DictationRules()
        overlap.replacements = [
            DictationReplacement(id: "ab", trigger: "a b", replacement: "AB"),
            DictationReplacement(id: "bc", trigger: "b c", replacement: "BC"),
        ]
        let overlapResult = try await DictationFormatting.perform(text: "a b c a b c", mode: .off, directory: nil,
            engine: LightCleanupEngine(), lightEngine: LightCleanupEngine(), rules: overlap)
        precondition(overlapResult.text == "AB c AB c")
        var longest = DictationRules()
        longest.replacements = [
            DictationReplacement(id: "short", trigger: "blue fox", replacement: "BlueFox"),
            DictationReplacement(id: "long", trigger: "blue fox pro", replacement: "BlueFox Pro"),
        ]
        let longestResult = try await DictationFormatting.perform(text: "blue fox pro", mode: .off, directory: nil,
            engine: LightCleanupEngine(), lightEngine: LightCleanupEngine(), rules: longest)
        precondition(longestResult.text == "BlueFox Pro")
        var cycle = DictationRules()
        cycle.replacements = [
            DictationReplacement(id: "a", trigger: "A", replacement: "B"),
            DictationReplacement(id: "b", trigger: "B", replacement: "A"),
        ]
        let cycleResult = try await DictationFormatting.perform(text: "A B", mode: .off, directory: nil,
            engine: LightCleanupEngine(), lightEngine: LightCleanupEngine(), rules: cycle)
        precondition(cycleResult.text == "B A") // Restored values are never rescanned.
        var duplicateRules = DictationRules()
        duplicateRules.replacements = [
            DictationReplacement(id: "first", trigger: "blue fox", replacement: "First"),
            DictationReplacement(id: "second", trigger: "Blue  Fox", replacement: "Second"),
        ]
        let duplicateResult = try await DictationFormatting.perform(text: "blue fox", mode: .off, directory: nil,
            engine: LightCleanupEngine(), lightEngine: LightCleanupEngine(), rules: duplicateRules)
        precondition(duplicateResult.text == "First")
        print("PASS replacement selection: longest at same start, earliest-start overlap, duplicate first wins, one-pass A→B/B→A without chains")

        var casing = DictationRules()
        casing.lowercase = true; casing.omitFinalPeriod = true
        casing.replacements = [DictationReplacement(id: "p", trigger: "каррот тайп", replacement: "CarrotType")]
        let casingResult = try await DictationFormatting.perform(text: "Вижу каррот тайп.", mode: .off, directory: nil,
            engine: LightCleanupEngine(), lightEngine: LightCleanupEngine(), rules: casing)
        precondition(casingResult.text == "вижу CarrotType")
        var removalConflict = DictationRules()
        removalConflict.removedWords = "каррот"
        removalConflict.replacements = [DictationReplacement(id: "p", trigger: "каррот тайп", replacement: "CarrotType")]
        let removalResult = try await DictationFormatting.perform(text: "Ну, каррот тайп.", mode: .off, directory: nil,
            engine: LightCleanupEngine(), lightEngine: LightCleanupEngine(), rules: removalConflict)
        precondition(!removalResult.text.contains("CarrotType"))
        var tokenSafety = DictationRules()
        tokenSafety.removedWords = "exact"
        tokenSafety.replacements = [DictationReplacement(id: "p", trigger: "blue fox", replacement: "BlueFox")]
        let tokenSafetyResult = try await DictationFormatting.perform(text: "blue fox", mode: .off, directory: nil,
            engine: LightCleanupEngine(), lightEngine: LightCleanupEngine(), rules: tokenSafety)
        precondition(tokenSafetyResult.text == "BlueFox") // A removed word may not cut the session token.
        print("PASS replacement order: exact lowercase/final-period surround the literal RHS; explicit word removal wins and cannot cut tokens or restore a removed trigger")

        var styleRules = DictationRules()
        styleRules.businessStyle = true
        styleRules.replacements = [DictationReplacement(id: "p", trigger: "blue fox", replacement: "BlueFox")]
        let echoEngine = RuleEngine()
        let unchangedStyle = try await DictationFormatting.perform(text: "blue fox", mode: .gemma,
            directory: URL(fileURLWithPath: "/fixture"), engine: echoEngine, lightEngine: LightCleanupEngine(), rules: styleRules)
        precondition(unchangedStyle.formatting.style == .unchanged && unchangedStyle.text == "BlueFox")
        let captured = await echoEngine.source
        precondition(captured?.contains("CtExactRepl") == true)
        let receivedRules = await echoEngine.received
        precondition(receivedRules?.replacements.isEmpty == true)
        print("PASS replacement model boundary: helper receives tokens and no pair list; business-style comparison uses the same marked representation")

        let corrupting = try await DictationFormatting.perform(text: "blue fox", mode: .gemma,
            directory: URL(fileURLWithPath: "/fixture"), engine: RuleEngine("blue fox"), lightEngine: LightCleanupEngine(), rules: styleRules)
        precondition(corrupting.text == "BlueFox" && corrupting.formatting.fallbackReason == .rejected)
        precondition(corrupting.formatting.actualMode == .light && !corrupting.text.contains("CtExactRepl"))
        let reordering = try await DictationFormatting.perform(text: "blue fox and blue fox", mode: .gemma,
            directory: URL(fileURLWithPath: "/fixture"), engine: RuleEngine("CtExactRepl1.Q and CtExactRepl0.Q"),
            lightEngine: LightCleanupEngine(), rules: styleRules)
        precondition(reordering.text == "BlueFox and BlueFox" && reordering.formatting.fallbackReason == .rejected)
        let movedIntoCode = try await DictationFormatting.perform(text: "blue fox", mode: .gemma,
            directory: URL(fileURLWithPath: "/fixture"), engine: RuleEngine("`CtExactRepl0.Q`"),
            lightEngine: LightCleanupEngine(), rules: styleRules)
        precondition(movedIntoCode.text == "BlueFox" && movedIntoCode.formatting.fallbackReason == .rejected)
        let recasedToken = try await DictationFormatting.perform(text: "blue fox", mode: .gemma,
            directory: URL(fileURLWithPath: "/fixture"), engine: RuleEngine("ctexactrepl0.q"),
            lightEngine: LightCleanupEngine(), rules: styleRules)
        precondition(recasedToken.text == "BlueFox" && recasedToken.formatting.fallbackReason == .rejected)
        let gluedToken = try await DictationFormatting.perform(text: "blue fox", mode: .gemma,
            directory: URL(fileURLWithPath: "/fixture"), engine: RuleEngine("CtExactRepl0.Q.foo"),
            lightEngine: LightCleanupEngine(), rules: styleRules)
        precondition(gluedToken.text == "BlueFox" && gluedToken.formatting.fallbackReason == .rejected)
        let timedOutWithMarker = try await DictationFormatting.perform(text: "blue fox", mode: .gemma,
            directory: URL(fileURLWithPath: "/fixture"), engine: TypedFailureEngine(.timedOut),
            lightEngine: LightCleanupEngine(), rules: styleRules)
        precondition(timedOutWithMarker.text == "BlueFox")
        precondition(timedOutWithMarker.formatting.fallbackReason == .timedOut)
        precondition(timedOutWithMarker.formatting.actualMode == .light)
        precondition(!timedOutWithMarker.text.contains("CtExactRepl"))
        let emptyWithMarker = try await DictationFormatting.perform(text: "blue fox", mode: .gemma,
            directory: URL(fileURLWithPath: "/fixture"), engine: RuleEngine(""),
            lightEngine: LightCleanupEngine(), rules: styleRules)
        precondition(emptyWithMarker.text == "BlueFox" && emptyWithMarker.formatting.fallbackReason == .rejected)
        precondition(emptyWithMarker.formatting.actualMode == .light && !emptyWithMarker.text.contains("CtExactRepl"))
        print("PASS replacement model rejection: dropped/reordered/recased/glued/code-moved markers, timeout and empty output discard the model result to visible Light without marker or pair leakage")

        precondition(FormattingBudget.outputLimit(sourceTokens: 800, promptTokens: 1400, contextLimit: 8192) == 1728)
        precondition(FormattingBudget.outputLimit(sourceTokens: 5000, promptTokens: 5600, contextLimit: 8192) == nil)
        precondition(FormattingBudget.outputLimit(sourceTokens: -1, promptTokens: 1, contextLimit: 8192) == nil)
        precondition(FormattingBudget.outputLimit(sourceTokens: Int.max, promptTokens: 1, contextLimit: 8192) == nil)
        precondition(FormattingBudget.contextLimit(configuration: Data(#"{"text_config":{"max_position_embeddings":4096}}"#.utf8)) == 4096)
        precondition(FormattingBudget.contextLimit(configuration: Data(#"{"max_position_embeddings":131072}"#.utf8)) == 16384)
        print("PASS budget: token reserve, context overflow, malicious counts, nested model context and bounded workload")

        for input in ["I like this design", "Ну ты и молодец", "Это типа данных", "Первая строка\nВторая строка", "\"Keep this quoted\"", "```swift\nlet x = 1\n```"] {
            precondition(TextCleanup.apply(input, mode: .light) == input, input)
        }
        precondition(TextCleanup.apply("```swift\n    let X = 1\n```", mode: .light) == "```swift\n    let X = 1\n```")
        precondition(TextCleanup.apply("`let X =  1`", mode: .light) == "`let X =  1`")
        precondition(TextCleanup.apply("https://EXAMPLE.com/Nu", mode: .light) == "https://EXAMPLE.com/Nu")
        precondition(TextCleanup.apply("эм привет\nuh world", mode: .light) == "Привет\nworld")
        precondition(TextCleanup.apply("эм", mode: .light).isEmpty)
        precondition(TextCleanup.apply("raw\n  source", mode: .off) == "raw\n  source")
        print("PASS real Light: meaningful fillers, newlines, quotes/code, unambiguous hesitations and Off preserved")

        precondition(!DictationIntegrity.accepts(source: "Не согласен на 15 процентов до 17:30", result: "Не согласен до 17:30"))
        precondition(!DictationIntegrity.accepts(source: "Температура -15", result: "Температура 15"))
        precondition(!DictationIntegrity.accepts(source: "Не более 15%", result: "Не более 15"))
        precondition(!DictationIntegrity.accepts(source: "Это 15", result: "Это 16"))
        precondition(!DictationIntegrity.accepts(source: "Мы не готовы?", result: "Мы не готовы."))
        precondition(!DictationIntegrity.accepts(source: "Мы не готовы.", result: "Мы не готовы?", exactQuestionCount: true))
        precondition(DictationIntegrity.accepts(source: "Мы не готовы", result: "Мы не готовы?"))
        precondition(DictationIntegrity.accepts(source: "Мы не готовы?", result: "мы не готовы?"))
        precondition(!DictationIntegrity.accepts(source: "Я не согласен", result: "Я согласен"))
        precondition(!DictationIntegrity.accepts(source: "\"I like this design.\"", result: "I like this design."))
        precondition(!DictationIntegrity.accepts(source: "um I like this", result: "Ум, I like this"))
        precondition(!DictationIntegrity.accepts(source: "https://example.com/path", result: "https://example.com"))
        precondition(!DictationIntegrity.accepts(source: "```swift\nlet x = 1\n```", result: "let x = 1"))
        precondition(!DictationIntegrity.accepts(source: "```swift\nlet X = 1\n```", result: "```swift\nlet x = 1\n```"))
        precondition(DictationIntegrity.accepts(source: "эм я не согласен на 15 процентов", result: "Я не согласен на 15 процентов."))
        print("PASS conservative output guards: missing/changed numbers, negations, question/quote/code/URL loss and introduced Cyrillic")

        let request = CleanupHelperRequest(text: "fixture", mode: "smart", modelDirectory: "/fixture",
            operation: .dictation, dictationRules: rules)
        let decoded = try JSONDecoder().decode(CleanupHelperRequest.self, from: JSONEncoder().encode(request))
        precondition(decoded.v == 4 && decoded.operation == .dictation && decoded.dictationRules == rules && decoded.instructions == nil)
        let transform = CleanupHelperRequest(text: "fixture", mode: "gemma", modelDirectory: "/fixture",
            operation: .custom, instructions: "Translate")
        precondition(transform.operation == .custom && transform.dictationRules == nil)
        let specialized = CleanupHelperRequest(text: "fixture", mode: HyTranslationModel.packageID,
            modelDirectory: "/fixture", operation: .translate, targetCode: "ru",
            specializedModelID: HyTranslationModel.packageID)
        precondition(specialized.operation == .translate && specialized.targetCode == "ru"
            && specialized.specializedModelID == HyTranslationModel.packageID)
        precondition(HyTranslationModel.isAllowedTarget("en") && !HyTranslationModel.isAllowedTarget("xx"))
        print("PASS helper contract: structured operation/rules, independent transform instructions, bounded translate target")

        precondition(AppTheme.load(defaults: defaults) == .system)
        defaults.set("unknown", forKey: AppTheme.defaultsKey)
        precondition(AppTheme.load(defaults: defaults) == .system)
        for theme in AppTheme.allCases {
            defaults.set(theme.rawValue, forKey: AppTheme.defaultsKey)
            precondition(AppTheme.load(defaults: defaults) == theme)
        }
        precondition(AppTheme.system.appearance == nil && AppTheme.light.appearance != nil && AppTheme.dark.appearance != nil)
        precondition(defaults.object(forKey: AppLanguage.defaultsKey) == nil)
        print("PASS theme: persisted choice, invalid/system fallback, native appearance reset and independent language preference")
    }
}
