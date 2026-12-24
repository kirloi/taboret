import AppKit
import Observation
import SwiftUI
import TaboretKit

/// A black pill at the top of the screen. It is a plain black window: it never looks at what is behind it.
@MainActor @Observable
final class Island {
    static let shared = Island()

    /// Off until asked for, and so is each part that needs a permission or reads another app's files.
    var isOn = UserDefaults.standard.bool(forKey: "islandOn") { didSet { UserDefaults.standard.set(isOn, forKey: "islandOn"); update() } }
    var showsMusic = Island.saved("islandMusic", true) { didSet { UserDefaults.standard.set(showsMusic, forKey: "islandMusic"); update() } }
    var showsTaboret = Island.saved("islandTaboret", true) { didSet { UserDefaults.standard.set(showsTaboret, forKey: "islandTaboret"); update() } }
    var showsClaude = Island.saved("islandClaude", false) { didSet { UserDefaults.standard.set(showsClaude, forKey: "islandClaude"); update() } }
    var showsCalendar = Island.saved("islandCalendar", false) {
        didSet {
            UserDefaults.standard.set(showsCalendar, forKey: "islandCalendar")
            if showsCalendar { Permissions.shared.want(.calendars) }
            update()
        }
    }

    /// Pointing at it opens it, unless a click is asked for.
    var opensOnClick = Island.saved("islandClick", false) { didSet { UserDefaults.standard.set(opensOnClick, forKey: "islandClick") } }

    private static func saved(_ key: String, _ start: Bool) -> Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? start }

    /// Something that has just happened, shown for two seconds.
    enum Flash: Equatable { case colour(Colour, String), clip(String, symbol: String) }
    private(set) var flash: Flash?
    private(set) var isOpen = false

    /// Whether there is anything to show closed.
    var hasContent: Bool {
        flash != nil || NowPlaying.shared.track != nil || !NowPlaying.shared.others.isEmpty || !ClaudeWatch.shared.tasks.isEmpty || showsCalendar
    }

    @ObservationIgnored private var panel: NSPanel?
    @ObservationIgnored private var flashing: Task<Void, Never>?
    @ObservationIgnored private var hovering: Task<Void, Never>?
    @ObservationIgnored private var screens: NSObjectProtocol?
    @ObservationIgnored private var staysOpen = false
    /// The size the pill has or is moving to, with the room it needs around it.
    @ObservationIgnored private var drawn = CGSize.zero

    func update() {
        isOn && showsMusic ? NowPlaying.shared.start() : NowPlaying.shared.stop()
        isOn && showsClaude ? ClaudeWatch.shared.start() : ClaudeWatch.shared.stop()
        isOn && showsCalendar ? AgendaStore.shared.start() : AgendaStore.shared.stop()
        if isOn, panel == nil { makePanel() }
        if !isOn { panel?.orderOut(nil) } else { place() }
    }

    func show(_ new: Flash) {
        guard isOn, showsTaboret else { return }
        flash = new
        flashing?.cancel()
        flashing = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { self.flash = nil }
        }
    }

    /// Waits a moment both ways: the mouse often only crosses it on the way to a menu.
    func hover(_ inside: Bool) {
        hovering?.cancel()
        guard inside != isOpen, !(inside && opensOnClick) else { return }
        hovering = Task {
            try? await Task.sleep(for: .milliseconds(inside ? 150 : 250))
            guard !Task.isCancelled else { return }
            if inside { self.open() } else { self.isOpen = false }
        }
    }

    /// Opened by its shortcut it stays until the pointer has come and gone, or the keys are pressed again.
    func open(byKeys: Bool = false) {
        hovering?.cancel()
        guard !isOpen else { return }
        staysOpen = byKeys
        if showsCalendar { AgendaStore.shared.showToday() }
        isOpen = true
    }

    func toggle() {
        guard isOn else { return Windows.showSettings(.island) }
        isOpen ? close() : open(byKeys: true)
    }

    func close() {
        hovering?.cancel()
        isOpen = false
    }

    // MARK: The window

    static let openWidth: CGFloat = 420

    /// The space between the two halves of the closed pill, where a MacBook has its camera.
    static var notch: CGFloat {
        guard let screen = NSScreen.screens.first, screen.safeAreaInsets.top > 0,
              let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea else { return 0 }
        return right.minX - left.maxX
    }
    static var barHeight: CGFloat {
        guard let screen = NSScreen.screens.first else { return 24 }
        return max(screen.safeAreaInsets.top, screen.frame.maxY - screen.visibleFrame.maxY, 24)
    }

    private func makePanel() {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        // Above the menu bar, on every desktop, but not over full screen apps.
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.appearance = NSAppearance(named: .darkAqua)
        let host = ClickThroughHost(rootView: AnyView(IslandView().environment(Store.shared)))
        // The window is sized here, by hand.
        host.sizingOptions = []
        panel.contentView = PointerView(host)
        self.panel = panel
        screens = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Island.shared.place() }
        }
        watchContent()
    }

    /// Shows or hides the window as things come and go.
    private func watchContent() {
        withObservationTracking { _ = hasContent } onChange: {
            Task { @MainActor in
                Island.shared.place()
                Island.shared.watchContent()
            }
        }
    }

    /// The window grows before the pill does, and shrinks only after it has settled.
    func makeRoom(for size: CGSize) {
        drawn = size
        place(keeping: panel?.frame.size ?? .zero)
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            guard self.drawn == size else { return }
            self.place()
            // It may have shrunk away from a pointer that isn't moving.
            if self.isOpen, !self.staysOpen, let panel = self.panel, !panel.frame.contains(NSEvent.mouseLocation) { self.hover(false) }
        }
    }

    private func place(keeping least: CGSize = .zero) {
        guard let panel, isOn, let screen = NSScreen.screens.first else { return }
        guard hasContent || isOpen else { return panel.orderOut(nil) }
        // No larger than what is drawn, or pointing beside the pill would open it.
        let width = max(drawn.width, least.width, 60), height = max(drawn.height, least.height, Self.barHeight)
        // An even width keeps the pill on whole pixels while the window changes around it.
        let even = (width / 2).rounded(.up) * 2
        let frame = CGRect(x: (screen.frame.midX - even / 2).rounded(), y: screen.frame.maxY - height.rounded(.up), width: even, height: height.rounded(.up))
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }
}

/// Buttons work with the first click, although Taboret is never the app in front.
private final class ClickThroughHost: NSHostingView<AnyView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// SwiftUI only notices the pointer while its app is in front, and drops tracking areas added
/// to its own view. This one holds that view and watches for it.
///
/// The view inside never changes size and hangs from the top centre. If it followed the window,
/// the pill would slide sideways each time the window made room for it.
private final class PointerView: NSView {
    private static let canvas = CGSize(width: 1000, height: 900)

    init(_ content: NSView) {
        super.init(frame: .zero)
        autoresizesSubviews = false
        content.frame.size = Self.canvas
        addSubview(content)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    required init?(coder: NSCoder) { nil }

    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        subviews.first?.setFrameOrigin(CGPoint(x: (size.width - Self.canvas.width) / 2, y: size.height - Self.canvas.height))
    }

    override func mouseEntered(with event: NSEvent) { Island.shared.hover(true) }
    override func mouseExited(with event: NSEvent) { Island.shared.hover(false) }
}
