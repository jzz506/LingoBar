import CoreKit
import Foundation

public struct HTTPRequest: Sendable, Equatable {
    public var url: URL
    public var method: String
    public var headers: [String: String]
    public var body: Data?
    public var timeout: TimeInterval

    public init(
        url: URL,
        method: String = "POST",
        headers: [String: String] = [:],
        body: Data? = nil,
        timeout: TimeInterval = 30
    ) {
        self.url = url
        self.method = method
        self.headers = headers
        self.body = body
        self.timeout = timeout
    }
}

public struct HTTPResponse: Sendable, Equatable {
    public let statusCode: Int
    public let headers: [String: String]
    public let body: Data

    public init(statusCode: Int, headers: [String: String], body: Data) {
        self.statusCode = statusCode
        self.headers = headers
        self.body = body
    }

    public func header(_ name: String) -> String? {
        headers.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
    }
}

public enum HTTPStreamEvent: Sendable, Equatable {
    case response(statusCode: Int, headers: [String: String])
    case body(Data)
}

public enum HTTPTransportError: Error, Equatable, Sendable {
    case invalidResponse
    case timeout
    case cancelled
    case connection(String)
    case responseTooLarge
    case redirectRejected
}

extension HTTPTransportError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "The server returned an invalid HTTP response."
        case .timeout:
            return "The network request timed out."
        case .cancelled:
            return "The network request was cancelled."
        case let .connection(reason):
            return "Network connection failed: \(reason)"
        case .responseTooLarge:
            return "The network response exceeded the size limit."
        case .redirectRejected:
            return "A cross-origin redirect was rejected."
        }
    }
}

public protocol HTTPTransport: Sendable {
    func send(_ request: HTTPRequest) async throws -> HTTPResponse
    func stream(_ request: HTTPRequest) -> AsyncThrowingStream<HTTPStreamEvent, Error>
}

/// Ephemeral URLSession transport. Responses are never cached to disk, cookies
/// are disabled, and cross-origin redirects are rejected before Authorization
/// headers can be forwarded.
public struct URLSessionTransport: HTTPTransport, @unchecked Sendable {
    public static let defaultMaximumResponseBytes = 8 * 1024 * 1024

    private let session: URLSession
    private let maximumResponseBytes: Int

    public init(
        configuration: URLSessionConfiguration = URLSessionTransport.ephemeralConfiguration(),
        maximumResponseBytes: Int = URLSessionTransport.defaultMaximumResponseBytes
    ) {
        self.session = URLSession(
            configuration: configuration,
            delegate: RedirectGuard(),
            delegateQueue: nil
        )
        self.maximumResponseBytes = maximumResponseBytes
    }

    /// Injection point for URLProtocol-based contract tests.
    public init(
        session: URLSession,
        maximumResponseBytes: Int = URLSessionTransport.defaultMaximumResponseBytes
    ) {
        self.session = session
        self.maximumResponseBytes = maximumResponseBytes
    }

    public static func ephemeralConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 60
        return configuration
    }

    public func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        var urlRequest = URLRequest(url: request.url)
        urlRequest.httpMethod = request.method
        urlRequest.httpBody = request.body
        urlRequest.timeoutInterval = request.timeout
        for (name, value) in request.headers {
            urlRequest.setValue(value, forHTTPHeaderField: name)
        }

        do {
            let (data, response) = try await session.data(for: urlRequest)
            guard let http = response as? HTTPURLResponse else {
                throw HTTPTransportError.invalidResponse
            }
            guard data.count <= maximumResponseBytes else {
                throw HTTPTransportError.responseTooLarge
            }
            return HTTPResponse(
                statusCode: http.statusCode,
                headers: headers(from: http),
                body: data
            )
        } catch let error as HTTPTransportError {
            throw error
        } catch {
            throw Self.map(error)
        }
    }

    public func stream(_ request: HTTPRequest) -> AsyncThrowingStream<HTTPStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            var urlRequest = URLRequest(url: request.url)
            urlRequest.httpMethod = request.method
            urlRequest.httpBody = request.body
            urlRequest.timeoutInterval = request.timeout
            for (name, value) in request.headers {
                urlRequest.setValue(value, forHTTPHeaderField: name)
            }

            let task = Task {
                do {
                    let (bytes, response) = try await session.bytes(for: urlRequest)
                    guard let http = response as? HTTPURLResponse else {
                        throw HTTPTransportError.invalidResponse
                    }
                    continuation.yield(.response(
                        statusCode: http.statusCode,
                        headers: headers(from: http)
                    ))

                    var buffer = Data()
                    buffer.reserveCapacity(512)
                    var total = 0
                    for try await byte in bytes {
                        try Task.checkCancellation()
                        total += 1
                        guard total <= maximumResponseBytes else {
                            throw HTTPTransportError.responseTooLarge
                        }
                        buffer.append(byte)
                        if buffer.count >= 128 {
                            continuation.yield(.body(buffer))
                            buffer.removeAll(keepingCapacity: true)
                        }
                    }
                    if !buffer.isEmpty {
                        continuation.yield(.body(buffer))
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish(throwing: HTTPTransportError.cancelled)
                } catch let error as HTTPTransportError {
                    continuation.finish(throwing: error)
                } catch {
                    continuation.finish(throwing: Self.map(error))
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    private static func map(_ error: Error) -> HTTPTransportError {
        guard let urlError = error as? URLError else {
            return .connection("unknown network error")
        }
        switch urlError.code {
        case .timedOut:
            return .timeout
        case .cancelled:
            return .cancelled
        case .cannotFindHost, .cannotConnectToHost, .networkConnectionLost,
             .notConnectedToInternet, .dnsLookupFailed:
            return .connection(L10n.serverUnavailable)
        case .secureConnectionFailed, .serverCertificateUntrusted,
             .serverCertificateHasBadDate, .serverCertificateNotYetValid:
            return .connection("TLS validation failed")
        case .httpTooManyRedirects:
            return .redirectRejected
        default:
            return .connection("network error")
        }
    }

    private func headers(from response: HTTPURLResponse) -> [String: String] {
        var result: [String: String] = [:]
        for (key, value) in response.allHeaderFields {
            guard let key = key as? String, let value = value as? String else { continue }
            result[key] = value
        }
        return result
    }
}

/// Rejects a redirect when scheme, host or effective port changes.
private final class RedirectGuard: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard let original = task.originalRequest?.url,
              let target = request.url,
              RedirectPolicy.allows(from: original, to: target) else {
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }
}

enum RedirectPolicy {
    static func allows(from lhs: URL, to rhs: URL) -> Bool {
        guard lhs.scheme?.lowercased() == rhs.scheme?.lowercased(),
              lhs.host?.lowercased() == rhs.host?.lowercased() else {
            return false
        }
        return effectivePort(lhs) == effectivePort(rhs)
    }

    private static func effectivePort(_ url: URL) -> Int? {
        if let port = url.port { return port }
        switch url.scheme?.lowercased() {
        case "https": return 443
        case "http": return 80
        default: return nil
        }
    }
}