import CoreKit
import Foundation

/// The wire protocol a model accepts. Some providers expose both an
/// OpenAI-compatible route and an Anthropic Messages route under one key.
public enum ProviderAPIFormat: String, Codable, Sendable, CaseIterable {
    case automatic
    case openAI = "openai"
    case anthropic

    public var displayName: String {
        switch self {
        case .automatic: return "Automatic"
        case .openAI: return "OpenAI Chat Completions"
        case .anthropic: return "Anthropic Messages"
        }
    }
}

/// One model reported by a provider catalog. `apiFormat` is nil when the
/// catalog did not expose enough metadata to decide; callers must not guess.
///
/// `id` is the wire model identifier. `displayName` is presentation-only and
/// must never be sent as the model. `supportedEndpoints` preserves the
/// provider's route metadata (for example `/chat/completions`, `/messages`).
public struct ProviderModelDescriptor: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var displayName: String
    public var apiFormat: ProviderAPIFormat?
    public var supportedEndpoints: [String]

    public init(
        id: String,
        displayName: String? = nil,
        apiFormat: ProviderAPIFormat? = nil,
        supportedEndpoints: [String] = []
    ) {
        self.id = id
        self.displayName = displayName ?? id
        self.apiFormat = apiFormat
        self.supportedEndpoints = supportedEndpoints
    }
}

public enum ProviderCatalogError: Error, LocalizedError, Equatable {
    case invalidConfiguration(String)
    case missingCredential
    case unauthorized
    case rateLimited
    case server(Int)
    case decoding(String)
    case connection(String)
    case emptyCatalog

    public var errorDescription: String? {
        switch self {
        case let .invalidConfiguration(message): return message
        case .missingCredential: return "An API key is required for this provider."
        case .unauthorized: return "The provider rejected the API key."
        case .rateLimited: return "The provider rate limit was reached."
        case let .server(status): return "The provider returned HTTP \(status)."
        case let .decoding(message): return message
        case let .connection(message): return message
        case .emptyCatalog: return "The provider returned no models."
        }
    }
}

/// Lists models for a configured provider. Implementations read the credential
/// through the injected store; the catalog never receives a key from the UI.
public protocol ProviderCataloging: Sendable {
    func listModels(configuration: ProviderConfig) async throws -> [ProviderModelDescriptor]
}

/// Shared HTTP helpers for catalogs.
enum ProviderCatalogSupport {
    static func credential(
        for configuration: ProviderConfig,
        store: any ProviderCredentialStore
    ) throws -> String {
        do {
            guard let value = try store.apiKey(for: configuration.id)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                !value.isEmpty else {
                throw ProviderCatalogError.missingCredential
            }
            return value
        } catch let error as ProviderCatalogError {
            throw error
        } catch {
            throw ProviderCatalogError.missingCredential
        }
    }

    static func checkStatus(_ status: Int, headers: [String: String]) throws {
        switch status {
        case 200..<300:
            return
        case 401, 403:
            throw ProviderCatalogError.unauthorized
        case 429:
            throw ProviderCatalogError.rateLimited
        case 500...599:
            throw ProviderCatalogError.server(status)
        default:
            throw ProviderCatalogError.server(status)
        }
    }

    static func send(
        _ request: HTTPRequest,
        transport: any HTTPTransport
    ) async throws -> HTTPResponse {
        do {
            let response = try await transport.send(request)
            try checkStatus(response.statusCode, headers: response.headers)
            return response
        } catch let error as ProviderCatalogError {
            throw error
        } catch let error as HTTPTransportError {
            switch error {
            case .timeout:
                throw ProviderCatalogError.connection("The provider did not respond in time.")
            case .cancelled:
                throw CancellationError()
            case let .connection(reason):
                throw ProviderCatalogError.connection(reason)
            default:
                throw ProviderCatalogError.connection("The provider could not be reached.")
            }
        } catch {
            throw ProviderCatalogError.connection("The provider could not be reached.")
        }
    }

    static func bearer(_ key: String) -> [String: String] {
        [
            "Authorization": "Bearer \(key)",
            "Accept": "application/json"
        ]
    }
}
/// Chooses the catalog implementation from the provider type, without asking
/// the UI to know vendor-specific endpoints.
public protocol ProviderCatalogProviding: Sendable {
    func listModels(configuration: ProviderConfig) async throws -> [ProviderModelDescriptor]
}

public struct DefaultProviderCatalogService: ProviderCatalogProviding {
    private let alibaba: AlibabaModelStudioCatalog
    private let commandCode: CommandCodeModelCatalog

    public init(
        transport: any HTTPTransport = URLSessionTransport(),
        credentialStore: any ProviderCredentialStore = KeychainProviderCredentialStore()
    ) {
        self.alibaba = AlibabaModelStudioCatalog(transport: transport, credentialStore: credentialStore)
        self.commandCode = CommandCodeModelCatalog(transport: transport, credentialStore: credentialStore)
    }

    public func listModels(configuration: ProviderConfig) async throws -> [ProviderModelDescriptor] {
        let type = configuration.options["providerType"] ?? configuration.id
        switch type {
        case AlibabaModelStudioProvider.providerID:
            return try await alibaba.listModels(configuration: configuration)
        case CommandCodeProvider.providerID:
            return try await commandCode.listModels(configuration: configuration)
        default:
            throw ProviderCatalogError.invalidConfiguration("this provider has no model catalog")
        }
    }
}
