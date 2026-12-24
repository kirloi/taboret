import AppKit
import Observation
import TaboretKit

/// The song in Music or Spotify, which tell every app when it changes, and which other apps
/// are playing sound. Of those macOS says who, never what.
@MainActor @Observable
final class NowPlaying {
    static let shared = NowPlaying()

    enum Player: String, CaseIterable {
        case music = "com.apple.Music", spotify = "com.spotify.client"

        var notice: Notification.Name {
            Notification.Name(self == .music ? "com.apple.Music.playerInfo" : "com.spotify.client.PlaybackStateChanged")
        }
        var isOpen: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: rawValue).isEmpty }
    }

    private(set) var track: Track?
    private(set) var player: Player?
    private(set) var cover: NSImage?
    /// True when macOS doesn't let Taboret talk to the player.
    private(set) var isRefused = false

    /// Any other app with sound, such as a browser with a video. One that stops stays for half a minute.
    private(set) var others: [SoundStore.App] = []
    @ObservationIgnored private var heard: [String: Date] = [:]
    private var timer: Timer?

    private var observers: [NSObjectProtocol] = []
    private var quitting: NSObjectProtocol?
    private var fading: Task<Void, Never>?

    func start() {
        guard observers.isEmpty else { return }
        for player in Player.allCases {
            observers.append(DistributedNotificationCenter.default().addObserver(forName: player.notice, object: nil, queue: .main) { notice in
                let track = Track(notice: notice.userInfo ?? [:])
                MainActor.assumeIsolated { NowPlaying.shared.show(track, from: player) }
            })
            // A song that was already playing sent its notice before we listened.
            if player.isOpen { ask(player) }
        }
        listen()
        let timer = Timer(timeInterval: 2, repeats: true) { _ in MainActor.assumeIsolated { NowPlaying.shared.listen() } }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        quitting = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { notice in
            let id = (notice.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated { if let id, id == NowPlaying.shared.player?.rawValue { NowPlaying.shared.clear() } }
        }
    }

    func stop() {
        observers.forEach { DistributedNotificationCenter.default().removeObserver($0) }
        observers = []
        if let quitting { NSWorkspace.shared.notificationCenter.removeObserver(quitting) }
        quitting = nil
        timer?.invalidate()
        timer = nil
        others = []
        clear()
    }

    private func listen() {
        let sound = SoundStore.shared, now = Date()
        sound.refreshApps()
        var found = sound.apps.filter { $0.isPlaying && Player(rawValue: $0.id) == nil }
        for app in found { heard[app.id] = now }
        for var old in others where !found.contains(where: { $0.id == old.id }) && now.timeIntervalSince(heard[old.id] ?? .distantPast) < 30 {
            old.isPlaying = false
            found.append(old)
        }
        if found != others { others = found }
    }

    /// The keyboard's play key, which macOS gives to whichever app played last. Needs Accessibility.
    func pressPlayKey() {
        for state in [0xA, 0xB] {
            NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state) << 8), timestamp: 0,
                               windowNumber: 0, context: nil, subtype: 8, data1: Int(NX_KEYTYPE_PLAY) << 16 | state << 8, data2: -1)?.cgEvent?.post(tap: .cghidEventTap)
        }
    }

    private func clear() {
        fading?.cancel()
        track = nil
        player = nil
        cover = nil
    }

    private func show(_ new: Track?, from source: Player) {
        guard let new else {
            if player == source { clear() }
            return
        }
        // One player paused must not hide the other, which is playing.
        if player != nil, player != source, track?.isPlaying == true, !new.isPlaying { return }
        let isNewSong = player != source || track?.title != new.title || track?.artist != new.artist
        track = new
        player = source
        if isNewSong {
            cover = nil
            if source == .music { loadCover(of: new) }
        }
        fading?.cancel()
        guard !new.isPlaying else { return }
        fading = Task {
            try? await Task.sleep(for: .seconds(120))
            if !Task.isCancelled { self.clear() }
        }
    }

    // MARK: Talking to the player

    func checkControls() {
        isRefused = false
        if let player = Player.allCases.first(where: \.isOpen) { ask(player) }
        if let track, player == .music { loadCover(of: track) }
    }

    func letGoOfControls() {
        cover = nil
        isRefused = false
    }

    enum Command: String { case playPause = "playpause", next = "next track", previous = "previous track" }

    func send(_ command: Command) {
        guard let player, player.isOpen else { return }
        Task { _ = await run("tell application id \"\(player.rawValue)\" to \(command.rawValue)") }
    }

    private func ask(_ player: Player) {
        Task {
            let answer = await run("""
            tell application id "\(player.rawValue)"
              if player state is playing then return name of current track & linefeed & artist of current track
            end tell
            """)
            let lines = answer?.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) ?? []
            if let title = lines.first, !title.isEmpty, track == nil {
                show(Track(title: title, artist: lines.count > 1 ? lines[1] : "", isPlaying: true), from: player)
            }
        }
    }

    /// Spotify gives only a web address for its covers, and Taboret uses no network.
    private func loadCover(of song: Track) {
        Task {
            guard let answer = await run("tell application id \"\(Player.music.rawValue)\" to get raw data of artwork 1 of current track"),
                  let data = Track.picture(fromScript: answer), let image = NSImage(data: data) else { return }
            // The song may have changed while the picture was on its way.
            if track?.title == song.title, track?.artist == song.artist { cover = image }
        }
    }

    /// In a process of its own: macOS's question about permission would otherwise freeze Taboret until answered.
    private func run(_ script: String) async -> String? {
        guard !Permissions.shared.isOff(.automation) else { return nil }
        Permissions.shared.want(.automation)
        let result: (text: String?, refused: Bool) = await Task.detached {
            let process = Process(), out = Pipe(), errors = Pipe()
            process.executableURL = URL(filePath: "/usr/bin/osascript")
            process.arguments = ["-e", script]
            process.standardOutput = out
            process.standardError = errors
            do { try process.run() } catch { return (nil, false) }
            let data = out.fileHandleForReading.readDataToEndOfFile()
            let problem = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            process.waitUntilExit()
            // -1743: the user said no.
            return (process.terminationStatus == 0 ? String(decoding: data, as: UTF8.self) : nil, problem.contains("-1743"))
        }.value
        isRefused = result.refused
        return result.text
    }
}
