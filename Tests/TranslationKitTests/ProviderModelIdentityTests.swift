import CoreKit
import Foundation
import Testing
@testable import TranslationKit

@Suite("Provider model identity")
struct ProviderModelIdentityTests {
    private let descriptor = ProviderModelDescriptor(
        id: "deepseek/deepseek-v4.1-flash",
        displayName: "DeepSeek V4.1 Flash (latest)",
        apiFormat: .openAI,
        supportedEndpoints: ["/chat/completions", "/responses", "/messages"]
    )

    @Test("repeated display name maps to the unique API id")
    func repeatedDisplayName() throws {
        let stored = "DeepSeek V4.1 Flash (latest)\n\nDeepSeek V4.1 Flash (latest)\n\nDeepSeek V4.1 Flash (latest)"
        let resolved = try ProviderModelSelectionNormalizer.resolve(
            selection: stored,
            in: [descriptor]
        )
        #expect(resolved.id == "deepseek/deepseek-v4.1-flash")
        #expect(resolved.displayName == "DeepSeek V4.1 Flash (latest)")
    }

    @Test("Anthropic route keeps its protocol metadata after repair")
    func anthropicRoute() async throws {
        let claude = ProviderModelDescriptor(
            id: "claude-sonnet-4-6",
            displayName: "Claude Sonnet 4.6",
            apiFormat: .anthropic,
            supportedEndpoints: ["/messages"]
        )
        let config = ProviderConfig(
            id: "commandcode",
            name: "Command Code",
            model: "Claude Sonnet 4.6",
            options: ["providerType": "commandcode"],
            isEnabled: true
        )
        let resolver = ProviderModelIdentityResolver(catalog: StubCatalog(models: [claude]))
        let repaired = try await resolver.resolve(config)

        #expect(repaired.model == "claude-sonnet-4-6")
        #expect(repaired.options["apiFormat"] == "anthropic")
        #expect(repaired.options["supportedEndpoints"] == "/messages")
    }

    @Test("exact API id wins without display-name matching")
    func exactID() throws {
        let resolved = try ProviderModelSelectionNormalizer.resolve(
            selection: "deepseek/deepseek-v4.1-flash",
            in: [descriptor]
        )
        #expect(resolved.id == descriptor.id)
    }

    @Test("ambiguous display names require reselection")
    func ambiguousDisplayName() {
        let other = ProviderModelDescriptor(
            id: "deepseek/other",
            displayName: "DeepSeek V4.1 Flash (latest)"
        )
        #expect(throws: ProviderModelSelectionError.self) {
            try ProviderModelSelectionNormalizer.resolve(
                selection: "DeepSeek V4.1 Flash (latest)",
                in: [descriptor, other]
            )
        }
    }

    @Test("unknown selection is rejected")
    func unknownSelection() {
        #expect(throws: ProviderModelSelectionError.self) {
            try ProviderModelSelectionNormalizer.resolve(
                selection: "Not A Real Model",
                in: [descriptor]
            )
        }
    }

    @Test("resolver repairs a legacy config and preserves route metadata")
    func resolverRepairsConfiguration() async throws {
        let config = ProviderConfig(
            id: "commandcode",
            name: "Command Code",
            model: "DeepSeek V4.1 Flash (latest)",
            options: ["providerType": "commandcode", "apiFormat": "openai"],
            isEnabled: true
        )
        let resolver = ProviderModelIdentityResolver(catalog: StubCatalog(models: [descriptor]))
        let repaired = try await resolver.resolve(config)

        #expect(repaired.model == "deepseek/deepseek-v4.1-flash")
        #expect(repaired.options["modelDisplayName"] == "DeepSeek V4.1 Flash (latest)")
        #expect(repaired.options["apiFormat"] == "openai")
        #expect(repaired.options["supportedEndpoints"] == "/chat/completions,/responses,/messages")
    }
}

private struct StubCatalog: ProviderCatalogProviding {
    let models: [ProviderModelDescriptor]

    func listModels(configuration: ProviderConfig) async throws -> [ProviderModelDescriptor] {
        models
    }
}