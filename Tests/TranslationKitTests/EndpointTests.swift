import Foundation
import Testing
@testable import TranslationKit

@Suite("Endpoint and redirect policy")
struct EndpointTests {
    @Test("normalizes common base URL shapes")
    func baseURLShapes() throws {
        let cases: [(String, String)] = [
            ("https://example.com", "https://example.com/v1/chat/completions"),
            ("https://example.com/", "https://example.com/v1/chat/completions"),
            ("https://example.com/v1", "https://example.com/v1/chat/completions"),
            ("https://example.com/v1/", "https://example.com/v1/chat/completions"),
            ("https://example.com/api", "https://example.com/api/v1/chat/completions"),
            ("https://example.com/v2", "https://example.com/v2/chat/completions"),
            (
                "https://example.com/v1/chat/completions",
                "https://example.com/v1/chat/completions"
            )
        ]
        for (input, expected) in cases {
            let url = try EndpointBuilder.chatCompletionsURL(baseURL: URL(string: input)!)
            #expect(url.absoluteString == expected)
        }
    }

    @Test("accepts loopback HTTP and rejects remote plaintext")
    func plaintextPolicy() throws {
        _ = try EndpointBuilder.chatCompletionsURL(
            baseURL: URL(string: "http://127.0.0.1:11434/v1")!
        )
        do {
            _ = try EndpointBuilder.chatCompletionsURL(
                baseURL: URL(string: "http://example.com/v1")!
            )
            Issue.record("expected insecure endpoint rejection")
        } catch let error as ProviderError {
            #expect(error == .insecureEndpoint)
        } catch {
            Issue.record("unexpected error")
        }
    }

    @Test("rejects dangerous schemes, userinfo and query credentials")
    func rejectedEndpoints() {
        let invalid = [
            "file:///tmp/secret",
            "javascript:alert(1)",
            "https://user:pass@example.com/v1",
            "https://example.com/v1?api_key=secret",
            "https://example.com/v1?token=secret"
        ]
        for raw in invalid {
            #expect(throws: (any Error).self) {
                _ = try EndpointBuilder.chatCompletionsURL(baseURL: URL(string: raw)!)
            }
        }
    }

    @Test("redirects stay on the same scheme, host and effective port")
    func redirectPolicy() {
        let base = URL(string: "https://api.example.com/v1/chat")!
        #expect(RedirectPolicy.allows(from: base, to: URL(string: "https://api.example.com/v2")!))
        #expect(RedirectPolicy.allows(from: base, to: URL(string: "https://api.example.com:443/v2")!))
        #expect(!RedirectPolicy.allows(from: base, to: URL(string: "https://evil.example.com/v2")!))
        #expect(!RedirectPolicy.allows(from: base, to: URL(string: "http://api.example.com/v2")!))
        #expect(!RedirectPolicy.allows(from: base, to: URL(string: "https://api.example.com:8443/v2")!))
    }
}