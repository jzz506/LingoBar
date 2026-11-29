import CoreKit
import SwiftUI

/// Presentation-only translation panel content. It never performs a request,
/// reads the pasteboard, or invents provider output. The controller supplies all
/// actions and the state supplies the already-sanitized content.
struct TranslationView: View {
    @ObservedObject var store: TranslationPanelStore

    @ViewBuilder
    var body: some View {
        if case let .ocr(content) = store.state.content {
            OCRResultView(store: store, content: content)
        } else {
            translationPanel
        }
    }

    private var translationPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            mainContent
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Divider()
            footer
        }
        .frame(minWidth: 320, idealWidth: 420, maxWidth: 900, minHeight: 160, alignment: .topLeading)
        .background(.regularMaterial)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.translationPanelAccessibility)
        .accessibilityIdentifier("TranslationPanel")
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(sourceLabel)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(targetLabel)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Text(store.state.providerLabel ?? L10n.noProvider)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)

            Button(action: store.togglePin) {
                Image(systemName: store.state.isPinned ? "pin.fill" : "pin")
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .help(store.state.isPinned ? L10n.unpinPanel : L10n.pinPanel)
            .accessibilityLabel(store.state.isPinned ? L10n.unpinPanel : L10n.pinPanel)

            Button(action: store.requestClose) {
                Image(systemName: "xmark")
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .help(L10n.closePanel)
            .accessibilityLabel(L10n.closePanel)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private var mainContent: some View {
        switch store.state.content {
        case .empty:
            emptyState
        case .loading:
            loadingState
        case let .results(results):
            resultList(results)
        case let .error(failure):
            errorState(failure)
        case .ocr:
            EmptyView()
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: "text.cursor")
                .font(.system(size: 22))
                .foregroundStyle(.secondary)
            Text(L10n.noTranslation)
                .font(.headline)
            Text(L10n.selectTextHint)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var loadingState: some View {
        VStack(alignment: .leading, spacing: 10) {
            ProgressView()
                .controlSize(.small)
            Text(L10n.translating)
                .font(.callout)
            Text(L10n.waitingForResult)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func resultList(_ results: [TranslationResult]) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                ForEach(Array(results.enumerated()), id: \.offset) { _, result in
                    TranslationResultCard(result: result, fontScale: store.state.fontScale)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorState(_ failure: TranslationPanelFailure) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Label(failure.summary, systemImage: "exclamationmark.triangle")
                    .font(.headline)
                    .foregroundStyle(.primary)
                if let detail = failure.detail, !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                Button(L10n.retry) {
                    store.retry()
                }
                .disabled(!store.canRetry)
                .accessibilityLabel(L10n.retryTranslation)
                if !failure.isRetryable {
                    Text(L10n.errorNotRetryable)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Text(store.statusText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)

            Spacer(minLength: 8)

            Button {
                store.retry()
            } label: {
                Label(L10n.retry, systemImage: "arrow.clockwise")
            }
            .buttonStyle(.borderless)
            .disabled(!store.canRetry)
            .accessibilityLabel(L10n.retryTranslation)

            Button {
                store.copyResults()
            } label: {
                Label(L10n.copy, systemImage: "doc.on.doc")
            }
            .buttonStyle(.borderless)
            .disabled(!store.canCopy)
            .accessibilityLabel(L10n.copyTranslation)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    private var sourceLabel: String {
        store.state.sourceLanguage?.maximalIdentifier ?? L10n.autoDetect
    }

    private var targetLabel: String {
        store.state.targetLanguage.maximalIdentifier
    }
}

private struct TranslationResultCard: View {
    let result: TranslationResult
    let fontScale: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(result.providerID)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                if result.isStreaming {
                    ProgressView()
                        .controlSize(.mini)
                    Text(L10n.streaming)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if let language = result.detectedSource {
                    Text(language.maximalIdentifier)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }

            Text(result.text)
                .font(.system(size: 14 * fontScale))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L10n.translationFrom(result.providerID))
    }
}