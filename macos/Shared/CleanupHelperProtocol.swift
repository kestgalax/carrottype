import Foundation

/// Versioned stdin/stdout JSON contract between CarrotType and CarrotTypeCleanupHelper (ADR-009 / ADR-012).
enum CleanupHelperProtocol {
    /// v4: structured operation (`dictation` | `custom` | `translate`), optional Translate-only package.
    static let version = 4
}

/// Operations the helper is allowed to perform. The app never sends a free-form purpose (v4).
enum CleanupOperation: String, Codable, Sendable {
    case dictation
    case custom
    case translate
}

/// Optional Translate-only MLX package (ADR-012 amendment, 2026-11-25).
/// Constants are shared so the app and the helper validate the same pin, artifact and target list.
enum HyTranslationModel {
    static let packageID = "cleanup.hy-mt3-1.8b-4bit"
    static let hubRepoID = "netprojects/Hy-MT3-1.8B-MLX-4bit"
    static let revision = "b8458d180fbf10ecc0af2152e037709fb46ada06"
    static let baseModelRevision = "57bf8ed7fc31768b33da091fdfe0bd018d94567e"
    static let weightFileName = "model.safetensors"
    static let weightByteCount: Int64 = 1_007_776_125
    static let weightSHA256 = "f97304e9768fff5052717965f787af81f3336beaabd01d731f20761f4cf6968b"
    static let revisionMarkerName = ".hub-revision"
    static let requiredFileNames = [
        "config.json", "tokenizer.json", "tokenizer_config.json", "chat_template.jinja",
        "model.safetensors.index.json", "LICENSE.txt", "NOTICE", weightFileName,
    ]

    /// Curated codes already offered by the transform pair pickers (ADR-012).
    static let targetLanguageNames: [String: String] = [
        "en": "English",
        "ru": "Russian",
        "de": "German",
        "fr": "French",
        "es": "Spanish",
        "it": "Italian",
        "pt": "Portuguese",
        "zh-Hans": "Chinese",
        "ja": "Japanese",
        "ko": "Korean",
    ]

    static func isAllowedTarget(_ code: String) -> Bool {
        targetLanguageNames[code] != nil
    }

    /// Tencent's default translation instruction (English prompt; Chinese for zh-Hans),
    /// with the source text after a blank line. No system prompt, no Qwen thinking.
    static func prompt(text: String, targetCode: String) -> String? {
        guard let name = targetLanguageNames[targetCode] else { return nil }
        if targetCode == "zh-Hans" {
            return "将以下文本翻译为中文，注意只需要输出翻译后的结果，不要额外解释：\n\n\(text)"
        }
        return "Translate the following text into \(name). Note that you should only output the translated result without any additional explanation:\n\n\(text)"
    }
}

/// File-level confinement for the pinned Translate-only package (ADR-015 path jail).
/// Directory confinement alone is not enough: a same-size file symlink inside the package could
/// point at a shard outside the models root. Required files must be regular files that resolve
/// inside the package directory.
enum ModelPackageFilePolicy {
    static func isRegularFileInsidePackage(_ url: URL, packageDirectory: URL) -> Bool {
        let fm = FileManager.default
        guard let attributes = try? fm.attributesOfItem(atPath: url.path),
              let type = attributes[.type] as? FileAttributeType,
              type == .typeRegular
        else { return false }
        let root = packageDirectory.resolvingSymlinksInPath().standardizedFileURL.path
        let resolved = url.resolvingSymlinksInPath().standardizedFileURL.path
        let prefix = root.hasSuffix("/") ? root : root + "/"
        return resolved.hasPrefix(prefix)
    }
}

struct CleanupHelperRequest: Codable, Sendable {
    var v: Int
    var text: String
    /// General modes `smart`, `smartPlus`, `gemma`, or the Translate-only package ID.
    var mode: String
    var modelDirectory: String
    /// Used as ChatSession instructions for `custom` and for general-model `translate`.
    var instructions: String?
    var operation: CleanupOperation
    /// Translate target for a specialized package (curated code from the pair catalog).
    var targetCode: String?
    /// Set only for an explicitly chosen Translate-only package.
    var specializedModelID: String?
    var dictationRules: DictationRules?

    init(
        text: String,
        mode: String,
        modelDirectory: String,
        operation: CleanupOperation,
        instructions: String? = nil,
        v: Int = CleanupHelperProtocol.version,
        targetCode: String? = nil,
        specializedModelID: String? = nil,
        dictationRules: DictationRules? = nil
    ) {
        self.v = v
        self.text = text
        self.mode = mode
        self.modelDirectory = modelDirectory
        self.operation = operation
        self.instructions = instructions
        self.targetCode = targetCode
        self.specializedModelID = specializedModelID
        self.dictationRules = dictationRules
    }
}

struct CleanupHelperResponse: Codable, Sendable {
    var v: Int
    var ok: Bool
    var text: String?
    /// Stable machine codes: `modelMissing`, `modelPathRejected`, `generationFailed`, `notAppleSilicon`, `invalidRequest`.
    var error: String?

    enum DecodeError: Error { case incompatibleVersion }

    static func decode(_ data: Data) throws -> CleanupHelperResponse {
        let line = data.prefix { $0 != UInt8(ascii: "\n") }
        let response = try JSONDecoder().decode(Self.self, from: Data(line))
        guard response.v == CleanupHelperProtocol.version else { throw DecodeError.incompatibleVersion }
        return response
    }

    static func success(_ text: String) -> CleanupHelperResponse {
        CleanupHelperResponse(v: CleanupHelperProtocol.version, ok: true, text: text, error: nil)
    }

    static func failure(_ code: String) -> CleanupHelperResponse {
        CleanupHelperResponse(v: CleanupHelperProtocol.version, ok: false, text: nil, error: code)
    }
}
