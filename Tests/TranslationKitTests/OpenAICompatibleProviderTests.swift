import CoreKit
import Foundation
import Testing
@testable import TranslationKit

@Suite("OpenAI-compatible provider")
struct OpenAICompatibleProviderTests {
    private func makeProvider(
        transport: StubHTTPTransport,
        credential: String? = "sk-test-secret",
        defaultBaseURL: URL? = URL(string: "https://api.openai.com/v1")!
    ) -> OpenAICompatibleProvider {
        OpenAICompatibleProvider(
            defaultBaseURL: defaultBaseURL,
            transport: transport,
            credentialStore: SpyCredentialStore(key: credential),
            timeout: 1
        )
    }

    @Test("non-streaming success parses text and usage")
    func nonStreamingSuccess() async throws {
        let transport = StubHTTPTransport(responses: [
            StubResponse(body: Fixtures.completionJSON(text: "你好", usage: (12, 3)))
        ])
        let result = try await makeProvider(transport: transport)
            .translate(Fixtures.request(), configuration: Fixtures.config())

        #expect(result.text == "你好")
        #expect(result.providerID == "openai-compatible")
        #expect(result.isStreaming == false)
        #expect(result.usage == Usage(inputTokens: 12, outputTokens: 3))
        #expect(transport.requests.count == 1)
    }

    @Test("sends bearer credential and never puts it in the body")
    func credentialHeader() async throws {
        let transport = StubHTTPTransport(responses: [StubResponse(body: Fixtures.completionJSON())])
        _ = try await makeProvider(transport: transport)
            .translate(Fixtures.request(), configuration: Fixtures.config())

        let request = try #require(transport.requests.first)
        #expect(request.headers["Authorization"] == "Bearer sk-test-secret")
        let body = String(data: request.body ?? Data(), encoding: .utf8) ?? ""
        #expect(!body.contains("sk-test-secret"))
        #expect(request.url.absoluteString == "https://example.com/v1/chat/completions")
    }

    @Test("missing credential is allowed and omits Authorization")
    func missingCredentialIsOptional() async throws {
        let transport = StubHTTPTransport(responses: [StubResponse(body: Fixtures.completionJSON())])
        _ = try await makeProvider(transport: transport, credential: nil)
            .translate(Fixtures.request(), configuration: Fixtures.config())
        #expect(transport.requests.first?.headers["Authorization"] == nil)
    }

    @Test("credential store failure is typed")
    func credentialStoreFailure() async {
        let transport = StubHTTPTransport()
        let provider = OpenAICompatibleProvider(
            transport: transport,
            credentialStore: SpyCredentialStore(key: nil, throwsError: true)
        )
        let error = await captureError {
            _ = try await provider.translate(Fixtures.request(), configuration: Fixtures.config())
        }
        #expect(error == .credentialUnavailable)
        #expect(transport.requests.isEmpty)
    }

    @Test("streaming yields deltas and a completed result")
    func streamingSuccess() async throws {
        let transport = StubHTTPTransport(responses: [
            StubResponse(streamChunks: [Fixtures.sseData(chunks: ["你", "好"])])
        ])
        let events = try await collect(
            try makeProvider(transport: transport)
                .stream(Fixtures.request(), configuration: Fixtures.config())
        )
        #expect(events.compactMap(deltaText).joined() == "你好")
        let completed = events.compactMap { event -> TranslationResult? in
            if case let .completed(result) = event { return result }
            return nil
        }.first
        #expect(completed?.text == "你好")
        #expect(completed?.isStreaming == true)
    }

    @Test("streaming reconstructs Unicode split across chunks")
    func streamingSplitUnicode() async throws {
        let data = Fixtures.sseData(chunks: ["你好，世界"])
        let split = data.count / 2
        let transport = StubHTTPTransport(responses: [
            StubResponse(streamChunks: [
                data.prefix(split),
                data.suffix(from: split)
            ])
        ])
        let events = try await collect(
            try makeProvider(transport: transport)
                .stream(Fixtures.request(), configuration: Fixtures.config())
        )
        #expect(events.compactMap(deltaText).joined() == "你好，世界")
    }

    @Test("missing DONE is a typed incomplete-stream error")
    func missingDone() async {
        let transport = StubHTTPTransport(responses: [
            StubResponse(streamChunks: [Fixtures.sseData(chunks: ["A"], done: false)])
        ])
        let provider = makeProvider(transport: transport)
        let error = await captureError {
            _ = try await collect(try provider.stream(Fixtures.request(), configuration: Fixtures.config()))
        }
        #expect(error == .streamIncomplete)
    }

    @Test("malformed SSE with no text yields empty response")
    func malformedStream() async {
        let transport = StubHTTPTransport(responses: [
            StubResponse(streamChunks: [Data("data: not-json\n\ndata: [DONE]\n\n".utf8)])
        ])
        let provider = makeProvider(transport: transport)
        let error = await captureError {
            _ = try await collect(try provider.stream(Fixtures.request(), configuration: Fixtures.config()))
        }
        #expect(error == .emptyResponse)
    }

    @Test("401 maps to auth error")
    func unauthorized() async {
        let transport = StubHTTPTransport(responses: [
            StubResponse(statusCode: 401, headers: ["x-request-id": "req-1"])
        ])
        let error = await captureError {
            _ = try await makeProvider(transport: transport)
                .translate(Fixtures.request(), configuration: Fixtures.config())
        }
        #expect(error == .unauthorized(status: 401, requestID: "req-1"))
    }

    @Test("403 maps to permission error")
    func forbidden() async {
        let transport = StubHTTPTransport(responses: [StubResponse(statusCode: 403)])
        let error = await captureError {
            _ = try await makeProvider(transport: transport)
                .translate(Fixtures.request(), configuration: Fixtures.config())
        }
        #expect(error == .forbidden(status: 403, requestID: nil))
    }

