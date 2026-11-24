import Foundation

/// Persisted, non-secret provider configuration.
///
/// API keys, cookies and authorization headers are intentionally absent. A
/// provider key is stored only in Keychain under `apiKeyAccount`.
public struct ProviderConfig: Codable, Sendable, Equatable, Identifiable, CustomStringConvertible {
    public var id: String
    public var kind: ProviderKind
    public var name: String
    public var baseURL: URL?
    public var model: String?
    /// Non-sensitive options only. Secure options belong in Keychain.
    public var options: [String: String]
    public var isEnabled: Bool
    public var sortOrder: Int
    public var createdAt: Date

    /// Keychain account name for this provider's API key.
    public var apiKeyAccount: String {
        "provider:\(id):apiKey"
    }

    public init(
        id: String,
        kind: ProviderKind = .translation,
        name: String,
        baseURL: URL? = nil,
        model: String? = nil,
        options: [String: String] = [:],
        isEnabled: Bool = true,
        sortOrder: Int = 0,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.kind = kind
        self.name = name
        self.baseURL = baseURL
        self.model = model
        self.options = options
        self.isEnabled = isEnabled
        self.sortOrder = sortOrder
        self.createdAt = createdAt
    }

    /// Avoids emitting endpoint details or option values in diagnostics.
    public var description: String {
        "ProviderConfig(id: \(id), kind: \(kind.rawValue), name: \(name), model: \(model ?? "nil"), enabled: \(isEnabled), sortOrder: \(sortOrder))"
    }
}