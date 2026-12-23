import AppKit
import Observation

/// The one permission that lets Taboret move windows and smooth the wheel.
@MainActor @Observable
final class Accessibility {
    static let shared = Accessibility()

    private(set) var isGranted = AXIsProcessTrusted()
    private var timer: Timer?

    /// Shows macOS's own request, then waits for the answer.
    func request() {
        // The key's value; the constant itself isn't safe to use from Swift 6 code.
        isGranted = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        wait()
    }

    func openSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        wait()
    }

    /// macOS doesn't tell an app when it is allowed, so it is asked once a second until it is.
    func wait() {
        guard !isGranted, timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated { Accessibility.shared.check() }
        }
    }

    private func check() {
        guard AXIsProcessTrusted() else { return }
        isGranted = true
        timer?.invalidate()
        timer = nil
        MouseStore.shared.update()
    }
}

/// Apps that do the same job, and would do it at the same time.
@MainActor
enum Rivals {
    static let windows = ["com.knollsoft.Rectangle": "Rectangle", "com.vorssaint.utils": "Vorssaint"]
    static let clipboard = ["org.p0deje.Maccy": "Maccy", "com.vorssaint.utils": "Vorssaint"]
    static let mouse = ["com.caldis.Mos": "Mos", "com.lujjjh.LinearMouse": "LinearMouse", "com.vorssaint.utils": "Vorssaint"]

    static func open(_ list: [String: String]) -> [String] {
        list.filter { !NSRunningApplication.runningApplications(withBundleIdentifier: $0.key).isEmpty }.values.sorted()
    }
}
