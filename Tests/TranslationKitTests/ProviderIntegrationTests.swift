import CoreKit
import Foundation
import Testing
@testable import TranslationKit

@Suite("Alibaba Model Studio provider")
struct AlibabaProviderTests {
    private func config(
        model: String = "qwen3.8-flash",
        baseURL: String = "https://ws.cn-beijing.maas.aliyuncs.com/compatible-mode/v1"
    ) -> ProviderConfig {
        ProviderConfig(
            id: "alibaba",
            kind: .translation,
            name: "Alibaba",
            baseURL: URL(string: baseURL),
            model: model,
            options: ["providerType": "alibaba", "region": "beijing"],
            isEnabled: true
        )
    }

    @Test("documented regional bases and Tokyo workspace requirement")
    func regions() throws {
        #expect(AlibabaModelStudioRegion.singapore.baseURL(workspaceID: nil)?.host == "dashscope-intl.aliyuncs.com")
        #expect(AlibabaModelStudioRegion.beijing.baseURL(workspaceID: nil)?.host == "dashscope.aliyuncs.com")
        #expect(AlibabaModelStudioRegion.japan.baseURL(workspaceID: nil) == nil)
        #expect(AlibabaModelStudioRegion.japan.baseURL(workspaceID: "ws")?.host == "ws.ap-northeast-1.maas.aliyuncs.com")
        #expect(AlibabaModelStudioRegion.beijing.baseURL(workspaceID: "ws")?.path == "/compatible-mode/v1")
    }

    @Test("translates through the OpenAI-compatible endpoint")
    func translate() async throws {
        let transport = StubHTTPTransport(responses: [
            StubResponse(body: Fixtures.completionJSON(text: "你好"))
        ])
        let provider = AlibabaModelStudioProvider(
            transport: transport,
            credentialStore: InMemoryProviderCredentialStore(values: ["alibaba": "test-key"])
        )
        let result = try await provider.translate(Fixtures.request(), configuration: config())

        #expect(result.text == "你好")
        let request = try #require(transport.requests.first)
        #expect(request.url.host == "ws.cn-beijing.maas.aliyuncs.com")
        #expect(request.url.path == "/compatible-mode/v1/chat/completions")
        #expect(request.headers["Authorization"] == "Bearer test-key")
        let body = try JSONSerialization.jsonObject(with: try #require(request.body)) as? [String: Any]
        #expect(body?["model"] as? String == "qwen3.8-flash")
    }

    @Test("rejects a non-Model-Studio endpoint")
    func endpointValidation() throws {
        let provider = AlibabaModelStudioProvider(
            transport: StubHTTPTransport(),
            credentialStore: InMemoryProviderCredentialStore(values: ["alibaba": "test-key"])
        )
        #expect(throws: ProviderError.self) {
            try provider.validate(configuration: config(baseURL: "https://api.openai.com/v1"))
        }
    }

    @Test("missing key is a typed credential error")
    func missingKey() async {
        let provider = AlibabaModelStudioProvider(
            transport: StubHTTPTransport(),
            credentialStore: InMemoryProviderCredentialStore()
        )
        do {
            _ = try await provider.translate(Fixtures.request(), configuration: config())
            Issue.record("expected credential error")
        } catch let error as ProviderError {
            #expect(error == .missingCredential)
        } catch {
            Issue.record("unexpected error")
        }
    }

