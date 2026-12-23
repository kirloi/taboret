import Foundation

/// How a colour is written when copied: a name and a template with `{placeholders}`.
public struct ColourFormat: Identifiable, Hashable, Codable, Sendable {
    public var id: String
    public var name: String
    public var template: String

    public init(id: String = UUID().uuidString, name: String, template: String) {
        self.id = id
        self.name = name
        self.template = template
    }

    public static let placeholders = "{HEX} {hex} {r} {g} {b} (0–255), {rf} {gf} {bf} (0–1), {h} {s} {l} (HSL), {L} {C} {H} (OKLCH)"

    public static let builtIn: [ColourFormat] = [
        .init(id: "hex", name: "Hex", template: "#{HEX}"),
        .init(id: "hex-lower", name: "Hex, lower case", template: "#{hex}"),
        .init(id: "rgb", name: "CSS rgb()", template: "rgb({r} {g} {b})"),
        .init(id: "hsl", name: "CSS hsl()", template: "hsl({h} {s}% {l}%)"),
        .init(id: "oklch", name: "CSS oklch()", template: "oklch({L}% {C} {H})"),
        .init(id: "swiftui", name: "SwiftUI", template: "Color(red: {rf}, green: {gf}, blue: {bf})"),
        .init(id: "appkit", name: "AppKit", template: "NSColor(srgbRed: {rf}, green: {gf}, blue: {bf}, alpha: 1)"),
    ]

    public func string(for colour: Colour) -> String {
        let bytes = colour.bytes, hsl = colour.hsl, ok = colour.oklch
        // String(format:) without a locale always writes a dot, which is what code needs.
        func number(_ v: Double, _ places: Int) -> String { String(format: "%.\(places)f", v) }
        let values = [
            "HEX": colour.hex, "hex": colour.hex.lowercased(),
            "r": "\(bytes.red)", "g": "\(bytes.green)", "b": "\(bytes.blue)",
            "rf": number(colour.red, 3), "gf": number(colour.green, 3), "bf": number(colour.blue, 3),
            "h": number(hsl.hue, 0), "s": number(hsl.saturation * 100, 0), "l": number(hsl.lightness * 100, 0),
            "L": number(ok.lightness * 100, 1), "C": number(ok.chroma, 3), "H": number(ok.hue, 1),
        ]
        return values.reduce(template) { $0.replacingOccurrences(of: "{\($1.key)}", with: $1.value) }
    }
}
