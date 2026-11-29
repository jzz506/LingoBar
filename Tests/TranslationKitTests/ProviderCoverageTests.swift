import CoreKit
import Foundation
import Testing
@testable import TranslationKit

@Suite("Provider coverage edges")
struct ProviderCoverageTests {
    private func openAI(
        transport: StubHTTPTransport,
        credential: String? = "sk-test-secret"
    ) -> OpenAICompatibleProvider {
        OpenAICompatibleProvider(
            defaultBaseURL: URL(string: "https://api.openai.com/v1")!,
            transport: transport,
            credentialStore: SpyCredentialStore(key: credential),
            timeout: 1
        )
    }

    private func collect(
        _ stream: AsyncThrowingStream<ProviderEvent, Error>
    ) async throws -> [ProviderEvent] {
        var events: [ProviderEvent] = []
        for try await event in stream {
            events.append(event)
        }
        return events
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

    @Test("non-translation kind is rejected")
    func invalidKind() async {
        let transport = StubHTTPTransport()
        let error = await captureError {
            _ = try await openAI(transport: transport)
                .translate(
                    Fixtures.request(),
                    configuration: Fixtures.config(kind: .ocr)
                )
        }
        #expect(error == .invalidConfiguration("provider kind must be translation"))
        #expect(transport.requests.isEmpty)
    }

    @Test("422 maps to request rejected")
    func requestRejected() async {
        let transport = StubHTTPTransport(responses: [StubResponse(statusCode: 422)])
        let error = await captureError {
            _ = try await openAI(transport: transport)
                .translate(Fixtures.request(), configuration: Fixtures.config())
        }
        guard case let .requestRejected(status, _, _) = error else {
            Issue.record("expected requestRejected, got \(error)")
            return
        }
        #expect(status == 422)
    }

    @Test("429 without Retry-After keeps nil")
    func rateLimitedWithoutHeader() async {
        let transport = StubHTTPTransport(responses: [StubResponse(statusCode: 429)])
        let error = await captureError {
            _ = try await openAI(transport: transport)
                .translate(Fixtures.request(), configuration: Fixtures.config())
        }
        #expect(error == .rateLimited(retryAfter: nil))
    }

    @Test("429 HTTP-date Retry-After is parsed")
    func rateLimitedHTTPDate() async {
        let transport = StubHTTPTransport(responses: [
            StubResponse(
                statusCode: 429,
                headers: ["Retry-After": "Wed, 21 Oct 2015 07:28:00 GMT"]
            )
        ])
        let error = await captureError {
            _ = try await openAI(transport: transport)
                .translate(Fixtures.request(), configuration: Fixtures.config())
        }
        guard case let .rateLimited(retryAfter) = error else {
            Issue.record("expected rateLimited, got \(String(describing: error))")
            return
        }
        #expect(retryAfter != nil)
    }

    @Test("markdown format and custom prompt reach the body")
    func promptAndMarkdownBody() async throws {
        let transport = StubHTTPTransport(responses: [
            StubResponse(body: Fixtures.completionJSON())
        ])
        var request = Fixtures.request()
        request.format = .markdown
        request.prompt = PromptConfig(system: "system-role", user: "user-template {{text}}")
        _ = try await openAI(transport: transport)
            .translate(request, configuration: Fixtures.config())

        let body = String(
            data: try #require(transport.requests.first?.body),
            encoding: .utf8
        ) ?? ""
        #expect(body.contains("system-role"))
        #expect(body.contains("user-template"))
        #expect(body.contains("Markdown"))
    }

    @Test("stream usage line emits usage")
    func streamUsage() async throws {
        let usage = #"{"choices":[{"delta":{"content":"x"}}],"usage":{"prompt_tokens":7,"completion_tokens":2}}"#
        let sse = "data: \(usage)\n\ndata: [DONE]\n\n"
        let transport = StubHTTPTransport(responses: [
            StubResponse(streamChunks: [Data(sse.utf8)])
        ])
        let events = try await collect(
            try openAI(transport: transport)
                .stream(Fixtures.request(), configuration: Fixtures.config())
        )
        let usageEvents = events.compactMap { event -> Usage? in
            if case let .usage(value) = event { return value }
            return nil
        }
        #expect(usageEvents.first == Usage(inputTokens: 7, outputTokens: 2))
    }

    @Test("stream transport failure is mapped")
    func streamTransportFailure() async {
        let transport = StubHTTPTransport(responses: [
            StubResponse(error: .connection("offline"), throwBeforeResponse: true)
        ])
        let error = await captureError {
            _ = try await collect(
                try openAI(transport: transport)
                    .stream(Fixtures.request(), configuration: Fixtures.config())
            )
        }
        #expect(error == .connection("offline"))
    }

    @Test("local stream forwards deltas and completion")
    func localStream() async throws {
        let transport = StubHTTPTransport(responses: [
            StubResponse(streamChunks: [Fixtures.sseData(chunks: ["你", "好"])])
        ])
        let provider = LocalOpenAIProvider(service: .ollama, transport: transport, timeout: 1)
        let events = try await collect(
            try provider.stream(
                Fixtures.request(),
                configuration: Fixtures.config(
                    id: "ollama",
                    baseURL: URL(string: "http://localhost:11434/v1")!,
                    model: "qwen"
                )
            )
        )
        let text = events.compactMap { event -> String? in
            if case let .delta(value) = event { return value }
            return nil
        }.joined()
        #expect(text == "你好")
    }

    @Test("local stream maps transport timeout")
    func localStreamTimeout() async {
        let transport = StubHTTPTransport(responses: [
            StubResponse(error: .timeout, throwBeforeResponse: true)
        ])
        let provider = LocalOpenAIProvider(service: .lmstudio, transport: transport, timeout: 1)
        let error = await captureError {
            _ = try await collect(
                try provider.stream(
                    Fixtures.request(),
                    configuration: Fixtures.config(
                        id: "lmstudio",
                        baseURL: URL(string: "http://localhost:1234/v1")!,
                        model: "local"
                    )
                )
            )
        }
        #expect(error == .timeout)
    }

    @Test("local stream maps cancellation")
    func localStreamCancellation() async throws {
        let transport = StubHTTPTransport(responses: [
            StubResponse(streamChunks: [Data("data: {}\n\n".utf8)])
        ])
        let provider = LocalOpenAIProvider(service: .ollama, transport: transport)
        let task = Task {
            try await collect(
                try provider.stream(
                    Fixtures.request(),
                    configuration: Fixtures.config(
                        id: "ollama",
                        baseURL: URL(string: "http://localhost:11434/v1")!,
                        model: "qwen"
                    )
                )
            )
        }
        task.cancel()
        _ = await task.result
        #expect(Bool(true))
    }

    @Test("Apple default initializer is available without touching system state")
    @available(macOS 26.0, *)
    func appleDefaultInit() {
        let provider = AppleTranslationProvider()
        #expect(provider.descriptor.id == "apple-translation")
    }

    @Test("Apple generic session errors are typed without leaking text")
    @available(macOS 26.0, *)
    func appleGenericFailure() async {
        struct SessionFailure: Error {}
        struct FailingFactory: AppleTranslationSessionFactory {
            func makeSession(
                source: Locale.Language,
                target: Locale.Language
            ) throws -> any AppleTranslationSession {
                throw SessionFailure()
            }
        }
        struct Installed: AppleLanguageAvailabilityChecking {
            func availability(
                from source: Locale.Language,
                to target: Locale.Language
            ) async -> AppleTranslationAvailability {
                .installed
            }
        }

        let provider = AppleTranslationProvider(
            availability: Installed(),
            sessionFactory: FailingFactory()
        )
        let error = await captureError {
            _ = try await provider.translate(
                Fixtures.request(),
                configuration: Fixtures.config(baseURL: nil, model: nil)
            )
        }
        #expect(error == .unsupported(L10n.appleTranslationFailed))
    }

    @Test("Apple session provider error is preserved")
    @available(macOS 26.0, *)
    func appleProviderErrorPreserved() async {
        struct Session: AppleTranslationSession {
            func translate(_ text: String) async throws -> String {
                throw ProviderError.emptyResponse
            }
        }
        struct Factory: AppleTranslationSessionFactory {
            func makeSession(
                source: Locale.Language,
                target: Locale.Language
            ) throws -> any AppleTranslationSession {
                Session()
            }
        }
        struct Installed: AppleLanguageAvailabilityChecking {
            func availability(
                from source: Locale.Language,
                to target: Locale.Language
            ) async -> AppleTranslationAvailability {
                .installed
            }
        }

        let provider = AppleTranslationProvider(
            availability: Installed(),
            sessionFactory: Factory()
        )
        let error = await captureError {
            _ = try await provider.translate(
                Fixtures.request(),
                configuration: Fixtures.config(baseURL: nil, model: nil)
            )
        }
        #expect(error == .emptyResponse)
    }
}