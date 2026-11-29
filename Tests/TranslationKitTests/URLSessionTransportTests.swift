import CoreKit
import Foundation
import Testing
@testable import TranslationKit

private struct StubURLProtocolResult: Sendable {
    var statusCode: Int = 200
    var headers: [String: String] = [:]
    var body: Data = Data()
    var chunks: [Data]? = nil
    var error: URLError? = nil
}

private final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var result = StubURLProtocolResult()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let result = Self.result
        if let error = result.error {
            client?.urlProtocol(self, didFailWithError: error)
            return
        }
        guard let url = request.url,
              let response = HTTPURLResponse(
                url: url,
                statusCode: result.statusCode,
                httpVersion: "HTTP/1.1",
                headerFields: result.headers
              ) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if let chunks = result.chunks {
            for chunk in chunks {
                client?.urlProtocol(self, didLoad: chunk)
            }
        } else if !result.body.isEmpty {
            client?.urlProtocol(self, didLoad: result.body)
        }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@Suite("URLSession transport", .serialized)
struct URLSessionTransportTests {
    private func makeTransport(maximumResponseBytes: Int = 1024 * 1024) -> URLSessionTransport {
        let configuration = URLSessionTransport.ephemeralConfiguration()
        configuration.protocolClasses = [StubURLProtocol.self]
        return URLSessionTransport(
            session: URLSession(configuration: configuration),
            maximumResponseBytes: maximumResponseBytes
        )
    }

    @Test("returns status, headers and body")
    func success() async throws {
        StubURLProtocol.result = StubURLProtocolResult(
            statusCode: 200,
            headers: ["Content-Type": "application/json"],
            body: Data("{}".utf8)
        )
        let response = try await makeTransport().send(
            HTTPRequest(url: URL(string: "https://stub.local/v1/chat/completions")!)
        )
        #expect(response.statusCode == 200)
        #expect(response.header("content-type") == "application/json")
        #expect(response.body == Data("{}".utf8))
    }

    @Test("passes 401 through without throwing")
    func unauthorizedStatus() async throws {
        StubURLProtocol.result = StubURLProtocolResult(statusCode: 401)
        let response = try await makeTransport().send(
            HTTPRequest(url: URL(string: "https://stub.local/v1/chat/completions")!)
        )
        #expect(response.statusCode == 401)
    }

    @Test("enforces maximum response size")
    func tooLarge() async {
        StubURLProtocol.result = StubURLProtocolResult(body: Data(repeating: 0x41, count: 64))
        do {
            _ = try await makeTransport(maximumResponseBytes: 8).send(
                HTTPRequest(url: URL(string: "https://stub.local/v1/chat/completions")!)
            )
            Issue.record("expected size error")
        } catch let error as HTTPTransportError {
            #expect(error == .responseTooLarge)
        } catch {
            Issue.record("unexpected error")
        }
    }

    @Test("streams chunked body")
    func stream() async throws {
        StubURLProtocol.result = StubURLProtocolResult(
            statusCode: 200,
            chunks: [Data("data: one\n\n".utf8), Data("data: two\n\n".utf8)]
        )
        let stream = makeTransport().stream(
            HTTPRequest(url: URL(string: "https://stub.local/v1/chat/completions")!)
        )
        var status: Int?
        var body = Data()
        for try await event in stream {
            switch event {
            case let .response(code, _): status = code
            case let .body(data): body.append(data)
            }
        }
        #expect(status == 200)
        #expect(String(decoding: body, as: UTF8.self) == "data: one\n\ndata: two\n\n")
    }

    @Test("network error is mapped")
    func networkError() async {
        StubURLProtocol.result = StubURLProtocolResult(error: URLError(.cannotConnectToHost))
        do {
            _ = try await makeTransport().send(
                HTTPRequest(url: URL(string: "https://stub.local/v1/chat/completions")!)
            )
            Issue.record("expected connection error")
        } catch let error as HTTPTransportError {
            #expect(error == .connection(L10n.serverUnavailable))
        } catch {
            Issue.record("unexpected error")
        }
    }
}