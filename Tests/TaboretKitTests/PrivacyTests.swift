import Foundation
import Testing

/// The promise in the README, checked against the source: no screen capture, and
/// no network outside the update check.
@Suite struct PrivacyTests {
    static let forbidden = [
        "URLSession", "URLRequest", "contentsOf: URL(string", "import Network", "NWConnection", "import WebKit", "CFSocket",
        "ScreenCaptureKit", "CGWindowListCreateImage", "CGDisplayCreateImage", "CGDisplayStream",
    ]

    @Test func onlyTheUpdateCheckGoesOnline() throws {
        let sources = URL(filePath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appending(path: "Sources")
        let files = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        #expect(!files.isEmpty)
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            let isUpdateCheck = file.lastPathComponent == "UpdateCheck.swift"
            for word in Self.forbidden where !(isUpdateCheck && word.hasPrefix("URL")) {
                #expect(!text.contains(word), "\(file.lastPathComponent) uses \(word)")
            }
        }
    }
}
