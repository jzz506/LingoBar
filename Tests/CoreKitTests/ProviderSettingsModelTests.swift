import CoreKit
import Foundation
import Testing
import TranslationKit
@testable import LingoBarApp

private final class FakeProviderCatalog: ProviderCatalogProviding, @unchecked Sendable {
    private let lock = NSLock()
    var result: Result<[ProviderModelDescriptor], Error>
    private(set) var requestedIDs: [String] = []

    init(result: Result<[ProviderModelDescriptor], Error>) {
        self.result = result
    }

    func listModels(configuration: ProviderConfig) async throws -> [ProviderModelDescriptor] {
        lock.withLock { requestedIDs.append(configuration.id) }
        return try result.get()
    }
}

@Suite("Provider settings model")
@MainActor
struct ProviderSettingsModelTests {
    private func makeModel(
        defaults: UserDefaults,
        credentials: InMemoryProviderCredentialStore,
        catalog: any ProviderCatalogProviding = FakeProviderCatalog(result: .success([]))
    ) -> SettingsModel {
        SettingsModel(
            store: UserDefaultsSettingsStore(defaults: defaults),
            permissions: PermissionCenter(probe: FakePermissionProbe(statuses: [:])),
            logs: LogBuffer(),
            catalog: catalog,
            credentials: credentials
        )
    }

    private func suite() throws -> (UserDefaults, String) {
        let name = "LingoBarTests.Provider.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return (defaults, name)
    }

    @Test("provider selection, model and default persist without secrets")
    func persistence() throws {
        let (defaults, name) = try suite()
        defer { defaults.removePersistentDomain(forName: name) }
        let credentials = InMemoryProviderCredentialStore()
        let model = makeModel(defaults: defaults, credentials: credentials)
        model.update(\.providerConfigurations, ProviderPresets.firstRun())

        model.setProviderEnabled("alibaba", true)
        model.setProviderModel("alibaba", model: "qwen3.8-flash", apiFormat: .openAI)
        model.setDefaultProviderID("alibaba")

        let reloaded = makeModel(defaults: defaults, credentials: credentials)
        let alibaba = try #require(reloaded.provider(id: "alibaba"))
        #expect(alibaba.isEnabled)
        #expect(alibaba.model == "qwen3.8-flash")
        #expect(alibaba.options["apiFormat"] == "openai")
        #expect(reloaded.settings.defaultProviderID == "alibaba")
        #expect(reloaded.settings.providerConfigurations.allSatisfy { $0.options["apiKey"] == nil })
    }

    @Test("model id, display name and endpoint metadata persist separately")
    func modelIdentityPersistence() throws {
        let (defaults, name) = try suite()
        defer { defaults.removePersistentDomain(forName: name) }
        let credentials = InMemoryProviderCredentialStore()
        let model = makeModel(defaults: defaults, credentials: credentials)
        model.update(\.providerConfigurations, ProviderPresets.firstRun())
        model.setProviderModel(
            "commandcode",
            model: "deepseek/deepseek-v4.1-flash",
            displayName: "DeepSeek V4.1 Flash (latest)",
            apiFormat: .openAI,
            supportedEndpoints: ["/chat/completions", "/responses", "/messages"]
        )

        let reloaded = makeModel(defaults: defaults, credentials: credentials)
        let provider = try #require(reloaded.provider(id: "commandcode"))
        #expect(provider.model == "deepseek/deepseek-v4.1-flash")
        #expect(provider.options["modelDisplayName"] == "DeepSeek V4.1 Flash (latest)")
        #expect(provider.options["apiFormat"] == "openai")
        #expect(provider.options["supportedEndpoints"] == "/chat/completions,/responses,/messages")

        reloaded.setProviderModel("commandcode", model: "manual-model")
        let manual = try #require(reloaded.provider(id: "commandcode"))
        #expect(manual.model == "manual-model")
        #expect(manual.options["modelDisplayName"] == nil)
    }

