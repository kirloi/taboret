import AppKit
import Observation
import SwiftUI
import TaboretKit

/// Says when there is a new version. It never downloads anything: that is done in the browser.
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
        guard !isChecking else { return }
        isChecking = true
        defer { isChecking = false }
        do {
            let latest = try await UpdateCheck.latest()
            UserDefaults.standard.set(Date(), forKey: "lastUpdateCheck")
            available = latest.flatMap { UpdateCheck.isNewer($0, than: Self.current) ? $0 : nil }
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
}

struct UpdateSettings: View {
    @Bindable private var updates = Updates.shared

    var body: some View {
        Card(title: "Updates", symbol: "arrow.down.circle") {
            SwitchRow(title: "Tell me about new versions", isOn: $updates.isOn)
            Text("Asks GitHub once a day, and is the only time Taboret goes online. Nothing about you or your work is sent.").explains()
            HStack {
                if let version = updates.available {
                    Text("Taboret \(version) is available.").font(.callout)
                    Spacer()
                    Button("Download…") { updates.download() }.help("Opens the download page in your browser")
                } else {
                    Text(updates.isChecking ? "Asking GitHub…" : updates.answer ?? "You have Taboret \(Updates.current).").font(.callout)
                    Spacer()
                    Button("Check Now") { Task { await updates.check() } }.disabled(updates.isChecking)
                }
            }
        }
    }
}
