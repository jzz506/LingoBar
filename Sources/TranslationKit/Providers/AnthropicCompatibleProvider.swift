import CoreKit
import Foundation

/// Anthropic Messages adapter. It is protocol-compatible with Anthropic and
/// with gateways (such as Command Code) that expose the Messages shape.
public struct AnthropicCompatibleProvider: TranslationProvider, @unchecked Sendable {
    public static let defaultBaseURL = URL(string: "https://api.anthropic.com/v1")!

    public enum AuthorizationStyle: Sendable {
        case bearer
        case xAPIKey
    }

    public let descriptor: ProviderDescriptor

    private let defaultBaseURL: URL?
    private let transport: any HTTPTransport
    private let credentialStore: any ProviderCredentialStore
    private let timeout: TimeInterval
    private let authorizationStyle: AuthorizationStyle
    private let requiresCredential: Bool
    private let defaultMaxTokens: Int
    private let diagnostics: ProviderDiagnostics

    public init(
        id: String = "anthropic-compatible",
        displayName: String = "Anthropic-compatible",
        defaultBaseURL: URL? = AnthropicCompatibleProvider.defaultBaseURL,
        transport: any HTTPTransport = URLSessionTransport(),
        credentialStore: any ProviderCredentialStore = KeychainProviderCredentialStore(),
        timeout: TimeInterval = 30,
        authorizationStyle: AuthorizationStyle = .xAPIKey,
        requiresCredential: Bool = false,
        defaultMaxTokens: Int = 4096,
        diagnostics: ProviderDiagnostics = ProviderDiagnostics()
    ) {
        self.descriptor = ProviderDescriptor(
            id: id,
            displayName: displayName,
            capabilities: [.nonStreaming, .streaming, .usageReporting]
        )
        self.defaultBaseURL = defaultBaseURL
        self.transport = transport
        self.credentialStore = credentialStore
        self.timeout = timeout
        self.authorizationStyle = authorizationStyle
        self.requiresCredential = requiresCredential
        self.defaultMaxTokens = defaultMaxTokens
        self.diagnostics = diagnostics
    }

    public func validate(configuration: ProviderConfig) throws {
        guard configuration.kind == .translation else {
            throw ProviderError.invalidConfiguration("provider kind must be translation")
        }
        guard let model = configuration.model?.trimmingCharacters(in: .whitespacesAndNewlines),
              !model.isEmpty else {
            throw ProviderError.invalidConfiguration("model is required")
        }
        guard let baseURL = configuration.baseURL ?? defaultBaseURL else {
            throw ProviderError.invalidConfiguration("base URL is required")
        }
        _ = try EndpointBuilder.messagesURL(baseURL: baseURL)
    }

