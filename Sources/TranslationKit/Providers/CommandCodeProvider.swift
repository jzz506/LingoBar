import CoreKit
import Foundation

/// Command Code exposes both OpenAI Chat Completions and Anthropic Messages
/// under `/provider/v1`. The model's metadata decides the route; a manual
/// `apiFormat` option can override it, but an unknown model is rejected rather
/// than silently sent to the other protocol.
public struct CommandCodeProvider: TranslationProvider, @unchecked Sendable {
    public static let providerID = "commandcode"
    public static let defaultBaseURL = URL(string: "https://api.commandcode.ai/provider/v1")!

    public let descriptor: ProviderDescriptor
    private let transport: any HTTPTransport
    private let credentialStore: any ProviderCredentialStore
    private let timeout: TimeInterval
    private let diagnostics: ProviderDiagnostics

    public init(
        id: String = CommandCodeProvider.providerID,
        displayName: String = "Command Code",
        transport: any HTTPTransport = URLSessionTransport(),
        credentialStore: any ProviderCredentialStore = KeychainProviderCredentialStore(),
        timeout: TimeInterval = 30,
        diagnostics: ProviderDiagnostics = ProviderDiagnostics()
    ) {
        self.descriptor = ProviderDescriptor(
            id: id,
            displayName: displayName,
            capabilities: [.nonStreaming, .streaming, .usageReporting]
        )
        self.transport = transport
        self.credentialStore = credentialStore
        self.timeout = timeout
        self.diagnostics = diagnostics
    }

    public func validate(configuration: ProviderConfig) throws {
        guard configuration.kind == .translation else {
            throw ProviderError.invalidConfiguration("provider kind must be translation")
        }
        guard let model = configuration.model?.trimmingCharacters(in: .whitespacesAndNewlines),
              !model.isEmpty else {
            throw ProviderError.invalidConfiguration("model is required")
        }
        _ = try Self.resolveFormat(model: model, configuration: configuration)
        let base = configuration.baseURL ?? Self.defaultBaseURL
        switch try Self.resolveFormat(model: model, configuration: configuration) {
        case .openAI:
            _ = try EndpointBuilder.chatCompletionsURL(baseURL: base)
        case .anthropic:
            _ = try EndpointBuilder.messagesURL(baseURL: base)
        case .automatic:
            throw ProviderError.invalidConfiguration("model API format is unknown; choose OpenAI or Anthropic")
        }
    }

    public func translate(
        _ request: TranslationRequest,
        configuration: ProviderConfig
    ) async throws -> TranslationResult {
        try validate(configuration: configuration)
        switch try Self.resolveFormat(model: configuration.model ?? "", configuration: configuration) {
        case .openAI:
            return try await openAIAdapter(configuration: configuration)
                .translate(request, configuration: configuration)
        case .anthropic:
            return try await anthropicAdapter(configuration: configuration)
                .translate(request, configuration: configuration)
        case .automatic:
            throw ProviderError.invalidConfiguration("model API format is unknown; choose OpenAI or Anthropic")
        }
    }

    public func stream(
        _ request: TranslationRequest,
        configuration: ProviderConfig
    ) throws -> AsyncThrowingStream<ProviderEvent, Error> {
        try validate(configuration: configuration)
        switch try Self.resolveFormat(model: configuration.model ?? "", configuration: configuration) {
        case .openAI:
            return try openAIAdapter(configuration: configuration).stream(request, configuration: configuration)
        case .anthropic:
            return try anthropicAdapter(configuration: configuration).stream(request, configuration: configuration)
        case .automatic:
            throw ProviderError.invalidConfiguration("model API format is unknown; choose OpenAI or Anthropic")
        }
    }

    // MARK: - Routing

    public static func resolveFormat(
        model: String,
        configuration: ProviderConfig
    ) throws -> ProviderAPIFormat {
        if let option = configuration.options["apiFormat"],
           let format = ProviderAPIFormat(rawValue: option.lowercased()) {
            if format != .automatic { return format }
        }
        if let inferred = inferFormat(
            fromModelID: model,
            supportedEndpoints: configuration.options["supportedEndpoints"]?
                .split(separator: ",")
                .map { String($0).trimmingCharacters(in: .whitespaces) } ?? []
        ) { return inferred }
        throw ProviderError.invalidConfiguration(
            "model API format is unknown; choose OpenAI or Anthropic in Settings"
        )
    }

    /// Documented rule: Anthropic models use `/messages`, OpenAI and open-weight
    /// models use `/chat/completions`. `supported_endpoints` from the live
    /// catalog takes precedence over vendor prefixes because it is the route
    /// contract the server itself publishes.
    static func inferFormat(
        fromModelID model: String,
        supportedEndpoints: [String] = []
    ) -> ProviderAPIFormat? {
        let lower = model.lowercased()
        let endpoints = supportedEndpoints.map { $0.lowercased() }
        if !endpoints.isEmpty {
            let hasChat = endpoints.contains { $0.contains("chat/completions") }
            let hasMessages = endpoints.contains { $0.contains("/messages") }
            if hasChat && !hasMessages { return .openAI }
            if hasMessages && !hasChat { return .anthropic }
            if hasMessages, lower.hasPrefix("claude") || lower.hasPrefix("anthropic/") {
                return .anthropic
            }
            if hasChat { return .openAI }
            // Only unsupported routes (for example /responses) were advertised.
            return nil
        }
        if lower.hasPrefix("claude") || lower.hasPrefix("anthropic/") {
            return .anthropic
        }
        for prefix in ["openai/", "deepseek/", "qwen/", "glm/", "kimi/", "moonshot/",
                       "minimax/", "meta/", "mistral/", "google/", "xai/"] {
            if lower.hasPrefix(prefix) { return .openAI }
        }
        return nil
    }

