import Foundation

/// Spreads a wheel notch over time on one axis. What goes in always comes out, to the pixel.
public struct ScrollSmoother: Sendable {
    private var remaining = 0.0
    private var carry = 0.0

    public init() {}

    public var isMoving: Bool { remaining != 0 }

    public mutating func add(_ pixels: Double) {
        guard pixels.isFinite else { return }
        // Turning the wheel back stops at once, instead of first finishing the old way.
        if remaining * pixels < 0 { remaining = 0; carry = 0 }
        remaining += pixels
    }

    /// The whole pixels to move now. `glide` is the time constant in seconds.
    public mutating func step(_ seconds: Double, glide: Double) -> Int {
        guard remaining != 0 else { return 0 }
        var move = remaining * (1 - exp(-seconds / max(glide, 0.001)))
        if abs(remaining) < 1 { move = remaining }
        remaining -= move
        carry += move
        let whole = remaining == 0 ? carry.rounded() : carry.rounded(.towardZero)
        carry = remaining == 0 ? 0 : carry - whole
        return Int(whole)
    }
}
