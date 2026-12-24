import Foundation
import Observation
import TaboretKit

/// The Claude Code sessions at work on this Mac. Reads only each session's small status
/// file: its state, name and time. Never the conversations, and never its keys.
@MainActor @Observable
final class ClaudeWatch {
    static let shared = ClaudeWatch()

    private(set) var tasks: [ClaudeTask] = []
    private var timer: Timer?
    private let folder = URL.homeDirectory.appending(path: ".claude/sessions")

    func start() {
        guard timer == nil else { return }
        read()
        let timer = Timer(timeInterval: 2, repeats: true) { _ in MainActor.assumeIsolated { ClaudeWatch.shared.read() } }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        tasks = []
    }

    private func read() {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let found = files.filter { $0.pathExtension == "json" }
            .compactMap { try? Data(contentsOf: $0) }
            .compactMap(ClaudeTask.init(status:))
            // A session that crashed leaves its file behind.
            .filter { kill($0.id, 0) == 0 }
            .sorted { $0.since < $1.since }
        if found != tasks { tasks = found }
    }
}
