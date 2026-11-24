import Foundation

/// Application defaults that are safe to persist outside Keychain.
///
/// `historyEnabled` and `clipboardFallbackEnabled` default to `false`: the app
/// must never persist source/result text or touch the pasteboard unless the user
/// explicitly turns those features on.
public struct AppSettings: Codable, Sendable, Equatable, CustomStringConvertible {
    public var sourceLanguage: Locale.Language?
    public var targetLanguage: Locale.Language
    public var historyEnabled: Bool
    public var clipboardFallbackEnabled: Bool

    public static let defaults = AppSettings()

    public init(
        sourceLanguage: Locale.Language? = nil,
        targetLanguage: Locale.Language = Locale.Language(identifier: "zh-Hans"),
        historyEnabled: Bool = false,
        clipboardFallbackEnabled: Bool = false
    ) {
        self.sourceLanguage = sourceLanguage
        self.targetLanguage = targetLanguage
        self.historyEnabled = historyEnabled
        self.clipboardFallbackEnabled = clipboardFallbackEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case sourceLanguage
        case targetLanguage
        case historyEnabled
        case clipboardFallbackEnabled
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sourceLanguage = try container.decodeIfPresent(Locale.Language.self, forKey: .sourceLanguage)
        targetLanguage = try container.decodeIfPresent(Locale.Language.self, forKey: .targetLanguage)
            ?? Locale.Language(identifier: "zh-Hans")
        historyEnabled = try container.decodeIfPresent(Bool.self, forKey: .historyEnabled) ?? false
        clipboardFallbackEnabled = try container.decodeIfPresent(Bool.self, forKey: .clipboardFallbackEnabled) ?? false
    }

    public var description: String {
        let sourceCode = sourceLanguage?.maximalIdentifier ?? "auto"
        return "AppSettings(source: \(sourceCode), target: \(targetLanguage.maximalIdentifier), historyEnabled: \(historyEnabled), clipboardFallbackEnabled: \(clipboardFallbackEnabled))"
    }
}