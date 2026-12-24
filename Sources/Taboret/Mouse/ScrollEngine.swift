import AppKit
import Observation
import os
import TaboretKit

/// The wheel's settings, and whether it is smoothed at all.
@MainActor @Observable
final class MouseStore {
    static let shared = MouseStore()

    /// Off until asked for: no events are seen before that.
    var isOn = UserDefaults.standard.bool(forKey: "scrollOn") {
        didSet {
            UserDefaults.standard.set(isOn, forKey: "scrollOn")
            if isOn, !Accessibility.shared.isGranted { Accessibility.shared.request() }
            update()
        }
    }
    /// 1...5
    var speed = UserDefaults.standard.object(forKey: "scrollSpeed") as? Double ?? 2.5 {
        didSet { UserDefaults.standard.set(speed, forKey: "scrollSpeed"); push() }
    }
    /// Seconds the page takes to settle, roughly a third of the whole glide.
    var glide = UserDefaults.standard.object(forKey: "scrollGlide") as? Double ?? 0.12 {
        didSet { UserDefaults.standard.set(glide, forKey: "scrollGlide"); push() }
    }
    var reversed = UserDefaults.standard.bool(forKey: "scrollReversed") {
        didSet { UserDefaults.standard.set(reversed, forKey: "scrollReversed"); push() }
    }

    private let engine = ScrollEngine()

    func update() {
        push()
        guard isOn, Accessibility.shared.isGranted else {
            engine.stop()
            // It calls again once the permission is given.
            if isOn { Accessibility.shared.wait() }
            return
        }
        if !engine.start() { Accessibility.shared.wait() }
    }

    private func push() {
        let now = ScrollEngine.Settings(speed: speed, glide: glide, reversed: reversed)
        engine.settings.withLock { $0 = now }
    }
}

/// Swallows each notch of a mouse wheel and plays it back as small, even steps.
/// Trackpads and the Magic Mouse are already smooth and pass untouched.
/// It has a thread of its own, so a busy interface never makes the whole Mac's scrolling wait.
final class ScrollEngine: @unchecked Sendable {
    struct Settings { var speed = 2.5, glide = 0.12, reversed = false }

    let settings = OSAllocatedUnfairLock(initialState: Settings())
    private static let mark: Int64 = 0x5442_5254 // "TBRT", to know our own events
    private static let rate = 1.0 / 120
    /// The least a notch moves, in pixels: macOS sends as little as 1 for a slow one.
    private static let notch = 30.0

    // Main thread.
    private var tap: CFMachPort?
    private var loop: CFRunLoop?
    // The engine's thread.
    private var timer: CFRunLoopTimer?
    private var vertical = ScrollSmoother(), horizontal = ScrollSmoother()
    private var flags = CGEventFlags()
    private var last = 0.0

    /// False when macOS doesn't allow it.
    func start() -> Bool {
        guard tap == nil else { return true }
        let mask = CGEventMask(1 << CGEventType.scrollWheel.rawValue)
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, me in
            let engine = Unmanaged<ScrollEngine>.fromOpaque(me!).takeUnretainedValue()
            return engine.handle(type, event) ? nil : Unmanaged.passUnretained(event)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        self.tap = tap
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [self] in
            loop = CFRunLoopGetCurrent()
            CFRunLoopAddSource(loop, source, .commonModes)
            ready.signal()
            CFRunLoopRun()
            if let timer { CFRunLoopTimerInvalidate(timer) }
            timer = nil
            vertical = ScrollSmoother()
            horizontal = ScrollSmoother()
        }
        thread.name = "Taboret scroll"
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
        return true
    }

    func stop() {
        guard let tap, let loop else { return }
        CGEvent.tapEnable(tap: tap, enable: false)
        CFMachPortInvalidate(tap)
        CFRunLoopStop(loop)
        self.tap = nil
        self.loop = nil
    }

    /// True when the event was taken and must not reach the app.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            // Not when the permission was taken away: a tap that insists would hold up every scroll.
            if let tap, AXIsProcessTrusted() { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        guard type == .scrollWheel, event.getIntegerValueField(.eventSourceUserData) != Self.mark,
              event.getIntegerValueField(.scrollWheelEventIsContinuous) == 0,
              // With ⌘ or ⌃ the wheel zooms, one notch at a time.
              event.flags.intersection([.maskCommand, .maskControl]).isEmpty else { return false }
        let now = settings.withLock { $0 }
        func pixels(_ field: CGEventField) -> Double {
            let delta = Double(event.getIntegerValueField(field))
            guard delta != 0 else { return 0 }
            return (delta < 0 ? -1 : 1) * max(abs(delta), Self.notch) * now.speed * (now.reversed ? -1 : 1)
        }
        let y = pixels(.scrollWheelEventPointDeltaAxis1), x = pixels(.scrollWheelEventPointDeltaAxis2)
        guard x != 0 || y != 0 else { return false }
        vertical.add(y)
        horizontal.add(x)
        flags = event.flags
        play()
        return true
    }

    private func play() {
        guard timer == nil else { return }
        last = CFAbsoluteTimeGetCurrent()
        let timer = CFRunLoopTimerCreateWithHandler(nil, last + Self.rate, Self.rate, 0, 0) { [weak self] _ in self?.tick() }
        CFRunLoopAddTimer(CFRunLoopGetCurrent(), timer, .commonModes)
        self.timer = timer
    }

    private func tick() {
        let now = CFAbsoluteTimeGetCurrent(), glide = settings.withLock { $0.glide }
        // Measured, not assumed: a late timer then moves further instead of slower.
        let passed = min(max(now - last, 0.001), 0.05)
        last = now
        let y = vertical.step(passed, glide: glide), x = horizontal.step(passed, glide: glide)
        if x != 0 || y != 0,
           let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: Int32(clamping: y), wheel2: Int32(clamping: x), wheel3: 0) {
            event.setIntegerValueField(.eventSourceUserData, value: Self.mark)
            event.flags = flags
            event.post(tap: .cgSessionEventTap)
        }
        if !vertical.isMoving, !horizontal.isMoving {
            if let timer { CFRunLoopTimerInvalidate(timer) }
            timer = nil
        }
    }
}