    @Test("429 maps with Retry-After seconds")
    func rateLimited() async {
        let transport = StubHTTPTransport(responses: [
            StubResponse(statusCode: 429, headers: ["Retry-After": "30"])
        ])
        let error = await captureError {
            _ = try await makeProvider(transport: transport)
                .translate(Fixtures.request(), configuration: Fixtures.config())
        }
        #expect(error == .rateLimited(retryAfter: 30))
    }

    @Test("500 HTML body maps to server error without exposing body")
    func serverError() async {
        let transport = StubHTTPTransport(responses: [
            StubResponse(statusCode: 500, body: Data("<html>secret</html>".utf8))
        ])
        let error = await captureError {
            _ = try await makeProvider(transport: transport)
                .translate(Fixtures.request(), configuration: Fixtures.config())
        }
        #expect(error == .server(status: 500, requestID: nil))
        #expect(error?.localizedDescription.contains("secret") == false)
    }

    @Test("empty and malformed JSON are typed")
    func emptyAndMalformed() async {
        let empty = StubHTTPTransport(responses: [StubResponse(body: Data())])
        let emptyError = await captureError {
            _ = try await makeProvider(transport: empty)
                .translate(Fixtures.request(), configuration: Fixtures.config())
        }
        #expect(emptyError == .emptyResponse)

        let malformed = StubHTTPTransport(responses: [StubResponse(body: Data("{".utf8))])
        let malformedError = await captureError {
            _ = try await makeProvider(transport: malformed)
                .translate(Fixtures.request(), configuration: Fixtures.config())
        }
        #expect(malformedError == .decoding("invalid JSON response"))
    }

    @Test("timeout is mapped")
    func timeout() async {
        let transport = StubHTTPTransport(responses: [StubResponse(error: .timeout)])
        let error = await captureError {
            _ = try await makeProvider(transport: transport)
                .translate(Fixtures.request(), configuration: Fixtures.config())
        }
        #expect(error == .timeout)
    }

    @Test("invalid endpoints are rejected before any request")
    func invalidEndpoints() async {
        let transport = StubHTTPTransport()
        let provider = makeProvider(transport: transport)

        let fileError = await captureError {
            _ = try await provider.translate(
                Fixtures.request(),
                configuration: Fixtures.config(baseURL: URL(string: "file:///tmp/x")!)
            )
        }
        #expect(fileError == .invalidEndpoint("only http and https are allowed"))

        let httpError = await captureError {
            _ = try await provider.translate(
                Fixtures.request(),
                configuration: Fixtures.config(baseURL: URL(string: "http://example.com/v1")!)
            )
        }
        #expect(httpError == .insecureEndpoint)
        #expect(transport.requests.isEmpty)
    }

    @Test("missing model and missing base URL are configuration errors")
    func missingConfiguration() async throws {
        let transport = StubHTTPTransport()
        let provider = makeProvider(transport: transport)

        let missingModel = await captureError {
            _ = try await provider.translate(
                Fixtures.request(),
                configuration: Fixtures.config(model: nil)
            )
        }
        #expect(missingModel == .invalidConfiguration("model is required"))

        let noDefault = OpenAICompatibleProvider(
            defaultBaseURL: nil,
            transport: transport,
            credentialStore: SpyCredentialStore(key: nil)
        )
        let missingBase = await captureError {
            _ = try await noDefault.translate(
                Fixtures.request(),
                configuration: Fixtures.config(baseURL: nil)
            )
        }
        #expect(missingBase == .invalidConfiguration("base URL is required"))
    }

    @Test("base URL normalization avoids duplicate path components")
    func endpointNormalization() throws {
        let cases: [(String, String)] = [
            ("https://api.openai.com/v1", "https://api.openai.com/v1/chat/completions"),
            ("https://api.openai.com/v1/", "https://api.openai.com/v1/chat/completions"),
            ("https://api.openai.com/v1/chat/completions", "https://api.openai.com/v1/chat/completions"),
            ("https://api.deepseek.com", "https://api.deepseek.com/v1/chat/completions"),
            ("https://x.example/compatible-mode/v1", "https://x.example/compatible-mode/v1/chat/completions")
        ]
        for (input, expected) in cases {
            let url = try EndpointBuilder.chatCompletionsURL(baseURL: URL(string: input)!)
            #expect(url.absoluteString == expected)
        }
    }

    @Test("URL credentials are rejected")
    func queryCredentialsRejected() {
        let url = URL(string: "https://example.com/v1?api_key=secret")!
        do {
            _ = try EndpointBuilder.chatCompletionsURL(baseURL: url)
            Issue.record("expected rejection")
        } catch let error as ProviderError {
            #expect(error == .invalidEndpoint("credentials must not appear in the URL query"))
        } catch {
            Issue.record("unexpected error")
        }
    }

    @Test("cancelling a slow mock stream yields cancellation")
    func cancellation() async {
        let provider = MockProvider(chunkSize: 1, delayNanoseconds: 5_000_000_000)
        let task = Task {
            try await collect(try provider.stream(Fixtures.request(), configuration: Fixtures.config(id: "mock", baseURL: nil, model: nil)))
        }
        try? await Task.sleep(nanoseconds: 20_000_000)
        task.cancel()
        let result = await task.result
        if case let .failure(error) = result {
            // Consumer cancellation is reported by the concurrency runtime as
            // CancellationError; a provider-generated cancellation is typed.
            #expect(error is CancellationError || (error as? ProviderError) == .cancelled)
        } else {
            Issue.record("expected cancellation")
        }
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

    private func deltaText(_ event: ProviderEvent) -> String? {
        if case let .delta(text) = event { return text }
        return nil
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