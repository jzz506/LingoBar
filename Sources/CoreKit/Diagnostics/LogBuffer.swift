import Foundation

/// One already-redacted diagnostic entry. Messages must never contain source
/// text, translated text, request bodies, credentials, or cookies.
public struct LogEntry: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let level: LogLevel
    public let category: String
    public let message: String

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        level: LogLevel,
        category: String,
        message: String
    ) {
        self.id = id
        self.timestamp = timestamp
        self.level = level
        self.category = LogRedactor.redact(category)
        self.message = LogRedactor.redact(message)
    }
}

public extension LogLevel {
    var rank: Int {
        switch self {
        case .debug: return 0
        case .info: return 1
        case .warning: return 2
        case .error: return 3
        }
    }

    var label: String {
        switch self {
        case .debug: return L10n.debugLevel
        case .info: return L10n.infoLevel
        case .warning: return L10n.warningLevel
        case .error: return L10n.errorLevel
        }
    }
}

/// In-memory, bounded log store. OSLog remains the durable system log; this
/// buffer exists solely so the in-app LogView can show safe recent diagnostics.
public final class LogBuffer: @unchecked Sendable {
    public static let shared = LogBuffer()

    private let lock = NSLock()
    private var storage: [LogEntry] = []
    private let capacity: Int

    public init(capacity: Int = 500) {
        self.capacity = max(1, capacity)
    }

    public var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return storage.count
    }

    public func append(
        level: LogLevel,
        category: String,
        message: String,
        timestamp: Date = Date()
    ) {
        let entry = LogEntry(
            timestamp: timestamp,
            level: level,
            category: category,
            message: message
        )
        lock.lock()
        storage.append(entry)
        if storage.count > capacity {
            storage.removeFirst(storage.count - capacity)
        }
        lock.unlock()
    }

    public func entries(matching query: LogQuery = LogQuery()) -> [LogEntry] {
        lock.lock()
        defer { lock.unlock() }
        return storage.filter(query.matches)
    }

    public func allEntries() -> [LogEntry] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    public func clear() {
        lock.lock()
        storage.removeAll()
        lock.unlock()
    }
}

public struct LogQuery: Sendable, Equatable {
    public var minimumLevel: LogLevel?
    public var searchText: String
    public var category: String?

    public init(minimumLevel: LogLevel? = nil, searchText: String = "", category: String? = nil) {
        self.minimumLevel = minimumLevel
        self.searchText = searchText
        self.category = category
    }

    public func matches(_ entry: LogEntry) -> Bool {
        if let minimumLevel, entry.level.rank < minimumLevel.rank {
            return false
        }
        if let category, !category.isEmpty, entry.category != category {
            return false
        }
        let needle = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !needle.isEmpty,
           !entry.message.localizedCaseInsensitiveContains(needle),
           !entry.category.localizedCaseInsensitiveContains(needle) {
            return false
        }
        return true
    }
}

public enum SensitiveDataScanner {
    private static let patterns: [String] = [
        #"sk-[A-Za-z0-9_-]{8,}"#,
        #"Bearer\s+(?!\[REDACTED\])[A-Za-z0-9._-]+"#,
        #"(?i)(api[_-]?key|access_token|token|cookie|authorization|password|secret)\s*[:=]\s*(?!\[REDACTED\])[^\s,;&]+"#
    ]

    public static func containsSensitiveData(_ text: String) -> Bool {
        patterns.contains { pattern in
            guard let expression = try? NSRegularExpression(pattern: pattern) else {
                return false
            }
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            return expression.firstMatch(in: text, range: range) != nil
        }
    }
}

public enum LogExportError: Error, Equatable {
    case noEntries
    case writeFailed
}

public enum LogExporter {
    /// Export is a second redaction boundary: entries are redacted at append and
    /// again here, then checked for residual credential-shaped strings.
    public static func sanitizedText(from entries: [LogEntry]) -> String {
        let lines = entries.map { entry -> String in
            let safe = LogRedactor.redact(entry.message)
            let safeCategory = LogRedactor.redact(entry.category)
            return "[\(ISO8601DateFormatter().string(from: entry.timestamp))] [\(entry.level.label)] [\(safeCategory)] \(safe)"
        }
        let body = lines.joined(separator: "\n")
        let redacted = LogRedactor.redact(body)
        if SensitiveDataScanner.containsSensitiveData(redacted) {
            return "[REDACTED: diagnostics omitted because sensitive data remained after redaction]"
        }
        return redacted
    }

    public static func write(_ entries: [LogEntry], to url: URL) throws {
        guard !entries.isEmpty else { throw LogExportError.noEntries }
        let text = sanitizedText(from: entries) + "\n"
        do {
            try Data(text.utf8).write(to: url, options: .atomic)
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o600],
                ofItemAtPath: url.path
            )
        } catch {
            throw LogExportError.writeFailed
        }
    }
}
