import CoreGraphics
import Foundation
import Testing
@testable import CoreKit

@Suite("Core coverage edges")
struct CoreCoverageTests {
    @Test("log convenience methods write redacted entries")
    func logConvenience() {
        let buffer = LogBuffer(capacity: 20)
        let log = Log(subsystem: "test.lingobar", category: "coverage", buffer: buffer)

        log.debug("debug sk-secret-value")
        log.info("info Bearer abc.def")
        log.warning("warning api_key=very-secret")
        log.error("error cookie=session-value")
        log.log(.info, "plain message")

        let entries = buffer.allEntries()
        #expect(entries.count == 5)
        #expect(entries.allSatisfy { !$0.message.contains("sk-secret-value") })
        #expect(entries.allSatisfy { !$0.message.contains("abc.def") })
        #expect(entries.allSatisfy { !$0.message.contains("very-secret") })
        #expect(entries.allSatisfy { !$0.message.contains("session-value") })
        #expect(entries.last?.message == "plain message")
    }

    @Test("redactor leaves ordinary diagnostics unchanged")
    func redactorOrdinary() {
        let text = "provider=ollama status=ready temperature=0.2"
        #expect(LogRedactor.redact(text) == text)
    }

    @Test("database rejects non-positive and duplicate migration versions")
    func invalidMigrationPlans() {
        do {
            _ = try Database(path: ":memory:", migrations: [Migration(version: 0, sql: "SELECT 1")])
            Issue.record("expected non-positive rejection")
        } catch let error as DatabaseError {
            #expect(error == .invalidMigrationPlan("versions must be positive"))
        } catch {
            Issue.record("unexpected error")
        }

        do {
            _ = try Database(path: ":memory:", migrations: [
                Migration(version: 1, sql: "SELECT 1"),
                Migration(version: 1, sql: "SELECT 2")
            ])
            Issue.record("expected duplicate rejection")
        } catch let error as DatabaseError {
            #expect(error == .invalidMigrationPlan("duplicate version 1"))
        } catch {
            Issue.record("unexpected error")
        }
    }

    @Test("database reports an open failure without crashing")
    func openFailure() {
        do {
            _ = try Database(path: "/nonexistent/lingobar/coverage.sqlite", migrations: [])
            Issue.record("expected open failure")
        } catch let error as DatabaseError {
            if case .openFailed = error {} else { Issue.record("unexpected \(error)") }
        } catch {
            Issue.record("unexpected error")
        }
    }

    @Test("database reports unknown tables and closes idempotently")
    func unknownTableAndClose() throws {
        let db = try Database(path: ":memory:", migrations: [])
        #expect(try db.tableExists("missing") == false)
        do {
            _ = try db.tableColumns("missing")
            Issue.record("expected unknown table")
        } catch let error as DatabaseError {
            #expect(error == .unknownTable("missing"))
        }
        db.close()
        db.close()
        do {
            _ = try db.schemaVersion()
            Issue.record("expected closed error")
        } catch let error as DatabaseError {
            #expect(error == .closed)
        }
    }

    @Test("positioner supports every edge mode on one display")
    func positionerEdges() {
        let screen = PanelScreenGeometry(
            frame: CGRect(x: -1920, y: 0, width: 1920, height: 1080),
            visibleFrame: CGRect(x: -1920, y: 0, width: 1920, height: 1040)
        )
        let positioner = PanelPositioner()
        let size = CGSize(width: 420, height: 320)
        let mouse = CGPoint(x: -1000, y: 500)

        for mode in [PanelPositioningMode.top, .bottom, .left, .right, .center] {
            let frame = positioner.position(
                requestedSize: size,
                screens: [screen],
                mouse: mouse,
                mode: mode,
                heightMode: .full
            )
            #expect(frame.width == 420)
            #expect(frame.height == 320)
            #expect(screen.visibleFrame.contains(frame) || screen.visibleFrame.intersects(frame))
        }

        let previous = positioner.position(
            requestedSize: size,
            screens: [screen],
            mouse: mouse,
            mode: .previous,
            previousOrigin: CGPoint(x: -1800, y: 700)
        )
        #expect(previous.origin == CGPoint(x: -1800, y: 700))
    }

