import Foundation
import Testing

/// The promise in the README, checked against the source: no network, no screen capture.
@Suite struct PrivacyTests {
    static let forbidden = [
        "URLSession", "import Network", "NWConnection", "import WebKit", "CFSocket",
        "ScreenCaptureKit", "CGWindowListCreateImage", "CGDisplayCreateImage", "CGDisplayStream",
    ]

    @Test func sourceUsesNoNetworkOrScreenCapture() throws {
        let sources = URL(filePath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appending(path: "Sources")
        let files = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        #expect(!files.isEmpty)
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for word in Self.forbidden {
                #expect(!text.contains(word), "\(file.lastPathComponent) uses \(word)")
            }
        }
    }
}
