import SwiftUI

@main
struct TaboretApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            CabinetView().environment(Store.shared)
        } label: {
            MenuBarLabel()
        }
        .menuBarExtraStyle(.window)
    }
}

private struct MenuBarLabel: View {
    var body: some View {
        if let image = Store.shared.menuBarIcon.image {
            Image(nsImage: image).accessibilityLabel("Taboret")
        } else {
            Image(systemName: "cabinet.fill").accessibilityLabel("Taboret")
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            // A menu bar app: no Dock icon. Info.plist says so too; this covers `swift run`.
            NSApp.setActivationPolicy(.accessory)
            Store.shared.start()
            // Opened by hand it shows its window; at login it stays out of the way.
            let event = NSAppleEventManager.shared().currentAppleEvent
            let atLogin = event?.eventID == kAEOpenApplication
                && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
            if !atLogin { Windows.showCabinet() }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { Updates.shared.finish() }
    }

    /// Closing the window leaves the menu bar icon and the shortcuts working.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Opening the app again shows the window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        MainActor.assumeIsolated { Windows.showCabinet() }
        return false
    }
}
