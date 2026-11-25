import AppKit
import CoreKit
import SwiftUI

@MainActor
final class InputTranslationModel: ObservableObject {
    @Published var text: String = ""
    @Published private(set) var validationMessage: String?

    var onSubmit: ((String) -> Void)?
    var onCancel: (() -> Void)?

    func prepare(prefill: String) {
        text = prefill
        validationMessage = nil
    }

    func submit() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            validationMessage = "Enter some text before translating."
            return
        }
        validationMessage = nil
        onSubmit?(trimmed)
    }

    func cancel() {
        onCancel?()
    }
}

private struct InputTranslationView: View {
    @ObservedObject var model: InputTranslationModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Translate text")
                .font(.headline)
            TextEditor(text: $model.text)
                .font(.body)
                .frame(minHeight: 180)
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.secondary.opacity(0.35))
                )
            if let validationMessage = model.validationMessage {
                Text(validationMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("Cancel") { model.cancel() }
                    .keyboardShortcut(.cancelAction)
                Button("Translate") { model.submit() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(16)
        .frame(minWidth: 480, minHeight: 280)
    }
}

/// Lazily created input window. It is only constructed when the user chooses
/// Translate Input; startup creates no window and no text field.
@MainActor
final class InputTranslationPanelController: NSObject, InputTranslationPresenting, NSWindowDelegate {
    private let model = InputTranslationModel()
    private var window: NSWindow?

    func presentInput(
        prefill: String,
        onSubmit: @escaping (String) -> Void,
        onCancel: @escaping () -> Void
    ) {
        model.prepare(prefill: prefill)
        model.onSubmit = { [weak self] text in
            self?.dismissInput()
            onSubmit(text)
        }
        model.onCancel = { [weak self] in
            self?.dismissInput()
            onCancel()
        }

        let window = ensureWindow()
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window.makeFirstResponder(window.contentView)
    }

    func dismissInput() {
        model.onSubmit = nil
        model.onCancel = nil
        window?.orderOut(nil)
    }

    private func ensureWindow() -> NSWindow {
        if let window { return window }
        let hosting = NSHostingController(rootView: InputTranslationView(model: model))
        let window = NSWindow(contentViewController: hosting)
        window.title = "Translate Input"
        window.styleMask = [.titled, .closable]
        window.setContentSize(NSSize(width: 520, height: 320))
        window.minSize = NSSize(width: 480, height: 280)
        window.isReleasedWhenClosed = false
        window.delegate = self
        self.window = window
        return window
    }

    func windowWillClose(_ notification: Notification) {
        model.onSubmit = nil
        model.onCancel = nil
    }
}
