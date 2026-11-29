import AppKit
import CoreKit
import Testing
@testable import LingoBarApp

@MainActor
private final class FakeStatusItem: StatusItemHandling {
    var menu: NSMenu?
    var image: NSImage?
    var toolTip: String?
    var removed = false

    func setImage(_ image: NSImage?) {
        self.image = image
    }

    func setToolTip(_ text: String?) {
        self.toolTip = text
    }

    func remove() {
        removed = true
    }
}

@MainActor
private final class FakeStatusFactory: StatusItemCreating {
    let item = FakeStatusItem()
    var createdCount = 0

    func makeStatusItem() -> StatusItemHandling {
        createdCount += 1
        return item
    }
}

@Suite("Menu bar controller")
@MainActor
struct MenuBarTests {
    @Test("installs one status item with lifecycle-safe install and uninstall")
    func lifecycle() {
        let factory = FakeStatusFactory()
        let controller = MenuBarController(factory: factory, actions: [:])

        controller.install()
        #expect(controller.isInstalled)
        #expect(factory.createdCount == 1)
        #expect(factory.item.image != nil)
        #expect(factory.item.toolTip == "LingoBar")
        #expect(factory.item.removed == false)

        controller.install()
        #expect(factory.createdCount == 1)

        controller.uninstall()
        #expect(controller.isInstalled == false)
        #expect(factory.item.removed)
    }

    @Test("menu contains actions and enables only wired commands")
    func menuItems() throws {
        let factory = FakeStatusFactory()
        let controller = MenuBarController(factory: factory, actions: [
            .settings: {},
            .quit: {}
        ])
        controller.install()
        defer { controller.uninstall() }

        let menu = try #require(controller.menuForTesting)
        let titles = menu.items.map(\.title)
        #expect(titles.contains(L10n.translateSelection))
        #expect(titles.contains(L10n.screenshotOCR))
        #expect(titles.contains(L10n.settingsMenu))
        #expect(titles.contains(L10n.quitApp))

        let selection = try #require(menu.items.first { $0.title == L10n.translateSelection })
        #expect(selection.isEnabled == false)
        let settings = try #require(menu.items.first { $0.title == L10n.settingsMenu })
        #expect(settings.isEnabled)
        let quit = try #require(menu.items.first { $0.title == L10n.quitApp })
        #expect(quit.isEnabled)
    }

    @Test("dispatch reaches the injected closure")
    func dispatch() {
        let factory = FakeStatusFactory()
        var settingsCalls = 0
        var quitCalls = 0
        let controller = MenuBarController(factory: factory, actions: [
            .settings: { settingsCalls += 1 },
            .quit: { quitCalls += 1 }
        ])
        controller.install()
        defer { controller.uninstall() }

        controller.dispatchForTesting(.settings)
        controller.dispatchForTesting(.quit)
        #expect(settingsCalls == 1)
        #expect(quitCalls == 1)
    }

    @Test("reinstall after uninstall is supported")
    func reinstall() {
        let factory = FakeStatusFactory()
        let controller = MenuBarController(factory: factory)
        controller.install()
        controller.uninstall()
        controller.install()
        #expect(controller.isInstalled)
        #expect(factory.createdCount == 2)
    }
}