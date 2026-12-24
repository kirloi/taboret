import Foundation
import Testing
@testable import TaboretKit

@Suite struct RenameTests {
    private func files(_ names: [String]) throws -> [URL] {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return try names.map { name in
            let url = folder.appending(path: name)
            try Data(name.utf8).write(to: url)
            return url
        }
    }
    private func names(in folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    }

    @Test func patternNumbersAndCase() throws {
        var rule = RenameRule()
        rule.mode = .advanced
        rule.pattern = "{name}-{n}"
        rule.letters = .web
        rule.start = 9
        let plan = Rename.plan(try files(["Azul Céu.PNG", "Logo (final).svg"]), rule: rule)
        #expect(plan.map(\.to.lastPathComponent) == ["azul-ceu-09.PNG", "logo-final-10.svg"])
        #expect(plan.allSatisfy { $0.problem == nil })
    }

    @Test func findPlainAndRegex() throws {
        let urls = try files(["a.b.txt"])
        var rule = RenameRule()
        rule.mode = .advanced
        rule.find = "."
        rule.replace = "_"
        #expect(Rename.plan(urls, rule: rule)[0].to.lastPathComponent == "a_b.txt")
        rule.find = "(a).(b)"
        rule.replace = "$2$1"
        rule.usesRegex = true
        #expect(Rename.plan(urls, rule: rule)[0].to.lastPathComponent == "ba.txt")
        rule.find = "("
        #expect(Rename.plan(urls, rule: rule)[0].problem != nil)
    }

    @Test func refusesClashesAndBadNames() throws {
        let urls = try files(["a.txt", "b.txt", "taken.txt"])
        var rule = RenameRule()
        rule.mode = .advanced
        rule.pattern = "same"
        #expect(Rename.plan(Array(urls.prefix(2)), rule: rule).allSatisfy { $0.problem != nil })
        rule.pattern = "TAKEN"
        #expect(Rename.plan([urls[0]], rule: rule)[0].problem != nil)
        for bad in ["", "x/y", "a:b", String(repeating: "x", count: 300)] {
            rule.pattern = bad
            #expect(Rename.plan([urls[0]], rule: rule)[0].problem != nil)
        }
    }

    @Test func eachModeDoesOneThing() {
        func name(_ mode: RenameRule.Mode, _ change: (inout RenameRule) -> Void = { _ in }) -> String {
            var rule = RenameRule()
            rule.mode = mode
            // Set for other modes, and must not leak into this one.
            rule.pattern = "{name}!"
            change(&rule)
            return rule.example("Praia azul", ext: "JPG")
        }
        #expect(name(.find) { $0.find = "azul"; $0.replace = "sul" } == "Praia sul.JPG")
        #expect(name(.sequence) { $0.text = "beach-"; $0.start = 7; $0.digits = 3 } == "beach-007.JPG")
        #expect(name(.compose) { $0.pattern = "{n} {name}" } == "01 Praia azul.JPG")
        #expect(name(.prefix) { $0.text = "a-" } == "a-Praia azul.JPG")
        #expect(name(.suffix) { $0.text = "-z" } == "Praia azul-z.JPG")
        #expect(name(.letters) { $0.letters = .title } == "Praia Azul.JPG")
        #expect(name(.ext) { $0.newExtension = ".png" } == "Praia azul.png")
        #expect(name(.ext) == "Praia azul.JPG")
        #expect(name(.advanced) { $0.letters = .web } == "praia-azul!.JPG")
    }

    @Test func insertsAndRemovesFromEitherEnd() {
        func name(_ mode: RenameRule.Mode, _ position: Int, count: Int = 2, fromEnd: Bool = false) -> String {
            var rule = RenameRule()
            (rule.mode, rule.text, rule.position, rule.count, rule.fromEnd) = (mode, "--", position, count, fromEnd)
            return rule.example("abcd", ext: "")
        }
        #expect(name(.insert, 1) == "a--bcd" && name(.insert, 1, fromEnd: true) == "abc--d" && name(.insert, 99) == "abcd--")
        #expect(name(.remove, 1) == "ad" && name(.remove, 0, fromEnd: true) == "ab" && name(.remove, 1, fromEnd: true) == "ad")
        #expect(name(.remove, 3, count: 9) == "abc" && name(.remove, 9) == "abcd" && name(.remove, 9, fromEnd: true) == "abcd")
    }

    @Test func newExtensionsSpareFoldersAndRefuseSlashes() throws {
        let urls = try files(["a.txt"]), app = urls[0].deletingLastPathComponent().appending(path: "Tool.app")
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        var rule = RenameRule()
        (rule.mode, rule.newExtension) = (.ext, "md")
        #expect(Rename.plan(urls + [app], rule: rule).map(\.to.lastPathComponent) == ["a.md", "Tool.app"])
        rule.newExtension = "a/b"
        #expect(Rename.plan(urls, rule: rule)[0].problem != nil)
    }

    @Test func aFileNamedLikeAPlaceholderKeepsItsName() throws {
        #expect(Rename.plan(try files(["{n}.txt"]), rule: RenameRule())[0].to.lastPathComponent == "{n}.txt")
    }

    @Test func swapsChangesCaseAndUndoes() throws {
        let urls = try files(["a.txt", "b.txt", "c.txt"])
        let folder = urls[0].deletingLastPathComponent()
        let undo = try Rename.run([(urls[0], urls[1]), (urls[1], urls[0]), (urls[2], folder.appending(path: "C.txt"))])
        #expect(try String(contentsOf: urls[0], encoding: .utf8) == "b.txt")
        #expect(try names(in: folder) == ["C.txt", "a.txt", "b.txt"])
        try Rename.run(undo)
        #expect(try String(contentsOf: urls[0], encoding: .utf8) == "a.txt")
        #expect(try names(in: folder) == ["a.txt", "b.txt", "c.txt"])
    }

    /// A file that appears after the plan was made must survive, and the batch must go back.
    @Test func neverOverwritesAndRollsBack() throws {
        let urls = try files(["a.txt", "b.txt", "taken.txt"])
        let folder = urls[0].deletingLastPathComponent()
        #expect(throws: Rename.Failed.self) {
            try Rename.run([(urls[0], folder.appending(path: "x.txt")), (urls[1], urls[2])])
        }
        #expect(try names(in: folder) == ["a.txt", "b.txt", "taken.txt"])
        #expect(try String(contentsOf: urls[2], encoding: .utf8) == "taken.txt")
    }
}
