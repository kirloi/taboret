import SwiftUI

/// The two windows the menu bar panel can't be: the pinned cabinet and the settings.
@MainActor
enum Windows {
    private static var cabinet: NSPanel?
    private static var settings: NSWindow?

    static func showCabinet() {
        if cabinet == nil {
            let panel = NSPanel(contentViewController: NSHostingController(
                rootView: CabinetView(isPinned: true).environment(Store.shared)))
            panel.styleMask = [.titled, .closable, .fullSizeContentView]
            panel.titlebarAppearsTransparent = true
            panel.titleVisibility = .hidden
            panel.title = "Taboret"
            panel.level = .floating
            panel.hidesOnDeactivate = false
            panel.isReleasedWhenClosed = false
            panel.isMovableByWindowBackground = true
            panel.center()
            cabinet = panel
        }
        NSApp.activate()
        cabinet?.makeKeyAndOrderFront(nil)
    }

    static func showSettings() {
        if settings == nil {
            let window = NSWindow(contentViewController: NSHostingController(
                rootView: SettingsView().environment(Store.shared)))
            window.styleMask = [.titled, .closable]
            window.title = "Taboret Settings"
            window.isReleasedWhenClosed = false
            window.center()
            settings = window
        }
        NSApp.activate()
        settings?.makeKeyAndOrderFront(nil)
    }
}
