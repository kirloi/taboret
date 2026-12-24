import AppKit
import TaboretKit
import UniformTypeIdentifiers

// Small things that more than one tool needs.

extension ClosedRange {
    func clamp(_ value: Bound) -> Bound { Swift.min(Swift.max(value, lowerBound), upperBound) }
}

extension Timer {
    /// Repeats on the main thread, menus open or not, until it is invalidated. macOS may be late by a
    /// quarter of the time, so it can wake once for several timers.
    @MainActor static func every(_ seconds: TimeInterval, _ action: @escaping @MainActor () -> Void) -> Timer {
        let timer = Timer(timeInterval: seconds, repeats: true) { _ in MainActor.assumeIsolated { action() } }
        timer.tolerance = seconds / 4
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }
}

extension NSPanel {
    /// Clear, without a frame, and never the window in use.
    static func overlay(level: NSWindow.Level, on spaces: NSWindow.CollectionBehavior) -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.level = level
        panel.collectionBehavior = spaces
        return panel
    }
}

/// macOS's own window for choosing files.
@MainActor
enum FileChooser {
    /// Empty when nothing was chosen. Without `types`, any file.
    static func files(_ types: [UTType] = [], folders: Bool = false) -> [URL] {
        NSApp.activate()
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = folders
        panel.allowedContentTypes = types
        return panel.runModal() == .OK ? panel.urls : []
    }

    /// The identifier of an app.
    static func app() -> String? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(filePath: "/Applications")
        return panel.runModal() == .OK ? panel.url.flatMap { Bundle(url: $0)?.bundleIdentifier } : nil
    }
}

/// One of macOS's command line tools, in a process of its own.
enum Tool {
    struct Answer: Sendable { var worked = false, text = "", problem = "" }

    static func run(_ path: String, _ arguments: [String]) async -> Answer {
        await Task.detached {
            let process = Process(), out = Pipe(), errors = Pipe()
            process.executableURL = URL(filePath: path)
            process.arguments = arguments
            process.standardOutput = out
            process.standardError = errors
            do { try process.run() } catch { return Answer() }
            let text = out.fileHandleForReading.readDataToEndOfFile(), problem = errors.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return Answer(worked: process.terminationStatus == 0, text: String(decoding: text, as: UTF8.self), problem: String(decoding: problem, as: UTF8.self))
        }.value
    }
}
