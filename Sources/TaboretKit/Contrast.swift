import Foundation

/// WCAG 2.1 contrast between text and background.
public enum Contrast {
    public static func luminance(_ c: Colour) -> Double {
        0.2126 * Colour.linear(c.red) + 0.7152 * Colour.linear(c.green) + 0.0722 * Colour.linear(c.blue)
    }

    /// 1...21, the same whichever colour is given first.
    public static func ratio(_ a: Colour, _ b: Colour) -> Double {
        let x = luminance(a), y = luminance(b)
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    /// Truncated, never rounded up: 4.499 must not read as 4.50 and fail.
    public static func shown(_ ratio: Double) -> String { String(format: "%.2f", (ratio * 100).rounded(.down) / 100) }

    public static func grade(_ ratio: Double) -> String {
        ratio >= Level.aaa.rawValue ? "AAA" : ratio >= Level.aa.rawValue ? "AA" : ratio >= Level.large.rawValue ? "AA Large" : "Fail"
    }

    public static func meaning(_ ratio: Double) -> String {
        ratio >= Level.aaa.rawValue ? "Enhanced contrast: 7 or more. Good for any text."
            : ratio >= Level.aa.rawValue ? "Good for body text: 4.5 or more. AAA asks for 7."
            : ratio >= Level.large.rawValue ? "Only for text of 24 px or more, and for icons."
            : "Under 3. Too close to read at any size."
    }

    public enum Level: Double, CaseIterable, Sendable {
        /// Large text at AA, and interface parts.
        case large = 3
        case aa = 4.5
        case aaa = 7
    }

    /// The nearest colour to `text`, changing only its OKLCH lightness, that reaches
    /// `level` on `background`. Nil when neither black-ward nor white-ward gets there.
    public static func fix(_ text: Colour, on background: Colour, level: Level) -> Colour? {
        if ratio(text, background) >= level.rawValue { return text }
        let start = text.oklch
        var best: (distance: Double, colour: Colour)?
        // Walk away from the current lightness in both directions, in steps too small to see.
        for direction in [-1.0, 1.0] {
            var distance = 0.0
            while distance <= 1 {
                distance += 0.002
                let lightness = min(max(start.lightness + direction * distance, 0), 1)
                let candidate = Colour(oklchLightness: lightness, chroma: start.chroma, hue: start.hue)
                // Judge the 8-bit colour that will actually be copied.
                guard let rounded = Colour(hex: candidate.hex), ratio(rounded, background) >= level.rawValue else { continue }
                if best == nil || distance < best!.distance { best = (distance, rounded) }
                break
            }
        }
        if let best { return best.colour }
        // Clipped chroma can stop short of pure black or white.
        return [Colour(red: 0, green: 0, blue: 0), Colour(red: 1, green: 1, blue: 1)]
            .first { ratio($0, background) >= level.rawValue }
    }
}
