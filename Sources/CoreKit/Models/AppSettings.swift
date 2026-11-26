import Foundation

/// Application defaults that are safe to persist outside Keychain.
///
/// `historyEnabled` and `clipboardFallbackEnabled` default to `false`: the app
/// must never persist source/result text or touch the pasteboard unless the user
/// explicitly turns those features on. OCR auto-copy defaults to `true` because
/// copying the recognized text is the primary result action; it replaces the
/// pasteboard and is disclosed in the OCR panel.
public struct AppSettings: Codable, Sendable, Equatable, CustomStringConvertible {
    public var sourceLanguage: Locale.Language?
    public var targetLanguage: Locale.Language
    public var historyEnabled: Bool
    public var clipboardFallbackEnabled: Bool
    public var ocrAutoCopyEnabled: Bool
    /// Non-secret provider configuration. API keys live in Keychain.
    public var providerConfigurations: [ProviderConfig]
    /// Preferred provider for translation. `nil` keeps the existing all-enabled
    /// parallel behavior.
    public var defaultProviderID: String?

    public static let defaults = AppSettings()

    public init(
        sourceLanguage: Locale.Language? = nil,
        targetLanguage: Locale.Language = Locale.Language(identifier: "zh-Hans"),
        historyEnabled: Bool = false,
        clipboardFallbackEnabled: Bool = false,
        ocrAutoCopyEnabled: Bool = true,
        providerConfigurations: [ProviderConfig] = [],
        defaultProviderID: String? = nil
    ) {
        self.sourceLanguage = sourceLanguage
        self.targetLanguage = targetLanguage
        self.historyEnabled = historyEnabled
        self.clipboardFallbackEnabled = clipboardFallbackEnabled
        self.ocrAutoCopyEnabled = ocrAutoCopyEnabled
        self.providerConfigurations = providerConfigurations
        self.defaultProviderID = defaultProviderID
    }

    private enum CodingKeys: String, CodingKey {
        case sourceLanguage
        case targetLanguage
        case historyEnabled
        case clipboardFallbackEnabled
        case ocrAutoCopyEnabled
        case providerConfigurations
        case defaultProviderID
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sourceLanguage = try container.decodeIfPresent(Locale.Language.self, forKey: .sourceLanguage)
        targetLanguage = try container.decodeIfPresent(Locale.Language.self, forKey: .targetLanguage)
            ?? Locale.Language(identifier: "zh-Hans")
        historyEnabled = try container.decodeIfPresent(Bool.self, forKey: .historyEnabled) ?? false
        clipboardFallbackEnabled = try container.decodeIfPresent(Bool.self, forKey: .clipboardFallbackEnabled) ?? false
        ocrAutoCopyEnabled = try container.decodeIfPresent(Bool.self, forKey: .ocrAutoCopyEnabled) ?? true
        providerConfigurations = try container.decodeIfPresent([ProviderConfig].self, forKey: .providerConfigurations) ?? []
        defaultProviderID = try container.decodeIfPresent(String.self, forKey: .defaultProviderID)
    }

    public var description: String {
        let sourceCode = sourceLanguage?.maximalIdentifier ?? "auto"
        return "AppSettings(source: \(sourceCode), target: \(targetLanguage.maximalIdentifier), historyEnabled: \(historyEnabled), clipboardFallbackEnabled: \(clipboardFallbackEnabled), ocrAutoCopyEnabled: \(ocrAutoCopyEnabled), providers: \(providerConfigurations.count), defaultProvider: \(defaultProviderID ?? "nil"))"
    }
}