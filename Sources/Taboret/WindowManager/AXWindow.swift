import AppKit

/// Another app's window, through the Accessibility API. Frames have their origin at the
/// top left of the main screen.
struct AXWindow {
    let element: AXUIElement

    /// The window in use in an app.
    static func focused(pid: pid_t) -> AXWindow? {
        let app = AXUIElementCreateApplication(pid)
        // An app that hangs must not hang Taboret with it.
        AXUIElementSetMessagingTimeout(app, 0.5)
        for name in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] {
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(app, name as CFString, &value) == .success, let value,
                  CFGetTypeID(value) == AXUIElementGetTypeID() else { continue }
            return AXWindow(element: value as! AXUIElement)
        }
        return nil
    }

    var isFullScreen: Bool {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, "AXFullScreen" as CFString, &value) == .success && (value as? Bool) == true
    }

    var frame: CGRect? {
        var point = CGPoint.zero, size = CGSize.zero
        guard let p = axValue(kAXPositionAttribute), AXValueGetValue(p, .cgPoint, &point),
              let s = axValue(kAXSizeAttribute), AXValueGetValue(s, .cgSize, &size) else { return nil }
        return CGRect(origin: point, size: size)
    }

    func move(to frame: CGRect) {
        // Size, place, size: macOS limits a window to the screen it is on, so the first
        // size may be cut short when it is changing screens.
        set(frame.size)
        var origin = frame.origin
        if let value = AXValueCreate(.cgPoint, &origin) {
            AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, value)
        }
        set(frame.size)
    }

    private func set(_ size: CGSize) {
        var size = size
        if let value = AXValueCreate(.cgSize, &size) {
            AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, value)
        }
    }

    private func axValue(_ name: String) -> AXValue? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success, let value,
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        return (value as! AXValue)
    }
}
