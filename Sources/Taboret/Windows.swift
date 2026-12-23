import SwiftUI

/// The cabinet as a window, and the settings.
@MainActor
enum Windows {
    private static var cabinet: NSWindow?
    private static var settings: NSWindow?
    private static var closing: NSObjectProtocol?

    static func showCabinet() {
        if cabinet == nil {
            let window = make(CabinetView(isWindow: true), title: "Taboret")
            window.styleMask.insert(.miniaturizable)
            // With its window open the app is in the Dock and in ⌘Tab; closed, only in the menu bar.
            closing = NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification, object: window, queue: .main
            ) { _ in
                MainActor.assumeIsolated { _ = NSApp.setActivationPolicy(.accessory) }
            }
            cabinet = window
            applyLevel()
        }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        cabinet?.makeKeyAndOrderFront(nil)
    }

    static func applyLevel() {
        cabinet?.level = Store.shared.floats ? .floating : .normal
    }

    static func showSettings() {
        if settings == nil { settings = make(SettingsView(), title: "Taboret Settings") }
        NSApp.activate()
        settings?.makeKeyAndOrderFront(nil)
    }

    /// A window in the cabinet's look: grey to the very top, no title bar of its own.
    private static func make(_ view: some View, title: String) -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(
            rootView: view.environment(Store.shared).background(Brand.page.ignoresSafeArea())))
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = title
        window.isReleasedWhenClosed = false
        window.isMovableByWindowBackground = true
        window.center()
        return window
    }
}