    @Test("catalog parses the official paginated shape")
    func catalog() async throws {
        let body = Data(#"""
        {"success":true,"output":{"total":2,"models":[
          {"model":"qwen3.8-flash","name":"Qwen3.8 Flash","capabilities":["TG"]},
          {"model":"text-embedding-v4","name":"Embedding","capabilities":["EMB"]}
        ]}}
        """#.utf8)
        let transport = StubHTTPTransport(responses: [
            StubResponse(body: body),
            StubResponse(body: Data(#"{"success":true,"output":{"total":2,"models":[]}}"#.utf8))
        ])
        let catalog = AlibabaModelStudioCatalog(
            transport: transport,
            credentialStore: InMemoryProviderCredentialStore(values: ["alibaba": "test-key"])
        )
        let models = try await catalog.listModels(configuration: config())

        #expect(models.map(\.id) == ["qwen3.8-flash"])
        #expect(models.first?.apiFormat == .openAI)
        let request = try #require(transport.requests.first)
        #expect(request.url.path == "/api/v1/models")
        #expect(request.url.query?.contains("page_no=1") == true)
    }

    @Test("cross-region 401 remains an authentication error")
    func unauthorized() async {
        let transport = StubHTTPTransport(responses: [
            StubResponse(statusCode: 401, body: Data(#"{"error":{"message":"invalid"}}"#.utf8))
        ])
        let provider = AlibabaModelStudioProvider(
            transport: transport,
            credentialStore: InMemoryProviderCredentialStore(values: ["alibaba": "wrong-region"])
        )
        do {
            _ = try await provider.translate(Fixtures.request(), configuration: config())
            Issue.record("expected unauthorized")
        } catch let error as ProviderError {
            if case let .unauthorized(status, _) = error {
                #expect(status == 401)
            } else {
                Issue.record("expected unauthorized, got \(error)")
            }
        } catch {
            Issue.record("unexpected error")
        }
    }
}

@Suite("Command Code provider")
struct CommandCodeProviderTests {
    private func config(model: String, format: ProviderAPIFormat = .automatic) -> ProviderConfig {
        ProviderConfig(
            id: "commandcode",
            kind: .translation,
            name: "Command Code",
            baseURL: CommandCodeProvider.defaultBaseURL,
            model: model,
            options: ["providerType": "commandcode", "apiFormat": format.rawValue],
            isEnabled: true
        )
    }

    @Test("OpenAI models use chat completions")
    func openAIRoute() async throws {
        let transport = StubHTTPTransport(responses: [
            StubResponse(body: Fixtures.completionJSON(text: "ok"))
        ])
        let provider = CommandCodeProvider(
            transport: transport,
            credentialStore: InMemoryProviderCredentialStore(values: ["commandcode": "cmd-key"])
        )
        let result = try await provider.translate(
            Fixtures.request(),
            configuration: config(model: "deepseek/deepseek-v4-flash")
        )

        #expect(result.text == "ok")
        let request = try #require(transport.requests.first)
        #expect(request.url.path == "/provider/v1/chat/completions")
        #expect(request.headers["Authorization"] == "Bearer cmd-key")
    }

    @Test("Claude models use the Messages endpoint")
    func anthropicRoute() async throws {
        let body = Data(#"{"content":[{"type":"text","text":"你好"}],"usage":{"input_tokens":3,"output_tokens":2}}"#.utf8)
        let transport = StubHTTPTransport(responses: [StubResponse(body: body)])
        let provider = CommandCodeProvider(
            transport: transport,
            credentialStore: InMemoryProviderCredentialStore(values: ["commandcode": "cmd-key"])
        )
        let result = try await provider.translate(
            Fixtures.request(),
            configuration: config(model: "claude-sonnet-4-6")
        )

        #expect(result.text == "你好")
        let request = try #require(transport.requests.first)
        #expect(request.url.path == "/provider/v1/messages")
        let json = try JSONSerialization.jsonObject(with: try #require(request.body)) as? [String: Any]
        #expect(json?["model"] as? String == "claude-sonnet-4-6")
        #expect(json?["max_tokens"] as? Int == 4096)
        #expect(json?["system"] as? String != nil)
    }

    @Test("unknown model metadata is rejected, never downgraded")
    func unknownModel() {
        let provider = CommandCodeProvider()
        do {
            try provider.validate(configuration: config(model: "mystery-model"))
            Issue.record("expected unknown API format")
        } catch let error as ProviderError {
            #expect(error == .invalidConfiguration("model API format is unknown; choose OpenAI or Anthropic in Settings"))
        } catch {
            Issue.record("unexpected error")
        }
    }

    @Test("manual format override is explicit")
    func manualOverride() throws {
        let provider = CommandCodeProvider()
        try provider.validate(configuration: config(model: "claude-sonnet-4-6", format: .openAI))
        #expect(try CommandCodeProvider.resolveFormat(
            model: "claude-sonnet-4-6",
            configuration: config(model: "claude-sonnet-4-6", format: .openAI)
        ) == .openAI)
    }

    @Test("catalog reads metadata and infers the route")
    func catalog() async throws {
        let body = Data(#"""
        {"catalogVersion":1,"data":[
          {"id":"claude-sonnet-4-6","name":"Claude Sonnet","api_format":"anthropic","minimumPlan":"pro"},
          {"id":"deepseek/deepseek-v4-flash","name":"DeepSeek","endpoint":"chat","minimumPlan":"pro"},
          {"id":"mystery"}
        ]}
        """#.utf8)
        let transport = StubHTTPTransport(responses: [StubResponse(body: body)])
        let catalog = CommandCodeModelCatalog(
            transport: transport,
            credentialStore: InMemoryProviderCredentialStore(values: ["commandcode": "cmd-key"])
        )
        let models = try await catalog.listModels(configuration: config(model: "unused"))
        #expect(models.count == 3)
        #expect(models[0].apiFormat == .anthropic)
        #expect(models[1].apiFormat == .openAI)
        #expect(models[2].apiFormat == nil)
        #expect(transport.requests.first?.url.path == "/provider/v1/models")
        #expect(transport.requests.first?.url.query?.contains("view=client") == true)
    }

    @Test("Anthropic SSE events become deltas and completion")
    func anthropicStream() async throws {
        let frames = [
            #"data: {"type":"message_start","message":{"usage":{"input_tokens":2}}}"# + "\n\n",
            #"data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"你"}}"# + "\n\n",
            #"data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"好"}}"# + "\n\n",
            #"data: {"type":"message_delta","usage":{"output_tokens":2}}"# + "\n\n",
            #"data: {"type":"message_stop"}"# + "\n\n"
        ]
        let transport = StubHTTPTransport(responses: [
            StubResponse(streamChunks: frames.map { Data($0.utf8) })
        ])
        let provider = CommandCodeProvider(
            transport: transport,
            credentialStore: InMemoryProviderCredentialStore(values: ["commandcode": "cmd-key"])
        )
        let stream = try provider.stream(Fixtures.request(), configuration: config(model: "claude-sonnet-4-6"))
        var text = ""
        var completed: TranslationResult?
        for try await event in stream {
            switch event {
            case let .delta(delta): text += delta
            case let .completed(result): completed = result
            case .usage: break
            }
        }
        #expect(text == "你好")
        #expect(completed?.text == "你好")
        #expect(completed?.isStreaming == true)
    }

    @Test("missing key is rejected before any request")
    func missingKey() async {
        let transport = StubHTTPTransport()
        let provider = CommandCodeProvider(
            transport: transport,
            credentialStore: InMemoryProviderCredentialStore()
        )
        do {
            _ = try await provider.translate(Fixtures.request(), configuration: config(model: "openai/gpt-test"))
            Issue.record("expected credential error")
        } catch let error as ProviderError {
            #expect(error == .missingCredential)
        } catch {
            Issue.record("unexpected error")
        }
        #expect(transport.requests.isEmpty)
    }

    @Test("default catalog service dispatches by provider type")
    func catalogDispatch() async throws {
        let transport = StubHTTPTransport(responses: [
            StubResponse(body: Data(#"{"data":[{"id":"openai/gpt-test"}]}"#.utf8))
        ])
        let service = DefaultProviderCatalogService(
            transport: transport,
            credentialStore: InMemoryProviderCredentialStore(values: ["commandcode": "cmd-key"])
        )
        let models = try await service.listModels(configuration: config(model: "openai/gpt-test"))
        #expect(models.map(\.id) == ["openai/gpt-test"])
    }
}
