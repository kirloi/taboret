import Foundation

public struct Swatch: Identifiable, Hashable, Codable, Sendable {
    public var id = UUID()
    public var name: String
    public var colour: Colour

    public init(name: String, colour: Colour) {
        self.name = name
        self.colour = colour
    }
}

public struct Palette: Identifiable, Hashable, Codable, Sendable {
    public var id = UUID()
    public var name: String
    public var swatches: [Swatch]
    // Optional, so libraries saved by an earlier build still open.
    public var notes: String?
    public var created: Date?
    public var modified: Date?
    public var locked: Bool?

    public init(name: String, swatches: [Swatch] = []) {
        self.name = name
        self.swatches = swatches
        created = Date()
        modified = created
    }

    public var isLocked: Bool { locked == true }

    /// A new palette with the same colours, unlocked.
    public func duplicate() -> Palette {
        var copy = Palette(name: name + " copy", swatches: swatches.map { Swatch(name: $0.name, colour: $0.colour) })
        copy.notes = notes
        return copy
    }
}

/// Everything Taboret remembers about colour, saved as one JSON file.
public struct Library: Codable, Equatable, Sendable {
    public static let historyLimit = 60

    public var palettes: [Palette] = []
    /// The palette picked colours also go into.
    public var activePalette: Palette.ID?
    public var history: [Colour] = []
    public var customFormats: [ColourFormat] = []
    public var defaultFormat = "hex"
    /// Bundle identifier of an app, to the format copied while it is in front.
    public var appFormats: [String: String] = [:]

    public init() {}

    public var formats: [ColourFormat] { ColourFormat.builtIn + customFormats }

    /// The app's own format, else the default, else Hex.
    public func format(forApp bundleID: String?) -> ColourFormat {
        let wanted = bundleID.flatMap { appFormats[$0] }
        return formats.first { $0.id == wanted }
            ?? formats.first { $0.id == defaultFormat }
            ?? ColourFormat.builtIn[0]
    }

    public mutating func remember(_ colour: Colour) {
        history.removeAll { $0 == colour }
        history.insert(colour, at: 0)
        if history.count > Self.historyLimit { history.removeLast(history.count - Self.historyLimit) }
    }

    /// A missing file is an empty library. An unreadable one is set aside, never overwritten.
    public static func load(from url: URL) -> (library: Library, setAside: URL?) {
        guard FileManager.default.fileExists(atPath: url.path) else { return (Library(), nil) }
        if let data = try? Data(contentsOf: url), let library = try? JSONDecoder().decode(Library.self, from: data) {
            return (library, nil)
        }
        let stamp = Int(Date().timeIntervalSince1970)
        let aside = url.deletingPathExtension().appendingPathExtension("unreadable-\(stamp).json")
        try? FileManager.default.moveItem(at: url, to: aside)
        return (Library(), aside)
    }

    public func save(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: url, options: .atomic)
    }
}
