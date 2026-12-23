import CoreGraphics
import Testing
@testable import TaboretKit

@Suite struct ScrollSmootherTests {
    @Test(arguments: [1.0, -3.0, 40.0, -737.0], [0.02, 0.12, 0.4])
    func everyPixelComesOut(pixels: Double, glide: Double) {
        var smoother = ScrollSmoother()
        smoother.add(pixels)
        var total = 0, steps = 0
        while smoother.isMoving, steps < 5000 { total += smoother.step(1.0 / 120, glide: glide); steps += 1 }
        #expect(total == Int(pixels))
        #expect(steps > 0 && steps < 1000)
    }

    @Test func turningBackStopsAtOnce() {
        var smoother = ScrollSmoother()
        smoother.add(500)
        _ = smoother.step(0.01, glide: 0.1)
        smoother.add(-10)
        #expect(smoother.step(0.01, glide: 0.001) <= 0)
    }
}

@Suite struct ColourToolTests {
    @Test(arguments: ["E62B21", "609438", "1B4D89", "FFFFFF", "000000", "FFE600"])
    func scaleKeepsTheBaseAndGetsDarker(hex: String) {
        let scale = ColourScale.make(from: Colour(hex: hex)!)
        #expect(scale.count == 10)
        #expect(scale.contains { $0.colour.hex == hex })
        let light = scale.map(\.colour.oklch.lightness)
        #expect(zip(light, light.dropFirst()).allSatisfy { $0 > $1 })
    }

    @Test func visionKeepsGreysAndMergesRedAndGreen() {
        for vision in ColourVision.allCases {
            #expect(vision.see(Colour(hex: "FFFFFF")!).hex == "FFFFFF")
            #expect(vision.see(Colour(hex: "808080")!).hex == "808080")
        }
        func gap(_ v: ColourVision) -> Double {
            abs(v.see(Colour(hex: "C04040")!).oklch.hue - v.see(Colour(hex: "508020")!).oklch.hue)
        }
        #expect(gap(.deuteranopia) < gap(.normal))
    }

    @Test func findsTheColoursOfAPicture() throws {
        let context = try #require(CGContext(data: nil, width: 100, height: 100, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
        context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 25, height: 100))
        let picture = try #require(context.makeImage())
        let colours = try #require(ImagePalette.colours(of: picture, count: 4))
        #expect(colours.first?.hex == "FFFFFF")
        #expect(colours.contains { $0.blue > 0.95 && $0.red < 0.1 })
    }
}