    @Test("catalog refresh repairs a legacy display-name model selection")
    func refreshRepairsLegacySelection() async throws {
        let (defaults, name) = try suite()
        defer { defaults.removePersistentDomain(forName: name) }
        let catalog = FakeProviderCatalog(result: .success([
            ProviderModelDescriptor(
                id: "deepseek/deepseek-v4.1-flash",
                displayName: "DeepSeek V4.1 Flash (latest)",
                apiFormat: .openAI,
                supportedEndpoints: ["/chat/completions", "/responses", "/messages"]
            )
        ]))
        let model = makeModel(
            defaults: defaults,
            credentials: InMemoryProviderCredentialStore(),
            catalog: catalog
        )
        model.update(\.providerConfigurations, ProviderPresets.firstRun())
        model.setProviderModel(
            "commandcode",
            model: "DeepSeek V4.1 Flash (latest)\n\nDeepSeek V4.1 Flash (latest)"
        )

        await model.refreshModels(for: "commandcode")

        let repaired = try #require(model.provider(id: "commandcode"))
        #expect(repaired.model == "deepseek/deepseek-v4.1-flash")
        #expect(repaired.options["modelDisplayName"] == "DeepSeek V4.1 Flash (latest)")
        #expect(model.status(for: "commandcode")?.contains("restored API model ID") == true)
    }

    @Test("disabling the default provider clears the default")
    func disablingDefault() throws {
        let (defaults, name) = try suite()
        defer { defaults.removePersistentDomain(forName: name) }
        let model = makeModel(defaults: defaults, credentials: InMemoryProviderCredentialStore())
        model.update(\.providerConfigurations, ProviderPresets.firstRun())
        model.setProviderEnabled("alibaba", true)
        model.setDefaultProviderID("alibaba")
        model.setProviderEnabled("alibaba", false)
        #expect(model.settings.defaultProviderID == nil)
    }

    @Test("API key is written only to the injected credential store")
    func apiKeyLifecycle() throws {
        let (defaults, name) = try suite()
        defer { defaults.removePersistentDomain(forName: name) }
        let credentials = InMemoryProviderCredentialStore()
        let model = makeModel(defaults: defaults, credentials: credentials)
        model.update(\.providerConfigurations, ProviderPresets.firstRun())

        model.apiKeyDrafts["alibaba"] = "  synthetic-key  "
        model.saveAPIKey("alibaba")
        #expect(try credentials.apiKey(for: "alibaba") == "synthetic-key")
        #expect(model.hasAPIKey(for: "alibaba"))
        #expect(model.apiKeyDrafts["alibaba"] == "")
        #expect(model.status(for: "alibaba") == "API key saved in Keychain.")

        model.removeAPIKey("alibaba")
        #expect(try credentials.apiKey(for: "alibaba") == nil)
        #expect(!model.hasAPIKey(for: "alibaba"))
    }

    @Test("model refresh and connection test use the catalog")
    func catalogCalls() async throws {
        let (defaults, name) = try suite()
        defer { defaults.removePersistentDomain(forName: name) }
        let catalog = FakeProviderCatalog(result: .success([
            ProviderModelDescriptor(id: "qwen3.8-flash", displayName: "Qwen", apiFormat: .openAI)
        ]))
        let model = makeModel(
            defaults: defaults,
            credentials: InMemoryProviderCredentialStore(),
            catalog: catalog
        )
        model.update(\.providerConfigurations, ProviderPresets.firstRun())
        model.setProviderEnabled("alibaba", true)

        await model.refreshModels(for: "alibaba")
        #expect(model.providerModels["alibaba"]?.map(\.id) == ["qwen3.8-flash"])
        #expect(model.status(for: "alibaba") == "1 models available.")

        await model.testConnection(for: "alibaba")
        #expect(model.status(for: "alibaba") == "Connected — 1 models available.")
        #expect(catalog.requestedIDs == ["alibaba", "alibaba"])
    }

