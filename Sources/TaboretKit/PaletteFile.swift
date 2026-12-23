import AppKit

/// Reading and writing palettes in the formats design tools and stylesheets use.
public enum PaletteFile: String, CaseIterable, Sendable {
    case ase, clr, gpl, json, css, scss

    public var name: String {
        switch self {
        case .ase: "Adobe Swatch Exchange (.ase)"
        case .clr: "macOS colour list (.clr)"
        case .gpl: "GIMP palette (.gpl)"
        case .json: "JSON"
        case .css: "CSS variables"
        case .scss: "SCSS variables"
        }
    }

    public struct Unreadable: LocalizedError {
        public let errorDescription: String?
        init(_ what: String) { errorDescription = what }
    }

    public func write(_ palette: Palette, to url: URL) throws {
        if self == .clr {
            let list = NSColorList(name: palette.name)
            var used: Set<String> = []
            for swatch in palette.swatches {
                // A colour list is keyed by name: two swatches with one name would become one.
                let key = Self.unique(swatch.name.isEmpty ? swatch.colour.hex : swatch.name, in: &used, separator: " ")
                let c = swatch.colour
                list.setColor(NSColor(srgbRed: c.red, green: c.green, blue: c.blue, alpha: 1), forKey: key)
            }
            try list.write(to: url)
        } else {
            try data(for: palette).write(to: url, options: .atomic)
        }
    }

    public static func read(_ url: URL) throws -> Palette {
        let title = url.deletingPathExtension().lastPathComponent
        guard let kind = PaletteFile(rawValue: url.pathExtension.lowercased()) else {
            throw Unreadable("Taboret reads ASE, CLR, GPL, JSON, CSS and SCSS files.")
        }
        let palette: Palette
        switch kind {
        case .clr:
            guard let list = NSColorList(name: title, fromFile: url.path) else { throw Unreadable("This colour list can't be opened.") }
            palette = Palette(name: title, swatches: list.allKeys.compactMap { key in
                guard let c = list.color(withKey: key)?.usingColorSpace(.sRGB) else { return nil }
                return Swatch(name: key, colour: Colour(red: c.redComponent, green: c.greenComponent, blue: c.blueComponent))
            })
        case .ase:
            palette = try ASE.read(try Data(contentsOf: url), name: title)
        case .json:
            let file = try JSONDecoder().decode(JSONFile.self, from: try Data(contentsOf: url))
            palette = Palette(name: file.name, swatches: file.colours.compactMap { entry in
                Colour(hex: entry.hex).map { Swatch(name: entry.name, colour: $0) }
            })
        case .gpl:
            palette = readGPL(try String(contentsOf: url, encoding: .utf8), name: title)
        case .css, .scss:
            palette = readVariables(try String(contentsOf: url, encoding: .utf8), name: title)
        }
        guard !palette.swatches.isEmpty else { throw Unreadable("No colours were found in this file.") }
        return palette
    }

    private struct JSONFile: Codable {
        struct Entry: Codable { var name: String; var hex: String }
        var name: String
        var colours: [Entry]
    }

    private func data(for palette: Palette) throws -> Data {
        switch self {
        case .ase:
            return ASE.data(for: palette)
        case .json:
            let file = JSONFile(name: palette.name, colours: palette.swatches.map { .init(name: $0.name, hex: "#" + $0.colour.hex) })
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            return try encoder.encode(file)
        case .gpl:
            let lines = palette.swatches.map { s in
                let b = s.colour.bytes
                return String(format: "%3d %3d %3d", b.red, b.green, b.blue) + "\t" + Self.oneLine(s.name)
            }
            return Data((["GIMP Palette", "Name: " + Self.oneLine(palette.name), "#"] + lines).joined(separator: "\n").appending("\n").utf8)
        case .css, .scss:
            var used: Set<String> = []
            let lines = palette.swatches.map { s in
                let name = Self.unique(Self.slug(s.name.isEmpty ? s.colour.hex : s.name), in: &used, separator: "-")
                return self == .css ? "  --\(name): #\(s.colour.hex);" : "$\(name): #\(s.colour.hex);"
            }
            let body = lines.joined(separator: "\n")
            return Data((self == .css ? ":root {\n\(body)\n}\n" : body + "\n").utf8)
        case .clr:
            preconditionFailure("NSColorList writes its own file")
        }
    }

    private static func unique(_ base: String, in used: inout Set<String>, separator: String) -> String {
        var name = base, n = 2
        while used.contains(name) {
            name = base + separator + String(n)
            n += 1
        }
        used.insert(name)
        return name
    }

    private static func oneLine(_ s: String) -> String {
        s.components(separatedBy: .newlines).joined(separator: " ")
    }

    /// A name safe in CSS and SCSS: letters, digits and hyphens.
    static func slug(_ name: String) -> String {
        let plain = name.folding(options: .diacriticInsensitive, locale: nil).lowercased()
        let parts = plain.split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
        let joined = parts.joined(separator: "-")
        // SCSS names can't start with a digit.
        guard let first = joined.first else { return "colour" }
        return first.isNumber ? "colour-" + joined : joined
    }

    private static func readGPL(_ text: String, name: String) -> Palette {
        var palette = Palette(name: name)
        for line in text.components(separatedBy: .newlines) {
            if line.hasPrefix("Name:") {
                palette.name = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                continue
            }
            let parts = line.split(maxSplits: 3, omittingEmptySubsequences: true) { $0 == " " || $0 == "\t" }
            guard parts.count >= 3, let r = Int(parts[0]), let g = Int(parts[1]), let b = Int(parts[2]) else { continue }
            let colour = Colour(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255)
            palette.swatches.append(Swatch(name: parts.count > 3 ? String(parts[3]) : colour.hex, colour: colour))
        }
        return palette
    }

    /// `--name: #hex;` and `$name: #hex;`. Other values are skipped.
    private static func readVariables(_ text: String, name: String) -> Palette {
        let pattern = #/(?:--|\$)([A-Za-z0-9_-]+)\s*:\s*(#(?:[0-9A-Fa-f]{6}|[0-9A-Fa-f]{3}))(?![0-9A-Fa-f])/#
        return Palette(name: name, swatches: text.matches(of: pattern).compactMap { match in
            Colour(hex: String(match.2)).map { Swatch(name: String(match.1), colour: $0) }
        })
    }
}
