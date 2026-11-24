import AppKit
import CoreKit
import SwiftUI

@main
struct LingoBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // Menu-bar-only app: do not create a main window at launch. Settings
        // are opened explicitly through the status item or the app menu.
        Settings {
            EmptyView()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var settingsWindowController: SettingsWindowController?
    private var menuBarController: MenuBarController?
    private var mainMenu: NSMenu?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // LSUIElement is also set in Info.plist; keep the policy explicit for
        // development builds launched outside the assembled bundle.
        NSApp.setActivationPolicy(.accessory)
        Log.app.info("Application launched")
        installMainMenu()
        installMenuBar()
    }

    func applicationWillTerminate(_ notification: Notification) {
        menuBarController?.uninstall()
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

    private func installMenuBar() {
        let controller = MenuBarController(actions: [
            .settings: { [weak self] in self?.showSettings(nil) },
            .about: { NSApp.orderFrontStandardAboutPanel(nil) },
            .quit: { NSApp.terminate(nil) }
        ])
        controller.install()
        menuBarController = controller
    }

    @objc func showSettings(_ sender: Any?) {
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController()
        }
        settingsWindowController?.show()
    }
}
