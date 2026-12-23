import CoreGraphics

/// Where a window can be put. All rectangles have their origin at the top left, y down,
/// as the Accessibility API gives them.
public enum WindowLayout: String, CaseIterable, Sendable {
    case leftHalf, rightHalf, topHalf, bottomHalf
    case topLeft, topRight, bottomLeft, bottomRight
    case leftThird, centreThird, rightThird, leftTwoThirds, rightTwoThirds
    case maximise, centre

    public var title: String {
        switch self {
        case .leftHalf: "Left half"
        case .rightHalf: "Right half"
        case .topHalf: "Top half"
        case .bottomHalf: "Bottom half"
        case .topLeft: "Top left"
        case .topRight: "Top right"
        case .bottomLeft: "Bottom left"
        case .bottomRight: "Bottom right"
        case .leftThird: "Left third"
        case .centreThird: "Centre third"
        case .rightThird: "Right third"
        case .leftTwoThirds: "Left two thirds"
        case .rightTwoThirds: "Right two thirds"
        case .maximise: "Maximise"
        case .centre: "Centre"
        }
    }

    /// The part of the screen it takes, 0...1. Nil for `centre`, which keeps the size.
    public var part: CGRect? {
        let third = 1.0 / 3
        return switch self {
        case .leftHalf: CGRect(x: 0, y: 0, width: 0.5, height: 1)
        case .rightHalf: CGRect(x: 0.5, y: 0, width: 0.5, height: 1)
        case .topHalf: CGRect(x: 0, y: 0, width: 1, height: 0.5)
        case .bottomHalf: CGRect(x: 0, y: 0.5, width: 1, height: 0.5)
        case .topLeft: CGRect(x: 0, y: 0, width: 0.5, height: 0.5)
        case .topRight: CGRect(x: 0.5, y: 0, width: 0.5, height: 0.5)
        case .bottomLeft: CGRect(x: 0, y: 0.5, width: 0.5, height: 0.5)
        case .bottomRight: CGRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)
        case .leftThird: CGRect(x: 0, y: 0, width: third, height: 1)
        case .centreThird: CGRect(x: third, y: 0, width: third, height: 1)
        case .rightThird: CGRect(x: 2 * third, y: 0, width: third, height: 1)
        case .leftTwoThirds: CGRect(x: 0, y: 0, width: 2 * third, height: 1)
        case .rightTwoThirds: CGRect(x: third, y: 0, width: 2 * third, height: 1)
        case .maximise: CGRect(x: 0, y: 0, width: 1, height: 1)
        case .centre: nil
        }
    }

    /// `gap` is the space around and between windows.
    public func frame(for window: CGRect, in screen: CGRect, gap: CGFloat = 0) -> CGRect {
        guard let part else {
            let size = CGSize(width: min(window.width, screen.width), height: min(window.height, screen.height))
            return CGRect(x: (screen.midX - size.width / 2).rounded(), y: (screen.midY - size.height / 2).rounded(),
                          width: size.width, height: size.height)
        }
        // Half the gap comes off the screen and half off each window, so every space is equal.
        let area = screen.insetBy(dx: gap / 2, dy: gap / 2)
        // Edges are rounded, not sizes: neighbours then always share the same edge.
        let left = (area.minX + part.minX * area.width).rounded(), right = (area.minX + part.maxX * area.width).rounded()
        let top = (area.minY + part.minY * area.height).rounded(), bottom = (area.minY + part.maxY * area.height).rounded()
        return CGRect(x: left, y: top, width: right - left, height: bottom - top).insetBy(dx: gap / 2, dy: gap / 2)
    }

    /// The layout for a window dropped at `point`: sides are halves, corners quarters, the top maximises.
    public static func snap(at point: CGPoint, in screen: CGRect, edge: CGFloat = 4, corner: CGFloat = 140) -> WindowLayout? {
        guard screen.insetBy(dx: -1, dy: -1).contains(point) else { return nil }
        let left = point.x <= screen.minX + edge, right = point.x >= screen.maxX - edge - 1
        let top = point.y <= screen.minY + edge, bottom = point.y >= screen.maxY - edge - 1
        let nearTop = point.y <= screen.minY + corner, nearBottom = point.y >= screen.maxY - corner
        let nearLeft = point.x <= screen.minX + corner, nearRight = point.x >= screen.maxX - corner
        if (left && nearTop) || (top && nearLeft) { return .topLeft }
        if (right && nearTop) || (top && nearRight) { return .topRight }
        if (left && nearBottom) || (bottom && nearLeft) { return .bottomLeft }
        if (right && nearBottom) || (bottom && nearRight) { return .bottomRight }
        if left { return .leftHalf }
        if right { return .rightHalf }
        return top ? .maximise : nil
    }
}
