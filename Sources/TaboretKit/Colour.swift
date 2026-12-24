import AppKit

/// An opaque sRGB colour. Channels are 0...1.
/// sRGB only, so a colour means the same in every file format written here.
public struct Colour: Hashable, Codable, Sendable {
    public var red, green, blue: Double

    public init(red: Double, green: Double, blue: Double) {
        // Wide-gamut picks and hand-edited files can fall outside sRGB, or not be numbers.
        func clamp(_ v: Double) -> Double { v.isFinite ? min(max(v, 0), 1) : 0 }
        self.red = clamp(red)
        self.green = clamp(green)
        self.blue = clamp(blue)
    }

    public static let white = Colour(red: 1, green: 1, blue: 1), black = Colour(red: 0, green: 0, blue: 0)

    /// Nil when macOS can't turn it into sRGB, as with a pattern.
    public init?(_ colour: NSColor) {
        guard let c = colour.usingColorSpace(.sRGB) else { return nil }
        self.init(red: c.redComponent, green: c.greenComponent, blue: c.blueComponent)
    }

    /// Reads `#RGB` or `#RRGGBB`, with or without `#`.
    public init?(hex: String) {
        var digits = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if digits.hasPrefix("#") { digits.removeFirst() }
        if digits.count == 3 { digits = digits.map { "\($0)\($0)" }.joined() }
        guard digits.count == 6, digits.allSatisfy(\.isHexDigit), let value = UInt32(digits, radix: 16) else { return nil }
        self.init(red: Double(value >> 16 & 0xFF) / 255,
                  green: Double(value >> 8 & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255)
    }

    public var bytes: (red: Int, green: Int, blue: Int) {
        (Int((red * 255).rounded()), Int((green * 255).rounded()), Int((blue * 255).rounded()))
    }

    /// Upper case, without `#`.
    public var hex: String {
        let b = bytes
        return String(format: "%02X%02X%02X", b.red, b.green, b.blue)
    }

    /// Hue in degrees, saturation and lightness 0...1.
    public var hsl: (hue: Double, saturation: Double, lightness: Double) {
        let high = max(red, green, blue), low = min(red, green, blue)
        let lightness = (high + low) / 2, delta = high - low
        guard delta > 0 else { return (0, 0, lightness) }
        let saturation = delta / (1 - abs(2 * lightness - 1))
        var hue: Double
        if high == red { hue = (green - blue) / delta }
        else if high == green { hue = (blue - red) / delta + 2 }
        else { hue = (red - green) / delta + 4 }
        hue *= 60
        if hue < 0 { hue += 360 }
        return (hue, min(saturation, 1), lightness)
    }

    static func linear(_ v: Double) -> Double {
        v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
    }

    static func encoded(_ v: Double) -> Double {
        v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055
    }

    /// OKLCH: lightness 0...1, chroma, hue in degrees. Björn Ottosson's OKLab matrices.
    public var oklch: (lightness: Double, chroma: Double, hue: Double) {
        let r = Self.linear(red), g = Self.linear(green), b = Self.linear(blue)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        let lightness = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s
        let a = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s
        let bb = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
        let chroma = (a * a + bb * bb).squareRoot()
        var hue = atan2(bb, a) * 180 / .pi
        if hue < 0 { hue += 360 }
        // Greys have no hue; without this they show a meaningless angle.
        return (lightness, chroma, chroma < 0.0005 ? 0 : hue)
    }

    /// Colours outside sRGB are clipped.
    public init(oklchLightness lightness: Double, chroma: Double, hue: Double) {
        let a = chroma * cos(hue * .pi / 180), b = chroma * sin(hue * .pi / 180)
        let l = pow(lightness + 0.3963377774 * a + 0.2158037573 * b, 3)
        let m = pow(lightness - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s = pow(lightness - 0.0894841775 * a - 1.2914855480 * b, 3)
        self.init(red: Self.encoded(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
                  green: Self.encoded(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
                  blue: Self.encoded(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s))
    }
}
