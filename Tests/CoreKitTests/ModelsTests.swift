import Foundation
import Testing
import CoreKit

private let english = Locale.Language(identifier: "en")
private let simplifiedChinese = Locale.Language(identifier: "zh-Hans")

@Test func translationRequestDefaultsAndRoundTrip() throws {
    let request = TranslationRequest(
        text: "A synthetic source sentence.",
        target: simplifiedChinese
    )

    #expect(request.source == nil)
    #expect(request.format == .plain)
    #expect(request.prompt == nil)
    #expect(!request.description.contains("synthetic source sentence"))

    let data = try JSONEncoder().encode(request)
    let decoded = try JSONDecoder().decode(TranslationRequest.self, from: data)
    #expect(decoded == request)
}

@Test func translationResultDefaultsAndRoundTrip() throws {
    let result = TranslationResult(
        providerID: "mock",
        text: "A synthetic translated sentence.",
        detectedSource: english,
        usage: Usage(inputTokens: 12, outputTokens: 8)
    )

    #expect(result.isStreaming == false)
    #expect(result.usage?.totalTokens == 20)
    #expect(!result.description.contains("synthetic translated sentence"))

    let data = try JSONEncoder().encode(result)
    let decoded = try JSONDecoder().decode(TranslationResult.self, from: data)
    #expect(decoded == result)
}

@Test func providerConfigRoundTripAndDescription() throws {
    let config = ProviderConfig(
        id: "mock",
        kind: .translation,
        name: "Mock",
        baseURL: URL(string: "https://example.invalid/v1?key=synthetic-secret"),
        model: "mock-model",
        options: ["temperature": "0"],
        isEnabled: true,
        sortOrder: 2
    )

    #expect(config.apiKeyAccount == "provider:mock:apiKey")
    #expect(!config.description.contains("synthetic-secret"))
    #expect(!config.description.contains("example.invalid"))

    let data = try JSONEncoder().encode(config)
    let decoded = try JSONDecoder().decode(ProviderConfig.self, from: data)
    #expect(decoded == config)
}

@Test func appSettingsDefaultsAndMissingFields() throws {
    let defaults = AppSettings.defaults
    #expect(defaults.sourceLanguage == nil)
    #expect(defaults.targetLanguage == simplifiedChinese)
    #expect(defaults.historyEnabled == false)
    #expect(defaults.clipboardFallbackEnabled == false)
    #expect(defaults.ocrAutoCopyEnabled == true)

    let data = Data(#"{"historyEnabled":true}"#.utf8)
    let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
    #expect(decoded.historyEnabled)
    #expect(decoded.clipboardFallbackEnabled == false)
    #expect(decoded.ocrAutoCopyEnabled == true)
    #expect(decoded.sourceLanguage == nil)
    #expect(decoded.targetLanguage == simplifiedChinese)
}

@Test func appSettingsRoundTrip() throws {
    let settings = AppSettings(
        sourceLanguage: english,
        targetLanguage: simplifiedChinese,
        historyEnabled: true,
        clipboardFallbackEnabled: true,
        ocrAutoCopyEnabled: false
    )

    let data = try JSONEncoder().encode(settings)
    let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
    #expect(decoded == settings)
}

@Test func historyItemRoundTripAndDescription() throws {
    let item = HistoryItem(
        kind: .translation,
        sourceText: "SECRET_SOURCE_TEXT",
        resultText: "SECRET_RESULT_TEXT",
        sourceLanguage: english,
        targetLanguage: simplifiedChinese,
        providerID: "mock",
        metadata: ["latency_ms": "12"]
    )

    #expect(!item.description.contains("SECRET_SOURCE_TEXT"))
    #expect(!item.description.contains("SECRET_RESULT_TEXT"))
    #expect(item.id.isEmpty == false)

    let data = try JSONEncoder().encode(item)
    let decoded = try JSONDecoder().decode(HistoryItem.self, from: data)
    #expect(decoded == item)
}