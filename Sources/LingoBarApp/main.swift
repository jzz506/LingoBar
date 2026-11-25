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
    private var composition: AppComposition?
    private var mainMenu: NSMenu?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // LSUIElement is also set in Info.plist; keep the policy explicit for
        // development builds launched outside the assembled bundle.
        NSApp.setActivationPolicy(.accessory)
        Log.app.info("Application launched")

        let composition = AppComposition.makeProduction()
        self.composition = composition

        installMainMenu()
        composition.installMenuBar()
    }

    func applicationWillTerminate(_ notification: Notification) {
        composition?.shutdown()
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
