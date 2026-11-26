import CoreKit
import Foundation
import Testing
@testable import TranslationKit

@Suite("Provider failure mapping")
struct ProviderFailureTests {
    private func catalogConfig(id: String = "alibaba") -> ProviderConfig {
        ProviderConfig(
            id: id,
            name: id,
            baseURL: URL(string: "https://ws.ap-southeast-1.maas.aliyuncs.com/compatible-mode/v1"),
            model: "model"
        )
    }

    private func store() throws -> InMemoryProviderCredentialStore {
        let store = InMemoryProviderCredentialStore()
        try store.setAPIKey("synthetic", for: "alibaba")
        try store.setAPIKey("synthetic", for: "commandcode")
        return store
    }

    @Test("Alibaba catalog maps 401 and 429 without leaking bodies")
    func alibabaCatalogStatuses() async throws {
        for (status, check) in [(401, "rejected"), (429, "rate limit")] {
            let transport = StubHTTPTransport()
            transport.enqueue(StubResponse(statusCode: status, body: Data(#"{"error":{"message":"secret-body"}}"#.utf8)))
            let catalog = AlibabaModelStudioCatalog(transport: transport, credentialStore: try store())
            do {
                _ = try await catalog.listModels(configuration: catalogConfig())
                Issue.record("expected failure")
            } catch let error as ProviderCatalogError {
                #expect(error.localizedDescription.contains(check))
                #expect(!error.localizedDescription.contains("secret-body"))
            }
        }
    }

    @Test("Alibaba catalog requires a base URL and reports an empty catalog")
    func alibabaCatalogEmptyAndMissingBase() async throws {
        let catalog = AlibabaModelStudioCatalog(transport: StubHTTPTransport(), credentialStore: try store())
        var config = catalogConfig()
        config.baseURL = nil
        do {
            _ = try await catalog.listModels(configuration: config)
            Issue.record("expected invalid configuration")
        } catch let error as ProviderCatalogError {
            #expect(error.localizedDescription.contains("endpoint is required"))
        }

        let transport = StubHTTPTransport()
        transport.enqueue(StubResponse(body: Data(#"{"success":true,"output":{"total":0,"models":[]}}"#.utf8)))
        let empty = AlibabaModelStudioCatalog(transport: transport, credentialStore: try store())
        do {
            _ = try await empty.listModels(configuration: catalogConfig())
            Issue.record("expected empty catalog")
        } catch let error as ProviderCatalogError {
            #expect(error == .emptyCatalog)
        }
    }

    @Test("Alibaba validation rejects wrong id, host and missing model")
    func alibabaValidation() throws {
        let provider = AlibabaModelStudioProvider(transport: StubHTTPTransport(), credentialStore: try store())
        var config = catalogConfig()
        config.id = "other"
        #expect(throws: ProviderError.self) { try provider.validate(configuration: config) }
        config = catalogConfig()
        config.baseURL = URL(string: "https://evil.example.com/compatible-mode/v1")
        #expect(throws: ProviderError.self) { try provider.validate(configuration: config) }
        config = catalogConfig()
        config.model = nil
        #expect(throws: ProviderError.self) { try provider.validate(configuration: config) }
    }

    @Test("Command Code catalog maps status and malformed payloads")
    func commandCodeCatalogFailures() async throws {
        let transport = StubHTTPTransport()
        transport.enqueue(StubResponse(statusCode: 401, body: Data(#"{"error":"denied"}"#.utf8)))
        let catalog = CommandCodeModelCatalog(transport: transport, credentialStore: try store())
        var config = catalogConfig(id: "commandcode")
        config.baseURL = CommandCodeProvider.defaultBaseURL
        do {
            _ = try await catalog.listModels(configuration: config)
            Issue.record("expected unauthorized")
        } catch let error as ProviderCatalogError {
            #expect(error == .unauthorized)
        }

        let malformed = StubHTTPTransport()
        malformed.enqueue(StubResponse(body: Data("nope".utf8)))
        let second = CommandCodeModelCatalog(transport: malformed, credentialStore: try store())
        do {
            _ = try await second.listModels(configuration: config)
            Issue.record("expected decoding failure")
        } catch let error as ProviderCatalogError {
            #expect(error.localizedDescription.contains("invalid model catalog"))
        }
    }

    @Test("Command Code format resolution respects manual override and rejects unknowns")
    func commandCodeFormatResolution() throws {
        #expect(try CommandCodeProvider.resolveFormat(model: "claude-sonnet-4-6", configuration: catalogConfig(id: "commandcode")) == .anthropic)
        #expect(try CommandCodeProvider.resolveFormat(model: "deepseek/deepseek-v4-flash", configuration: catalogConfig(id: "commandcode")) == .openAI)
        var manual = catalogConfig(id: "commandcode")
        manual.options["apiFormat"] = "openai"
        #expect(try CommandCodeProvider.resolveFormat(model: "claude-sonnet-4-6", configuration: manual) == .openAI)
        manual.options["apiFormat"] = "anthropic"
        #expect(try CommandCodeProvider.resolveFormat(model: "deepseek/deepseek-v4-flash", configuration: manual) == .anthropic)
        manual.options["apiFormat"] = "automatic"
        #expect(throws: ProviderError.self) {
            try CommandCodeProvider.resolveFormat(model: "unknown-vendor/model", configuration: manual)
        }
    }

    @Test("Catalog transport errors become typed connection or cancellation errors")
    func catalogTransportErrors() async throws {
        let timeout = StubHTTPTransport()
        timeout.enqueue(StubResponse(error: .timeout))
        do {
            _ = try await ProviderCatalogSupport.send(
                HTTPRequest(url: URL(string: "https://example.com")!, body: Data(), timeout: 1),
                transport: timeout
            )
            Issue.record("expected timeout")
        } catch let error as ProviderCatalogError {
            #expect(error.localizedDescription.contains("did not respond"))
        }

        let cancelled = StubHTTPTransport()
        cancelled.enqueue(StubResponse(error: .cancelled))
        do {
            _ = try await ProviderCatalogSupport.send(
                HTTPRequest(url: URL(string: "https://example.com")!, body: Data(), timeout: 1),
                transport: cancelled
            )
            Issue.record("expected cancellation")
        } catch is CancellationError {
            // expected
        }

        let refused = StubHTTPTransport()
        refused.enqueue(StubResponse(error: .connection("refused")))
        do {
            _ = try await ProviderCatalogSupport.send(
                HTTPRequest(url: URL(string: "https://example.com")!, body: Data(), timeout: 1),
                transport: refused
            )
            Issue.record("expected connection failure")
        } catch let error as ProviderCatalogError {
            #expect(error.localizedDescription.contains("refused"))
        }
    }

    @Test("Command Code empty catalog and missing key are explicit")
    func commandCodeEmptyAndMissingKey() async throws {
        let emptyStore = InMemoryProviderCredentialStore()
        let catalog = CommandCodeModelCatalog(transport: StubHTTPTransport(), credentialStore: emptyStore)
        var config = catalogConfig(id: "commandcode")
        config.baseURL = CommandCodeProvider.defaultBaseURL
        do {
            _ = try await catalog.listModels(configuration: config)
            Issue.record("expected missing credential")
        } catch let error as ProviderCatalogError {
            #expect(error == .missingCredential)
        }

        let transport = StubHTTPTransport()
        transport.enqueue(StubResponse(body: Data(#"{"models":[]}"#.utf8)))
        let empty = CommandCodeModelCatalog(transport: transport, credentialStore: try store())
        do {
            _ = try await empty.listModels(configuration: config)
            Issue.record("expected empty catalog")
        } catch let error as ProviderCatalogError {
            #expect(error == .emptyCatalog)
        }
    }

    @Test("Alibaba catalog keeps Text Generation and builds legacy catalog URLs")
    func alibabaTextGenerationAndLegacyURL() async throws {
        let transport = StubHTTPTransport()
        transport.enqueue(StubResponse(body: Data(#"{"success":true,"output":{"total":1,"models":[{"model":"qwen3.8-flash","capabilities":["Text Generation"]}]}}"#.utf8)))
        let catalog = AlibabaModelStudioCatalog(transport: transport, credentialStore: try store())
        let config = ProviderConfig(
            id: "alibaba",
            name: "Alibaba",
            baseURL: URL(string: "https://dashscope.aliyuncs.com/compatible-mode/v1"),
            model: "qwen3.8-flash"
        )
        let models = try await catalog.listModels(configuration: config)
        #expect(models.map(\.id) == ["qwen3.8-flash"])
        let url = try #require(transport.requests.first?.url)
        #expect(url.host == "dashscope.aliyuncs.com")
        #expect(url.path == "/api/v1/models")
    }

    @Test("Anthropic adapter maps common errors and malformed bodies")
    func anthropicErrors() async throws {
        let store = try store()
        let provider = AnthropicCompatibleProvider(transport: StubHTTPTransport(), credentialStore: store)
        let config = ProviderConfig(
            id: "commandcode",
            name: "Command Code",
            baseURL: URL(string: "https://api.commandcode.ai/provider/v1"),
            model: "claude-sonnet-4-6",
            options: ["apiFormat": "anthropic"]
        )
        let request = Fixtures.request()

        let unauthorized = StubHTTPTransport()
        unauthorized.enqueue(StubResponse(statusCode: 401, body: Data(#"{"error":{"message":"bad key"}}"#.utf8)))
        let provider401 = AnthropicCompatibleProvider(transport: unauthorized, credentialStore: store)
        do {
            _ = try await provider401.translate(request, configuration: config)
            Issue.record("expected unauthorized")
        } catch let error as ProviderError {
            if case let .unauthorized(status, _) = error { #expect(status == 401) } else { Issue.record("unexpected \(error)") }
        }

        let empty = StubHTTPTransport()
        empty.enqueue(StubResponse(body: Data()))
        let providerEmpty = AnthropicCompatibleProvider(transport: empty, credentialStore: store)
        do {
            _ = try await providerEmpty.translate(request, configuration: config)
            Issue.record("expected empty response")
        } catch let error as ProviderError {
            #expect(error == .emptyResponse)
        }

        let malformed = StubHTTPTransport()
        malformed.enqueue(StubResponse(body: Data("nope".utf8)))
        let providerMalformed = AnthropicCompatibleProvider(transport: malformed, credentialStore: store)
        do {
            _ = try await providerMalformed.translate(request, configuration: config)
            Issue.record("expected decoding failure")
        } catch let error as ProviderError {
            if case .decoding = error {} else { Issue.record("unexpected \(error)") }
        }
    }
}
