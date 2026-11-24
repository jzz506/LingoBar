import CoreKit
import Foundation
import Testing
@testable import TranslationKit

@Suite("Local OpenAI providers")
struct LocalProviderTests {
    @Test("presets use loopback and required IDs")
    func presets() {
        #expect(LocalProviderService.ollama.defaultBaseURL.absoluteString == "http://localhost:11434/v1")
        #expect(LocalProviderService.lmstudio.defaultBaseURL.absoluteString == "http://localhost:1234/v1")
        #expect(LocalProviderService.ollama.defaultConfiguration.id == "ollama")
        #expect(LocalProviderService.lmstudio.defaultConfiguration.id == "lmstudio")
        #expect(LocalProviderService.ollama.defaultConfiguration.model == nil)
    }

    @Test("local success sends no Authorization header")
    func successWithoutCredential() async throws {
        let transport = StubHTTPTransport(responses: [
            StubResponse(body: Fixtures.completionJSON(text: "本地"))
        ])
        let provider = LocalOpenAIProvider(service: .ollama, transport: transport)
        let result = try await provider.translate(
            Fixtures.request(),
            configuration: Fixtures.config(
                id: "ollama",
                baseURL: URL(string: "http://localhost:11434/v1")!,
                model: "llama3"
            )
        )
        #expect(result.text == "本地")
        #expect(transport.requests.first?.headers["Authorization"] == nil)
        #expect(transport.requests.first?.url.absoluteString == "http://localhost:11434/v1/chat/completions")
    }

    @Test("local adapter rejects remote base URLs")
    func remoteRejected() async {
        let transport = StubHTTPTransport()
        let provider = LocalOpenAIProvider(service: .lmstudio, transport: transport)
        let error = await captureError {
            _ = try await provider.translate(
                Fixtures.request(),
                configuration: Fixtures.config(
                    id: "lmstudio",
                    baseURL: URL(string: "https://example.com/v1")!,
                    model: "local-model"
                )
            )
        }
        #expect(error == .invalidEndpoint("local providers require a loopback base URL"))
        #expect(transport.requests.isEmpty)
    }

    @Test("local adapter rejects plaintext non-loopback URLs")
    func remotePlainHTTPRejected() {
        let provider = LocalOpenAIProvider(service: .ollama, transport: StubHTTPTransport())
        do {
            try provider.validate(configuration: Fixtures.config(
                id: "ollama",
                baseURL: URL(string: "http://192.168.1.2:11434/v1")!,
                model: "llama3"
            ))
            Issue.record("expected rejection")
        } catch let error as ProviderError {
            #expect(error == .insecureEndpoint)
        } catch {
            Issue.record("unexpected error")
        }
    }

    @Test("connection refused is readable")
    func connectionRefused() async {
        let transport = StubHTTPTransport(responses: [
            StubResponse(error: .connection("server unavailable"))
        ])
        let provider = LocalOpenAIProvider(service: .ollama, transport: transport)
        let error = await captureError {
            _ = try await provider.translate(
                Fixtures.request(),
                configuration: Fixtures.config(
                    id: "ollama",
                    baseURL: URL(string: "http://localhost:11434/v1")!,
                    model: "llama3"
                )
            )
        }
        #expect(error == .connection("local Ollama server unavailable; is it running?"))
    }

    @Test("missing model is a configuration error")
    func missingModel() {
        let provider = LocalOpenAIProvider(service: .ollama, transport: StubHTTPTransport())
        do {
            try provider.validate(configuration: Fixtures.config(
                id: "ollama",
                baseURL: URL(string: "http://localhost:11434/v1")!,
                model: nil
            ))
            Issue.record("expected rejection")
        } catch let error as ProviderError {
            #expect(error == .invalidConfiguration("model is required"))
        } catch {
            Issue.record("unexpected error")
        }
    }

    private func captureError(
        _ operation: () async throws -> Void
    ) async -> ProviderError? {
        do {
            try await operation()
            return nil
        } catch let error as ProviderError {
            return error
        } catch {
            return nil
        }
    }
}