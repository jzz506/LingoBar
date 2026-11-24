import CoreKit
import Foundation
import Testing
@testable import TranslationKit

@Suite("Provider registry")
struct ProviderRegistryTests {
    @Test("registers and looks up by stable ID")
    func registerAndLookup() throws {
        let registry = ProviderRegistry()
        let mock = MockProvider()
        try registry.register(mock)
        #expect(registry.provider(id: "mock")?.descriptor.displayName == "Mock")
        #expect(registry.capabilities(for: "mock")?.contains(.deterministicMock) == true)
    }

    @Test("duplicate IDs are rejected")
    func duplicateID() throws {
        let registry = ProviderRegistry()
        try registry.register(MockProvider())
        do {
            try registry.register(MockProvider())
            Issue.record("expected duplicate rejection")
        } catch let error as ProviderError {
            #expect(error == .duplicateProvider("mock"))
        }
    }

    @Test("enumeration is deterministic")
    func deterministicEnumeration() throws {
        let registry = ProviderRegistry()
        try registry.register(MockProvider(id: "zeta"))
        try registry.register(MockProvider(id: "alpha"))
        try registry.register(MockProvider(id: "middle"))
        #expect(registry.descriptors.map(\.id) == ["alpha", "middle", "zeta"])
    }

    @Test("disabled configuration is rejected")
    func disabled() throws {
        let registry = ProviderRegistry()
        try registry.register(MockProvider())
        do {
            _ = try registry.resolve(configuration: Fixtures.config(
                id: "mock",
                baseURL: nil,
                model: nil,
                enabled: false
            ))
            Issue.record("expected disabled rejection")
        } catch let error as ProviderError {
            #expect(error == .providerDisabled("mock"))
        }
    }

    @Test("unknown provider is rejected")
    func unknown() {
        let registry = ProviderRegistry()
        do {
            _ = try registry.resolve(configuration: Fixtures.config(id: "missing"))
            Issue.record("expected unknown rejection")
        } catch let error as ProviderError {
            #expect(error == .unknownProvider("missing"))
        } catch {
            Issue.record("unexpected error")
        }
    }

    @Test("configuration providerType selects a shared adapter")
    func providerType() throws {
        let registry = ProviderRegistry()
        let transport = StubHTTPTransport()
        try registry.register(OpenAICompatibleProvider(
            transport: transport,
            credentialStore: SpyCredentialStore(key: nil)
        ))
        let config = Fixtures.config(
            id: "deepseek",
            options: ["providerType": "openai-compatible"]
        )
        let provider = try registry.resolve(configuration: config)
        #expect(provider.descriptor.id == "openai-compatible")
    }

    @Test("invalid kind is rejected by the adapter")
    func invalidKind() throws {
        let registry = ProviderRegistry()
        try registry.register(MockProvider())
        do {
            _ = try registry.resolve(configuration: Fixtures.config(
                id: "mock",
                baseURL: nil,
                model: nil,
                kind: .ocr
            ))
            Issue.record("expected kind rejection")
        } catch let error as ProviderError {
            #expect(error == .invalidConfiguration("provider kind must be translation"))
        }
    }

    @Test("enabled configurations are sorted by order and ID")
    func sortedConfigurations() throws {
        let registry = ProviderRegistry()
        try registry.register(MockProvider(id: "mock-a"))
        try registry.register(MockProvider(id: "mock-b"))
        let configurations = [
            Fixtures.config(id: "mock-b", baseURL: nil, model: nil),
            Fixtures.config(id: "mock-a", baseURL: nil, model: nil)
        ]
        let resolved = try registry.resolvedProviders(configurations: configurations)
        #expect(resolved.map(\.configuration.id) == ["mock-a", "mock-b"])
    }

    @Test("duplicate configuration IDs are rejected")
    func duplicateConfigurationIDs() throws {
        let registry = ProviderRegistry()
        try registry.register(MockProvider())
        do {
            _ = try registry.resolvedProviders(configurations: [
                Fixtures.config(id: "mock", baseURL: nil, model: nil),
                Fixtures.config(id: "mock", baseURL: nil, model: nil)
            ])
            Issue.record("expected duplicate configuration rejection")
        } catch let error as ProviderError {
            #expect(error == .invalidConfiguration("duplicate configuration id mock"))
        }
    }
}