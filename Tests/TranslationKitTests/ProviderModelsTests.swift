import CoreKit
import Foundation
import Testing
@testable import TranslationKit

@Suite("Provider models and catalogs")
struct ProviderModelsTests {
    @Test("format labels and catalog error messages are stable")
    func labelsAndErrors() {
        #expect(ProviderAPIFormat.automatic.displayName == "Automatic")
        #expect(ProviderAPIFormat.openAI.displayName == "OpenAI Chat Completions")
        #expect(ProviderAPIFormat.anthropic.displayName == "Anthropic Messages")
        #expect(ProviderCatalogError.missingCredential.localizedDescription.contains("API key"))
        #expect(ProviderCatalogError.unauthorized.localizedDescription.contains("rejected"))
        #expect(ProviderCatalogError.rateLimited.localizedDescription.contains("rate limit"))
        #expect(ProviderCatalogError.server(503).localizedDescription.contains("503"))
        #expect(ProviderCatalogError.decoding("bad").localizedDescription == "bad")
        #expect(ProviderCatalogError.connection("down").localizedDescription == "down")
        #expect(ProviderCatalogError.emptyCatalog.localizedDescription.contains("no models"))
    }

    @Test("catalog HTTP status mapping is typed")
    func statusMapping() throws {
        try ProviderCatalogSupport.checkStatus(200, headers: [:])
        #expect(throws: ProviderCatalogError.self) { try ProviderCatalogSupport.checkStatus(401, headers: [:]) }
        #expect(throws: ProviderCatalogError.self) { try ProviderCatalogSupport.checkStatus(403, headers: [:]) }
        #expect(throws: ProviderCatalogError.self) { try ProviderCatalogSupport.checkStatus(429, headers: [:]) }
        #expect(throws: ProviderCatalogError.self) { try ProviderCatalogSupport.checkStatus(500, headers: [:]) }
        #expect(throws: ProviderCatalogError.self) { try ProviderCatalogSupport.checkStatus(418, headers: [:]) }
    }

