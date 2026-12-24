import AppKit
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

    /// The zones, the edges and the shortcuts, all chosen in the settings.
    var plan = UserDefaults.standard.data(forKey: "windowsPlan").flatMap(WindowPlan.read) ?? WindowPlan() {
        didSet {
            guard plan != oldValue else { return }
            UserDefaults.standard.set(try? JSONEncoder().encode(plan), forKey: "windowsPlan")
            // Drawing a zone changes the plan at every cell; the keys only when a shortcut does.
            if plan.actions.map({ plan[shortcut: $0] }) != oldValue.actions.map({ oldValue[shortcut: $0] }) { update() }
        }
    }
    /// Shortcuts macOS refused, because something else has them.
    private(set) var refused: Set<WindowAction> = []
    /// While a shortcut is being chosen ours are let go, or they would act instead of being typed.
    var isRecording = false { didSet { if isRecording != oldValue { update() } } }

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
        refused = []
        guard isOn else { return }

        if !isRecording {
            for action in plan.actions {
                guard let shortcut = plan[shortcut: action] else { continue }
                if let key = HotKey.register(keyCode: shortcut.keyCode, modifiers: shortcut.modifiers, action: { WindowManager.shared.perform(action) }) {
                    keys.append(key)
                } else {
                    refused.insert(action)
                }
            }
        }
        if snaps {
            monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDragged, .leftMouseUp]) { event in
                let up = event.type == .leftMouseUp
                MainActor.assumeIsolated { up ? WindowManager.shared.dropped() : WindowManager.shared.dragged() }
            }
        }
    }

    // MARK: Moving

    func perform(_ action: WindowAction) {
        switch action {
        case .zone(let id):
            guard let zone = plan.zone(id), let window = target() else { return }
            place(window, zone)
        case .nextScreen: nextScreen()
        case .putBack: restore()
        }
    }

    private func place(_ window: AXWindow, _ zone: WindowZone) {
        guard let frame = window.frame, let screen = Self.screen(for: frame) else { return NSSound.beep() }
        move(window, from: frame, to: zone.frame(for: frame, in: Self.flip(screen.visibleFrame), gap: CGFloat(gap)))
    }

    /// Same place and proportions on the next screen.
    private func nextScreen() {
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
    private func restore() {
        guard let window = target() else { return }
        guard let i = moved.firstIndex(where: { CFEqual($0.window, window.element) }) else { return NSSound.beep() }
        window.move(to: moved.remove(at: i).before)
    }

    private func move(_ window: AXWindow, from frame: CGRect, to target: CGRect) {
        guard target.width > 0, target.height > 0 else { return }
        var before = frame
        if let i = moved.firstIndex(where: { CFEqual($0.window, window.element) }) {
            // Several zones in a row still go back to the first place; a window moved by hand since starts afresh.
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
            if Permissions.shared.isOff(.accessibility) {
                // Turned off on purpose: the drawer says so, and has the button to change it.
                Store.shared.openDrawer = .windows
                Windows.showCabinet()
            } else {
                Accessibility.shared.request()
            }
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
    private var snapping: WindowZone?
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
        var zone = plan.zone(at: mouse, in: Self.flip(screen.frame))
        if zone != nil, !current.isMoving {
            // Only a window that moved without changing size is being dragged.
            if let now = current.window.frame, now.size == current.start.size, now.origin != current.start.origin {
                drag?.isMoving = true
            } else {
                zone = nil
            }
        }
        guard zone != snapping || screen != snapScreen else { return }
        snapping = zone
        if let zone {
            shade.show(Self.flip(zone.frame(for: current.start, in: Self.flip(screen.visibleFrame), gap: CGFloat(gap))))
            snapScreen = screen
        } else {
            shade.hide()
        }
    }

    private var snapScreen: NSScreen?

    private func dropped() {
        if let zone = snapping, let drag, let screen = snapScreen {
            // The screen under the mouse, not the one holding most of the window.
            let goal = zone.frame(for: drag.start, in: Self.flip(screen.visibleFrame), gap: CGFloat(gap))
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
