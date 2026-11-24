import CoreGraphics
import Foundation

/// A keyboard command that belongs to the panel, never to the global registry.
public enum PanelKeyboardCommand: Equatable, Sendable {
    case close
    case togglePin
    case retry
    case increaseFont
    case decreaseFont
}

/// Testable keyboard intent. The production panel converts NSEvent into this
/// value; tests construct it directly and never install an event monitor.
public struct PanelKeyboardInput: Equatable, Sendable {
    public let keyCode: UInt16
    public let modifiers: KeyModifiers

    public init(keyCode: UInt16, modifiers: KeyModifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }
}

public enum PanelKeyboardMapper {
    private static let wKey: UInt16 = 0x0D
    private static let pKey: UInt16 = 0x23
    private static let rKey: UInt16 = 0x0F
    private static let equalsKey: UInt16 = 0x18
    private static let minusKey: UInt16 = 0x1B
    private static let keypadPlusKey: UInt16 = 0x45
    private static let keypadMinusKey: UInt16 = 0x4E

    /// Maps only the documented panel-local shortcuts. Command+S is deliberately
    /// absent because Favorite is a P1 feature.
    public static func command(for input: PanelKeyboardInput) -> PanelKeyboardCommand? {
        let key = input.keyCode
        let modifiers = input.modifiers

        if key == KeyCode.escape && modifiers.isEmpty {
            return .close
        }
        if key == wKey && modifiers == .command {
            return .close
        }
        if key == pKey && modifiers == .command {
            return .togglePin
        }
        if key == rKey && modifiers == .command {
            return .retry
        }
        if (key == equalsKey || key == keypadPlusKey)
            && (modifiers == .command || modifiers == [.command, .shift]) {
            return .increaseFont
        }
        if (key == minusKey || key == keypadMinusKey) && modifiers == .command {
            return .decreaseFont
        }
        return nil
    }
}


/// A user-readable, already-sanitized failure. Provider/network details are
/// supplied separately and must not contain keys or selected text.
public struct TranslationPanelFailure: Equatable, Sendable {
    public let summary: String
    public let detail: String?
    public let isRetryable: Bool

    public init(summary: String, detail: String? = nil, isRetryable: Bool = true) {
        self.summary = summary
        self.detail = detail
        self.isRetryable = isRetryable
    }
}

public enum TranslationPanelContent: Equatable, Sendable {
    case empty
    case loading
    case results([TranslationResult])
    case error(TranslationPanelFailure)
    /// OCR results are a distinct content kind: the panel reuses its placement,
    /// pinning and font controls, but never treats OCR text as a translation.
    case ocr(OCRPanelContent)

    public var canRetry: Bool {
        switch self {
        case .results, .error:
            return true
        case let .ocr(content):
            return content.failure?.isRetryable ?? true
        case .empty, .loading:
            return false
        }
    }

    public var copyText: String? {
        switch self {
        case let .results(results):
            let text = results
                .map(\.text)
                .filter { !$0.isEmpty }
                .joined(separator: "\n\n")
            return text.isEmpty ? nil : text
        case let .ocr(content):
            return content.text(for: .paragraphs)
        case .empty, .loading, .error:
            return nil
        }
    }
}

public enum PanelCommandOutcome: Equatable, Sendable {
    case none
    case close
    case retry
}

/// Pure panel state. Rendering and NSPanel lifecycle live elsewhere so every
/// transition can be tested without a window server.
public struct TranslationPanelState: Equatable, Sendable {
    public static let minimumFontScale: CGFloat = 0.8
    public static let maximumFontScale: CGFloat = 1.6
    public static let fontScaleStep: CGFloat = 0.1

    public private(set) var isVisible: Bool
    public private(set) var isPinned: Bool
    public private(set) var width: CGFloat
    public private(set) var maximumHeightMode: PanelMaximumHeightMode
    public private(set) var fontScale: CGFloat
    public private(set) var positioningMode: PanelPositioningMode
    public private(set) var content: TranslationPanelContent
    public private(set) var sourceLanguage: Locale.Language?
    public private(set) var targetLanguage: Locale.Language
    public private(set) var providerLabel: String?

    public init(
        settings: AppSettings = .defaults,
        width: CGFloat = PanelSizeConstraints.standard.defaultWidth,
        maximumHeightMode: PanelMaximumHeightMode = .seventyPercent,
        fontScale: CGFloat = 1.0,
        positioningMode: PanelPositioningMode = .nearMouse,
        content: TranslationPanelContent = .empty,
        providerLabel: String? = nil
    ) {
        self.isVisible = false
        self.isPinned = false
        self.width = PanelSizeConstraints.standard.clampedWidth(
            width,
            availableWidth: PanelSizeConstraints.standard.maximumWidth
        )
        self.maximumHeightMode = maximumHeightMode
        self.fontScale = Self.clampedFontScale(fontScale)
        self.positioningMode = positioningMode
        self.content = content
        self.sourceLanguage = settings.sourceLanguage
        self.targetLanguage = settings.targetLanguage
        self.providerLabel = providerLabel
    }

    public mutating func show() {
        isVisible = true
    }

    public mutating func hide() {
        isVisible = false
    }

    /// Closing hides the panel and clears the transient pin. Width, font scale
    /// and placement preferences survive so the next invocation is predictable.
    public mutating func close() {
        isVisible = false
        isPinned = false
    }

    public mutating func togglePin() {
        isPinned.toggle()
    }

    public mutating func setPinned(_ pinned: Bool) {
        isPinned = pinned
    }

    public mutating func setWidth(_ width: CGFloat) {
        self.width = PanelSizeConstraints.standard.clampedWidth(
            width,
            availableWidth: PanelSizeConstraints.standard.maximumWidth
        )
    }

    public mutating func setMaximumHeightMode(_ mode: PanelMaximumHeightMode) {
        maximumHeightMode = mode
    }

    public mutating func setPositioningMode(_ mode: PanelPositioningMode) {
        positioningMode = mode
    }

    public mutating func setContent(_ content: TranslationPanelContent) {
        self.content = content
    }

    public mutating func setProviderLabel(_ label: String?) {
        providerLabel = label
    }

    public mutating func increaseFontScale() {
        fontScale = Self.clampedFontScale(fontScale + Self.fontScaleStep)
    }

    public mutating func decreaseFontScale() {
        fontScale = Self.clampedFontScale(fontScale - Self.fontScaleStep)
    }

    /// Applies a panel-local command. `retry` is only a request; the injected
    /// callback decides whether a request can actually be made.
    public mutating func handle(_ command: PanelKeyboardCommand) -> PanelCommandOutcome {
        switch command {
        case .close:
            close()
            return .close
        case .togglePin:
            togglePin()
            return .none
        case .retry:
            return content.canRetry ? .retry : .none
        case .increaseFont:
            increaseFontScale()
            return .none
        case .decreaseFont:
            decreaseFontScale()
            return .none
        }
    }

    private static func clampedFontScale(_ value: CGFloat) -> CGFloat {
        guard value.isFinite else { return 1.0 }
        return min(max(value, minimumFontScale), maximumFontScale)
    }
}
