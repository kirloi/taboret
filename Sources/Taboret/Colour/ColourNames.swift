import AppKit
import TaboretKit

/// A readable name for a colour, from the crayon box macOS already ships.
@MainActor
enum ColourNames {
    private static let crayons: [(name: String, colour: Colour)] = {
        guard let list = NSColorList(named: "Crayons") else { return [] }
        return list.allKeys.compactMap { key in
            guard let c = list.color(withKey: key)?.usingColorSpace(.sRGB) else { return nil }
            return (key, Colour(red: c.redComponent, green: c.greenComponent, blue: c.blueComponent))
        }
    }()

    /// The nearest crayon in OKLab, which is close to how different colours look.
    static func name(for colour: Colour) -> String {
        func point(_ c: Colour) -> (Double, Double, Double) {
            let ok = c.oklch
            return (ok.lightness, ok.chroma * cos(ok.hue * .pi / 180), ok.chroma * sin(ok.hue * .pi / 180))
        }
        let p = point(colour)
        func distance(_ c: Colour) -> Double {
            let q = point(c)
            return pow(p.0 - q.0, 2) + pow(p.1 - q.1, 2) + pow(p.2 - q.2, 2)
        }
        return crayons.min { distance($0.colour) < distance($1.colour) }?.name ?? "#" + colour.hex
    }
}
