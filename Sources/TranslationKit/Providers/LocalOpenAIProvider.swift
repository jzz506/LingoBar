import CoreKit
import Foundation

/// Local OpenAI-compatible services. Both presets share the generic adapter but
/// keep distinct provider IDs and defaults.
public enum LocalProviderService: String, Sendable, CaseIterable {
    case ollama
    case lmstudio

    public var displayName: String {
        switch self {
        case .ollama: return "Ollama"
        case .lmstudio: return "LM Studio"
        }
    }

    public var defaultBaseURL: URL {
        switch self {
        case .ollama: return URL(string: "http://localhost:11434/v1")!
        case .lmstudio: return URL(string: "http://localhost:1234/v1")!
        }
    }

    public var defaultConfiguration: ProviderConfig {
        ProviderConfig(
            id: rawValue,
            kind: .translation,
            name: displayName,
            baseURL: defaultBaseURL,
            model: nil,
            options: [:],
            isEnabled: true,
            sortOrder: self == .ollama ? 10 : 20
        )
    }
}

/// Ollama / LM Studio adapter. Only loopback base URLs are accepted, so a local
/// preset can never silently become a remote-network client.
public struct LocalOpenAIProvider: TranslationProvider, @unchecked Sendable {
    public let descriptor: ProviderDescriptor
    public let service: LocalProviderService

    private let inner: OpenAICompatibleProvider

    public init(
        service: LocalProviderService,
        transport: any HTTPTransport = URLSessionTransport(),
        timeout: TimeInterval = 30
    ) {
        self.service = service
        self.descriptor = ProviderDescriptor(
            id: service.rawValue,
            displayName: service.displayName,
            capabilities: [.nonStreaming, .streaming, .usageReporting, .local]
        )
        self.inner = OpenAICompatibleProvider(
            id: service.rawValue,
            displayName: service.displayName,
            defaultBaseURL: service.defaultBaseURL,
            transport: transport,
            credentialStore: NoopCredentialStore(),
            timeout: timeout
        )
    }

    public func validate(configuration: ProviderConfig) throws {
        try inner.validate(configuration: configuration)
        let baseURL = configuration.baseURL ?? service.defaultBaseURL
        guard EndpointBuilder.isLoopback(baseURL) else {
            throw ProviderError.invalidEndpoint("local providers require a loopback base URL")
        }
    }

    public func translate(
        _ request: TranslationRequest,
        configuration: ProviderConfig
    ) async throws -> TranslationResult {
        try validate(configuration: configuration)
        do {
            return try await inner.translate(request, configuration: configuration)
        } catch let error as ProviderError {
            throw localError(error)
        }
    }

    public func stream(
        _ request: TranslationRequest,
        configuration: ProviderConfig
    ) throws -> AsyncThrowingStream<ProviderEvent, Error> {
        try validate(configuration: configuration)
        let stream = try inner.stream(request, configuration: configuration)
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await event in stream {
                        continuation.yield(event)
                    }
                    continuation.finish()
                } catch let error as ProviderError {
                    continuation.finish(throwing: localError(error))
                } catch is CancellationError {
                    continuation.finish(throwing: ProviderError.cancelled)
                } catch {
                    continuation.finish(throwing: ProviderError.connection(L10n.localServerUnavailable(service.displayName)))
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    private func localError(_ error: ProviderError) -> ProviderError {
        guard case .connection = error else { return error }
        return .connection(L10n.localServerUnavailable(service.displayName))
    }
}

private struct NoopCredentialStore: ProviderCredentialStore {
    func apiKey(for providerID: String) throws -> String? {
        nil
    }
}