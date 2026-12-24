import AppKit
import Foundation
import Testing
@testable import TaboretKit

@Suite struct UpdateCheckTests {
    @Test func comparesVersionsByNumber() {
        #expect(UpdateCheck.isNewer("0.10.0", than: "0.9.2"))
        #expect(!UpdateCheck.isNewer("0.1.0", than: "0.1.0"))
        #expect(!UpdateCheck.isNewer("0.0.9", than: "0.1.0"))
    }

    @Test func acceptsOnlyAVersion() {
        func read(_ tag: String) -> String? { UpdateCheck.version(in: Data(#"{"tag_name":"\#(tag)","name":"x"}"#.utf8)) }
        #expect(read("v1.2.3") == "1.2.3")
        #expect(read("1.2") == "1.2")
        #expect(read("v1.2 Click here") == nil)
        #expect(read("beta") == nil)
        #expect(UpdateCheck.version(in: Data("no".utf8)) == nil)
    }
}

@Suite struct SharedPartsTests {
    @Test func readsAppKitColours() {
        #expect(Colour(NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))?.hex == "FF0000")
        #expect(Colour(NSColor(patternImage: NSImage(size: NSSize(width: 2, height: 2)))) == nil)
    }

    @Test func slidersShowWhatTheyWouldGive() {
        let value = HSL(hue: 120, saturation: 0.5, lightness: 0.4)
        for part in HSLPart.allCases where part != .hue {
            var end = value
            end[keyPath: part.path] = part.top
            #expect(part.stops(value).last == end.colour)
        }
        #expect(HSLPart.hue.stops(value).count == 7)
    }
}
