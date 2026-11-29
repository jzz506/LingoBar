import AppKit
import CoreKit
import Testing
@testable import LingoBarApp

@Suite("Main menu")
@MainActor
struct MainMenuTests {
    @Test("builds app, edit and window menus")
    func buildsMenus() {
        let menu = MainMenuBuilder.build(
            settingsTarget: nil,
            settingsAction: Selector(("showSettings:"))
        )
        #expect(menu.items.count == 3)
        #expect(menu.items[0].submenu?.title == "LingoBar")
        #expect(menu.items[1].submenu?.title == L10n.editMenu)
        #expect(menu.items[2].submenu?.title == L10n.windowMenu)
    }

    @Test("settings item is wired and uses command comma")
    func settingsItem() throws {
        let menu = MainMenuBuilder.build(
            settingsTarget: nil,
            settingsAction: Selector(("showSettings:"))
        )
        let appMenu = try #require(menu.items.first?.submenu)
        let settings = try #require(appMenu.items.first { $0.title == L10n.settingsMenu })
        #expect(settings.keyEquivalent == ",")
        #expect(settings.action == Selector(("showSettings:")))
    }

    @Test("quit and standard editing selectors are present")
    func standardItems() throws {
        let menu = MainMenuBuilder.build(
            settingsTarget: nil,
            settingsAction: Selector(("showSettings:"))
        )
        let appMenu = try #require(menu.items.first?.submenu)
        let quit = try #require(appMenu.items.first { $0.title == L10n.quitApp })
        #expect(quit.keyEquivalent == "q")

        let editMenu = try #require(menu.items[1].submenu)
        let titles = editMenu.items.map(\.title)
        #expect(titles.contains(L10n.cut))
        #expect(titles.contains(L10n.copy))
        #expect(titles.contains(L10n.paste))
        #expect(titles.contains(L10n.selectAll))
    }
}