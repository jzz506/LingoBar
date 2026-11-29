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
                Picker(L10n.level, selection: $query.minimumLevel) {
                    Text(L10n.allLevels).tag(LogLevel?.none)
                    Text(L10n.debugLevel).tag(LogLevel?.some(.debug))
                    Text(L10n.infoLevel).tag(LogLevel?.some(.info))
                    Text(L10n.warnings).tag(LogLevel?.some(.warning))
                    Text(L10n.errors).tag(LogLevel?.some(.error))
                }
                .frame(width: 150)

                TextField(L10n.filterMessages, text: $query.searchText)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 160)

                Spacer()

                Button(L10n.clear, action: { onClear?() })
                    .disabled(onClear == nil || entries.isEmpty)
                Button(L10n.export, action: { onExport?() })
                    .disabled(onExport == nil || entries.isEmpty)
            }

            Divider()

            if entries.isEmpty {
                ContentUnavailableView(
                    L10n.noDiagnostics,
                    systemImage: "doc.text.magnifyingglass",
                    description: Text(L10n.noDiagnosticsDescription)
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

            Text(L10n.exportRedactionNotice)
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
