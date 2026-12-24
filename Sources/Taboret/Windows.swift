import SwiftUI

/// The cabinet as a window, and the settings.
@MainActor
enum Windows {
    private static var cabinet: NSWindow?
    private static var settings: NSWindow?
    private static var closing: NSObjectProtocol?
    private static let sides = Sides()

    static func showCabinet() {
        if cabinet == nil {
            let window = make(CabinetView(isWindow: true), title: "Taboret")
            window.styleMask.formUnion([.miniaturizable, .resizable])
            window.collectionBehavior = .fullScreenNone
            window.delegate = sides
            // Without its limits, or the size of the content would also be the only one allowed.
            (window.contentViewController as? NSHostingController<AnyView>)?.sizingOptions = .preferredContentSize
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
        // AppKit would put a focus ring on the first drawer. Tab still starts there; the clipboard's search keeps it.
        if Store.shared.openDrawer != .clipboard { Task { cabinet?.makeFirstResponder(nil) } }
    }

    static func applyLevel() {
        cabinet?.level = Store.shared.floats ? .floating : .normal
    }

    static func showSettings(_ page: SettingsPage? = nil) {
        if let page { Store.shared.settingsPage = page }
        if settings == nil { settings = make(SettingsView(), title: "Taboret Settings") }
        NSApp.activate()
        settings?.makeKeyAndOrderFront(nil)
        // As above: no focus ring on the first tab until Tab is pressed.
        Task { settings?.makeFirstResponder(nil) }
    }

    /// A window in the cabinet's look: grey to the very top, no title bar of its own.
    private static func make(_ view: some View, title: String) -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(
            rootView: AnyView(view.environment(Store.shared)
                // Dragged by its background only. AppKit's own setting would also move the
                // window while a colour slider is being dragged.
                .background(Brand.page.ignoresSafeArea().gesture(WindowDragGesture())))))
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = title
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }
}

/// The window is as large as its drawers. Dragging a side makes the open one wider, and the window follows.
private final class Sides: NSObject, NSWindowDelegate {
    func windowWillResize(_ window: NSWindow, to size: NSSize) -> NSSize {
        let store = Store.shared
        guard store.openDrawer != nil else { return window.frame.size }
        let rest = window.frame.width - store.openWidth
        store.openWidth = Store.widths.clamp(size.width - rest)
        return NSSize(width: rest + store.openWidth, height: window.frame.height)
    }
}