    private func openAIAdapter(configuration: ProviderConfig) -> OpenAICompatibleProvider {
        OpenAICompatibleProvider(
            id: descriptor.id,
            displayName: descriptor.displayName,
            defaultBaseURL: Self.defaultBaseURL,
            transport: transport,
            credentialStore: credentialStore,
            timeout: timeout,
            requiresCredential: true,
            diagnostics: diagnostics
        )
    }

    private func anthropicAdapter(configuration: ProviderConfig) -> AnthropicCompatibleProvider {
        AnthropicCompatibleProvider(
            id: descriptor.id,
            displayName: descriptor.displayName,
            defaultBaseURL: Self.defaultBaseURL,
            transport: transport,
            credentialStore: credentialStore,
            timeout: timeout,
            authorizationStyle: .bearer,
            requiresCredential: true,
            diagnostics: diagnostics
        )
    }
}

/// Command Code live model catalog. The response shape is treated as
/// extensible: `data` or `models`, and endpoint hints in several common field
/// names. Unknown endpoint metadata stays `nil`.
public struct CommandCodeModelCatalog: ProviderCataloging {
    private let transport: any HTTPTransport
    private let credentialStore: any ProviderCredentialStore

    public init(
        transport: any HTTPTransport = URLSessionTransport(),
        credentialStore: any ProviderCredentialStore = KeychainProviderCredentialStore()
    ) {
        self.transport = transport
        self.credentialStore = credentialStore
    }

    public func listModels(configuration: ProviderConfig) async throws -> [ProviderModelDescriptor] {
        let key = try ProviderCatalogSupport.credential(for: configuration, store: credentialStore)
        let base = configuration.baseURL ?? CommandCodeProvider.defaultBaseURL
        guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
            throw ProviderCatalogError.invalidConfiguration("invalid endpoint")
        }
        components.path = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        components.path = "/" + components.path + "/models"
        components.queryItems = [URLQueryItem(name: "view", value: "client")]
        guard let url = components.url else {
            throw ProviderCatalogError.invalidConfiguration("invalid endpoint")
        }
        let request = HTTPRequest(
            url: url,
            method: "GET",
            headers: ProviderCatalogSupport.bearer(key),
            body: Data(),
            timeout: 20
        )
        let response = try await ProviderCatalogSupport.send(request, transport: transport)
        let decoded: Envelope
        do {
            decoded = try JSONDecoder().decode(Envelope.self, from: response.body)
        } catch {
            throw ProviderCatalogError.decoding("invalid model catalog response")
        }
        let entries = decoded.data ?? decoded.models ?? []
        guard !entries.isEmpty else { throw ProviderCatalogError.emptyCatalog }
        return entries.map { entry in
            ProviderModelDescriptor(
                id: entry.id,
                displayName: entry.name ?? entry.displayName ?? entry.id,
                apiFormat: Self.inferFormat(entry),
                supportedEndpoints: entry.supportedEndpoints ?? []
            )
        }
    }

    static func inferFormat(_ entry: Entry) -> ProviderAPIFormat? {
        if let endpoints = entry.supportedEndpoints, !endpoints.isEmpty {
            let normalized = endpoints.map { $0.lowercased() }
            let hasChat = normalized.contains { $0.contains("chat/completions") }
            let hasMessages = normalized.contains { $0.contains("/messages") }
            if hasChat && !hasMessages { return .openAI }
            if hasMessages && !hasChat { return .anthropic }
            if hasMessages, entry.id.lowercased().hasPrefix("claude") { return .anthropic }
            if hasChat { return .openAI }
            return nil
        }
        for hint in [entry.endpoint, entry.api, entry.format, entry.protocol, entry.apiFormat, entry.type] {
            guard let hint = hint?.lowercased() else { continue }
            if hint.contains("anthropic") || hint.contains("messages") { return .anthropic }
            if hint.contains("openai") || hint.contains("chat") { return .openAI }
        }
        if let provider = entry.provider?.lowercased() {
            if provider.contains("anthropic") || provider.contains("claude") { return .anthropic }
            if ["openai", "deepseek", "qwen", "glm", "kimi", "moonshot", "minimax", "meta", "mistral"]
                .contains(where: { provider.contains($0) }) {
                return .openAI
            }
        }
        return CommandCodeProvider.inferFormat(fromModelID: entry.id)
    }

    struct Entry: Decodable {
        let id: String
        let name: String?
        let displayName: String?
        let endpoint: String?
        let api: String?
        let format: String?
        let `protocol`: String?
        let apiFormat: String?
        let type: String?
        let provider: String?
        let supportedEndpoints: [String]?

        enum CodingKeys: String, CodingKey {
            case id, name, endpoint, api, format, provider, type
            case displayName = "display_name"
            case `protocol`
            case apiFormat = "api_format"
            case supportedEndpoints = "supported_endpoints"
        }
    }

    struct Envelope: Decodable {
        let data: [Entry]?
        let models: [Entry]?
    }
}