    public func translate(
        _ request: TranslationRequest,
        configuration: ProviderConfig
    ) async throws -> TranslationResult {
        try validate(configuration: configuration)
        let credential = try readCredential(for: configuration)
        let body = try requestBody(for: request, configuration: configuration, stream: false)
        let httpRequest = makeHTTPRequest(
            url: try endpoint(for: configuration),
            body: body,
            credential: credential
        )
        let started = Date()
        let endpoint = try self.endpoint(for: configuration)
        let response: HTTPResponse
        do {
            response = try await transport.send(httpRequest)
        } catch {
            let mapped = map(error)
            diagnostics.transportFailure(
                mapped,
                providerID: descriptor.id,
                model: configuration.model ?? "",
                endpoint: endpoint,
                format: .anthropic,
                duration: Date().timeIntervalSince(started)
            )
            throw mapped
        }
        let duration = Date().timeIntervalSince(started)
        let detail = ProviderHTTPErrorParser.parse(
            status: response.statusCode,
            headers: response.headers,
            body: response.body
        )
        if !(200..<300).contains(response.statusCode) {
            diagnostics.failure(
                detail,
                providerID: descriptor.id,
                model: configuration.model ?? "",
                endpoint: endpoint,
                format: .anthropic,
                duration: duration
            )
        }
        try checkStatus(response.statusCode, headers: response.headers, body: response.body)
        guard !response.body.isEmpty else { throw ProviderError.emptyResponse }
        let decoded: MessagesResponse
        do {
            decoded = try JSONDecoder().decode(MessagesResponse.self, from: response.body)
        } catch {
            throw ProviderError.decoding("invalid JSON response")
        }
        let text = decoded.content.compactMap { $0.text }.joined()
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ProviderError.emptyResponse
        }
        diagnostics.success(
            providerID: descriptor.id,
            model: configuration.model ?? "",
            endpoint: endpoint,
            format: .anthropic,
            status: response.statusCode,
            duration: duration
        )
        return TranslationResult(
            providerID: descriptor.id,
            text: text,
            isStreaming: false,
            usage: decoded.usage?.usage
        )
    }

    public func stream(
        _ request: TranslationRequest,
        configuration: ProviderConfig
    ) throws -> AsyncThrowingStream<ProviderEvent, Error> {
        try validate(configuration: configuration)
        let credential = try readCredential(for: configuration)
        let body = try requestBody(for: request, configuration: configuration, stream: true)
        let httpRequest = makeHTTPRequest(
            url: try endpoint(for: configuration),
            body: body,
            credential: credential
        )
        let events = transport.stream(httpRequest)

        return AsyncThrowingStream { continuation in
            let task = Task {
                var lastStatus: Int?
                var lastHeaders: [String: String] = [:]
                do {
                    var parser = SSEDataParser()
                    var fullText = ""
                    var inputTokens: Int?
                    var outputTokens: Int?
                    var sawResponse = false
                    var sawStop = false

                    loop: for try await event in events {
                        try Task.checkCancellation()
                        switch event {
                        case let .response(statusCode, headers):
                            sawResponse = true
                            lastStatus = statusCode
                            lastHeaders = headers
                            try checkStatus(statusCode, headers: headers)
                        case let .body(data):
                            guard sawResponse else {
                                throw ProviderError.decoding("stream body arrived before HTTP status")
                            }
                            for frame in try parser.consume(data) {
                                guard let object = try? JSONSerialization.jsonObject(with: frame),
                                      let dictionary = object as? [String: Any],
                                      let type = dictionary["type"] as? String else {
                                    continue
                                }
                                switch type {
                                case "message_start":
                                    if let message = dictionary["message"] as? [String: Any],
                                       let usage = message["usage"] as? [String: Any] {
                                        inputTokens = usage["input_tokens"] as? Int
                                    }
                                case "content_block_delta":
                                    if let delta = dictionary["delta"] as? [String: Any],
                                       let text = delta["text"] as? String {
                                        fullText += text
                                        continuation.yield(.delta(text))
                                    }
                                case "message_delta":
                                    if let usage = dictionary["usage"] as? [String: Any] {
                                        outputTokens = usage["output_tokens"] as? Int
                                    }
                                case "message_stop":
                                    sawStop = true
                                case "error":
                                    throw ProviderError.server(status: 500, requestID: nil)
                                default:
                                    continue
                                }
                            }
                            if sawStop { break loop }
                        }
                    }
                    guard sawStop else { throw ProviderError.streamIncomplete }
                    guard !fullText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        throw ProviderError.emptyResponse
                    }
                    let usage = Usage(
                        inputTokens: inputTokens,
                        outputTokens: outputTokens
                    )
                    continuation.yield(.usage(usage))
                    diagnostics.success(
                        providerID: descriptor.id,
                        model: configuration.model ?? "",
                        endpoint: diagnosticEndpoint(for: configuration),
                        format: .anthropic,
                        status: lastStatus ?? 200,
                        duration: 0
                    )
                    continuation.yield(.completed(TranslationResult(
                        providerID: descriptor.id,
                        text: fullText,
                        isStreaming: true,
                        usage: usage
                    )))
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish(throwing: ProviderError.cancelled)
                } catch {
                    let mapped = map(error)
                    if let lastStatus, !(200..<300).contains(lastStatus) {
                        diagnostics.failure(
                            ProviderHTTPErrorParser.parse(status: lastStatus, headers: lastHeaders, body: Data()),
                            providerID: descriptor.id,
                            model: configuration.model ?? "",
                            endpoint: diagnosticEndpoint(for: configuration),
                            format: .anthropic,
                            duration: 0
                        )
                    } else if mapped != .cancelled {
                        diagnostics.transportFailure(
                            mapped,
                            providerID: descriptor.id,
                            model: configuration.model ?? "",
                            endpoint: diagnosticEndpoint(for: configuration),
                            format: .anthropic,
                            duration: 0
                        )
                    }
                    continuation.finish(throwing: mapped)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: - Request

    private func endpoint(for configuration: ProviderConfig) throws -> URL {
        guard let baseURL = configuration.baseURL ?? defaultBaseURL else {
            throw ProviderError.invalidConfiguration("base URL is required")
        }
        return try EndpointBuilder.messagesURL(baseURL: baseURL)
    }

    private func readCredential(for configuration: ProviderConfig) throws -> String? {
        do {
            let value = try credentialStore.apiKey(for: configuration.id)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if requiresCredential, value?.isEmpty != false {
                throw ProviderError.missingCredential
            }
            return value?.isEmpty == false ? value : nil
        } catch let error as ProviderError {
            throw error
        } catch {
            throw ProviderError.credentialUnavailable
        }
    }

    private func makeHTTPRequest(
        url: URL,
        body: Data,
        credential: String?
    ) -> HTTPRequest {
        var headers = [
            "Content-Type": "application/json",
            "Accept": "application/json"
        ]
        if let credential {
            switch authorizationStyle {
            case .bearer:
                headers["Authorization"] = "Bearer \(credential)"
            case .xAPIKey:
                headers["x-api-key"] = credential
                headers["anthropic-version"] = "2023-06-01"
            }
        }
        return HTTPRequest(url: url, method: "POST", headers: headers, body: body, timeout: timeout)
    }

    private func requestBody(
        for request: TranslationRequest,
        configuration: ProviderConfig,
        stream: Bool
    ) throws -> Data {
        guard let model = configuration.model, !model.isEmpty else {
            throw ProviderError.invalidConfiguration("model is required")
        }
        let maxTokens = Int(configuration.options["maxTokens"] ?? "") ?? defaultMaxTokens
        let payload = MessagesRequest(
            model: model.trimmingCharacters(in: .whitespacesAndNewlines),
            max_tokens: min(max(1, maxTokens), 32_000),
            system: systemPrompt(for: request),
            messages: [.init(role: "user", content: userPrompt(for: request))],
            stream: stream
        )
        do {
            return try JSONEncoder().encode(payload)
        } catch {
            throw ProviderError.invalidConfiguration("could not encode request")
        }
    }

    private func systemPrompt(for request: TranslationRequest) -> String {
        let target = request.target.maximalIdentifier
        let source = request.source?.maximalIdentifier ?? "auto-detect"
        var system = request.prompt?.system?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if system.isEmpty {
            system = "You are a translation engine. Translate the user's text from \(source) to \(target). "
                + "Preserve meaning, paragraph breaks, and Markdown formatting when present. "
                + "Return only the translation."
        }
        if request.format == .markdown, !system.localizedCaseInsensitiveContains("markdown") {
            system += " Preserve Markdown syntax."
        }
        return system
    }

    private func userPrompt(for request: TranslationRequest) -> String {
        if let custom = request.prompt?.user?.trimmingCharacters(in: .whitespacesAndNewlines),
           !custom.isEmpty {
            return "\(custom)\n\n\(request.text)"
        }
        return request.text
    }

    // MARK: - Errors

    private func diagnosticEndpoint(for configuration: ProviderConfig) -> URL {
        (try? endpoint(for: configuration))
            ?? configuration.baseURL
            ?? defaultBaseURL
            ?? Self.defaultBaseURL
    }

    private func checkStatus(_ status: Int, headers: [String: String], body: Data? = nil) throws {
        guard (200..<300).contains(status) else {
            let detail = ProviderHTTPErrorParser.parse(
                status: status,
                headers: headers,
                body: body ?? Data()
            )
            let requestID = detail.requestID
            switch status {
            case 401:
                throw ProviderError.unauthorized(status: status, requestID: requestID)
            case 403:
                throw ProviderError.forbidden(status: status, requestID: requestID)
            case 429:
                throw ProviderError.rateLimited(retryAfter: nil)
            case 500...599:
                throw ProviderError.server(status: status, requestID: requestID)
            default:
                throw ProviderError.requestRejected(
                    status: status,
                    requestID: requestID,
                    message: detail.message
                )
            }
        }
    }

    private func map(_ error: Error) -> ProviderError {
        if let providerError = error as? ProviderError { return providerError }
        if let transportError = error as? HTTPTransportError {
            switch transportError {
            case .timeout: return .timeout
            case .cancelled: return .cancelled
            case .responseTooLarge: return .responseTooLarge
            case .redirectRejected: return .connection("cross-origin redirect rejected")
            case .invalidResponse: return .decoding("invalid HTTP response")
            case let .connection(reason): return .connection(reason)
            }
        }
        if error is CancellationError { return .cancelled }
        return .connection("network error")
    }
}

private struct MessagesRequest: Encodable {
    struct Message: Encodable {
        let role: String
        let content: String
    }

    let model: String
    let max_tokens: Int
    let system: String
    let messages: [Message]
    let stream: Bool
}

private struct MessagesResponse: Decodable {
    struct Content: Decodable {
        let type: String?
        let text: String?
    }

    let content: [Content]
    let usage: UsagePayload?
}

/// Minimal SSE data-frame parser used by Anthropic-shaped streams. Event names
/// are not required because the JSON payload carries `type`.
struct SSEDataParser {
    private var buffer = Data()

    mutating func consume(_ data: Data) throws -> [Data] {
        buffer.append(data)
        guard buffer.count <= 4 * 1024 * 1024 else {
            throw ProviderError.responseTooLarge
        }
        var frames: [Data] = []
        while let range = buffer.range(of: Data("\n\n".utf8)) {
            let chunk = buffer.subdata(in: 0..<range.lowerBound)
            buffer.removeSubrange(0..<range.upperBound)
            if let frame = parse(chunk) {
                frames.append(frame)
            }
        }
        return frames
    }

    private func parse(_ chunk: Data) -> Data? {
        guard let string = String(data: chunk, encoding: .utf8) else { return nil }
        var dataLines: [String] = []
        for line in string.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(line).trimmingCharacters(in: .init(charactersIn: "\r"))
            if line.hasPrefix("data:") {
                var value = String(line.dropFirst(5))
                if value.hasPrefix(" ") { value.removeFirst() }
                dataLines.append(value)
            }
        }
        guard let joined = dataLines.first(where: { !$0.isEmpty }) else { return nil }
        guard joined != "[DONE]" else { return nil }
        return Data(joined.utf8)
    }
}