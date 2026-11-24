import CoreKit
import Foundation
import Testing

@Suite("Diagnostics log buffer")
struct LogBufferTests {
    @Test("entries are redacted at append and can be filtered")
    func appendAndFilter() {
        let buffer = LogBuffer()
        buffer.append(level: .info, category: "app", message: "started")
        buffer.append(level: .error, category: "provider", message: "API key sk-1234567890 failed")
        buffer.append(level: .warning, category: "provider", message: "Authorization: Bearer abc.def")

        #expect(buffer.count == 3)
        #expect(buffer.entries().count == 3)
        #expect(buffer.entries(matching: LogQuery(minimumLevel: .warning)).count == 2)
        #expect(buffer.entries(matching: LogQuery(searchText: "started")).count == 1)
        #expect(buffer.entries(matching: LogQuery(category: "provider")).count == 2)
        #expect(buffer.allEntries().allSatisfy { !$0.message.contains("sk-1234567890") })
        #expect(buffer.allEntries().allSatisfy { !$0.message.contains("abc.def") })
    }

    @Test("buffer is bounded")
    func bounded() {
        let buffer = LogBuffer(capacity: 2)
        buffer.append(level: .info, category: "a", message: "1")
        buffer.append(level: .info, category: "a", message: "2")
        buffer.append(level: .info, category: "a", message: "3")
        #expect(buffer.count == 2)
        #expect(buffer.allEntries().map(\.message) == ["2", "3"])
    }

    @Test("export text is redacted and residual scan is clean")
    func exportText() {
        let entries = [
            LogEntry(level: .error, category: "provider", message: "Authorization: Bearer secret-token"),
            LogEntry(level: .info, category: "app", message: "api_key=secret-value"),
            LogEntry(level: .warning, category: "app", message: "Cookie: session=abc123")
        ]
        let text = LogExporter.sanitizedText(from: entries)
        #expect(!text.contains("secret-token"))
        #expect(!text.contains("secret-value"))
        #expect(!text.contains("session=abc123"))
        #expect(!SensitiveDataScanner.containsSensitiveData(text))
    }

    @Test("exports to a private temporary file")
    func writeFile() throws {
        let entries = [LogEntry(level: .error, category: "app", message: "sk-abcdefghijklmnop")]
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("lingobar-log-\(UUID().uuidString).log")
        defer { try? FileManager.default.removeItem(at: url) }

        try LogExporter.write(entries, to: url)
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(!text.contains("sk-abcdefghijklmnop"))
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
    }

    @Test("empty export is rejected")
    func emptyExport() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("lingobar-empty.log")
        #expect(throws: LogExportError.noEntries) {
            try LogExporter.write([], to: url)
        }
    }
}
@Suite("Sensitive diagnostics redaction")
struct SensitiveDiagnosticsTests {
    @Test("password, secret and access token are removed before export")
    func labelsAreRedacted() {
        let entries = [
            LogEntry(level: .error, category: "settings", message: "password=hunter2"),
            LogEntry(level: .error, category: "settings", message: "secret: value-123"),
            LogEntry(level: .error, category: "provider", message: "access_token=abc.def")
        ]
        let text = LogExporter.sanitizedText(from: entries)
        #expect(!text.contains("hunter2"))
        #expect(!text.contains("value-123"))
        #expect(!text.contains("abc.def"))
        #expect(!SensitiveDataScanner.containsSensitiveData(text))
    }
}
