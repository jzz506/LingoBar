import AppKit
import CoreKit
import SwiftUI
import Testing
@testable import LingoBarApp

@Suite("Settings and diagnostics layout")
@MainActor
struct SettingsLayoutTests {
    private func model() -> SettingsModel {
        SettingsModel(
            store: InMemorySettingsStore(),
            permissions: PermissionCenter(probe: FakePermissionProbe(statuses: [:])),
            logs: LogBuffer()
        )
    }

    @Test("settings view lays out offscreen at its minimum size")
    func settingsLayout() {
        let hosting = NSHostingView(rootView: SettingsView(model: model()))
        hosting.frame = NSRect(x: 0, y: 0, width: 680, height: 560)
        hosting.layoutSubtreeIfNeeded()
        #expect(hosting.fittingSize.width >= 620)
        #expect(hosting.fittingSize.height >= 500)
    }

    @Test("log view lays out with empty and populated entries")
    func logLayout() {
        let empty = NSHostingView(
            rootView: LogView(query: .constant(LogQuery()), entries: [])
        )
        empty.frame = NSRect(x: 0, y: 0, width: 640, height: 420)
        empty.layoutSubtreeIfNeeded()
        #expect(empty.fittingSize.width > 0)
        #expect(empty.fittingSize.height > 0)

        let entry = LogEntry(level: .error, category: "provider", message: "request failed")
        let populated = NSHostingView(
            rootView: LogView(query: .constant(LogQuery()), entries: [entry])
        )
        populated.frame = NSRect(x: 0, y: 0, width: 640, height: 420)
        populated.layoutSubtreeIfNeeded()
        #expect(populated.fittingSize.height > 0)
    }

    @Test("app entry point is AppKit-owned and has no SwiftUI Settings scene")
    func entryPointHasNoSwiftUISettingsScene() throws {
        let testsDirectory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let mainSource = testsDirectory
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/LingoBarApp/main.swift")
        let source = try String(contentsOf: mainSource, encoding: .utf8)

        #expect(source.contains("NSApplication.shared"))
        #expect(!source.contains(": App {"))
        #expect(!source.contains("Settings {"))
    }
}