    @Test("credential helper never returns a blank key")
    func credentialHelper() throws {
        let store = InMemoryProviderCredentialStore()
        let config = ProviderConfig(id: "alibaba", name: "Alibaba", model: "qwen3.8-flash")
        #expect(throws: ProviderCatalogError.self) {
            _ = try ProviderCatalogSupport.credential(for: config, store: store)
        }
        try store.setAPIKey("  ", for: config.id)
        #expect(throws: ProviderCatalogError.self) {
            _ = try ProviderCatalogSupport.credential(for: config, store: store)
        }
        try store.setAPIKey(" key ", for: config.id)
        #expect(try ProviderCatalogSupport.credential(for: config, store: store) == "key")
    }

    @Test("catalog dispatch rejects unknown provider types")
    func unknownCatalogType() async {
        let service = DefaultProviderCatalogService(
            transport: StubHTTPTransport(),
            credentialStore: InMemoryProviderCredentialStore()
        )
        let config = ProviderConfig(id: "custom", name: "Custom", model: "m", options: ["providerType": "custom"])
        do {
            _ = try await service.listModels(configuration: config)
            Issue.record("expected invalid configuration")
        } catch let error as ProviderCatalogError {
            #expect(error.localizedDescription.contains("no model catalog"))
        } catch {
            Issue.record("unexpected error: \(error)")
        }
    }

    @Test("Alibaba regional endpoints follow the documented hosts")
    func alibabaRegions() throws {
        let singapore = try #require(AlibabaModelStudioRegion.singapore.baseURL(workspaceID: "ws"))
        #expect(singapore.host == "ws.ap-southeast-1.maas.aliyuncs.com")
        let beijing = try #require(AlibabaModelStudioRegion.beijing.baseURL(workspaceID: nil))
        #expect(beijing.host == "dashscope.aliyuncs.com")
        #expect(AlibabaModelStudioRegion.virginia.baseURL(workspaceID: nil)?.host == "dashscope-us.aliyuncs.com")
        #expect(AlibabaModelStudioRegion.hongKong.baseURL(workspaceID: nil)?.host == "cn-hongkong.dashscope.aliyuncs.com")
        #expect(AlibabaModelStudioRegion.japan.baseURL(workspaceID: nil) == nil)
        #expect(AlibabaModelStudioRegion.japan.baseURL(workspaceID: "ws")?.host == "ws.ap-northeast-1.maas.aliyuncs.com")
    }

    @Test("Alibaba catalog turns a documented envelope into models")
    func alibabaCatalogSuccess() async throws {
        let transport = StubHTTPTransport()
        transport.enqueue(StubResponse(body: Data(#"{"success":true,"output":{"total":2,"models":[{"model":"qwen3.8-flash","name":"Qwen Flash","capabilities":["TG"]},{"model":"vision-only","capabilities":["VG"]}]}}"#.utf8)))
        transport.enqueue(StubResponse(body: Data(#"{"success":true,"output":{"total":2,"models":[]}}"#.utf8)))
        let store = InMemoryProviderCredentialStore()
        try store.setAPIKey("key", for: "alibaba")
        let catalog = AlibabaModelStudioCatalog(transport: transport, credentialStore: store)
        let config = ProviderConfig(id: "alibaba", name: "Alibaba", baseURL: AlibabaModelStudioRegion.singapore.baseURL(workspaceID: "ws"), model: "qwen3.8-flash")
        let models = try await catalog.listModels(configuration: config)
        #expect(models.map(\.id) == ["qwen3.8-flash"])
        #expect(models.first?.displayName == "Qwen Flash")
        #expect(models.first?.apiFormat == .openAI)
        let url = try #require(transport.requests.first?.url)
        #expect(url.path == "/api/v1/models")
        #expect(url.query?.contains("page_no=1") == true)
    }

    @Test("Alibaba catalog rejects missing keys and malformed envelopes")
    func alibabaCatalogFailures() async throws {
        let store = InMemoryProviderCredentialStore()
        let catalog = AlibabaModelStudioCatalog(transport: StubHTTPTransport(), credentialStore: store)
        let config = ProviderConfig(id: "alibaba", name: "Alibaba", baseURL: URL(string: "https://ws.ap-southeast-1.maas.aliyuncs.com/compatible-mode/v1"), model: "m")
        do {
            _ = try await catalog.listModels(configuration: config)
            Issue.record("expected missing credential")
        } catch let error as ProviderCatalogError {
            #expect(error == .missingCredential)
        }

        try store.setAPIKey("key", for: "alibaba")
        let transport = StubHTTPTransport()
        transport.enqueue(StubResponse(body: Data("not-json".utf8)))
        let malformed = AlibabaModelStudioCatalog(transport: transport, credentialStore: store)
        do {
            _ = try await malformed.listModels(configuration: config)
            Issue.record("expected decoding failure")
        } catch let error as ProviderCatalogError {
            #expect(error.localizedDescription.contains("invalid model catalog"))
        }
    }

    @Test("Command Code catalog accepts both data and models arrays")
    func commandCodeCatalogShapes() async throws {
        let store = InMemoryProviderCredentialStore()
        try store.setAPIKey("key", for: "commandcode")
        for body in [
            #"{"data":[{"id":"claude-sonnet-4-6","display_name":"Claude Sonnet"},{"id":"deepseek/deepseek-v4-flash"}]}"#,
            #"{"models":[{"id":"claude-sonnet-4-6","name":"Claude Sonnet"},{"id":"deepseek/deepseek-v4-flash"}]}"#
        ] {
            let transport = StubHTTPTransport()
            transport.enqueue(StubResponse(body: Data(body.utf8)))
            let catalog = CommandCodeModelCatalog(transport: transport, credentialStore: store)
            let config = ProviderConfig(id: "commandcode", name: "Command Code", baseURL: URL(string: "https://api.commandcode.ai/provider/v1"), model: "claude-sonnet-4-6")
            let models = try await catalog.listModels(configuration: config)
            #expect(models.map(\.id) == ["claude-sonnet-4-6", "deepseek/deepseek-v4-flash"])
            #expect(models.first?.apiFormat == .anthropic)
            #expect(models.last?.apiFormat == .openAI)
        }
    }

    @Test("Command Code catalog rejects an empty live catalog")
    func commandCodeEmpty() async throws {
        let store = InMemoryProviderCredentialStore()
        try store.setAPIKey("key", for: "commandcode")
        let transport = StubHTTPTransport()
        transport.enqueue(StubResponse(body: Data(#"{"data":[]}"#.utf8)))
        let catalog = CommandCodeModelCatalog(transport: transport, credentialStore: store)
        let config = ProviderConfig(id: "commandcode", name: "Command Code", baseURL: URL(string: "https://api.commandcode.ai/provider/v1"), model: "m")
        do {
            _ = try await catalog.listModels(configuration: config)
            Issue.record("expected empty catalog")
        } catch let error as ProviderCatalogError {
            #expect(error == .emptyCatalog)
        }
    }
}
