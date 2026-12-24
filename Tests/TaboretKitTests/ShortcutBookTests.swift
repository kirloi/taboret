import Foundation
import Testing
@testable import TaboretKit

@Suite struct ShortcutBookTests {
    private let first = Shortcut(keyCode: 35, modifiers: 6400, label: "⌃⌥⌘P")
    private let other = Shortcut(keyCode: 11, modifiers: 256, label: "⌘B")

    @Test func changedAndEmptiedOnesAreKept() throws {
        var book = ShortcutBook()
        #expect(book["pick", standard: first] == first && book["board", standard: nil] == nil)
        book["board", standard: nil] = other
        book["pick", standard: first] = nil
        let read = try JSONDecoder().decode(ShortcutBook.self, from: JSONEncoder().encode(book))
        #expect(read == book)
        #expect(read["pick", standard: first] == nil)
        #expect(read["board", standard: nil] == other)
        #expect(read["history", standard: first] == first)
    }
}
