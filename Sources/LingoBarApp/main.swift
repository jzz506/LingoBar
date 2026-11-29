import AppKit
import CoreKit

/// AppKit application entry point.
///
/// LingoBar is a menu-bar-only app. It must not use SwiftUI's `App`/`Settings`
/// scene graph: when `Settings` is the only scene, macOS opens an empty
/// system-owned settings window at launch. That window has no relation to the
/// real `SettingsWindowController` and made the app look unusable.
@main
enum LingoBarMain {
    @MainActor private static var delegate: AppDelegate?

    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        Self.delegate = delegate
        app.delegate = delegate
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var composition: AppComposition?
    private var mainMenu: NSMenu?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // LSUIElement is also set in Info.plist; keep the policy explicit for
        // development builds launched outside the assembled bundle.
        NSApp.setActivationPolicy(.accessory)
        Log.app.info(L10n.applicationLaunched)

        let composition = AppComposition.makeProduction()
        self.composition = composition

        installMainMenu()
        composition.installMenuBar()
    }

    func applicationWillTerminate(_ notification: Notification) {
        composition?.shutdown()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        // Returning from System Settings after granting a permission should be
        // reflected without requiring a full app relaunch. This is read-only.
        composition?.refreshPermissions()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private func installMainMenu() {
        let menu = MainMenuBuilder.build(
            settingsTarget: self,
            settingsAction: #selector(showSettings(_:))
        )
        NSApp.mainMenu = menu
        mainMenu = menu
    }

    @objc func showSettings(_ sender: Any?) {
        composition?.showSettings()
    }
}
