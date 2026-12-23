import Testing
@testable import TaboretKit

@Suite struct HSLTests {
    @Test func knownValues() {
        let v = HSL(Colour(hex: "FB542B")!)
        #expect(BoardField.allCases.map { $0.string(v) } == ["#FB542B", "251, 84, 43", "0, 67, 83, 2", "12°, 83, 98", "12°, 96, 58"])
    }

    @Test func everyColourComesBack() {
        for r in stride(from: 0, through: 255, by: 51) { for g in stride(from: 0, through: 255, by: 17) { for b in stride(from: 0, through: 255, by: 15) {
            let colour = Colour(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255)
            let v = HSL(colour)
            #expect(v.colour.hex == colour.hex)
            let s = v.square
            #expect(HSL(hue: v.hue, across: s.across, up: s.up).colour.hex == colour.hex)
        } } }
    }

    @Test func greyBlackAndWhiteKeepTheHue() {
        let old = HSL(hue: 200, saturation: 0.5, lightness: 0.5)
        #expect(HSL(Colour(hex: "808080")!, keeping: old).hue == 200)
        #expect(HSL(Colour(hex: "000000")!, keeping: old) == HSL(hue: 200, saturation: 0.5, lightness: 0))
        // Dragged along the bottom of the square, the marker follows.
        #expect(abs(HSL(hue: 200, across: 0.7, up: 0).square.across - 0.7) < 1e-9)
    }

    @Test func readsWhatIsTyped() {
        let old = HSL(hue: 10, saturation: 1, lightness: 0.5)
        #expect(BoardField.rgb.read("rgb(251 84 43)", keeping: old)?.colour.hex == "FB542B")
        #expect(BoardField.hsl.read("0, 100%, 50%", keeping: old)?.colour.hex == "FF0000")
        #expect(BoardField.cmyk.read("0 100 100 0", keeping: old)?.colour.hex == "FF0000")
        #expect(BoardField.hsv.read("120° 100 100", keeping: old)?.colour.hex == "00FF00")
        #expect(BoardField.hsl.read("999, 500, 50", keeping: old)?.saturation == 1)
        #expect(BoardField.rgb.read("1, 2", keeping: old) == nil)
        #expect(BoardField.hex.read("nope", keeping: old) == nil)
    }
}