    @Test("permission guidance names the exact settings location")
    func permissionGuidance() {
        for kind in PermissionKind.allCases {
            let state = PermissionState(kind: kind, status: .denied)
            #expect(state.kind == kind)
        }
        #expect(PermissionKind.accessibility.guidance.contains(L10n.permissionAccessibility))
        #expect(PermissionKind.screenRecording.guidance.contains(L10n.permissionScreenRecording))
        #expect(PermissionKind.automation.guidance.contains(L10n.permissionAutomation))
    }

    @Test("key modifier flags and ordering cover all supported bits")
    func modifierFlags() {
        let all: KeyModifiers = [.command, .option, .control, .shift]
        #expect(all.carbonFlags != 0)
        #expect(all.displayOrder == [.control, .option, .shift, .command])
        #expect(KeyModifiers.command.carbonFlags != 0)
        #expect(KeyModifiers.option.carbonFlags != 0)
        #expect(KeyModifiers.control.carbonFlags != 0)
        #expect(KeyModifiers.shift.carbonFlags != 0)
        #expect(KeyModifiers(rawValue: 1 << 9).hasUnsupportedBits)
        #expect(KeyModifiers(rawValue: 0).isEmpty)
    }

    @Test("key code helpers identify enter and modifier keys")
    func keyCodeHelpers() {
        #expect(KeyCode.isReturnOrEnter(KeyCode.returnKey))
        #expect(KeyCode.isReturnOrEnter(KeyCode.keypadEnter))
        #expect(!KeyCode.isReturnOrEnter(0x00))
        #expect(KeyCode.isModifierKey(0x36))
        #expect(!KeyCode.isModifierKey(0x00))
        #expect(KeyCode.label(for: 0x00) == "A")
        #expect(KeyCode.code(for: "a") == 0x00)
        #expect(KeyCode.code(for: "enter") == KeyCode.returnKey)
        #expect(KeyCode.code(for: "not-a-key") == nil)
    }

    @Test("shortcut parsing rejects malformed and unsupported forms")
    func shortcutParsingEdges() throws {
        #expect(throws: KeyComboError.malformed("empty string")) {
            try KeyCombo.parse("   ")
        }
        #expect(throws: KeyComboError.malformed("empty component")) {
            try KeyCombo.parse("Option++D")
        }
        #expect(throws: KeyComboError.unsupportedModifier("Hyper")) {
            try KeyCombo.parse("Hyper+D")
        }
        #expect(throws: KeyComboError.unsupportedKey("NOPE")) {
            try KeyCombo.parse("Option+NOPE")
        }
        let combo = try KeyCombo.parse("⌃⌥⇧⌘D")
        #expect(combo.display == "⌃+⌥+⇧+⌘+D")
    }

    @Test("positioner handles missing screens, nil mouse, tiny and huge displays")
    func positionerFallbacks() {
        let positioner = PanelPositioner()
        let size = CGSize(width: 2000, height: 0)
        let empty = positioner.position(
            requestedSize: size,
            screens: [],
            mouse: nil,
            mode: .center
        )
        #expect(empty == .zero)

        let tiny = PanelScreenGeometry(
            frame: CGRect(x: 0, y: 0, width: 200, height: 100),
            visibleFrame: CGRect(x: 0, y: 0, width: 200, height: 90)
        )
        let tinyFrame = positioner.position(
            requestedSize: size,
            screens: [tiny],
            mouse: nil,
            mode: .center,
            heightMode: .seventyPercent
        )
        #expect(tinyFrame.width == 200)
        #expect(tinyFrame.height <= 63)

        let normal = PanelScreenGeometry(
            frame: CGRect(x: 0, y: 0, width: 1600, height: 1000),
            visibleFrame: CGRect(x: 0, y: 0, width: 1600, height: 950)
        )
        let clamped = positioner.position(
            requestedSize: size,
            screens: [normal],
            mouse: CGPoint(x: 100, y: 100),
            mode: .nearMouse,
            heightMode: .full
        )
        #expect(clamped.width == 900)
        #expect(clamped.height > 0)
    }
}
