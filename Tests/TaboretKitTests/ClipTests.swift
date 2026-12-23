import AppKit
import Testing
@testable import TaboretKit

private func clip(_ text: String) -> Clip { Clip(kind: .text, text: text) }

@Suite struct ClipHistoryTests {
    @Test func limitDropsTheOldestButNeverAPinned() {
        var history = ClipHistory()
        history.limit = 10
        history.add(clip("keep"))
        history.clips[0].pinned = true
        for i in 0..<25 { history.add(clip("\(i)")) }
        #expect(history.clips.count == 11)
        #expect(history.clips.contains { $0.text == "keep" })
        #expect(history.clear().count == 10)
        #expect(history.clips.map(\.text) == ["keep"])
    }

    @Test func sameThingMovesUpAndStaysPinned() {
        var history = ClipHistory()
        history.add(clip("a"))
        history.clips[0].pinned = true
        let id = history.clips[0].id
        history.add(clip("b"))
        history.add(clip("a"))
        #expect(history.clips.map(\.text) == ["a", "b"])
        #expect(history.clips[0].pinned && history.clips[0].id == id)
    }

    @Test func loweringTheLimitTrimsAndOnlyStepsOfTenExist() {
        var history = ClipHistory()
        history.limit = 100
        for i in 0..<50 { history.add(clip("\(i)")) }
        history.limit = 20
        #expect(history.trim().count == 30)
        history.limit = 25
        #expect(history.limit == 30)
    }

    @Test func pinnedComeFirstAndSearchIgnoresCaseAndAccents() {
        var history = ClipHistory()
        history.add(clip("Candidatura até já"))
        history.add(clip("other"))
        history.clips[1].pinned = true
        #expect(history.matching("", kind: nil).first?.text == "Candidatura até já")
        #expect(history.matching("ATE", kind: nil).count == 1)
        #expect(history.matching("", kind: .image).isEmpty)
    }
}

@Suite struct ClipReaderTests {
    /// A private pasteboard: the real one is never touched.
    private func board(_ fill: (NSPasteboard) -> Void) -> NSPasteboard {
        let pasteboard = NSPasteboard.withUniqueName()
        pasteboard.clearContents()
        fill(pasteboard)
        return pasteboard
    }

    @Test(arguments: [("#609438", Clip.Kind.colour), ("https://example.com/a", .link), ("see https://example.com", .text), ("609438", .text)])
    func readsTheKind(text: String, kind: Clip.Kind) {
        let pasteboard = board { $0.setString(text, forType: .string) }
        defer { pasteboard.releaseGlobally() }
        #expect(ClipReader.read(pasteboard, app: "x")?.clip.kind == kind)
    }

    @Test(arguments: ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType", "com.agilebits.onepassword"])
    func neverKeepsSecrets(marker: String) {
        let pasteboard = board {
            $0.setString("hunter2", forType: .string)
            $0.setString("", forType: .init(marker))
        }
        defer { pasteboard.releaseGlobally() }
        #expect(ClipReader.read(pasteboard, app: nil) == nil)
    }

    @Test func readsAnImageAndNamesItByContent() throws {
        let image = NSImage(size: NSSize(width: 4, height: 4), flipped: false) { rect in
            NSColor.red.setFill()
            rect.fill()
            return true
        }
        let tiff = try #require(image.tiffRepresentation)
        let pasteboard = board { $0.setData(tiff, forType: .tiff) }
        defer { pasteboard.releaseGlobally() }
        let read = try #require(ClipReader.read(pasteboard, app: nil))
        #expect(read.clip.kind == .image && read.png != nil)
        #expect(read.clip.imageFile == ClipReader.read(pasteboard, app: nil)?.clip.imageFile)
    }

    @Test func readsFilesAsFiles() {
        let pasteboard = board { $0.writeObjects([URL(filePath: "/tmp/a.svg") as NSURL, URL(filePath: "/tmp/b.png") as NSURL]) }
        defer { pasteboard.releaseGlobally() }
        #expect(ClipReader.read(pasteboard, app: nil)?.clip.text == "/tmp/a.svg\n/tmp/b.png")
    }
}
