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
        .accessibilityLabel("LingoBar OCR result")
        .accessibilityIdentifier("OCRResultPanel")
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("OCR Result")
                    .font(.system(size: 13, weight: .semibold))
                Text(content.providerLabel)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if content.lowConfidenceCount > 0 {
                Label(
                    "\(content.lowConfidenceCount) low confidence",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.orange)
                .help("Low-confidence OCR lines are kept unchanged and marked.")
            }

            Button(action: store.togglePin) {
                Image(systemName: store.state.isPinned ? "pin.fill" : "pin")
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .help(store.state.isPinned ? "Unpin panel" : "Pin panel")
            .accessibilityLabel(store.state.isPinned ? "Unpin panel" : "Pin panel")

            Button(action: store.requestClose) {
                Image(systemName: "xmark")
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .help("Close panel")
            .accessibilityLabel("Close panel")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var modePicker: some View {
        HStack(spacing: 10) {
            Picker(
                "OCR text mode",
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
                "Auto-copy",
                isOn: Binding(
                    get: { store.ocrAutoCopyEnabled },
                    set: { store.setOCRAutoCopyEnabled($0) }
                )
            )
            .toggleStyle(.checkbox)
            .font(.system(size: 11))
            .help("Copy the selected OCR view as plain text; this replaces the clipboard.")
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
                Text("Raw OCR was not copied. Retry after adjusting the crop or image.")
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
                Text("Try a tighter crop or a clearer image. Raw OCR was not modified.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(store.ocrTextMode == .raw
                        ? "Raw OCR output, joined in recognizer order. Characters are not corrected."
                        : "Paragraphs are grouped from the raw OCR lines. Characters are not corrected.")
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
                                    Text(paragraph.lineCount == 1 ? "1 line" : "\(paragraph.lineCount) lines")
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
                Label("Copy", systemImage: "doc.on.doc")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(!store.canCopy)
            .accessibilityIdentifier("OCRCopyButton")

            Button(action: store.retry) {
                Label("Retry", systemImage: "arrow.clockwise")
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
                ? "OCR failed; retry is available."
                : "OCR failed; this error is not retryable."
        }
        if !store.ocrAutoCopyEnabled {
            return "Auto-copy is off; copy is manual."
        }
        if let message = content.autoCopyMessage {
            return message
        }
        return "Auto-copy is on; replaces the clipboard with plain text."
    }
}