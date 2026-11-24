import AppKit
import CoreKit
import SwiftUI

@main
struct LingoBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup(LingoBarCore.applicationName) {
            SkeletonView()
        }
        .defaultSize(width: 460, height: 280)
        .windowResizability(.contentSize)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // LSUIElement is also set in Info.plist; keep the policy explicit for
        // development builds launched outside the assembled bundle.
        NSApp.setActivationPolicy(.accessory)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

private struct SkeletonView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(LingoBarCore.applicationName)
                .font(.largeTitle.bold())

            Text("Application skeleton")
                .font(.title3)
                .foregroundStyle(.secondary)

            Divider()

            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
                GridRow {
                    Text("Version").foregroundStyle(.secondary)
                    Text("\(LingoBarCore.marketingVersion) (\(LingoBarCore.buildVersion))")
                }
                GridRow {
                    Text("Bundle").foregroundStyle(.secondary)
                    Text(LingoBarCore.bundleIdentifier)
                }
                GridRow {
                    Text("Minimum macOS").foregroundStyle(.secondary)
                    Text(LingoBarCore.minimumSystemVersion)
                }
            }
            .font(.callout)

            Spacer(minLength: 8)

            Text("Translation and OCR are not implemented in this build.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .frame(minWidth: 420, minHeight: 240, alignment: .topLeading)
    }
}
