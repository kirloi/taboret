import AppKit
import Carbon.HIToolbox
import SwiftUI
import TaboretKit

/// Shows a shortcut, and takes the next keys pressed when clicked.
struct ShortcutField: View {
    let name: String
    let shortcut: Shortcut?
    /// Whether macOS refused these keys.
    var isRefused = false
    /// Returns why the keys can't be used, or nil when they were taken.
    let choose: (Shortcut?) -> String?
    @State private var monitor: Any?
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .trailing, spacing: 3) {
            HStack(spacing: 4) {
                Button { monitor == nil ? start() : stop() } label: {
                    Text(monitor != nil ? "Press the keys…" : shortcut?.label ?? "Add shortcut")
                        .font(.callout)
                        .foregroundStyle(monitor != nil ? Brand.red : shortcut == nil ? .secondary : Brand.ink)
                        .frame(width: 120, height: 26)
                        .background(Brand.tile, in: .rect(cornerRadius: 7))
                        .overlay { if monitor != nil { RoundedRectangle(cornerRadius: 7).strokeBorder(Brand.red) } }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help("Click, then press the keys. Esc cancels.")
                .accessibilityLabel("Shortcut for \(name)")
                .accessibilityValue(shortcut?.label ?? "None")
                IconButton(title: "Remove the shortcut for \(name)", symbol: "xmark", size: 16) {
                    stop()
                    problem = choose(nil)
                }
                .opacity(shortcut == nil ? 0 : 1)
                .disabled(shortcut == nil)
            }
            if let text = problem ?? (isRefused ? "Something else has these keys" : nil) {
                Text(text).font(.caption).foregroundStyle(Brand.red).multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true)
            }
        }
        .onDisappear(perform: stop)
        // A closed window doesn't make its views disappear, and the keys would stay held.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stop() }
    }

    private func start() {
        // One at a time: the other field gives up when this one starts.
        NotificationCenter.default.post(name: Self.started, object: nil)
        problem = nil
        Shortcuts.shared.isRecording = true
        // Only keys pressed in Taboret's own window: no permission, and nothing from other apps.
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated { take(event) }
            return nil
        }
        stopper = NotificationCenter.default.addObserver(forName: Self.started, object: nil, queue: nil) { _ in
            MainActor.assumeIsolated { stop() }
        }
    }

    private static let started = Notification.Name("ShortcutFieldStarted")
    @State private var stopper: NSObjectProtocol?

    private func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        if let stopper { NotificationCenter.default.removeObserver(stopper) }
        stopper = nil
        Shortcuts.shared.isRecording = false
    }

    private func take(_ event: NSEvent) {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if event.keyCode == kVK_Escape, flags.isEmpty { return stop() }
        // Shift alone still types letters, so it isn't enough. Function keys need nothing.
        guard !flags.subtracting(.shift).isEmpty || Self.functionKeys[Int(event.keyCode)] != nil else {
            problem = "Add ⌃, ⌥ or ⌘"
            return
        }
        stop()
        problem = choose(Self.shortcut(event, flags))
    }

    private static func shortcut(_ event: NSEvent, _ flags: NSEvent.ModifierFlags) -> Shortcut {
        let code = Int(event.keyCode)
        var carbon = 0, label = ""
        // In the order macOS writes them.
        for (flag, mask, symbol) in [(NSEvent.ModifierFlags.control, controlKey, "⌃"), (.option, optionKey, "⌥"), (.shift, shiftKey, "⇧"), (.command, cmdKey, "⌘")] where flags.contains(flag) {
            carbon |= mask
            label += symbol
        }
        let key = named[code] ?? functionKeys[code] ?? event.characters(byApplyingModifiers: [])?.uppercased() ?? "?"
        return Shortcut(keyCode: code, modifiers: carbon, label: label + key)
    }

    private static let named = [
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_Return: "↩", kVK_ANSI_KeypadEnter: "⌤",
        kVK_Tab: "⇥", kVK_Space: "Space", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "⎋",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
    ]
    private static let functionKeys = [
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10",
        kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
    ]
}
