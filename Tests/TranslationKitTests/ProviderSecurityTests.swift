import CoreKit
import Foundation
import Testing
@testable import TranslationKit

@Suite("Provider security")
struct ProviderSecurityTests {
    @Test("ProviderConfig never encodes credentials")
    func configHasNoCredential() throws {
        let config = ProviderConfig(
            id: "openai-compatible",
            name: "Test",
            baseURL: URL(string: "https://example.com/v1"),
            model: "test",
            options: ["providerType": "openai-compatible"]
        )
        let data = try JSONEncoder().encode(config)
        let json = String(decoding: data, as: UTF8.self).lowercased()
        #expect(!json.contains("apikey"))
        #expect(!json.contains("api_key"))
        #expect(!json.contains("authorization"))
        #expect(!json.contains("bearer"))
        #expect(config.apiKeyAccount == "provider:openai-compatible:apiKey")
    }

    @Test("errors do not echo response bodies or credentials")
    func errorsAreSanitized() {
        let secretBody = "sk-super-secret / translate me"
        let error = ProviderError.server(status: 500, requestID: "req-123")
        #expect(!error.localizedDescription.contains(secretBody))
        #expect(!error.localizedDescription.contains("Authorization"))
        #expect(error.localizedDescription.contains("500"))
        #expect(error.localizedDescription.contains("req-123"))
    }

    @Test("provider descriptions omit endpoint and options")
    func configDescription() {
        let config = ProviderConfig(
            id: "p",
            name: "P",
            baseURL: URL(string: "https://secret.example.com/v1?token=abc")!,
            model: "m",
            options: ["token": "secret"]
        )
        #expect(!config.description.contains("secret.example.com"))
        #expect(!config.description.contains("secret"))
    }

    @Test("request and result descriptions omit user content")
    func contentDescriptions() {
        let request = Fixtures.request(text: "private source text")
        let result = TranslationResult(providerID: "p", text: "private result text")
        #expect(!request.description.contains("private source"))
        #expect(!result.description.contains("private result"))
    }

    @Test("authorization headers are not placed in the URL")
    func authorizationNotInURL() async throws {
        let transport = StubHTTPTransport(responses: [StubResponse(body: Fixtures.completionJSON())])
        let provider = OpenAICompatibleProvider(
            transport: transport,
            credentialStore: SpyCredentialStore(key: "sk-test")
        )
        _ = try await provider.translate(Fixtures.request(), configuration: Fixtures.config())
        let request = try #require(transport.requests.first)
        #expect(!request.url.absoluteString.contains("sk-test"))
        #expect(request.url.query == nil)
    }
}