    @Test("catalog failure is surfaced without a key or body")
    func catalogFailure() async throws {
        let (defaults, name) = try suite()
        defer { defaults.removePersistentDomain(forName: name) }
        let catalog = FakeProviderCatalog(result: .failure(ProviderCatalogError.unauthorized))
        let model = makeModel(
            defaults: defaults,
            credentials: InMemoryProviderCredentialStore(),
            catalog: catalog
        )
        model.update(\.providerConfigurations, ProviderPresets.firstRun())
        await model.testConnection(for: "alibaba")
        #expect(model.status(for: "alibaba") == "The provider rejected the API key.")
    }

    @Test("endpoint editor rejects remote HTTP and credential query strings")
    func endpointValidation() throws {
        let (defaults, name) = try suite()
        defer { defaults.removePersistentDomain(forName: name) }
        let model = makeModel(defaults: defaults, credentials: InMemoryProviderCredentialStore())
        model.update(\.providerConfigurations, ProviderPresets.firstRun())
        let original = model.provider(id: "alibaba")?.baseURL

        model.setProviderBaseURL("alibaba", value: "http://example.com/v1")
        #expect(model.provider(id: "alibaba")?.baseURL == original)
        #expect(model.status(for: "alibaba")?.contains("https") == true)

        model.setProviderBaseURL("alibaba", value: "https://example.com/v1?api_key=secret")
        #expect(model.provider(id: "alibaba")?.baseURL == original)
    }

    @Test("Alibaba region and workspace update the endpoint together")
    func alibabaRegion() throws {
        let (defaults, name) = try suite()
        defer { defaults.removePersistentDomain(forName: name) }
        let model = makeModel(defaults: defaults, credentials: InMemoryProviderCredentialStore())
        model.update(\.providerConfigurations, ProviderPresets.firstRun())
        model.applyAlibabaRegion(providerID: "alibaba", region: .beijing, workspaceID: "ws123")

        let provider = try #require(model.provider(id: "alibaba"))
        #expect(provider.baseURL?.host == "ws123.cn-beijing.maas.aliyuncs.com")
        #expect(model.alibabaRegion(for: provider) == .beijing)
        #expect(model.workspaceID(for: provider) == "ws123")
    }

    @Test("draft keys never enter persisted settings or descriptions")
    func draftKeyPrivacy() throws {
        let (defaults, name) = try suite()
        defer { defaults.removePersistentDomain(forName: name) }
        let model = makeModel(defaults: defaults, credentials: InMemoryProviderCredentialStore())
        model.update(\.providerConfigurations, ProviderPresets.firstRun())
        model.apiKeyDrafts["alibaba"] = "synthetic-private-key"
        model.toggleAPIKeyVisibility("alibaba")

        #expect(model.isAPIKeyVisible("alibaba"))
        #expect(!String(describing: model.settings).contains("synthetic-private-key"))
        let data = try JSONEncoder().encode(model.settings)
        #expect(!String(decoding: data, as: UTF8.self).contains("synthetic-private-key"))
    }

    @Test("the two providers enable independently")
    func independentEnablement() throws {
        let (defaults, name) = try suite()
        defer { defaults.removePersistentDomain(forName: name) }
        let model = makeModel(defaults: defaults, credentials: InMemoryProviderCredentialStore())
        model.update(\.providerConfigurations, ProviderPresets.firstRun())
        model.setProviderEnabled("alibaba", true)
        #expect(model.provider(id: "alibaba")?.isEnabled == true)
        #expect(model.provider(id: "commandcode")?.isEnabled == false)
        model.setProviderEnabled("commandcode", true)
        model.setProviderEnabled("alibaba", false)
        #expect(model.provider(id: "alibaba")?.isEnabled == false)
        #expect(model.provider(id: "commandcode")?.isEnabled == true)
    }
}
