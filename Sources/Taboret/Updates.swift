import AppKit
import Observation
import SwiftUI
import TaboretKit

/// Finds a new version and installs it, only if asked to.
@MainActor @Observable
final class Updates {
    static let shared = Updates()
    static let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"

    /// Off until asked for: Taboret doesn't go online before that.
    var isOn = UserDefaults.standard.bool(forKey: "checksUpdates") {
        didSet {
            UserDefaults.standard.set(isOn, forKey: "checksUpdates")
            if isOn { Task { await check() } }
            watch()
        }
    }
    /// The new version, until it is fetched or left for later.
    private(set) var available: String?
    private(set) var isChecking = false
    /// What the last check in this session found, when it wasn't a new version.
    private(set) var answer: String?
    private var timer: Timer?

    /// Taboret stays open for days, so once an hour it sees whether a day has gone by.
    func watch() {
        timer?.invalidate()
        timer = isOn ? .every(3600) { Updates.shared.checkIfDue() } : nil
        checkIfDue()
    }

    private func checkIfDue() {
        let last = UserDefaults.standard.object(forKey: "lastUpdateCheck") as? Date ?? .distantPast
        // A date in the future means the clock was changed.
        guard isOn, !(0..<86_400).contains(Date().timeIntervalSince(last)) else { return }
        Task { await check() }
    }

    func check() async {
        await ask()
        if isOn, canInstall { await bring() }
    }

    private func ask() async {
        guard !isChecking else { return }
        isChecking = true
        defer { isChecking = false }
        do {
            let latest = try await UpdateCheck.latest()
            UserDefaults.standard.set(Date(), forKey: "lastUpdateCheck")
            available = latest.flatMap { UpdateCheck.isNewer($0.version, than: Self.current) ? $0.version : nil }
            release = latest
            answer = available == nil ? "Taboret \(Self.current) is the latest version." : nil
        } catch {
            // Tried again within the hour. Only someone who asked reads this.
            answer = "GitHub didn’t answer. Check your connection and try again."
        }
    }

    func download() {
        NSWorkspace.shared.open(UpdateCheck.page)
        available = nil
    }

    /// The next daily check says it again.
    func later() { available = nil }

    /// The new version, checked and waiting for Taboret to quit.
    private var ready: URL?
    private var release: UpdateCheck.Release?
    private var opensAgain = false
    var isReady: Bool { ready != nil }
    /// Without it there is only the download page.
    var canInstall: Bool { available != nil && release?.image != nil && UpdateInstaller.canReplace(Bundle.main.bundleURL) }

    /// What there is to say about a newer version.
    var news: String? {
        guard let available else { return nil }
        if isChecking { return "Downloading Taboret \(available)…" }
        if let problem { return problem }
        if isReady { return "Taboret \(available) is ready\(isOn ? ", and is installed when you quit" : "")." }
        return "Taboret \(available) is available."
    }
    private var problem: String?
    var hasFailed: Bool { problem != nil }

    private func bring() async {
        guard !isChecking, ready == nil, let release else { return }
        isChecking = true
        defer { isChecking = false }
        do {
            let image = try await UpdateCheck.download(release)
            ready = try await UpdateInstaller.prepare(image, replacing: Bundle.main.bundleURL, version: release.version)
            problem = nil
        } catch {
            problem = "The new version couldn’t be installed. Try again, or download it."
        }
    }

    func install() {
        Task {
            await bring()
            guard isReady else { return }
            opensAgain = true
            NSApp.terminate(nil)
        }
    }

    /// The last thing Taboret does.
    func finish() {
        guard let ready, isOn || opensAgain else { return }
        // It opens again either way: if the swap fails, the old one is still there.
        try? UpdateInstaller.swap(ready, into: Bundle.main.bundleURL)
        if opensAgain { try? UpdateInstaller.reopen(Bundle.main.bundleURL) }
    }
}

struct UpdateSettings: View {
    @Bindable private var updates = Updates.shared

    var body: some View {
        Card(title: "Updates", symbol: "arrow.down.circle") {
            SwitchRow(title: "Keep Taboret up to date", isOn: $updates.isOn)
            Text("Asks GitHub once a day, and installs a new version when you quit. It is the only time Taboret goes online, and nothing about you or your work is sent.").explains()
            HStack {
                if let news = updates.news {
                    Text(news).font(.callout)
                    Spacer()
                    if updates.canInstall { Button("Install and Restart") { updates.install() }.disabled(updates.isChecking) }
                    if !updates.canInstall || updates.hasFailed { Button("Download…") { updates.download() }.help("Opens the download page in your browser") }
                } else {
                    Text(updates.isChecking ? "Asking GitHub…" : updates.answer ?? "You have Taboret \(Updates.current).").font(.callout)
                    Spacer()
                    Button("Check Now") { Task { await updates.check() } }.disabled(updates.isChecking)
                }
            }
        }
    }
}
