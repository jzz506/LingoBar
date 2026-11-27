import CoreKit
import Foundation
import Testing
@testable import TranslationKit

@Suite("Provider contract surface")
struct ContractSurfaceTests {
    @Test("Every ProviderError has a privacy-safe description")
    func providerErrorDescriptions() {
        let errors: [ProviderError] = [
            .invalidConfiguration("missing model"),
            .unknownProvider("missing"),
            .duplicateProvider("dup"),
            .providerDisabled("off"),
            .missingCredential,
            .credentialUnavailable,
            .invalidEndpoint("bad"),
            .insecureEndpoint,
            .unauthorized(status: 401, requestID: "req-1"),
            .unauthorized(status: 401, requestID: nil),
            .forbidden(status: 403, requestID: "req-2"),
            .forbidden(status: 403, requestID: nil),
            .rateLimited(retryAfter: 2.2),
            .rateLimited(retryAfter: nil),
            .server(status: 500, requestID: "req-3"),
            .server(status: 500, requestID: nil),
            .requestRejected(status: 422, requestID: nil, message: nil),
            .timeout,
            .cancelled,
            .connection("offline"),
            .decoding("bad JSON"),
            .emptyResponse,
            .responseTooLarge,
            .streamIncomplete,
            .unsupported("streaming")
        ]

        for error in errors {
            let description = error.localizedDescription
            #expect(!description.isEmpty)
            #expect(!description.contains("sk-"))
            #expect(!description.contains("Bearer "))
        }
        #expect(ProviderError.rateLimited(retryAfter: 2.2).localizedDescription.contains("3 seconds"))
        #expect(ProviderError.unauthorized(status: 401, requestID: "r").localizedDescription.contains("request r"))
        #expect(ProviderError.forbidden(status: 403, requestID: nil).localizedDescription.contains("403"))
        #expect(ProviderError.server(status: 500, requestID: "r").localizedDescription.contains("request r"))
    }

    @Test("ProviderRunError wraps provider failures without leaking content")
    func runErrorDescriptions() {
        let errors: [ProviderRunError] = [
            .configuration(.missingCredential),
            .provider(.timeout),
            .timeout,
            .cancelled
        ]
        for error in errors {
            #expect(!error.localizedDescription.isEmpty)
        }
        #expect(ProviderRunError.configuration(.missingCredential).localizedDescription.contains("configuration"))
        #expect(ProviderRunError.provider(.timeout).localizedDescription.contains("timed out"))
        #expect(ProviderRunError.timeout.providerError == .timeout)
        #expect(ProviderRunError.cancelled.providerError == .cancelled)
        #expect(ProviderRunError.provider(.emptyResponse).providerError == .emptyResponse)
    }

    @Test("OrchestrationError descriptions")
    func orchestrationErrorDescriptions() {
        #expect(OrchestrationError.noProviders.localizedDescription.contains("one provider"))
        #expect(OrchestrationError.tooManyProviders(limit: 12).localizedDescription.contains("12"))
        #expect(OrchestrationError.duplicateConfigurationID("p").localizedDescription.contains("p"))
    }

    @Test("ProviderRun success and failure projections")
    func runProjections() {
        let result = TranslationResult(providerID: "p", text: "translated")
        let success = ProviderRun(
            id: "p", providerID: "p", displayName: "P", sortOrder: 1,
            state: .succeeded, result: result
        )
        let failure = ProviderRun(
            id: "q", providerID: "q", displayName: "Q", sortOrder: 2,
            state: .failed, error: .timeout
        )
        let cancelled = ProviderRun(
            id: "r", providerID: "r", displayName: "R", sortOrder: 3,
            state: .cancelled, error: .cancelled
        )
        let aggregate = OrchestrationResult(runs: [success, failure, cancelled])

        #expect(success.isSuccess)
        #expect(!failure.isSuccess)
        #expect(aggregate.successfulResults == [result])
        #expect(aggregate.failures.map(\.id) == ["q", "r"])
        #expect(aggregate.hasPartialFailure)
        #expect(!OrchestrationResult(runs: [success]).hasPartialFailure)
        #expect(!OrchestrationResult(runs: []).hasPartialFailure)
    }

    @Test("In-memory credential store stays in memory")
    func credentialStore() throws {
        let store = InMemoryProviderCredentialStore(values: ["p": "secret"])
        #expect(try store.apiKey(for: "p") == "secret")
        #expect(try store.apiKey(for: "q") == nil)
        store.set("next", for: "q")
        #expect(try store.apiKey(for: "q") == "next")
        store.set(nil, for: "p")
        #expect(try store.apiKey(for: "p") == nil)
    }

    @Test("ProviderCapabilities are distinct option bits")
    func capabilities() {
        let all: ProviderCapabilities = [
            .nonStreaming, .streaming, .usageReporting, .local,
            .credentialOptional, .deterministicMock
        ]
        #expect(all.contains(.streaming))
        #expect(!ProviderCapabilities.nonStreaming.contains(.local))
    }
}