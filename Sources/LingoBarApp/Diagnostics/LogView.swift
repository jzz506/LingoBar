import CoreKit
import SwiftUI

/// Redacted, filterable diagnostics list. Export is injected so tests never
/// touch the pasteboard, a save panel, or the filesystem through the UI.
public struct LogView: View {
    @Binding private var query: LogQuery
    private let entries: [LogEntry]
    private let onExport: (() -> Void)?
    private let onClear: (() -> Void)?

    public init(
        query: Binding<LogQuery>,
        entries: [LogEntry],
        onExport: (() -> Void)? = nil,
        onClear: (() -> Void)? = nil
    ) {
        self._query = query
        self.entries = entries
        self.onExport = onExport
        self.onClear = onClear
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Picker("Level", selection: $query.minimumLevel) {
                    Text("All").tag(LogLevel?.none)
                    Text("Debug").tag(LogLevel?.some(.debug))
                    Text("Info").tag(LogLevel?.some(.info))
                    Text("Warnings").tag(LogLevel?.some(.warning))
                    Text("Errors").tag(LogLevel?.some(.error))
                }
                .frame(width: 150)

                TextField("Filter messages", text: $query.searchText)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 160)

                Spacer()

                Button("Clear", action: { onClear?() })
                    .disabled(onClear == nil || entries.isEmpty)
                Button("Export…", action: { onExport?() })
                    .disabled(onExport == nil || entries.isEmpty)
            }

            Divider()

            if entries.isEmpty {
                ContentUnavailableView(
                    "No diagnostics",
                    systemImage: "doc.text.magnifyingglass",
                    description: Text("Diagnostics appear here after the app records an event.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(entries) { entry in
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 8) {
                                    Text(entry.level.label)
                                        .font(.caption.bold())
                                        .foregroundStyle(color(for: entry.level))
                                    Text(entry.category)
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                    Text(entry.timestamp.formatted(date: .omitted, time: .standard))
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                                Text(entry.message)
                                    .font(.callout.monospaced())
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(8)
                            .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
                .frame(minHeight: 180)
            }

            Text("Exported logs are redacted again before writing; keys, cookies and authorization values are never exported.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private func color(for level: LogLevel) -> Color {
        switch level {
        case .debug: return .secondary
        case .info: return .primary
        case .warning: return .orange
        case .error: return .red
        }
    }
}
