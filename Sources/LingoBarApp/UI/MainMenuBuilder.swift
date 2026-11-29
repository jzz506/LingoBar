import AppKit
import CoreKit

/// Pure, inspectable application menu construction. Tests inspect the menu
/// without launching the application or creating a window.
@MainActor
public enum MainMenuBuilder {
    public static func build(
        settingsTarget: AnyObject?,
        settingsAction: Selector?
    ) -> NSMenu {
        let appName = LingoBarCore.applicationName
        let mainMenu = NSMenu(title: L10n.mainMenu)

        let appItem = NSMenuItem()
        let appMenu = NSMenu(title: appName)
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        let about = NSMenuItem(
            title: L10n.aboutApp,
            action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: ""
        )
        appMenu.addItem(about)
        appMenu.addItem(.separator())

        let settings = NSMenuItem(
            title: L10n.settingsMenu,
            action: settingsAction,
            keyEquivalent: ","
        )
        settings.target = settingsTarget
        appMenu.addItem(settings)
        appMenu.addItem(.separator())

        let servicesItem = NSMenuItem(title: L10n.services, action: nil, keyEquivalent: "")
        let services = NSMenu(title: L10n.services)
        servicesItem.submenu = services
        appMenu.addItem(servicesItem)
        appMenu.addItem(.separator())

        let hide = NSMenuItem(
            title: L10n.hideApp,
            action: #selector(NSApplication.hide(_:)),
            keyEquivalent: "h"
        )
        appMenu.addItem(hide)

        let hideOthers = NSMenuItem(
            title: L10n.hideOthers,
            action: #selector(NSApplication.hideOtherApplications(_:)),
            keyEquivalent: "h"
        )
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(hideOthers)

        appMenu.addItem(
            NSMenuItem(
                title: L10n.showAll,
                action: #selector(NSApplication.unhideAllApplications(_:)),
                keyEquivalent: ""
            )
        )
        appMenu.addItem(.separator())
        appMenu.addItem(
            NSMenuItem(
                title: L10n.quitApp,
                action: #selector(NSApplication.terminate(_:)),
                keyEquivalent: "q"
            )
        )

        mainMenu.addItem(makeEditMenu())
        mainMenu.addItem(makeWindowMenu())
        return mainMenu
    }

    private static func makeEditMenu() -> NSMenuItem {
        let item = NSMenuItem()
        let menu = NSMenu(title: L10n.editMenu)
        item.submenu = menu

        menu.addItem(NSMenuItem(title: L10n.undo, action: Selector(("undo:")), keyEquivalent: "z"))
        let redo = NSMenuItem(title: L10n.redo, action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        menu.addItem(redo)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: L10n.cut, action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        menu.addItem(NSMenuItem(title: L10n.copy, action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        menu.addItem(NSMenuItem(title: L10n.paste, action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        menu.addItem(NSMenuItem(title: L10n.selectAll, action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        return item
    }

    private static func makeWindowMenu() -> NSMenuItem {
        let item = NSMenuItem()
        let menu = NSMenu(title: L10n.windowMenu)
        item.submenu = menu
        menu.addItem(NSMenuItem(title: L10n.minimize, action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
        menu.addItem(NSMenuItem(title: L10n.zoom, action: #selector(NSWindow.performZoom(_:)), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: L10n.bringAllToFront, action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: ""))
        return item
    }
}
