import CoreKit
import Foundation
@testable import TranslationKit

struct StubResponse: Sendable {
    var statusCode: Int = 200
    var headers: [String: String] = [:]
    var body: Data = Data()
    var streamChunks: [Data]? = nil
    var error: HTTPTransportError? = nil
    var throwBeforeResponse: Bool = false
}

final class StubHTTPTransport: HTTPTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var responses: [StubResponse] = []
    private var recordedRequests: [HTTPRequest] = []

    init(responses: [StubResponse] = []) {
        self.responses = responses
    }

    func enqueue(_ response: StubResponse) {
        lock.lock()
        defer { lock.unlock() }
        responses.append(response)
    }

    var requests: [HTTPRequest] {
        lock.lock()
        defer { lock.unlock() }
        return recordedRequests
    }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        let response = try pop(request)
        if let error = response.error { throw error }
        return HTTPResponse(
            statusCode: response.statusCode,
            headers: response.headers,
            body: response.body
        )
    }

    func stream(_ request: HTTPRequest) -> AsyncThrowingStream<HTTPStreamEvent, Error> {
        let response: StubResponse
        do {
            response = try pop(request)
        } catch {
            return AsyncThrowingStream { $0.finish(throwing: error) }
        }

        return AsyncThrowingStream { continuation in
            if let error = response.error {
                if !response.throwBeforeResponse {
                    continuation.yield(.response(
                        statusCode: response.statusCode,
                        headers: response.headers
                    ))
                }
                continuation.finish(throwing: error)
                return
            }
            continuation.yield(.response(
                statusCode: response.statusCode,
                headers: response.headers
            ))
            let chunks = response.streamChunks ?? (response.body.isEmpty ? [] : [response.body])
            for chunk in chunks {
                continuation.yield(.body(chunk))
            }
            continuation.finish()
        }
    }

    private func pop(_ request: HTTPRequest) throws -> StubResponse {
        lock.lock()
        defer { lock.unlock() }
        recordedRequests.append(request)
        guard !responses.isEmpty else {
            throw HTTPTransportError.connection("no stub response")
        }
        return responses.removeFirst()
    }
}

final class SpyCredentialStore: ProviderCredentialStore, @unchecked Sendable {
    private let lock = NSLock()
    private let key: String?
    private let throwsError: Bool
    private var readCount = 0

    init(key: String?, throwsError: Bool = false) {
        self.key = key
        self.throwsError = throwsError
    }

    var reads: Int {
        lock.lock()
        defer { lock.unlock() }
        return readCount
    }

    func apiKey(for providerID: String) throws -> String? {
        lock.lock()
        readCount += 1
        lock.unlock()
        if throwsError { throw KeychainError.osStatus(-1) }
        return key
    }
}

enum Fixtures {
    static let target = Locale.Language(identifier: "zh-Hans")
    static let source = Locale.Language(identifier: "en")

    static func request(text: String = "Hello world") -> TranslationRequest {
        TranslationRequest(text: text, source: source, target: target)
    }

    static func config(
        id: String = "openai-compatible",
        baseURL: URL? = URL(string: "https://example.com/v1")!,
        model: String? = "test-model",
        kind: ProviderKind = .translation,
        enabled: Bool = true,
        options: [String: String] = [:]
    ) -> ProviderConfig {
        ProviderConfig(
            id: id,
            kind: kind,
            name: "Test",
            baseURL: baseURL,
            model: model,
            options: options,
            isEnabled: enabled
        )
    }

    static func completionJSON(
        text: String = "你好",
        usage: (Int, Int)? = (12, 3)
    ) -> Data {
        var object: [String: Any] = [
            "choices": [
                ["message": ["role": "assistant", "content": text]]
            ]
        ]
        if let usage {
            object["usage"] = [
                "prompt_tokens": usage.0,
                "completion_tokens": usage.1
            ]
        }
        return try! JSONSerialization.data(withJSONObject: object)
    }

    static func sseData(
        chunks: [String],
        done: Bool = true,
        crlf: Bool = false
    ) -> Data {
        var output = ""
        let newline = crlf ? "\r\n" : "\n"
        for chunk in chunks {
            let object: [String: Any] = [
                "choices": [
                    ["delta": ["content": chunk]]
                ]
            ]
            let json = String(data: try! JSONSerialization.data(withJSONObject: object), encoding: .utf8)!
            output += "data: \(json)\(newline)\(newline)"
        }
        if done {
            output += "data: [DONE]\(newline)\(newline)"
        }
        return Data(output.utf8)
    }
}