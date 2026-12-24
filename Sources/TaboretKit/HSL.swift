import Foundation

/// A colour as the board edits it. It remembers its hue and saturation in greys, black
/// and white, where a `Colour` has none, so a slider never jumps back to zero.
public struct HSL: Equatable, Sendable {
    /// Degrees, 0...360.
    public var hue: Double { didSet { hue = Self.clamp(hue, 360) } }
    /// 0...1
    public var saturation: Double { didSet { saturation = Self.clamp(saturation, 1) } }
    public var lightness: Double { didSet { lightness = Self.clamp(lightness, 1) } }

    private static func clamp(_ v: Double, _ top: Double) -> Double { v.isFinite ? min(max(v, 0), top) : 0 }

    public init(hue: Double, saturation: Double, lightness: Double) {
        self.hue = Self.clamp(hue, 360)
        self.saturation = Self.clamp(saturation, 1)
        self.lightness = Self.clamp(lightness, 1)
    }

    /// `old` supplies what the colour itself can't say.
    public init(_ colour: Colour, keeping old: HSL? = nil) {
        let v = colour.hsl
        let isEnd = v.lightness <= 0 || v.lightness >= 1
        self.init(hue: v.saturation == 0 ? old?.hue ?? 0 : v.hue,
                  saturation: isEnd ? old?.saturation ?? 0 : v.saturation, lightness: v.lightness)
    }

    /// From the board's square: saturation across, brightness up.
    public init(hue: Double, across: Double, up: Double, keeping old: HSL? = nil) {
        let across = Self.clamp(across, 1), up = Self.clamp(up, 1)
        let lightness = up * (1 - across / 2)
        let room = min(lightness, 1 - lightness)
        // At black the limit is used, so the marker stays under the pointer; at white nothing says.
        let saturation = room > 0 ? (up - lightness) / room : up == 0 ? across / (2 - across) : old?.saturation ?? 0
        self.init(hue: hue, saturation: saturation, lightness: lightness)
    }

    /// HSV's saturation and value: where the colour sits in the square.
    public var square: (across: Double, up: Double) {
        let up = lightness + saturation * min(lightness, 1 - lightness)
        return (up > 0 ? 2 * (1 - lightness / up) : 2 * saturation / (1 + saturation), up)
    }

    public var colour: Colour {
        let chroma = (1 - abs(2 * lightness - 1)) * saturation
        let sector = (hue / 60).truncatingRemainder(dividingBy: 6)
        let x = chroma * (1 - abs(sector.truncatingRemainder(dividingBy: 2) - 1)), low = lightness - chroma / 2
        let (r, g, b) = switch Int(sector) {
        case 0: (chroma, x, 0.0)
        case 1: (x, chroma, 0.0)
        case 2: (0.0, chroma, x)
        case 3: (0.0, x, chroma)
        case 4: (x, 0.0, chroma)
        default: (chroma, 0.0, x)
        }
        return Colour(red: r + low, green: g + low, blue: b + low)
    }
}

/// One of the three values, as a slider moves it.
public enum HSLPart: String, CaseIterable, Sendable {
    case hue = "Hue", saturation = "Saturation", lightness = "Lightness"

    public var path: WritableKeyPath<HSL, Double> & Sendable {
        switch self {
        case .hue: \.hue
        case .saturation: \.saturation
        case .lightness: \.lightness
        }
    }

    /// Where its slider ends.
    public var top: Double { self == .hue ? 360 : 1 }

    /// The colours along its slider, while the other two stay as they are. Hues are shown pure.
    public func stops(_ value: HSL) -> [Colour] {
        switch self {
        case .hue: stride(from: 0.0, through: 360, by: 60).map { HSL(hue: $0, saturation: 1, lightness: 0.5).colour }
        case .saturation: [0.0, 1].map { HSL(hue: value.hue, saturation: $0, lightness: value.lightness).colour }
        case .lightness: [0.0, 0.25, 0.5, 0.75, 1].map { HSL(hue: value.hue, saturation: value.saturation, lightness: $0).colour }
        }
    }
}

/// How the board shows a colour, and reads it back when it is typed.
public enum BoardField: String, CaseIterable, Sendable {
    case hex = "HEX", rgb = "RGB", cmyk = "CMYK", hsv = "HSV", hsl = "HSL"

    public func string(_ value: HSL) -> String {
        func percent(_ v: Double) -> Int { Int((v * 100).rounded()) }
        let colour = value.colour
        switch self {
        case .hex: return "#" + colour.hex
        case .rgb:
            let b = colour.bytes
            return "\(b.red), \(b.green), \(b.blue)"
        case .cmyk:
            // Plain arithmetic, as in web tools. A printer's profile gives other numbers.
            let top = max(colour.red, colour.green, colour.blue)
            func ink(_ v: Double) -> Int { top > 0 ? percent((top - v) / top) : 0 }
            return "\(ink(colour.red)), \(ink(colour.green)), \(ink(colour.blue)), \(percent(1 - top))"
        case .hsv:
            let s = value.square
            return "\(Int(value.hue.rounded()))°, \(percent(s.across)), \(percent(s.up))"
        case .hsl:
            return "\(Int(value.hue.rounded()))°, \(percent(value.saturation)), \(percent(value.lightness))"
        }
    }

    /// Nil when it isn't a colour. Signs such as °, % and commas are ignored.
    public func read(_ text: String, keeping old: HSL) -> HSL? {
        if self == .hex { return Colour(hex: text).map { HSL($0, keeping: old) } }
        let n = text.split { !($0.isASCII && ($0.isNumber || $0 == ".")) }.compactMap { Double($0) }
        guard n.count == (self == .cmyk ? 4 : 3) else { return nil }
        switch self {
        case .rgb: return HSL(Colour(red: n[0] / 255, green: n[1] / 255, blue: n[2] / 255), keeping: old)
        case .cmyk:
            func light(_ ink: Double) -> Double { (1 - ink / 100) * (1 - n[3] / 100) }
            return HSL(Colour(red: light(n[0]), green: light(n[1]), blue: light(n[2])), keeping: old)
        case .hsv: return HSL(hue: n[0], across: n[1] / 100, up: n[2] / 100, keeping: old)
        default: return HSL(hue: n[0], saturation: n[1] / 100, lightness: n[2] / 100)
        }
    }
}
