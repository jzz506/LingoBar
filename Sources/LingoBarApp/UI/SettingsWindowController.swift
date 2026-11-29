import CoreKit
import AppKit
import SwiftUI

/// Lazily created, single settings window. No window is constructed at launch.
@MainActor
public final class SettingsWindowController: NSWindowController {
    public convenience init(model: SettingsModel = SettingsModel()) {
        let hosting = NSHostingController(rootView: SettingsView(model: model))
        let window = NSWindow(contentViewController: hosting)
        window.title = L10n.settingsWindowTitle
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.setContentSize(NSSize(width: 680, height: 560))
        window.minSize = NSSize(width: 620, height: 500)
        window.isReleasedWhenClosed = false
        window.center()
        window.setFrameAutosaveName("LingoBar.SettingsWindow")
        self.init(window: window)
        model.onExportLogs = { entries in
            LogExportPanel.export(entries)
        }
    }

    public func show() {
        guard let window else { return }
        showWindow(nil)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
