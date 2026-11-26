import CoreKit
import Foundation

/// Alibaba Cloud Model Studio (DashScope) regions with officially documented
/// workspace hosts. The legacy hosts are also documented and are used when no
/// workspace ID is supplied.
public enum AlibabaModelStudioRegion: String, Codable, Sendable, CaseIterable {
    case singapore
    case beijing
    case virginia
    case hongKong
    case japan

    public var displayName: String {
        switch self {
        case .singapore: return "Singapore"
        case .beijing: return "China (Beijing)"
        case .virginia: return "US (Virginia)"
        case .hongKong: return "China (Hong Kong)"
        case .japan: return "Japan (Tokyo)"
        }
    }

    var workspaceSuffix: String {
        switch self {
        case .singapore: return "ap-southeast-1.maas.aliyuncs.com"
        case .beijing: return "cn-beijing.maas.aliyuncs.com"
        case .virginia: return "us-east-1.maas.aliyuncs.com"
        case .hongKong: return "cn-hongkong.maas.aliyuncs.com"
        case .japan: return "ap-northeast-1.maas.aliyuncs.com"
        }
    }

    var legacyHost: String? {
        switch self {
        case .singapore: return "dashscope-intl.aliyuncs.com"
        case .beijing: return "dashscope.aliyuncs.com"
        case .virginia: return "dashscope-us.aliyuncs.com"
        case .hongKong: return "cn-hongkong.dashscope.aliyuncs.com"
        case .japan: return nil
        }
    }

    /// Builds the OpenAI-compatible base URL. A workspace ID is required for
    /// Tokyo; legacy hosts are used elsewhere when it is absent.
    public func baseURL(workspaceID: String?) -> URL? {
        let id = workspaceID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !id.isEmpty {
            var components = URLComponents()
            components.scheme = "https"
            components.host = "\(id).\(workspaceSuffix)"
            components.path = "/compatible-mode/v1"
            return components.url
        }
        guard let legacyHost else { return nil }
        var components = URLComponents()
        components.scheme = "https"
        components.host = legacyHost
        components.path = "/compatible-mode/v1"
        return components.url
    }

    public var apiModelsHostSuffix: String { workspaceSuffix }
}

public struct AlibabaModelStudioProvider: TranslationProvider, @unchecked Sendable {
    public static let providerID = "alibaba"
    public static let defaultRegion: AlibabaModelStudioRegion = .singapore
    static let documentedHosts = [
        "maas.aliyuncs.com",
        "dashscope.aliyuncs.com",
        "dashscope-intl.aliyuncs.com",
        "dashscope-us.aliyuncs.com",
        "cn-hongkong.dashscope.aliyuncs.com"
    ]

    public let descriptor: ProviderDescriptor
    private let inner: OpenAICompatibleProvider

    public init(
        id: String = AlibabaModelStudioProvider.providerID,
        displayName: String = "Alibaba Cloud Model Studio",
        transport: any HTTPTransport = URLSessionTransport(),
        credentialStore: any ProviderCredentialStore = KeychainProviderCredentialStore(),
        timeout: TimeInterval = 30
    ) {
        self.descriptor = ProviderDescriptor(
            id: id,
            displayName: displayName,
            capabilities: [.nonStreaming, .streaming, .usageReporting]
        )
        self.inner = OpenAICompatibleProvider(
            id: id,
            displayName: displayName,
            defaultBaseURL: nil,
            transport: transport,
            credentialStore: credentialStore,
            timeout: timeout,
            requiresCredential: true
        )
    }

    public func validate(configuration: ProviderConfig) throws {
        guard configuration.id == descriptor.id else {
            throw ProviderError.invalidConfiguration("provider id does not match adapter")
        }
        try inner.validate(configuration: configuration)
        guard let host = configuration.baseURL?.host?.lowercased(),
              AlibabaModelStudioProvider.documentedHosts.contains(where: { host == $0 || host.hasSuffix("." + $0) }) else {
            throw ProviderError.invalidEndpoint("use a documented Model Studio endpoint")
        }
    }

    public func translate(
        _ request: TranslationRequest,
        configuration: ProviderConfig
    ) async throws -> TranslationResult {
        try validate(configuration: configuration)
        return try await inner.translate(request, configuration: configuration)
    }

    public func stream(
        _ request: TranslationRequest,
        configuration: ProviderConfig
    ) throws -> AsyncThrowingStream<ProviderEvent, Error> {
        try validate(configuration: configuration)
        return try inner.stream(request, configuration: configuration)
    }
}

/// Official model catalog: `GET /api/v1/models` on the workspace host. This is
/// separate from the `/compatible-mode/v1` chat base.
public struct AlibabaModelStudioCatalog: ProviderCataloging {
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
        guard let baseURL = configuration.baseURL else {
            throw ProviderCatalogError.invalidConfiguration("endpoint is required")
        }
        let key = try ProviderCatalogSupport.credential(for: configuration, store: credentialStore)
        var models: [ProviderModelDescriptor] = []
        var page = 1
        var total = Int.max
        while models.count < total && page <= 5 {
            let url = try catalogURL(baseURL: baseURL, page: page)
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
            guard decoded.success != false, let output = decoded.output else {
                throw ProviderCatalogError.decoding("model catalog reported an error")
            }
            total = output.total ?? output.models?.count ?? 0
            let batch = output.models ?? []
            for entry in batch {
                if let capabilities = entry.capabilities, !capabilities.isEmpty,
                   !capabilities.contains("TG") && !capabilities.contains("Text Generation") {
                    continue
                }
                models.append(ProviderModelDescriptor(
                    id: entry.model,
                    displayName: entry.name ?? entry.model,
                    apiFormat: .openAI
                ))
            }
            if batch.isEmpty { break }
            page += 1
        }
        guard !models.isEmpty else { throw ProviderCatalogError.emptyCatalog }
        return models
    }

    private func catalogURL(baseURL: URL, page: Int) throws -> URL {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw ProviderCatalogError.invalidConfiguration("invalid endpoint")
        }
        var path = components.path
        if let range = path.range(of: "/compatible-mode/v1") {
            path = String(path[..<range.lowerBound]) + "/api/v1/models"
        } else {
            path = "/api/v1/models"
        }
        components.path = path
        components.queryItems = [
            URLQueryItem(name: "page_no", value: String(page)),
            URLQueryItem(name: "page_size", value: "100")
        ]
        guard let url = components.url else {
            throw ProviderCatalogError.invalidConfiguration("invalid endpoint")
        }
        return url
    }

    private struct Envelope: Decodable {
        struct Output: Decodable {
            let total: Int?
            let models: [Entry]?
        }
        struct Entry: Decodable {
            let model: String
            let name: String?
            let capabilities: [String]?
        }
        let success: Bool?
        let output: Output?
    }
}