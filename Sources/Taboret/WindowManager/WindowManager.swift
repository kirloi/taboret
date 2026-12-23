import AppKit
import Carbon.HIToolbox
import Observation
import TaboretKit

/// Puts the window you are using in its place, by shortcut, by click or by dragging it to an edge.
@MainActor @Observable
final class WindowManager {
    static let shared = WindowManager()
    static let gaps = [0, 6, 12, 20]

    /// Off until asked for: no shortcuts taken, no mouse watched.
    var isOn = UserDefaults.standard.bool(forKey: "windowsOn") {
        didSet {
            UserDefaults.standard.set(isOn, forKey: "windowsOn")
            update()
            if isOn, !Accessibility.shared.isGranted { Accessibility.shared.request() }
        }
    }
    var snaps = UserDefaults.standard.object(forKey: "windowsSnap") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(snaps, forKey: "windowsSnap")
            update()
        }
    }
    var gap = UserDefaults.standard.integer(forKey: "windowsGap") {
        didSet { UserDefaults.standard.set(gap, forKey: "windowsGap") }
    }

    /// Rectangle's keys, with ⌃⌥, since that is what most hands already know.
    static func key(for layout: WindowLayout) -> (code: Int, label: String) {
        switch layout {
        case .leftHalf: (kVK_LeftArrow, "←")
        case .rightHalf: (kVK_RightArrow, "→")
        case .topHalf: (kVK_UpArrow, "↑")
        case .bottomHalf: (kVK_DownArrow, "↓")
        case .topLeft: (kVK_ANSI_U, "U")
        case .topRight: (kVK_ANSI_I, "I")
        case .bottomLeft: (kVK_ANSI_J, "J")
        case .bottomRight: (kVK_ANSI_K, "K")
        case .leftThird: (kVK_ANSI_D, "D")
        case .centreThird: (kVK_ANSI_F, "F")
        case .rightThird: (kVK_ANSI_G, "G")
        case .leftTwoThirds: (kVK_ANSI_E, "E")
        case .rightTwoThirds: (kVK_ANSI_T, "T")
        case .maximise: (kVK_Return, "↩")
        case .centre: (kVK_ANSI_C, "C")
        }
    }

    private var keys: [UInt32] = []
    private var monitor: Any?
    /// Where each window was before Taboret moved it, and where Taboret left it.
    private var moved: [(window: AXUIElement, before: CGRect, after: CGRect)] = []

    func update() {
        keys.forEach(HotKey.unregister)
        keys = []
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        drag = nil
        guard isOn else { return }

        let plain = controlKey | optionKey
        keys = WindowLayout.allCases.compactMap { layout in
            HotKey.register(keyCode: Self.key(for: layout).code, modifiers: plain) { WindowManager.shared.apply(layout) }
        }
        let others = [
            HotKey.register(keyCode: kVK_Delete, modifiers: plain) { WindowManager.shared.restore() },
            HotKey.register(keyCode: kVK_RightArrow, modifiers: plain | cmdKey) { WindowManager.shared.nextScreen() },
        ].compactMap { $0 }
        keys += others
        if keys.count < WindowLayout.allCases.count + 2 {
            Store.shared.problem = "Another app already uses some of the window shortcuts. The others work."
        }
        if snaps {
            monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDragged, .leftMouseUp]) { event in
                let up = event.type == .leftMouseUp
                MainActor.assumeIsolated { up ? WindowManager.shared.dropped() : WindowManager.shared.dragged() }
            }
        }
    }

    // MARK: Moving

    func apply(_ layout: WindowLayout) {
        guard let window = target() else { return }
        place(window, layout)
    }

    private func place(_ window: AXWindow, _ layout: WindowLayout) {
        guard let frame = window.frame, let screen = Self.screen(for: frame) else { return NSSound.beep() }
        move(window, from: frame, to: layout.frame(for: frame, in: Self.flip(screen.visibleFrame), gap: CGFloat(gap)))
    }

    /// Same place and proportions on the next screen.
    func nextScreen() {
        let screens = NSScreen.screens
        guard let window = target() else { return }
        guard screens.count > 1, let frame = window.frame, let screen = Self.screen(for: frame),
              let i = screens.firstIndex(of: screen) else { return NSSound.beep() }
        let a = Self.flip(screen.visibleFrame), b = Self.flip(screens[(i + 1) % screens.count].visibleFrame)
        let x = b.width / a.width, y = b.height / a.height
        move(window, from: frame, to: CGRect(x: b.minX + (frame.minX - a.minX) * x, y: b.minY + (frame.minY - a.minY) * y,
                                             width: frame.width * x, height: frame.height * y).integral)
    }

    /// Back to where it was before Taboret moved it.
    func restore() {
        guard let window = target() else { return }
        guard let i = moved.firstIndex(where: { CFEqual($0.window, window.element) }) else { return NSSound.beep() }
        window.move(to: moved.remove(at: i).before)
    }

    private func move(_ window: AXWindow, from frame: CGRect, to target: CGRect) {
        guard target.width > 0, target.height > 0 else { return }
        var before = frame
        if let i = moved.firstIndex(where: { CFEqual($0.window, window.element) }) {
            // Several layouts in a row still go back to the first place; a window moved by hand since starts afresh.
            if moved[i].after == frame { before = moved[i].before }
            moved.remove(at: i)
        }
        window.move(to: target)
        moved.append((window.element, before, window.frame ?? target))
        if moved.count > 50 { moved.removeFirst() }
    }

    /// The window in use, in the app in front, or in the one before Taboret.
    private func target() -> AXWindow? {
        guard Accessibility.shared.isGranted else {
            Accessibility.shared.request()
            return nil
        }
        let me = ProcessInfo.processInfo.processIdentifier
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        guard let pid = front == me ? Store.shared.otherPID : front,
              let window = AXWindow.focused(pid: pid), !window.isFullScreen else {
            NSSound.beep()
            return nil
        }
        return window
    }

    // MARK: Screens

    /// Between AppKit's coordinates (origin at the bottom) and Accessibility's (at the top).
    static func flip(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: (NSScreen.screens.first?.frame.height ?? 0) - rect.maxY, width: rect.width, height: rect.height)
    }

    /// The screen that holds most of the window.
    private static func screen(for frame: CGRect) -> NSScreen? {
        func area(_ screen: NSScreen) -> CGFloat {
            let shared = flip(screen.frame).intersection(frame)
            return shared.isNull ? 0 : shared.width * shared.height
        }
        return NSScreen.screens.max { area($0) < area($1) }
    }

    // MARK: Dragging to an edge

    private var drag: (window: AXWindow, start: CGRect, isMoving: Bool)?
    private var dragChecked = false
    private var snapping: WindowLayout?
    @ObservationIgnored private lazy var shade = SnapShade()

    private func dragged() {
        guard Accessibility.shared.isGranted else { return }
        // Asked once per drag: most drags select text and never touch a window.
        if !dragChecked {
            dragChecked = true
            if let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
               let window = AXWindow.focused(pid: pid), let frame = window.frame, !window.isFullScreen {
                drag = (window, frame, false)
            }
        }
        guard let current = drag else { return }
        let mouse = Self.flip(CGRect(origin: NSEvent.mouseLocation, size: .zero)).origin
        guard let screen = NSScreen.screens.first(where: { Self.flip($0.frame).contains(mouse) }) else { return }
        var layout = WindowLayout.snap(at: mouse, in: Self.flip(screen.frame))
        if layout != nil, !current.isMoving {
            // Only a window that moved without changing size is being dragged.
            if let now = current.window.frame, now.size == current.start.size, now.origin != current.start.origin {
                drag?.isMoving = true
            } else {
                layout = nil
            }
        }
        guard layout != snapping else { return }
        snapping = layout
        if let layout {
            shade.show(Self.flip(layout.frame(for: current.start, in: Self.flip(screen.visibleFrame), gap: CGFloat(gap))))
            snapScreen = screen
        } else {
            shade.hide()
        }
    }

    private var snapScreen: NSScreen?

    private func dropped() {
        if let layout = snapping, let drag, let screen = snapScreen {
            // The screen under the mouse, not the one holding most of the window.
            let goal = layout.frame(for: drag.start, in: Self.flip(screen.visibleFrame), gap: CGFloat(gap))
            // After the app has finished its own drag, which would move the window again.
            Task {
                try? await Task.sleep(for: .milliseconds(60))
                self.move(drag.window, from: drag.start, to: goal)
            }
        }
        shade.hide()
        snapping = nil
        drag = nil
        dragChecked = false
    }
}

/// The rectangle that shows where a dragged window will land.
@MainActor
private final class SnapShade {
    private lazy var panel: NSPanel = {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let view = NSView()
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor(white: 0.5, alpha: 0.28).cgColor
        view.layer?.borderColor = NSColor(white: 1, alpha: 0.7).cgColor
        view.layer?.borderWidth = 2
        view.layer?.cornerRadius = 12
        panel.contentView = view
        return panel
    }()

    func show(_ frame: CGRect) {
        panel.setFrame(frame.insetBy(dx: 6, dy: 6), display: true)
        panel.orderFrontRegardless()
    }

    func hide() { panel.orderOut(nil) }
}
