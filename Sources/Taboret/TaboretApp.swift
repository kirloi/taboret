import SwiftUI

@main
struct TaboretApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra("Taboret", systemImage: "cabinet.fill") {
            CabinetView().environment(Store.shared)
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
        }
    }

    /// Opening the app again shows the cabinet, in case the menu bar icon is out of sight.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        MainActor.assumeIsolated { Windows.showCabinet() }
        return false
    }
}
