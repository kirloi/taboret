import CoreGraphics
import Foundation

/// A key combination, and how it is written on the keyboard in use when it was chosen.
public struct Shortcut: Codable, Hashable, Sendable {
    public var keyCode: Int
    /// Carbon's modifier flags.
    public var modifiers: Int
    public var label: String

    public init(keyCode: Int, modifiers: Int, label: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.label = label
    }

    /// The label is only for reading: the same keys are the same shortcut.
    public func isSameKeys(as other: Shortcut?) -> Bool { keyCode == other?.keyCode && modifiers == other?.modifiers }
}

/// A place for a window: part of the screen, or its centre.
public struct WindowZone: Codable, Hashable, Identifiable, Sendable {
    /// Cells of the grid it is drawn on. 12 by 6 holds halves, thirds, quarters and sixths exactly.
    public static let columns = 12, rows = 6

    public struct Cells: Codable, Hashable, Sendable {
        public var column, row, width, height: Int

        public init(column: Int, row: Int, width: Int, height: Int) {
            self.column = column
            self.row = row
            self.width = width
            self.height = height
        }

        /// The cells between two corners, in any order, kept inside the grid.
        public init(from a: (column: Int, row: Int), to b: (column: Int, row: Int)) {
            func clamp(_ v: Int, _ count: Int) -> Int { min(max(v, 0), count - 1) }
            let x = [clamp(a.column, WindowZone.columns), clamp(b.column, WindowZone.columns)].sorted()
            let y = [clamp(a.row, WindowZone.rows), clamp(b.row, WindowZone.rows)].sorted()
            self.init(column: x[0], row: y[0], width: x[1] - x[0] + 1, height: y[1] - y[0] + 1)
        }

        var isValid: Bool {
            column >= 0 && row >= 0 && width > 0 && height > 0 && column + width <= WindowZone.columns && row + height <= WindowZone.rows
        }
    }

    /// In points, for a centred window.
    public struct Size: Codable, Hashable, Sendable {
        public static let limits = 200...10_000
        public var width, height: Int

        public init(width: Int, height: Int) {
            self.width = min(max(width, Self.limits.lowerBound), Self.limits.upperBound)
            self.height = min(max(height, Self.limits.lowerBound), Self.limits.upperBound)
        }
    }

    public var id = UUID()
    public var name: String
    /// Nil centres the window.
    public var cells: Cells?
    /// The size of a centred window. Nil keeps the one it has.
    public var size: Size?
    public var shortcut: Shortcut?

    public init(name: String, cells: Cells?, size: Size? = nil) {
        self.name = name
        self.cells = cells
        self.size = size
    }

    /// The same place, whatever its name and shortcut.
    public func isSamePlace(as other: WindowZone) -> Bool { cells == other.cells && size == other.size }

    var isValid: Bool {
        cells?.isValid ?? size.map { Size.limits.contains($0.width) && Size.limits.contains($0.height) } ?? true
    }

    /// All rectangles have their origin at the top left, y down, as the Accessibility API
    /// gives them. `gap` is the space around and between windows.
    public func frame(for window: CGRect, in screen: CGRect, gap: CGFloat = 0) -> CGRect {
        guard let cells else {
            let wanted = size.map { CGSize(width: $0.width, height: $0.height) } ?? window.size
            let size = CGSize(width: min(wanted.width, screen.width), height: min(wanted.height, screen.height))
            return CGRect(x: (screen.midX - size.width / 2).rounded(), y: (screen.midY - size.height / 2).rounded(),
                          width: size.width, height: size.height)
        }
        // Half the gap comes off the screen and half off each window, so every space is equal.
        let area = screen.insetBy(dx: gap / 2, dy: gap / 2)
        // Edges are rounded, not sizes: neighbours then always share the same edge.
        func x(_ column: Int) -> CGFloat { (area.minX + area.width * CGFloat(column) / CGFloat(Self.columns)).rounded() }
        func y(_ row: Int) -> CGFloat { (area.minY + area.height * CGFloat(row) / CGFloat(Self.rows)).rounded() }
        let left = x(cells.column), top = y(cells.row)
        return CGRect(x: left, y: top, width: x(cells.column + cells.width) - left, height: y(cells.row + cells.height) - top)
            .insetBy(dx: gap / 2, dy: gap / 2)
    }

    /// The five a new cabinet has.
    public static var base: [WindowZone] { Array(ready.prefix(5)) }

    /// Ready-made ones. The rest can be added in the settings, or drawn.
    public static var ready: [WindowZone] {
        func zone(_ name: String, _ column: Int, _ row: Int, _ width: Int, _ height: Int) -> WindowZone {
            WindowZone(name: name, cells: Cells(column: column, row: row, width: width, height: height))
        }
        return [
            zone("Left half", 0, 0, 6, 6), zone("Right half", 6, 0, 6, 6),
            zone("Bottom left", 0, 3, 6, 3),
            zone("Maximise", 0, 0, 12, 6),
            WindowZone(name: "Centre", cells: nil, size: Size(width: 1200, height: 720)),
            zone("Top half", 0, 0, 12, 3), zone("Bottom half", 0, 3, 12, 3),
            zone("Top left", 0, 0, 6, 3), zone("Top right", 6, 0, 6, 3), zone("Bottom right", 6, 3, 6, 3),
            zone("Left third", 0, 0, 4, 6), zone("Centre third", 4, 0, 4, 6), zone("Right third", 8, 0, 4, 6),
            zone("Left two thirds", 0, 0, 8, 6), zone("Right two thirds", 4, 0, 8, 6),
            WindowZone(name: "Centre, same size", cells: nil),
        ]
    }
}

