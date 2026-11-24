import CoreKit
import Foundation
import Testing
@testable import TranslationKit

@Suite("Mock provider")
struct MockProviderTests {
    @Test("non-streaming output is labelled and deterministic")
    func nonStreaming() async throws {
        let provider = MockProvider()
        let config = Fixtures.config(id: "mock", baseURL: nil, model: nil)
        let first = try await provider.translate(Fixtures.request(text: "hello"), configuration: config)
        let second = try await provider.translate(Fixtures.request(text: "hello"), configuration: config)
        #expect(first.text == "[MOCK TRANSLATION] hello")
        #expect(first == second)
    }

    @Test("streaming emits chunks and a completed result")
    func streaming() async throws {
        let provider = MockProvider(chunkSize: 3)
        let config = Fixtures.config(id: "mock", baseURL: nil, model: nil)
        var deltas: [String] = []
        var completed: TranslationResult?
        for try await event in try provider.stream(Fixtures.request(text: "abcdef"), configuration: config) {
            switch event {
            case let .delta(text): deltas.append(text)
            case let .completed(result): completed = result
            case .usage: break
            }
        }
        #expect(deltas.joined() == "[MOCK TRANSLATION] abcdef")
        #expect(completed?.text == "[MOCK TRANSLATION] abcdef")
        #expect(completed?.isStreaming == true)
        #expect(deltas.allSatisfy { $0.hasPrefix("[MOCK") || !$0.isEmpty })
    }

    @Test("failure is surfaced as a typed error")
    func failure() async {
        let provider = MockProvider(failure: .server(status: 500, requestID: nil))
        let config = Fixtures.config(id: "mock", baseURL: nil, model: nil)
        do {
            _ = try await provider.translate(Fixtures.request(), configuration: config)
            Issue.record("expected failure")
        } catch let error as ProviderError {
            #expect(error == .server(status: 500, requestID: nil))
        } catch {
            Issue.record("unexpected error")
        }
    }

    @Test("invalid kind is rejected")
    func invalidKind() {
        let provider = MockProvider()
        do {
            try provider.validate(configuration: Fixtures.config(
                id: "mock",
                baseURL: nil,
                model: nil,
                kind: .ocr
            ))
            Issue.record("expected rejection")
        } catch let error as ProviderError {
            #expect(error == .invalidConfiguration("provider kind must be translation"))
        } catch {
            Issue.record("unexpected error")
        }
    }
}