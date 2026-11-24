import Foundation

/// The kind of user-visible history entry. P0 defines the model and schema only;
/// it does not write history by default.
public enum HistoryKind: String, Codable, Sendable, Equatable {
    case translation
    case ocr
}

/// A history record. `sourceText` and `resultText` are user content and must not
/// appear in logs, diagnostics, or `description`.
public struct HistoryItem: Codable, Sendable, Equatable, Identifiable, CustomStringConvertible {
    public var id: String
    public var kind: HistoryKind
    public var sourceText: String
    public var resultText: String
    public var sourceLanguage: Locale.Language?
    public var targetLanguage: Locale.Language?
    public var providerID: String?
    public var createdAt: Date
    /// Non-sensitive metadata only, serialized to `meta_json` by the store.
    public var metadata: [String: String]

    public init(
        id: String = UUID().uuidString,
        kind: HistoryKind = .translation,
        sourceText: String = "",
        resultText: String = "",
        sourceLanguage: Locale.Language? = nil,
        targetLanguage: Locale.Language? = nil,
        providerID: String? = nil,
        createdAt: Date = Date(),
        metadata: [String: String] = [:]
    ) {
        self.id = id
        self.kind = kind
        self.sourceText = sourceText
        self.resultText = resultText
        self.sourceLanguage = sourceLanguage
        self.targetLanguage = targetLanguage
        self.providerID = providerID
        self.createdAt = createdAt
        self.metadata = metadata
    }

    public var description: String {
        "HistoryItem(id: \(id), kind: \(kind.rawValue), sourceLength: \(sourceText.count), resultLength: \(resultText.count), providerID: \(providerID ?? "nil"))"
    }
}