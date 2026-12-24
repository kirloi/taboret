/// How the wheel feels.
public struct ScrollFeel: Codable, Equatable, Sendable {
    /// 1...5
    public var speed: Double
    /// Seconds the page takes to settle, roughly a third of the whole glide.
    public var glide: Double
    public var reversed: Bool

    public init(speed: Double = 2.5, glide: Double = 0.12, reversed: Bool = false) {
        self.speed = speed
        self.glide = glide
        self.reversed = reversed
    }
}

/// The apps where the wheel behaves in another way.
public struct ScrollRules: Codable, Equatable, Sendable {
    public enum Way: String, Codable, CaseIterable, Sendable {
        case off = "Not smoothed", same = "Smoothed", own = "Its own feel"
    }

    public struct App: Codable, Equatable, Identifiable, Sendable {
        /// Its bundle identifier.
        public let id: String
        public var way: Way
        /// Counts unless the app is just `same`. When `off`, only its direction does.
        public var feel: ScrollFeel
    }

    /// Smooths only in the apps listed, instead of everywhere.
    public var onlyListed = false
    public var apps: [App] = []

    public init() {}

    /// A new app starts as what it was most likely added for.
    public mutating func add(_ id: String, feel: ScrollFeel) {
        guard !apps.contains(where: { $0.id == id }) else { return }
        apps.append(App(id: id, way: onlyListed ? .same : .off, feel: feel))
    }

    /// What to do with a notch over an app. The direction is kept where nothing is smoothed,
    /// or the wheel would turn one way in some apps and the other way in the rest.
    public func rule(for id: String?, general: ScrollFeel) -> (isSmooth: Bool, feel: ScrollFeel) {
        guard let app = apps.first(where: { $0.id == id }) else { return (!onlyListed, general) }
        return (app.way != .off, app.way == .same ? general : app.feel)
    }
}
