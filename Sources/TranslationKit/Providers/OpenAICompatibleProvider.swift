import CoreKit
import Foundation

/// Generic OpenAI-compatible Chat Completions adapter.
///
/// One adapter serves any compatible endpoint. Vendor names are deliberately
/// not encoded here; they belong in configuration/presets.
public struct OpenAICompatibleProvider: TranslationProvider, @unchecked Sendable {
    public static let defaultBaseURL = URL(string: "https://api.openai.com/v1")!

    public let descriptor: ProviderDescriptor

    private let defaultBaseURL: URL?
    private let transport: any HTTPTransport
    private let credentialStore: any ProviderCredentialStore
    private let timeout: TimeInterval
    private let requiresCredential: Bool
    private let diagnostics: ProviderDiagnostics

    public init(
        id: String = "openai-compatible",
        displayName: String = "OpenAI-compatible",
        defaultBaseURL: URL? = OpenAICompatibleProvider.defaultBaseURL,
        transport: any HTTPTransport = URLSessionTransport(),
        credentialStore: any ProviderCredentialStore = KeychainProviderCredentialStore(),
        timeout: TimeInterval = 30,
        requiresCredential: Bool = false,
        diagnostics: ProviderDiagnostics = ProviderDiagnostics()
    ) {
        self.descriptor = ProviderDescriptor(
            id: id,
            displayName: displayName,
            capabilities: [.nonStreaming, .streaming, .usageReporting, .credentialOptional]
        )
        self.defaultBaseURL = defaultBaseURL
        self.transport = transport
        self.credentialStore = credentialStore
        self.timeout = timeout
        self.requiresCredential = requiresCredential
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
        _ = try EndpointBuilder.chatCompletionsURL(baseURL: baseURL)
    }

