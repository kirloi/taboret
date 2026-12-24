import Foundation
import Testing
@testable import TaboretKit

private let white = Colour(hex: "#FFFFFF")!
private let black = Colour(hex: "000")!
private let red = Colour(hex: "#E62B21")!

@Suite struct ColourTests {
    @Test func gradesNeverRoundUp() {
        #expect([21, 7, 6.999, 4.5, 4.499, 3, 2.999].map(Contrast.grade) == ["AAA", "AAA", "AA", "AA", "AA Large", "AA Large", "Fail"])
        #expect([4.499, 6.999, 21].map(Contrast.shown) == ["4.49", "6.99", "21.00"])
    }

    @Test func readsAndWritesHex() {
        #expect(red.hex == "E62B21")
        #expect(Colour(hex: "#abc")?.hex == "AABBCC")
        for bad in ["", "#12", "#GGGGGG", "#1234567", "+12345"] { #expect(Colour(hex: bad) == nil) }
    }

    @Test func clampsWhatIsOutside() {
        let c = Colour(red: .nan, green: 2, blue: -1)
        #expect(c.bytes == (0, 255, 0))
    }

    @Test func formats() {
        func text(_ id: String) -> String { ColourFormat.builtIn.first { $0.id == id }!.string(for: red) }
        #expect(text("hex") == "#E62B21")
        #expect(text("rgb") == "rgb(230 43 33)")
        #expect(text("hsl") == "hsl(3 80% 52%)")
        #expect(ColourFormat(name: "x", template: "{L} {C}").string(for: white) == "100.0 0.000")
    }

    @Test func oklchRoundTrips() {
        for hex in ["E62B21", "00FF00", "0000FF", "808080", "000000", "FFFFFF"] {
            let ok = Colour(hex: hex)!.oklch
            #expect(Colour(oklchLightness: ok.lightness, chroma: ok.chroma, hue: ok.hue).hex == hex)
        }
    }

    @Test func contrast() {
        #expect(abs(Contrast.ratio(black, white) - 21) < 0.001)
        #expect(Contrast.ratio(white, white) == 1)
    }

    @Test(arguments: Contrast.Level.allCases, ["FFFFFF", "000000", "F2F2F2", "E62B21", "1B4D89"])
    func fixReachesTheLevel(level: Contrast.Level, background: String) {
        let back = Colour(hex: background)!
        for text in [red, white, black, Colour(hex: "888888")!] {
            guard let fixed = Contrast.fix(text, on: back, level: level) else {
                // Only acceptable when not even black or white gets there.
                #expect(max(Contrast.ratio(black, back), Contrast.ratio(white, back)) < level.rawValue)
                continue
            }
            #expect(Contrast.ratio(fixed, back) >= level.rawValue)
        }
    }
}

@Suite struct LibraryTests {
    static func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func appFormatWinsAndUnknownFallsBack() {
        var library = Library()
        library.defaultFormat = "rgb"
        library.appFormats = ["com.apple.dt.Xcode": "swiftui", "gone": "deleted"]
        #expect(library.format(forApp: "com.apple.dt.Xcode").id == "swiftui")
        #expect(library.format(forApp: "gone").id == "rgb")
        #expect(library.format(forApp: nil).id == "rgb")
    }

    @Test func historyHasNoRepeatsAndALimit() {
        var library = Library()
        for i in 0..<100 { library.remember(Colour(red: Double(i) / 255, green: 0, blue: 0)) }
        library.remember(library.history[5])
        #expect(library.history.count == Library.historyLimit)
        #expect(Set(library.history).count == library.history.count)
    }

    @Test func savesAndKeepsAnUnreadableFile() throws {
        let url = try Self.folder().appending(path: "library.json")
        var library = Library()
        library.palettes = [Palette(name: "Brand", swatches: [Swatch(name: "Red", colour: red)])]
        try library.save(to: url)
        #expect(Library.load(from: url).library == library)

        try Data("not json".utf8).write(to: url)
        let loaded = Library.load(from: url)
        let aside = try #require(loaded.setAside)
        #expect(try String(contentsOf: aside, encoding: .utf8) == "not json")
    }

    @Test(arguments: PaletteFile.allCases)
    func paletteRoundTrips(kind: PaletteFile) throws {
        let palette = Palette(name: "brand", swatches: [
            Swatch(name: "red", colour: red), Swatch(name: "white", colour: white), Swatch(name: "red", colour: black),
        ])
        let url = try Self.folder().appending(path: "brand.\(kind.rawValue)")
        try kind.write(palette, to: url)
        let back = try PaletteFile.read(url)
        #expect(back.swatches.map(\.colour.hex).sorted() == ["000000", "E62B21", "FFFFFF"])
    }

    @Test func refusesDamagedFiles() throws {
        let folder = try Self.folder()
        let good = ASE.data(for: Palette(name: "x", swatches: [Swatch(name: "red", colour: red)]))
        for length in 0..<good.count {
            _ = try? ASE.read(good.prefix(length), name: "x")
        }
        let empty = folder.appending(path: "empty.css")
        try Data("body { margin: 0 }".utf8).write(to: empty)
        #expect(throws: PaletteFile.Unreadable.self) { try PaletteFile.read(empty) }
    }

    @Test func variableNamesAreSafe() {
        #expect(PaletteFile.slug("Azul Céu 2") == "azul-ceu-2")
        #expect(PaletteFile.slug("500") == "colour-500")
        #expect(PaletteFile.slug("···") == "colour")
    }
}

@Suite struct PaletteTests {
    @Test func opensALibraryFromTheFirstBuild() throws {
        let old = #"{"appFormats":{},"customFormats":[],"defaultFormat":"hex","history":[],"palettes":[{"id":"6F1C1D0E-0000-4000-8000-000000000001","name":"Old","swatches":[]}]}"#
        let library = try JSONDecoder().decode(Library.self, from: Data(old.utf8))
        #expect(library.palettes.first?.name == "Old")
        #expect(library.palettes.first?.isLocked == false)
    }

    @Test func duplicateIsUnlockedAndSeparate() {
        var palette = Palette(name: "A", swatches: [Swatch(name: "red", colour: red)])
        palette.locked = true
        let copy = palette.duplicate()
        #expect(!copy.isLocked && copy.id != palette.id && copy.swatches[0].id != palette.swatches[0].id)
    }

    @Test func sortingPutsGreysLastAndKeepsEveryColour() {
        let swatches = [white, red, Colour(hex: "1B4D89")!, black].map { Swatch(name: $0.hex, colour: $0) }
        #expect(ColourSort.hue.apply(swatches).map(\.name) == ["E62B21", "1B4D89", "FFFFFF", "000000"])
        #expect(ColourSort.lightness.apply(swatches).first?.name == "FFFFFF")
        #expect(ColourSort.manual.apply(swatches) == swatches)
    }
}
