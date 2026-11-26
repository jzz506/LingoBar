import CoreKit
import Foundation

/// Capabilities a provider can advertise without performing a network request.
public struct ProviderCapabilities: OptionSet, Sendable, Hashable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let nonStreaming = ProviderCapabilities(rawValue: 1 << 0)
    public static let streaming = ProviderCapabilities(rawValue: 1 << 1)
    public static let usageReporting = ProviderCapabilities(rawValue: 1 << 2)
    public static let local = ProviderCapabilities(rawValue: 1 << 3)
    public static let credentialOptional = ProviderCapabilities(rawValue: 1 << 4)
    public static let deterministicMock = ProviderCapabilities(rawValue: 1 << 5)
}

/// Stable, non-secret metadata used by registries and UI adapters.
public struct ProviderDescriptor: Sendable, Equatable, Identifiable {
    public let id: String
    public let displayName: String
    public let kind: ProviderKind
    public let capabilities: ProviderCapabilities

    public init(
        id: String,
        displayName: String,
        kind: ProviderKind = .translation,
        capabilities: ProviderCapabilities
    ) {
        self.id = id
        self.displayName = displayName
        self.kind = kind
        self.capabilities = capabilities
    }
}

/// A typed stream event. Text is user content and must not be logged.
public enum ProviderEvent: Sendable, Equatable {
    case delta(String)
    case usage(Usage)
    case completed(TranslationResult)
}

/// Typed provider failures. Descriptions deliberately contain no request text,
/// translation text, credentials or raw response bodies.
public enum ProviderError: Error, Equatable, Sendable {
    case invalidConfiguration(String)
    case unknownProvider(String)
    case duplicateProvider(String)
    case providerDisabled(String)
    case missingCredential
    case credentialUnavailable
    case invalidEndpoint(String)
    case insecureEndpoint
    case unauthorized(status: Int, requestID: String?)
    case forbidden(status: Int, requestID: String?)
    case rateLimited(retryAfter: TimeInterval?)
    case server(status: Int, requestID: String?)
    case requestRejected(status: Int)
    case timeout
    case cancelled
    case connection(String)
    case decoding(String)
    case emptyResponse
    case responseTooLarge
    case streamIncomplete
    case unsupported(String)
}

extension ProviderError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case let .invalidConfiguration(reason):
            return "Invalid provider configuration: \(reason)"
        case let .unknownProvider(id):
            return "Unknown provider: \(id)"
        case let .duplicateProvider(id):
            return "Duplicate provider identifier: \(id)"
        case let .providerDisabled(id):
            return "Provider is disabled: \(id)"
        case .missingCredential:
            return "This provider requires an API key."
        case .credentialUnavailable:
            return "The API key could not be read from Keychain."
        case let .invalidEndpoint(reason):
            return "Invalid endpoint: \(reason)"
        case .insecureEndpoint:
            return "Endpoint must use HTTPS unless it is a loopback address."
        case let .unauthorized(status, requestID):
            return "Authentication failed (HTTP \(status)\(requestID.map { ", request \($0)" } ?? "")). Check the API key."
        case let .forbidden(status, requestID):
            return "Permission denied (HTTP \(status)\(requestID.map { ", request \($0)" } ?? ""))."
        case let .rateLimited(retryAfter):
            if let retryAfter {
                return "Rate limited. Retry after \(Int(retryAfter.rounded(.up))) seconds."
            }
            return "Rate limited by the provider."
        case let .server(status, requestID):
            return "Provider server error (HTTP \(status)\(requestID.map { ", request \($0)" } ?? ""))."
        case let .requestRejected(status):
            return "Provider rejected the request (HTTP \(status))."
        case .timeout:
            return "The provider request timed out."
        case .cancelled:
            return "The provider request was cancelled."
        case let .connection(reason):
            return "Could not connect to the provider: \(reason)"
        case let .decoding(reason):
            return "Could not decode the provider response: \(reason)"
        case .emptyResponse:
            return "The provider returned an empty response."
        case .responseTooLarge:
            return "The provider response exceeded the size limit."
        case .streamIncomplete:
            return "The provider stream ended before completion."
        case let .unsupported(reason):
            return "Unsupported provider operation: \(reason)"
        }
    }
}

/// Credentials are read exclusively through this abstraction. Implementations
/// must not expose values in descriptions, errors, or logs.
public protocol ProviderCredentialStore: Sendable {
    func apiKey(for providerID: String) throws -> String?
}

/// Settings-only write boundary. Read-only provider adapters never need it.
public protocol ProviderCredentialEditing: ProviderCredentialStore {
    func setAPIKey(_ key: String?, for providerID: String) throws
}

/// Production credential lookup. Construction does not read the Keychain.
public struct KeychainProviderCredentialStore: ProviderCredentialEditing {
    private let keychain: KeychainStore
    private let account: @Sendable (String) -> String

    public init(
        keychain: KeychainStore = KeychainStore(),
        account: @escaping @Sendable (String) -> String = { KeychainStore.account(providerID: $0) }
    ) {
        self.keychain = keychain
        self.account = account
    }

    public func apiKey(for providerID: String) throws -> String? {
        try keychain.get(account: account(providerID))
    }

    public func setAPIKey(_ key: String?, for providerID: String) throws {
        let accountName = account(providerID)
        guard let key, !key.isEmpty else {
            if try keychain.get(account: accountName) != nil {
                try keychain.delete(account: accountName)
            }
            return
        }
        if try keychain.get(account: accountName) == nil {
            try keychain.set(key, account: accountName)
        } else {
            try keychain.update(key, account: accountName)
        }
    }
}

/// Test/offline credential store. Values stay in memory only.
public final class InMemoryProviderCredentialStore: ProviderCredentialEditing, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: String]

    public init(values: [String: String] = [:]) {
        self.values = values
    }

    public func apiKey(for providerID: String) throws -> String? {
        lock.lock()
        defer { lock.unlock() }
        return values[providerID]
    }

    public func set(_ key: String?, for providerID: String) {
        lock.lock()
        defer { lock.unlock() }
        values[providerID] = key
    }

    public func setAPIKey(_ key: String?, for providerID: String) throws {
        set(key, for: providerID)
    }
}

/// A provider adapter. Implementations are immutable/sendable and never store
/// per-request state; the registry may be read from multiple tasks.
public protocol TranslationProvider: Sendable {
    var descriptor: ProviderDescriptor { get }

    /// Synchronous validation so invalid configuration never reaches the network.
    func validate(configuration: ProviderConfig) throws

    func translate(
        _ request: TranslationRequest,
        configuration: ProviderConfig
    ) async throws -> TranslationResult

    /// Validation and credential lookup happen before the stream is returned.
    func stream(
        _ request: TranslationRequest,
        configuration: ProviderConfig
    ) throws -> AsyncThrowingStream<ProviderEvent, Error>
}

public extension ProviderConfig {
    /// A configuration may describe a named preset (for example `deepseek`)
    /// while sharing the generic OpenAI-compatible adapter.
    var providerTypeID: String {
        options["providerType"] ?? id
    }
}