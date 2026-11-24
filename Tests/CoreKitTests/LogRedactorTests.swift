import Foundation
import Testing
import CoreKit

@Test func redactsSyntheticAPIKey() {
    let secret = "sk-synthetic1234567890"
    let output = LogRedactor.redact("request failed: api_key=\(secret)")
    #expect(!output.contains(secret))
    #expect(output.contains("[REDACTED]"))
}

@Test func redactsBearerToken() {
    let secret = "synthetic.bearer-token_123"
    let output = LogRedactor.redact("Authorization: Bearer \(secret)")
    #expect(!output.contains(secret))
    #expect(output.contains("[REDACTED]"))
}

@Test func redactsCookieAndAuthorizationHeaders() {
    let cookie = "synthetic-cookie-value"
    let token = "synthetic-auth-value"
    let output = LogRedactor.redact(
        "Cookie: session=\(cookie)\nAuthorization: \(token)"
    )
    #expect(!output.contains(cookie))
    #expect(!output.contains(token))
}

@Test func redactsSensitiveURLQueryParameters() {
    let output = LogRedactor.redact(
        "https://example.invalid/v1?key=url-secret&token=url-token&api_key=url-api&access_token=url-access&q=keep"
    )
    #expect(!output.contains("url-secret"))
    #expect(!output.contains("url-token"))
    #expect(!output.contains("url-api"))
    #expect(!output.contains("url-access"))
    #expect(output.contains("q=keep"))
}

@Test func leavesOrdinaryDiagnosticTextAlone() {
    let message = "translation completed in 12 ms"
    #expect(LogRedactor.redact(message) == message)
}

@Test func descriptionsDoNotContainSourceOrTranslationText() {
    let source = "SYNTHETIC_SOURCE_SENTENCE"
    let translation = "SYNTHETIC_RESULT_SENTENCE"

    let request = TranslationRequest(
        text: source,
        target: Locale.Language(identifier: "zh-Hans")
    )
    let result = TranslationResult(providerID: "mock", text: translation)
    let item = HistoryItem(sourceText: source, resultText: translation)

    #expect(!request.description.contains(source))
    #expect(!result.description.contains(translation))
    #expect(!item.description.contains(source))
    #expect(!item.description.contains(translation))
}