/// Where a dragged window can be dropped.
public enum ScreenEdge: String, Codable, CaseIterable, Sendable {
    case topLeft, top, topRight, left, right, bottomLeft, bottom, bottomRight

    public var title: String {
        switch self {
        case .topLeft: "Top left corner"
        case .top: "Top edge"
        case .topRight: "Top right corner"
        case .left: "Left edge"
        case .right: "Right edge"
        case .bottomLeft: "Bottom left corner"
        case .bottom: "Bottom edge"
        case .bottomRight: "Bottom right corner"
        }
    }

    /// The places `point` touches, the most exact first: a corner, then its edge.
    static func at(_ point: CGPoint, in screen: CGRect, edge: CGFloat = 4, corner: CGFloat = 140) -> [ScreenEdge] {
        guard screen.insetBy(dx: -1, dy: -1).contains(point) else { return [] }
        let left = point.x <= screen.minX + edge, right = point.x >= screen.maxX - edge - 1
        let top = point.y <= screen.minY + edge, bottom = point.y >= screen.maxY - edge - 1
        let nearTop = point.y <= screen.minY + corner, nearBottom = point.y >= screen.maxY - corner
        let nearLeft = point.x <= screen.minX + corner, nearRight = point.x >= screen.maxX - corner
        var found: [ScreenEdge] = []
        if (left && nearTop) || (top && nearLeft) { found.append(.topLeft) }
        else if (right && nearTop) || (top && nearRight) { found.append(.topRight) }
        else if (left && nearBottom) || (bottom && nearLeft) { found.append(.bottomLeft) }
        else if (right && nearBottom) || (bottom && nearRight) { found.append(.bottomRight) }
        if left { found.append(.left) }
        if right { found.append(.right) }
        if top { found.append(.top) }
        if bottom { found.append(.bottom) }
        return found
    }
}

/// What a window shortcut does.
public enum WindowAction: Hashable, Sendable { case zone(UUID), nextScreen, putBack }

/// The user's zones, what each edge does, and the shortcuts, which start empty.
public struct WindowPlan: Codable, Equatable, Sendable {
    public var zones: [WindowZone]
    public private(set) var edges: [String: UUID]
    public var nextScreen: Shortcut?
    public var putBack: Shortcut?

    public init() {
        zones = WindowZone.base
        edges = [:]
        self[.left] = zones[0].id
        self[.right] = zones[1].id
        self[.bottomLeft] = zones[2].id
        self[.top] = zones[3].id
    }

    public subscript(edge: ScreenEdge) -> UUID? {
        get { edges[edge.rawValue] }
        set { edges[edge.rawValue] = newValue }
    }

    public func zone(_ id: UUID?) -> WindowZone? { zones.first { $0.id == id } }

    /// A corner with nothing set does what its edge does.
    public func zone(at point: CGPoint, in screen: CGRect) -> WindowZone? {
        ScreenEdge.at(point, in: screen).lazy.compactMap { zone(self[$0]) }.first
    }

    public mutating func remove(_ id: UUID) {
        zones.removeAll { $0.id == id }
        edges = edges.filter { $0.value != id }
    }

    public var actions: [WindowAction] { zones.map { .zone($0.id) } + [.nextScreen, .putBack] }

    public subscript(shortcut action: WindowAction) -> Shortcut? {
        get {
            switch action {
            case .zone(let id): zone(id)?.shortcut
            case .nextScreen: nextScreen
            case .putBack: putBack
            }
        }
        set {
            switch action {
            case .zone(let id): if let i = zones.firstIndex(where: { $0.id == id }) { zones[i].shortcut = newValue }
            case .nextScreen: nextScreen = newValue
            case .putBack: putBack = newValue
            }
        }
    }

    public func name(of action: WindowAction) -> String {
        switch action {
        case .zone(let id): zone(id)?.name ?? ""
        case .nextScreen: "Next screen"
        case .putBack: "Put it back"
        }
    }

    /// Another action that already has these keys. Nil when they are free.
    public func user(of shortcut: Shortcut, besides action: WindowAction?) -> WindowAction? {
        actions.first { $0 != action && shortcut.isSameKeys(as: self[shortcut: $0]) }
    }

    /// Nil when it can't be read, or when a zone falls outside the grid.
    public static func read(_ data: Data) -> WindowPlan? {
        guard let plan = try? JSONDecoder().decode(WindowPlan.self, from: data),
              plan.zones.allSatisfy(\.isValid), Set(plan.zones.map(\.id)).count == plan.zones.count else { return nil }
        return plan
    }
}
