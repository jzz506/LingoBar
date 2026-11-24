import CoreKit
import Foundation
import Testing
@testable import TranslationKit

@available(macOS 15.0, *)
private final class FakeAppleAvailability: AppleLanguageAvailabilityChecking, @unchecked Sendable {
    let state: AppleTranslationAvailability
    private(set) var calls = 0

    init(_ state: AppleTranslationAvailability) {
        self.state = state
    }

    func availability(
        from source: Locale.Language,
        to target: Locale.Language
    ) async -> AppleTranslationAvailability {
        calls += 1
        return state
    }
}

@available(macOS 15.0, *)
private struct FakeAppleSession: AppleTranslationSession {
    let output: String
    let error: Error?

    func translate(_ text: String) async throws -> String {
        if let error { throw error }
        return output
    }
}

@available(macOS 15.0, *)
private final class FakeAppleSessionFactory: AppleTranslationSessionFactory, @unchecked Sendable {
    let output: String
    let error: Error?
    private(set) var calls = 0

    init(output: String = "译文", error: Error? = nil) {
        self.output = output
        self.error = error
    }

    func makeSession(
        source: Locale.Language,
        target: Locale.Language
    ) throws -> any AppleTranslationSession {
        calls += 1
        return FakeAppleSession(output: output, error: error)
    }
}

@Suite("Apple Translation provider")
struct AppleTranslationProviderTests {
    private func config() -> ProviderConfig {
        ProviderConfig(
            id: "apple-translation",
            kind: .translation,
            name: "Apple Translation"
        )
    }

    @available(macOS 15.0, *)
    @Test("installed languages translate through the injected session")
    func installed() async throws {
        let availability = FakeAppleAvailability(.installed)
        let factory = FakeAppleSessionFactory(output: "你好")
        let provider = AppleTranslationProvider(
            availability: availability,
            sessionFactory: factory
        )

        let result = try await provider.translate(
            Fixtures.request(text: "hello"),
            configuration: config()
        )

        #expect(result.providerID == "apple-translation")
        #expect(result.text == "你好")
        #expect(result.detectedSource == Fixtures.source)
        #expect(availability.calls == 1)
        #expect(factory.calls == 1)
    }

    @available(macOS 15.0, *)
    @Test("supported but not installed does not create a session or download")
    func supportedButNotInstalled() async throws {
        let availability = FakeAppleAvailability(.supported)
        let factory = FakeAppleSessionFactory()
        let provider = AppleTranslationProvider(
            availability: availability,
            sessionFactory: factory
        )

        do {
            _ = try await provider.translate(
                Fixtures.request(text: "hello"),
                configuration: config()
            )
            Issue.record("expected unsupported")
        } catch let error as ProviderError {
            #expect(error == .unsupported(
                "Apple language pack is not installed; open System Settings to install it"
            ))
        }
        #expect(factory.calls == 0)
    }

    @available(macOS 15.0, *)
    @Test("unsupported language pair returns a typed error")
    func unsupportedPair() async throws {
        let provider = AppleTranslationProvider(
            availability: FakeAppleAvailability(.unsupported),
            sessionFactory: FakeAppleSessionFactory()
        )

        do {
            _ = try await provider.translate(
                Fixtures.request(text: "hello"),
                configuration: config()
            )
            Issue.record("expected unsupported")
        } catch let error as ProviderError {
            #expect(error == .unsupported(
                "Apple Translation does not support this language pair"
            ))
        }
    }

    @available(macOS 15.0, *)
    @Test("missing source language is rejected before availability lookup")
    func missingSource() async throws {
        let availability = FakeAppleAvailability(.installed)
        let provider = AppleTranslationProvider(
            availability: availability,
            sessionFactory: FakeAppleSessionFactory()
        )
        let request = TranslationRequest(text: "hello", source: nil, target: Fixtures.target)

        do {
            _ = try await provider.translate(request, configuration: config())
            Issue.record("expected invalidConfiguration")
        } catch let error as ProviderError {
            #expect(error == .invalidConfiguration("source language is required"))
        }
        #expect(availability.calls == 0)
    }

    @available(macOS 15.0, *)
    @Test("empty system output is a typed empty response")
    func emptyOutput() async throws {
        let provider = AppleTranslationProvider(
            availability: FakeAppleAvailability(.installed),
            sessionFactory: FakeAppleSessionFactory(output: "")
        )

        do {
            _ = try await provider.translate(
                Fixtures.request(text: "hello"),
                configuration: config()
            )
            Issue.record("expected emptyResponse")
        } catch let error as ProviderError {
            #expect(error == .emptyResponse)
        }
    }

    @available(macOS 15.0, *)
    @Test("session cancellation maps to a typed cancelled error")
    func cancellation() async throws {
        let provider = AppleTranslationProvider(
            availability: FakeAppleAvailability(.installed),
            sessionFactory: FakeAppleSessionFactory(error: CancellationError())
        )

        do {
            _ = try await provider.translate(
                Fixtures.request(text: "hello"),
                configuration: config()
            )
            Issue.record("expected cancelled")
        } catch let error as ProviderError {
            #expect(error == .cancelled)
        }
    }

    @available(macOS 15.0, *)
    @Test("stream emits one completed event")
    func stream() async throws {
        let provider = AppleTranslationProvider(
            availability: FakeAppleAvailability(.installed),
            sessionFactory: FakeAppleSessionFactory(output: "你好")
        )

        var events: [ProviderEvent] = []
        for try await event in try provider.stream(
            Fixtures.request(text: "hello"),
            configuration: config()
        ) {
            events.append(event)
        }

        #expect(events.count == 1)
        if case let .completed(result) = events[0] {
            #expect(result.text == "你好")
            #expect(result.isStreaming == false)
        } else {
            Issue.record("expected completed event")
        }
    }

    @available(macOS 15.0, *)
    @Test("non-translation kind is rejected")
    func invalidKind() throws {
        let provider = AppleTranslationProvider(
            availability: FakeAppleAvailability(.installed),
            sessionFactory: FakeAppleSessionFactory()
        )
        var configuration = config()
        configuration.kind = .ocr

        #expect(throws: ProviderError.self) {
            try provider.validate(configuration: configuration)
        }
    }
}
