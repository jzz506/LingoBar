import CoreKit
import Foundation

/// A parsed Server-Sent Event from an OpenAI-compatible stream.
public enum SSEEvent: Sendable, Equatable {
    case text(String)
    case usage(Usage)
    case done
    case malformed
}

/// Incremental SSE parser. It buffers raw bytes until a complete line exists,
/// so a multi-byte UTF-8 character split across network chunks is reconstructed
/// correctly. It never logs event data.
public struct SSEParser: Sendable {
    private static let maximumLineBytes = 512 * 1024
    private static let maximumBufferedBytes = 1024 * 1024

    private var buffer = Data()
    private var dataLines: [String] = []
    private var isDone = false

    public init() {}

    public mutating func consume(_ data: Data) throws -> [SSEEvent] {
        guard !isDone else { return [] }
        buffer.append(data)
        guard buffer.count <= Self.maximumBufferedBytes else {
            throw ProviderError.responseTooLarge
        }

        var events: [SSEEvent] = []
        while let newline = buffer.firstIndex(of: 0x0A) {
            let lineData = buffer[buffer.startIndex..<newline]
            buffer.removeSubrange(buffer.startIndex...newline)
            let line = String(decoding: lineData, as: UTF8.self)
            events.append(contentsOf: try process(line: line))
            if isDone { break }
        }
        return events
    }

    public mutating func finish() throws -> [SSEEvent] {
        guard !isDone else { return [] }
        var events: [SSEEvent] = []
        if !buffer.isEmpty {
            let line = String(decoding: buffer, as: UTF8.self)
            buffer.removeAll(keepingCapacity: false)
            events.append(contentsOf: try process(line: line))
        }
        if !isDone {
            events.append(contentsOf: try dispatch())
        }
        return events
    }

    private mutating func process(line rawLine: String) throws -> [SSEEvent] {
        guard !isDone else { return [] }
        var line = rawLine
        if line.hasSuffix("\r") {
            line.removeLast()
        }

        if line.isEmpty {
            return try dispatch()
        }
        if line.hasPrefix(":") {
            return []
        }
        if line.hasPrefix("data:") {
            var value = String(line.dropFirst(5))
            if value.hasPrefix(" ") {
                value.removeFirst()
            }
            if value.trimmingCharacters(in: .whitespaces) == "[DONE]" {
                isDone = true
                dataLines.removeAll(keepingCapacity: false)
                return [.done]
            }
            guard value.utf8.count <= Self.maximumLineBytes else {
                throw ProviderError.responseTooLarge
            }
            dataLines.append(value)
            return []
        }
        // event:, id:, retry: and unknown fields do not affect translation text.
        return []
    }

    private mutating func dispatch() throws -> [SSEEvent] {
        guard !dataLines.isEmpty else { return [] }
        let payload = dataLines.joined(separator: "\n")
        dataLines.removeAll(keepingCapacity: true)
        guard let data = payload.data(using: .utf8) else {
            return [.malformed]
        }
        guard let chunk = try? JSONDecoder().decode(StreamChunk.self, from: data) else {
            return [.malformed]
        }

        var events: [SSEEvent] = []
        if let usage = chunk.usage?.usage {
            events.append(.usage(usage))
        }
        for choice in chunk.choices ?? [] {
            if let text = choice.delta?.content, !text.isEmpty {
                events.append(.text(text))
            } else if let text = choice.message?.content, !text.isEmpty {
                events.append(.text(text))
            } else if let text = choice.text, !text.isEmpty {
                events.append(.text(text))
            }
        }
        return events
    }
}

private struct StreamChunk: Decodable {
    let choices: [StreamChoice]?
    let usage: UsagePayload?
}

private struct StreamChoice: Decodable {
    let delta: StreamMessage?
    let message: StreamMessage?
    let text: String?
}

private struct StreamMessage: Decodable {
    let content: String?
}

struct UsagePayload: Decodable {
    let promptTokens: Int?
    let completionTokens: Int?

    var usage: Usage {
        Usage(inputTokens: promptTokens, outputTokens: completionTokens)
    }

    private enum CodingKeys: String, CodingKey {
        case promptTokens = "prompt_tokens"
        case completionTokens = "completion_tokens"
    }
}