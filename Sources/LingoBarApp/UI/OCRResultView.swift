import CoreKit
import SwiftUI

/// Presentation-only OCR result. Raw OCR and paragraph grouping are shown as
/// separate, explicitly labeled views; neither is silently rewritten.
struct OCRResultView: View {
    @ObservedObject var store: TranslationPanelStore
    let content: OCRPanelContent

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            modePicker
            Divider()
            textArea
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Divider()
            footer
        }
        .frame(minWidth: 320, idealWidth: 420, maxWidth: 900, minHeight: 180, alignment: .topLeading)
        .background(.regularMaterial)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.ocrPanelAccessibility)
        .accessibilityIdentifier("OCRResultPanel")
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.ocrResult)
                    .font(.system(size: 13, weight: .semibold))
                Text(content.providerLabel)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if content.lowConfidenceCount > 0 {
                Label(
                    L10n.lowConfidenceCount(content.lowConfidenceCount),
                    systemImage: "exclamationmark.triangle"
                )
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.orange)
                .help(L10n.lowConfidenceHelp)
            }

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

    private var modePicker: some View {
        HStack(spacing: 10) {
            Picker(
                L10n.ocrTextMode,
                selection: Binding(
                    get: { store.ocrTextMode },
                    set: { store.setOCRTextMode($0) }
                )
            ) {
                ForEach(OCRTextMode.allCases, id: \.self) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 240)

            Spacer(minLength: 8)

            Toggle(
                L10n.autoCopy,
                isOn: Binding(
                    get: { store.ocrAutoCopyEnabled },
                    set: { store.setOCRAutoCopyEnabled($0) }
                )
            )
            .toggleStyle(.checkbox)
            .font(.system(size: 11))
            .help(L10n.autoCopyHelp)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var textArea: some View {
        if let failure = content.failure {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 22))
                    .foregroundStyle(.orange)
                Text(failure.summary)
                    .font(.headline)
                if let detail = failure.detail, !detail.isEmpty {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                Text(L10n.rawOCRNotCopied)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if let notice = content.notice, content.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: "text.viewfinder")
                    .font(.system(size: 22))
                    .foregroundStyle(.secondary)
                Text(notice)
                    .font(.headline)
                Text(L10n.tryBetterImage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(store.ocrTextMode == .raw
                        ? L10n.rawOCRNotice
                        : L10n.paragraphNotice)
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if store.ocrTextMode == .raw {
                        Text(content.rawText)
                            .font(.system(size: 13 * store.state.fontScale, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityIdentifier("OCRRawText")
                    } else {
                        ForEach(Array(content.paragraphs.enumerated()), id: \.offset) { _, paragraph in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    if paragraph.isLowConfidence {
                                        Image(systemName: "exclamationmark.triangle.fill")
                                            .font(.system(size: 9))
                                            .foregroundStyle(.orange)
                                    }
                                    Text(L10n.lineCount(paragraph.lineCount))
                                        .font(.system(size: 9))
                                        .foregroundStyle(.tertiary)
                                }
                                Text(paragraph.text)
                                    .font(.system(size: 14 * store.state.fontScale))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .accessibilityIdentifier("OCRParagraph")
                        }
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var footer: some View {
        HStack(alignment: .center, spacing: 10) {
            Text(footerStatus)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: store.copyResults) {
                Label(L10n.copy, systemImage: "doc.on.doc")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(!store.canCopy)
            .accessibilityIdentifier("OCRCopyButton")

            Button(action: store.retry) {
                Label(L10n.retry, systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(!store.canRetry)
            .accessibilityIdentifier("OCRRetryButton")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private var footerStatus: String {
        if let feedback = store.ocrCopyFeedback {
            return feedback
        }
        if let failure = content.failure {
            return failure.isRetryable
                ? L10n.ocrFailedRetry
                : L10n.ocrFailedNoRetry
        }
        if !store.ocrAutoCopyEnabled {
            return L10n.autoCopyOff
        }
        if let message = content.autoCopyMessage {
            return message
        }
        return L10n.autoCopyOn
    }
}