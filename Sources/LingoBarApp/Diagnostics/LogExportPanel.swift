import AppKit
import CoreKit
import UniformTypeIdentifiers

/// Save-panel adapter for diagnostics export. Nothing here runs during tests or
/// headless verification; the pure redaction/file path is `LogExporter`.
@MainActor
public enum LogExportPanel {
    public static func export(_ entries: [LogEntry]) {
        guard !entries.isEmpty else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "LingoBar-Diagnostics.log"
        panel.canCreateDirectories = true
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try LogExporter.write(entries, to: url)
            } catch {
                let alert = NSAlert()
                alert.messageText = "Diagnostics could not be exported"
                alert.informativeText = "The file was not written. Sensitive values remain redacted."
                alert.alertStyle = .warning
                alert.runModal()
            }
        }
    }
}
