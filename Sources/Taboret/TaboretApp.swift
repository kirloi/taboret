import SwiftUI

@main
struct TaboretApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    private static let logo = Bundle.main.url(forResource: "menubar", withExtension: "svg").flatMap(NSImage.init(contentsOf:))

    var body: some Scene {
        MenuBarExtra {
            CabinetView().environment(Store.shared)
        } label: {
            // In its own colours, so not a template. `swift run` has no bundle to find it in.
            if let logo = Self.logo {
                Image(nsImage: logo).accessibilityLabel("Taboret")
            } else {
                Image(systemName: "cabinet.fill").accessibilityLabel("Taboret")
            }
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            // A menu bar app: no Dock icon. Info.plist says so too; this covers `swift run`.
            NSApp.setActivationPolicy(.accessory)
            Store.shared.start()
            Windows.showCabinet()
        }
    }

    /// Closing the window leaves the menu bar icon and the shortcuts working.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Opening the app again shows the window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        MainActor.assumeIsolated { Windows.showCabinet() }
        return false
    }
}
