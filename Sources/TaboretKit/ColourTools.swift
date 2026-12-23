import CoreGraphics
import Foundation

/// Shades from one colour, numbered as CSS frameworks do.
public enum ColourScale {
    private static let steps: [(name: Int, lightness: Double)] = [
        (50, 0.975), (100, 0.945), (200, 0.89), (300, 0.81), (400, 0.72),
        (500, 0.64), (600, 0.56), (700, 0.48), (800, 0.40), (900, 0.32),
    ]

    /// The base colour itself takes the step it is nearest to.
    public static func make(from base: Colour) -> [Swatch] {
        let ok = base.oklch
        let home = steps.indices.min { abs(steps[$0].lightness - ok.lightness) < abs(steps[$1].lightness - ok.lightness) }!
        return steps.indices.map { i in
            if i == home { return Swatch(name: "\(steps[i].name)", colour: base) }
            let lightness = steps[i].lightness
            // Near white there is little room for colour: full chroma would be clipped and shift the hue.
            let room = min(1, (1 - lightness) / max(1 - ok.lightness, 0.15))
            return Swatch(name: "\(steps[i].name)",
                          colour: Colour(oklchLightness: lightness, chroma: ok.chroma * room, hue: ok.hue))
        }
    }
}

/// How people with a colour vision deficiency see a colour.
public enum ColourVision: String, CaseIterable, Sendable {
    case normal = "Normal", protanopia = "Protanopia", deuteranopia = "Deuteranopia"
    case tritanopia = "Tritanopia", achromatopsia = "Achromatopsia"

    /// Machado, Oliveira and Fernandes, 2009, at full severity, on linear RGB.
    private var matrix: [Double]? {
        switch self {
        case .normal: nil
        case .protanopia: [0.152286, 1.052583, -0.204868, 0.114503, 0.786281, 0.099216, -0.003882, -0.048116, 1.051998]
        case .deuteranopia: [0.367322, 0.860646, -0.227968, 0.280085, 0.672501, 0.047413, -0.011820, 0.042940, 0.968881]
        case .tritanopia: [1.255528, -0.076749, -0.178779, -0.078411, 0.930809, 0.147602, 0.004733, 0.691367, 0.303900]
        case .achromatopsia: [0.2126, 0.7152, 0.0722, 0.2126, 0.7152, 0.0722, 0.2126, 0.7152, 0.0722]
        }
    }

    public func see(_ colour: Colour) -> Colour {
        guard let m = matrix else { return colour }
        let r = Colour.linear(colour.red), g = Colour.linear(colour.green), b = Colour.linear(colour.blue)
        func row(_ i: Int) -> Double { Colour.encoded(max(0, m[i] * r + m[i + 1] * g + m[i + 2] * b)) }
        return Colour(red: row(0), green: row(3), blue: row(6))
    }
}

/// The main colours of a picture.
public enum ImagePalette {
    /// Most common first. Nil when the picture can't be read.
    public static func colours(of image: CGImage, count: Int = 6) -> [Colour]? {
        let side = 64
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                          bytesPerRow: side * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return nil }
        // Grouped in OKLab, where distance is close to how different colours look.
        var points: [SIMD3<Double>] = []
        for i in stride(from: 0, to: pixels.count, by: 4) where pixels[i + 3] > 200 {
            points.append(lab(Colour(red: Double(pixels[i]) / 255, green: Double(pixels[i + 1]) / 255, blue: Double(pixels[i + 2]) / 255)))
        }
        guard let first = points.first else { return nil }
        func distance(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { let d = a - b; return (d * d).sum() }
        // Each start is the point farthest from the others: small accents get in, and the result never varies.
        var centres = [first]
        var nearest = points.map { distance($0, first) }
        while centres.count < count, let far = nearest.indices.max(by: { nearest[$0] < nearest[$1] }), nearest[far] > 0.0009 {
            centres.append(points[far])
            for i in points.indices { nearest[i] = min(nearest[i], distance(points[i], points[far])) }
        }
        var sizes = [Int](repeating: 0, count: centres.count)
        for _ in 0..<12 {
            var sums = [SIMD3<Double>](repeating: .zero, count: centres.count)
            sizes = [Int](repeating: 0, count: centres.count)
            for p in points {
                let k = centres.indices.min { distance(p, centres[$0]) < distance(p, centres[$1]) }!
                sums[k] += p
                sizes[k] += 1
            }
            for k in centres.indices where sizes[k] > 0 { centres[k] = sums[k] / Double(sizes[k]) }
        }
        var seen: Set<String> = []
        return centres.indices.filter { sizes[$0] > 0 }.sorted { sizes[$0] > sizes[$1] }.map { k in
            let c = centres[k]
            return Colour(oklchLightness: c.x, chroma: (c.y * c.y + c.z * c.z).squareRoot(), hue: atan2(c.z, c.y) * 180 / .pi)
        }.filter { seen.insert($0.hex).inserted }
    }

    private static func lab(_ colour: Colour) -> SIMD3<Double> {
        let ok = colour.oklch, hue = ok.hue * .pi / 180
        return SIMD3(ok.lightness, ok.chroma * cos(hue), ok.chroma * sin(hue))
    }
}