    public func translate(
        _ request: TranslationRequest,
        configuration: ProviderConfig
    ) async throws -> TranslationResult {
        try validate(configuration: configuration)
        let endpoint = try endpoint(for: configuration)
        let credential = try readCredential(for: configuration)
        let body = try requestBody(for: request, configuration: configuration, stream: false)
        let httpRequest = makeHTTPRequest(url: endpoint, body: body, credential: credential)

        let started = Date()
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
                format: .openAI,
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
                format: .openAI,
                duration: duration
            )
        }
        try checkStatus(response.statusCode, headers: response.headers, body: response.body)
        guard !response.body.isEmpty else {
            throw ProviderError.emptyResponse
        }
        let decoded: ChatCompletionResponse
        do {
            decoded = try JSONDecoder().decode(ChatCompletionResponse.self, from: response.body)
        } catch {
            throw ProviderError.decoding("invalid JSON response")
        }
        let text = decoded.choices.first?.message?.content ?? decoded.choices.first?.text ?? ""
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ProviderError.emptyResponse
        }
        diagnostics.success(
            providerID: descriptor.id,
            model: configuration.model ?? "",
            endpoint: endpoint,
            format: .openAI,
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
        let endpoint = try endpoint(for: configuration)
        let credential = try readCredential(for: configuration)
        let body = try requestBody(for: request, configuration: configuration, stream: true)
        let httpRequest = makeHTTPRequest(url: endpoint, body: body, credential: credential)
        let events = transport.stream(httpRequest)

        return AsyncThrowingStream { continuation in
            let task = Task {
                var lastStatus: Int?
                var lastHeaders: [String: String] = [:]
                do {
                    var parser = SSEParser()
                    var fullText = ""
                    var usage: Usage?
                    var sawDone = false
                    var sawResponse = false

                    streamLoop: for try await event in events {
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
                            for parsed in try parser.consume(data) {
                                switch parsed {
                                case let .text(text):
                                    fullText += text
                                    continuation.yield(.delta(text))
                                case let .usage(value):
                                    usage = value
                                    continuation.yield(.usage(value))
                                case .done:
                                    sawDone = true
                                case .malformed:
                                    continue
                                }
                            }
                            if sawDone { break streamLoop }
                        }
                    }
                    if !sawDone {
                        for parsed in try parser.finish() {
                            switch parsed {
                            case let .text(text):
                                fullText += text
                                continuation.yield(.delta(text))
                            case let .usage(value):
                                usage = value
                                continuation.yield(.usage(value))
                            case .done:
                                sawDone = true
                            case .malformed:
                                continue
                            }
                        }
                    }
                    guard sawDone else {
                        throw ProviderError.streamIncomplete
                    }
                    guard !fullText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        throw ProviderError.emptyResponse
                    }
                    diagnostics.success(
                        providerID: descriptor.id,
                        model: configuration.model ?? "",
                        endpoint: endpoint,
                        format: .openAI,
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
                            endpoint: endpoint,
                            format: .openAI,
                            duration: 0
                        )
                    } else if mapped != .cancelled {
                        diagnostics.transportFailure(
                            mapped,
                            providerID: descriptor.id,
                            model: configuration.model ?? "",
                            endpoint: endpoint,
                            format: .openAI,
                            duration: 0
                        )
                    }
                    continuation.finish(throwing: mapped)
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    private func endpoint(for configuration: ProviderConfig) throws -> URL {
        guard let baseURL = configuration.baseURL ?? defaultBaseURL else {
            throw ProviderError.invalidConfiguration("base URL is required")
        }
        return try EndpointBuilder.chatCompletionsURL(baseURL: baseURL)
    }

    private func readCredential(for configuration: ProviderConfig) throws -> String? {
        do {
            let key = try credentialStore.apiKey(for: configuration.id)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if requiresCredential, key?.isEmpty != false {
                throw ProviderError.missingCredential
            }
            return key?.isEmpty == false ? key : nil
        } catch let error as ProviderError {
            throw error
        } catch {
            throw ProviderError.credentialUnavailable
        }
    }

    private func makeHTTPRequest(url: URL, body: Data, credential: String?) -> HTTPRequest {
        var headers = [
            "Content-Type": "application/json",
            "Accept": "application/json"
        ]
        if let credential {
            headers["Authorization"] = "Bearer \(credential)"
        }
        return HTTPRequest(
            url: url,
            method: "POST",
            headers: headers,
            body: body,
            timeout: timeout
        )
    }

    private func requestBody(
        for request: TranslationRequest,
        configuration: ProviderConfig,
        stream: Bool
    ) throws -> Data {
        guard let model = configuration.model?.trimmingCharacters(in: .whitespacesAndNewlines),
              !model.isEmpty else {
            throw ProviderError.invalidConfiguration("model is required")
        }
        let payload = ChatRequest(
            model: model,
            messages: messages(for: request),
            stream: stream
        )
        do {
            return try JSONEncoder().encode(payload)
        } catch {
            throw ProviderError.invalidConfiguration("could not encode request")
        }
    }

    private func messages(for request: TranslationRequest) -> [ChatMessage] {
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

        var user = request.text
        if let custom = request.prompt?.user?.trimmingCharacters(in: .whitespacesAndNewlines),
           !custom.isEmpty {
            user = "\(custom)\n\n\(request.text)"
        }
        return [
            ChatMessage(role: "system", content: system),
            ChatMessage(role: "user", content: user)
        ]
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
            case 402, 403:
                throw ProviderError.forbidden(status: status, requestID: requestID)
            case 429:
                throw ProviderError.rateLimited(retryAfter: retryAfter(from: headers))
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

    private func retryAfter(from headers: [String: String]) -> TimeInterval? {
        guard let raw = header(headers, "Retry-After")?.trimmingCharacters(in: .whitespaces) else {
            return nil
        }
        if let seconds = TimeInterval(raw) {
            return max(0, seconds)
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        guard let date = formatter.date(from: raw) else { return nil }
        return max(0, date.timeIntervalSinceNow)
    }

    private func header(_ headers: [String: String], _ name: String) -> String? {
        headers.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
    }

    private func map(_ error: Error) -> ProviderError {
        if let providerError = error as? ProviderError {
            return providerError
        }
        if let transportError = error as? HTTPTransportError {
            switch transportError {
            case .timeout:
                return .timeout
            case .cancelled:
                return .cancelled
            case .responseTooLarge:
                return .responseTooLarge
            case .redirectRejected:
                return .connection("cross-origin redirect rejected")
            case .invalidResponse:
                return .decoding("invalid HTTP response")
            case let .connection(reason):
                return .connection(reason)
            }
        }
        if error is CancellationError {
            return .cancelled
        }
        return .connection("network error")
    }
}

private struct ChatRequest: Encodable {
    let model: String
    let messages: [ChatMessage]
    let stream: Bool
}

private struct ChatMessage: Encodable {
    let role: String
    let content: String
}

private struct ChatCompletionResponse: Decodable {
    let choices: [ChatChoice]
    let usage: UsagePayload?
}

private struct ChatChoice: Decodable {
    let message: ChatMessageResponse?
    let text: String?
}

private struct ChatMessageResponse: Decodable {
    let content: String?
}