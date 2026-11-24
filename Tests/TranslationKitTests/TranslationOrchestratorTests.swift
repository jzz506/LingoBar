import CoreKit
import Foundation
import Testing
@testable import TranslationKit

@Suite("Translation orchestrator")
struct TranslationOrchestratorTests {
    @Test("partial success returns successes and failures in sort order")
    func partialSuccess() async throws {
        let registry = ProviderRegistry()
        try registry.register(MockProvider(
            id: "fast",
            displayName: "Fast",
            prefix: "FAST "
        ))
        try registry.register(MockProvider(
            id: "slow",
            displayName: "Slow",
            prefix: "SLOW ",
            delayNanoseconds: 60_000_000
        ))
        try registry.register(MockProvider(
            id: "failure",
            displayName: "Failure",
            failure: .server(status: 500, requestID: nil)
        ))

        let orchestrator = TranslationOrchestrator(
            registry: registry,
            configuration: OrchestrationConfiguration(perProviderTimeout: .seconds(2))
        )
        let result = try await orchestrator.translate(
            Fixtures.request(text: "hello"),
            providers: [
                configuration(id: "failure", sortOrder: 30),
                configuration(id: "fast", sortOrder: 10),
                configuration(id: "slow", sortOrder: 20)
            ]
        )

        #expect(result.runs.map(\.id) == ["fast", "slow", "failure"])
        #expect(result.successfulResults.count == 2)
        #expect(result.failures.count == 1)
        #expect(result.hasPartialFailure)
        #expect(result.runs[0].result?.text == "FAST hello")
        #expect(result.runs[1].result?.text == "SLOW hello")
        #expect(result.runs[2].state == .failed)
        #expect(result.runs[2].error == .provider(.server(status: 500, requestID: nil)))
    }

    @Test("a timed-out provider does not fail the whole pass")
    func timeoutIsIsolated() async throws {
        let registry = ProviderRegistry()
        try registry.register(MockProvider(
            id: "fast",
            prefix: "FAST "
        ))
        try registry.register(MockProvider(
            id: "slow",
            prefix: "SLOW ",
            delayNanoseconds: 5_000_000_000
        ))

        let orchestrator = TranslationOrchestrator(
            registry: registry,
            configuration: OrchestrationConfiguration(perProviderTimeout: .milliseconds(50))
        )
        let result = try await orchestrator.translate(
            Fixtures.request(),
            providers: [
                configuration(id: "fast", sortOrder: 1),
                configuration(id: "slow", sortOrder: 2)
            ]
        )

        #expect(result.runs.count == 2)
        #expect(result.runs[0].state == .succeeded)
        #expect(result.runs[1].state == .timedOut)
        #expect(result.runs[1].error == .timeout)
        #expect(result.successfulResults.count == 1)
    }

    @Test("cancellation cancels in-flight providers without leaving work behind")
    func cancellation() async throws {
        let registry = ProviderRegistry()
        try registry.register(MockProvider(
            id: "slow",
            prefix: "SLOW ",
            delayNanoseconds: 5_000_000_000
        ))
        let orchestrator = TranslationOrchestrator(
            registry: registry,
            configuration: OrchestrationConfiguration(perProviderTimeout: .seconds(10))
        )

        let task = Task {
            try await orchestrator.translate(
                Fixtures.request(),
                providers: [configuration(id: "slow", sortOrder: 1)]
            )
        }

        try await Task.sleep(for: .milliseconds(30))
        task.cancel()
        let result = try await task.value

        #expect(result.runs.count == 1)
        #expect(result.runs[0].state == .cancelled)
        #expect(result.runs[0].error == .cancelled)
        #expect(result.successfulResults.isEmpty)
    }

    @Test("invalid provider configuration is a per-run failure")
    func invalidConfiguration() async throws {
        let registry = ProviderRegistry()
        try registry.register(MockProvider(id: "mock"))

        let orchestrator = TranslationOrchestrator(registry: registry)
        let result = try await orchestrator.translate(
            Fixtures.request(),
            providers: [
                configuration(id: "missing", sortOrder: 1),
                configuration(id: "mock", sortOrder: 2)
            ]
        )

        #expect(result.runs.count == 2)
        #expect(result.runs[0].state == .failed)
        #expect(result.runs[0].error == .provider(.unknownProvider("missing")))
        #expect(result.runs[1].state == .succeeded)
    }

    @Test("empty and oversized provider sets are rejected")
    func setValidation() async throws {
        let orchestrator = TranslationOrchestrator(registry: ProviderRegistry())

        do {
            _ = try await orchestrator.translate(Fixtures.request(), providers: [])
            Issue.record("expected noProviders")
        } catch let error as OrchestrationError {
            #expect(error == .noProviders)
        }

        let thirteen = (0..<13).map { configuration(id: "provider-\($0)", sortOrder: $0) }
        do {
            _ = try await orchestrator.translate(Fixtures.request(), providers: thirteen)
            Issue.record("expected tooManyProviders")
        } catch let error as OrchestrationError {
            #expect(error == .tooManyProviders(limit: 12))
        }
    }

    @Test("duplicate configuration IDs are rejected")
    func duplicateIDs() async throws {
        let orchestrator = TranslationOrchestrator(registry: ProviderRegistry())
        do {
            _ = try await orchestrator.translate(
                Fixtures.request(),
                providers: [
                    configuration(id: "same", sortOrder: 1),
                    configuration(id: "same", sortOrder: 2)
                ]
            )
            Issue.record("expected duplicateConfigurationID")
        } catch let error as OrchestrationError {
            #expect(error == .duplicateConfigurationID("same"))
        }
    }

    private func configuration(id: String, sortOrder: Int) -> ProviderConfig {
        ProviderConfig(
            id: id,
            name: id,
            baseURL: nil,
            model: nil,
            options: [:],
            isEnabled: true,
            sortOrder: sortOrder
        )
    }
}