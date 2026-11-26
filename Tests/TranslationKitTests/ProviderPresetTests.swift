import CoreKit
import Foundation
import Testing
@testable import TranslationKit

@Suite("Provider presets")
struct ProviderPresetTests {
    @Test("first run enables only Mock and keeps local presets disabled")
    func firstRunDefaults() {
        let presets = ProviderPresets.firstRun()
        #expect(presets.map(\.id) == ["mock", "ollama", "lmstudio", "alibaba", "commandcode"])
        #expect(presets.filter(\.isEnabled).map(\.id) == ["mock"])
        #expect(presets.first { $0.id == "ollama" }?.baseURL?.absoluteString == "http://localhost:11434/v1")
        #expect(presets.first { $0.id == "lmstudio" }?.baseURL?.absoluteString == "http://localhost:1234/v1")
        #expect(presets.allSatisfy { $0.model == nil })
        #expect(presets.allSatisfy { $0.options["apiKey"] == nil })
    }

    @Test("local presets require an explicit model before enabling")
    func localPresetNeedsModel() throws {
        let registry = ProviderRegistry()
        try registry.register(MockProvider())
        try registry.register(LocalOpenAIProvider(service: .ollama))
        let ollama = try #require(ProviderPresets.firstRun().first { $0.id == "ollama" })
        do {
            try registry.validate(configuration: ollama)
            Issue.record("expected missing model rejection")
        } catch let error as ProviderError {
            #expect(error == .invalidConfiguration("model is required"))
        } catch {
            Issue.record("unexpected error")
        }
    }
}