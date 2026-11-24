import Foundation

/// The broad capability a configured provider serves.
public enum ProviderKind: String, Codable, Sendable, Equatable, CaseIterable {
    case translation
    case ocr
    case tts
}

/// The format of a translation result.
public enum TextFormat: String, Codable, Sendable, Equatable {
    case plain
    case markdown
}

/// Optional custom prompt material. These strings are never logged.
public struct PromptConfig: Codable, Sendable, Equatable, CustomStringConvertible {
    public var system: String?
    public var user: String?

    public init(system: String? = nil, user: String? = nil) {
        self.system = system
        self.user = user
    }

    public var description: String {
        "PromptConfig(systemLength: \(system?.count ?? 0), userLength: \(user?.count ?? 0))"
    }
}

/// Token accounting reported by a provider. Not all providers report both fields.
public struct Usage: Codable, Sendable, Equatable {
    public var inputTokens: Int?
    public var outputTokens: Int?

    public var totalTokens: Int? {
        guard let inputTokens, let outputTokens else { return nil }
        return inputTokens + outputTokens
    }

    public init(inputTokens: Int? = nil, outputTokens: Int? = nil) {
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
    }
}

/// A single translation request. The text and prompt are user content and are
/// deliberately omitted from `description`.
public struct TranslationRequest: Codable, Sendable, Equatable, CustomStringConvertible {
    public var text: String
    public var source: Locale.Language?
    public var target: Locale.Language
    public var format: TextFormat
    public var prompt: PromptConfig?

    public init(
        text: String,
        source: Locale.Language? = nil,
        target: Locale.Language,
        format: TextFormat = .plain,
        prompt: PromptConfig? = nil
    ) {
        self.text = text
        self.source = source
        self.target = target
        self.format = format
        self.prompt = prompt
    }

    public var description: String {
        let sourceCode = source?.maximalIdentifier ?? "auto"
        return "TranslationRequest(textLength: \(text.count), source: \(sourceCode), target: \(target.maximalIdentifier), format: \(format.rawValue))"
    }
}

/// A single provider response. The translated text is user content and is
/// deliberately omitted from `description`.
public struct TranslationResult: Codable, Sendable, Equatable, CustomStringConvertible {
    public var providerID: String
    public var text: String
    public var detectedSource: Locale.Language?
    public var isStreaming: Bool
    public var usage: Usage?

    public init(
        providerID: String,
        text: String,
        detectedSource: Locale.Language? = nil,
        isStreaming: Bool = false,
        usage: Usage? = nil
    ) {
        self.providerID = providerID
        self.text = text
        self.detectedSource = detectedSource
        self.isStreaming = isStreaming
        self.usage = usage
    }

    public var description: String {
        "TranslationResult(providerID: \(providerID), textLength: \(text.count), isStreaming: \(isStreaming))"
    }
}