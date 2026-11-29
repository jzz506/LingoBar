import AppKit
import CoreKit

/// Commands available from the menu-bar entry. Translation/OCR commands are
/// placeholders until the corresponding app pipelines are wired; absent
/// handlers leave the item disabled rather than faking execution.
public enum MenuBarCommand: String, CaseIterable, Sendable {
    case selectionTranslation
    case inputTranslation
    case screenshotTranslation
    case screenshotOCR
    case silentScreenshotOCR
    case settings
    case about
    case quit

    public var title: String {
        switch self {
        case .selectionTranslation: return L10n.translateSelection
        case .inputTranslation: return L10n.translateInput
        case .screenshotTranslation: return L10n.translateScreenshot
        case .screenshotOCR: return L10n.screenshotOCR
        case .silentScreenshotOCR: return L10n.silentScreenshotOCR
        case .settings: return L10n.settingsMenu
        case .about: return L10n.aboutApp
        case .quit: return L10n.quitApp
        }
    }
}

@MainActor
public protocol StatusItemHandling: AnyObject {
    var menu: NSMenu? { get set }
    func setImage(_ image: NSImage?)
    func setToolTip(_ text: String?)
    func remove()
}

@MainActor
public protocol StatusItemCreating {
    func makeStatusItem() -> StatusItemHandling
}

@MainActor
private final class SystemStatusItemHandle: StatusItemHandling {
    private let item: NSStatusItem
    private let bar: NSStatusBar

    init(item: NSStatusItem, bar: NSStatusBar) {
        self.item = item
        self.bar = bar
    }

    var menu: NSMenu? {
        get { item.menu }
        set { item.menu = newValue }
    }

    func setImage(_ image: NSImage?) {
        item.button?.image = image
        item.button?.image?.isTemplate = true
    }

    func setToolTip(_ text: String?) {
        item.button?.toolTip = text
    }

    func remove() {
        bar.removeStatusItem(item)
    }
}

@MainActor
public struct SystemStatusItemFactory: StatusItemCreating {
    public init() {}

    public func makeStatusItem() -> StatusItemHandling {
        let bar = NSStatusBar.system
        let item = bar.statusItem(withLength: NSStatusItem.squareLength)
        return SystemStatusItemHandle(item: item, bar: bar)
    }
}

@MainActor
private final class MenuBarActionTarget: NSObject {
    var actions: [MenuBarCommand: () -> Void] = [:]

    @objc func invoke(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let command = MenuBarCommand(rawValue: raw) else {
            return
        }
        actions[command]?()
    }
}

/// Owns exactly one status item. Install/uninstall are idempotent, and the
/// controller has no reference to HotkeyManager or FloatingPanelController.
@MainActor
public final class MenuBarController {
    private let factory: any StatusItemCreating
    private let actions: [MenuBarCommand: () -> Void]
    private let actionTarget = MenuBarActionTarget()
    private var handle: (any StatusItemHandling)?
    private var builtMenu: NSMenu?

    public private(set) var isInstalled = false

    public init(
        factory: any StatusItemCreating = SystemStatusItemFactory(),
        actions: [MenuBarCommand: () -> Void] = [:]
    ) {
        self.factory = factory
        self.actions = actions
        self.actionTarget.actions = actions
    }

    public func install() {
        guard !isInstalled else { return }
        let handle = factory.makeStatusItem()
        handle.setImage(NSImage(systemSymbolName: "character.bubble", accessibilityDescription: L10n.appName))
        handle.setToolTip(L10n.appName)
        let menu = buildMenu()
        handle.menu = menu
        self.handle = handle
        self.builtMenu = menu
        self.isInstalled = true
    }

    public func uninstall() {
        guard isInstalled else { return }
        handle?.remove()
        handle = nil
        builtMenu = nil
        isInstalled = false
    }

    /// Exposed for tests only; never used to mutate the live menu.
    public var menuForTesting: NSMenu? { builtMenu }

    /// Exposed for tests only; the production path is the menu action target.
    func dispatchForTesting(_ command: MenuBarCommand) {
        actions[command]?()
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu(title: L10n.appName)
        menu.autoenablesItems = false

        let header = NSMenuItem(title: L10n.appName, action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        for command in [
            MenuBarCommand.selectionTranslation,
            .inputTranslation,
            .screenshotTranslation,
            .screenshotOCR,
            .silentScreenshotOCR
        ] {
            let item = NSMenuItem(title: command.title, action: #selector(MenuBarActionTarget.invoke(_:)), keyEquivalent: "")
            item.target = actionTarget
            item.representedObject = command.rawValue
            item.isEnabled = actions[command] != nil
            if actions[command] == nil {
                item.toolTip = L10n.unavailable
            }
            menu.addItem(item)
        }

        menu.addItem(.separator())
        for command in [MenuBarCommand.settings, .about, .quit] {
            let item = NSMenuItem(title: command.title, action: #selector(MenuBarActionTarget.invoke(_:)), keyEquivalent: "")
            item.target = actionTarget
            item.representedObject = command.rawValue
            item.isEnabled = actions[command] != nil
            menu.addItem(item)
        }
        return menu
    }
}
