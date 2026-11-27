import CoreKit
import Foundation
import Testing
@testable import TranslationKit

@Suite("Command Code route metadata")
struct CommandCodeRouteMetadataTests {
    @Test("supported endpoints choose the documented route")
    func supportedEndpointRouting() {
        #expect(CommandCodeProvider.inferFormat(
            fromModelID: "deepseek/deepseek-v4.1-flash",
            supportedEndpoints: ["/chat/completions", "/responses", "/messages"]
        ) == .openAI)
        #expect(CommandCodeProvider.inferFormat(
            fromModelID: "claude-sonnet-4-6",
            supportedEndpoints: ["/chat/completions", "/responses", "/messages"]
        ) == .anthropic)
        #expect(CommandCodeProvider.inferFormat(
            fromModelID: "claude-sonnet-4-6",
            supportedEndpoints: ["/messages"]
        ) == .anthropic)
        #expect(CommandCodeProvider.inferFormat(
            fromModelID: "deepseek/deepseek-v4.1-flash",
            supportedEndpoints: ["/responses"]
        ) == nil)
    }

    @Test("catalog keeps supported endpoints and display names separate")
    func catalogMetadata() async throws {
        let body = Data(#"""
        {"data":[
          {"id":"deepseek/deepseek-v4.1-flash","name":"DeepSeek V4.1 Flash (latest)",
           "supported_endpoints":["/chat/completions","/responses","/messages"]},
          {"id":"claude-sonnet-4-6","name":"Claude Sonnet",
           "supported_endpoints":["/messages"]}
        ]}
        """#.utf8)
        let transport = StubHTTPTransport(responses: [StubResponse(body: body)])
        let catalog = CommandCodeModelCatalog(
            transport: transport,
            credentialStore: InMemoryProviderCredentialStore(values: ["commandcode": "test-key"])
        )
        let models = try await catalog.listModels(configuration: CommandCodeProviderTestsConfig.config())
        #expect(models[0].id == "deepseek/deepseek-v4.1-flash")
        #expect(models[0].displayName == "DeepSeek V4.1 Flash (latest)")
        #expect(models[0].apiFormat == .openAI)
        #expect(models[0].supportedEndpoints.count == 3)
        #expect(models[1].apiFormat == .anthropic)
    }

    @Test("request body uses the model id, never the display name")
    func bodyUsesID() async throws {
        let transport = StubHTTPTransport(responses: [StubResponse(body: Fixtures.completionJSON())])
        let provider = CommandCodeProvider(
            transport: transport,
            credentialStore: InMemoryProviderCredentialStore(values: ["commandcode": "test-key"])
        )
        _ = try await provider.translate(
            Fixtures.request(),
            configuration: CommandCodeProviderTestsConfig.config(
                model: "deepseek/deepseek-v4.1-flash",
                options: [
                    "modelDisplayName": "DeepSeek V4.1 Flash (latest)",
                    "supportedEndpoints": "/chat/completions,/responses,/messages"
                ]
            )
        )
        let body = try #require(transport.requests.first?.body)
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["model"] as? String == "deepseek/deepseek-v4.1-flash")
    }

    enum CommandCodeProviderTestsConfig {
        static func config(
            model: String = "deepseek/deepseek-v4.1-flash",
            options: [String: String] = [:]
        ) -> ProviderConfig {
            var merged = ["providerType": "commandcode", "apiFormat": "automatic"]
            options.forEach { merged[$0.key] = $0.value }
            return ProviderConfig(
                id: "commandcode",
                kind: .translation,
                name: "Command Code",
                baseURL: CommandCodeProvider.defaultBaseURL,
                model: model,
                options: merged,
                isEnabled: true
            )
        }
    }
}

@Suite("Provider HTTP failure details")
struct ProviderHTTPFailureTests {
    @Test("400 error envelope is parsed and redacted")
    func parsesEnvelope() async {
        let body = Data(#"""
        {"error":{"message":"Invalid model sk-abcdefgh","type":"invalid_request_error","code":"model_not_found","param":"model"}}
        """#.utf8)
        let transport = StubHTTPTransport(responses: [
            StubResponse(statusCode: 400, headers: ["x-request-id": "req-42"], body: body)
        ])
        let provider = OpenAICompatibleProvider(
            id: "commandcode",
            defaultBaseURL: URL(string: "https://api.commandcode.ai/provider/v1"),
            transport: transport,
            credentialStore: InMemoryProviderCredentialStore(values: ["commandcode": "test-key"]),
            requiresCredential: true
        )
        do {
            _ = try await provider.translate(Fixtures.request(), configuration: Fixtures.config(
                id: "commandcode",
                baseURL: URL(string: "https://api.commandcode.ai/provider/v1"),
                model: "deepseek/deepseek-v4.1-flash"
            ))
            Issue.record("expected requestRejected")
        } catch let error as ProviderError {
            guard case let .requestRejected(status, requestID, message) = error else {
                Issue.record("unexpected error: \(error)")
                return
            }
            #expect(status == 400)
            #expect(requestID == "req-42")
            #expect(message?.contains("model_not_found") == false)
            #expect(message?.contains("sk-abcdefgh") == false)
            #expect(message?.contains("[REDACTED]") == true)
        } catch {
            Issue.record("unexpected error: \(error)")
        }
    }

    @Test("diagnostics log the safe failure context and never the key")
    func diagnosticsRedaction() {
        let buffer = LogBuffer(capacity: 20)
        let diagnostics = ProviderDiagnostics(log: Log(category: "provider", buffer: buffer))
        let detail = ProviderHTTPErrorDetail(
            status: 400,
            requestID: "req-7",
            type: "invalid_request_error",
            code: "model_not_found",
            param: "model",
            message: "bad model sk-abcdefgh"
        )
        diagnostics.failure(
            detail,
            providerID: "commandcode",
            model: "deepseek/deepseek-v4.1-flash",
            endpoint: URL(string: "https://api.commandcode.ai/provider/v1/chat/completions")!,
            format: .openAI,
            duration: 0.012
        )
        let text = buffer.allEntries().map(\.message).joined(separator: "\n")
        #expect(text.contains("status=400"))
        #expect(text.contains("request_id=req-7"))
        #expect(text.contains("model=deepseek/deepseek-v4.1-flash"))
        #expect(text.contains("api_format=openai"))
        #expect(text.contains("error_code=model_not_found"))
        #expect(!text.contains("sk-abcdefgh"))
        #expect(!text.contains("test-key"))
    }
}
