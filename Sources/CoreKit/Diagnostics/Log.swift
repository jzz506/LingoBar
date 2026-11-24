import Foundation
import OSLog

public enum LogLevel: String, Sendable, Hashable, CaseIterable, Codable {
    case debug
    case info
    case warning
    case error
}

/// Credential and URL redaction for diagnostics.
///
/// This is intentionally independent of OSLog so it can be tested without
/// reading or exporting system logs.
public enum LogRedactor {
    public static func redact(_ input: String) -> String {
        var output = input
        output = replacing(
            #"(?i)([?&](?:key|token|api_key|access_token)=)[^&#\s]+"#,
            in: output,
            with: "$1[REDACTED]"
        )
        output = replacing(#"sk-[A-Za-z0-9_-]{8,}"#, in: output, with: "[REDACTED]")
        output = replacing(
            #"(?i)Bearer\s+[A-Za-z0-9._-]+"#,
            in: output,
            with: "Bearer [REDACTED]"
        )
        output = replacing(
            #"(?i)(api[_-]?key|access_token|token|cookie|authorization|password|secret)\s*[:=]\s*[^\s,;&]+"#,
            in: output,
            with: "$1=[REDACTED]"
        )
        return output
    }

    private static func replacing(_ pattern: String, in input: String, with template: String) -> String {
        guard let expression = try? NSRegularExpression(pattern: pattern) else {
            return input
        }
        let range = NSRange(input.startIndex..<input.endIndex, in: input)
        return expression.stringByReplacingMatches(
            in: input,
            options: [],
            range: range,
            withTemplate: template
        )
    }
}

/// Unified OSLog entry point.
///
/// Dynamic messages are redacted and logged with `.private` privacy. Callers
/// must not pass source text, translated text, request bodies, cookies, or keys.
public struct Log: Sendable {
    public static let app = Log(buffer: .shared)

    private let logger: Logger
    private let category: String
    private let buffer: LogBuffer?

    public init(
        subsystem: String = "com.lingobar.LingoBar",
        category: String = "app",
        buffer: LogBuffer? = nil
    ) {
        self.logger = Logger(subsystem: subsystem, category: category)
        self.category = category
        self.buffer = buffer
    }

    public func log(_ level: LogLevel, _ message: String) {
        let safeMessage = LogRedactor.redact(message)
        buffer?.append(level: level, category: category, message: safeMessage)
        switch level {
        case .debug:
            logger.debug("\(safeMessage, privacy: .private)")
        case .info:
            logger.info("\(safeMessage, privacy: .private)")
        case .warning:
            logger.warning("\(safeMessage, privacy: .private)")
        case .error:
            logger.error("\(safeMessage, privacy: .private)")
        }
    }

    public func debug(_ message: String) {
        log(.debug, message)
    }

    public func info(_ message: String) {
        log(.info, message)
    }

    public func warning(_ message: String) {
        log(.warning, message)
    }

    public func error(_ message: String) {
        log(.error, message)
    }
}