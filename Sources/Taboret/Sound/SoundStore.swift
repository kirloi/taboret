import AppKit
import AudioToolbox
import CoreAudio
import Observation

/// The output, its volume, and the volume of each app that is playing.
@MainActor @Observable
final class SoundStore {
    static let shared = SoundStore()

    struct Device: Identifiable, Hashable { let id: AudioObjectID; let uid: String; let name: String }
    struct App: Identifiable, Equatable {
        let id: String
        let name: String
        let icon: NSImage?
        var processes: [AudioObjectID]
        /// False for one kept only because its volume was changed.
        var isPlaying = false
    }

    private(set) var devices: [Device] = []
    private(set) var output: AudioObjectID = 0
    /// Nil when the output has no volume of its own, as with many monitors.
    private(set) var volume: Float?
    private(set) var isMuted = false
    private(set) var apps: [App] = []
    /// By app; full volume when missing. Never saved: an app that starts out quiet would be a mystery.
    private(set) var gains: [String: Float] = [:]
    /// Apps whose sound isn't arriving, probably because macOS hasn't allowed it.
    private(set) var silent: Set<String> = []

    @ObservationIgnored private var taps: [String: AppTap] = [:]
    @ObservationIgnored private var watched: Set<AudioObjectID> = []

    private init() {
        refresh()
        AudioObject.watch(AudioObject.system, kAudioHardwarePropertyDefaultOutputDevice) { SoundStore.shared.refresh() }
        AudioObject.watch(AudioObject.system, kAudioHardwarePropertyDevices) { SoundStore.shared.refresh() }
        AudioObject.watch(AudioObject.system, kAudioHardwarePropertyProcessObjectList) { SoundStore.shared.refreshApps() }
    }

    // MARK: Output

    func refresh() {
        devices = AudioObject.list(AudioObject.system, kAudioHardwarePropertyDevices).compactMap { id in
            guard !AudioObject.list(id, kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeOutput).isEmpty,
                  AudioObject.get(id, kAudioDevicePropertyIsHidden, or: UInt32(0)) != 1,
                  let uid = AudioObject.string(id, kAudioDevicePropertyDeviceUID),
                  let name = AudioObject.string(id, kAudioObjectPropertyName),
                  // Our own private devices.
                  name != "Taboret" else { return nil }
            return Device(id: id, uid: uid, name: name)
        }
        output = AudioObject.get(AudioObject.system, kAudioHardwarePropertyDefaultOutputDevice, or: AudioObjectID(0)) ?? 0
        if output != 0, watched.insert(output).inserted {
            for selector in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute] {
                AudioObject.watch(output, selector, scope: kAudioObjectPropertyScopeOutput) { SoundStore.shared.readVolume() }
            }
        }
        readVolume()
        refreshApps()
    }

    private func readVolume() {
        volume = AudioObject.get(output, kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope: kAudioObjectPropertyScopeOutput, or: Float(0))
        isMuted = AudioObject.get(output, kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeOutput, or: UInt32(0)) == 1
    }

    func setVolume(_ new: Float) {
        AudioObject.set(output, kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope: kAudioObjectPropertyScopeOutput, to: min(max(new, 0), 1))
        if isMuted, new > 0 { AudioObject.set(output, kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeOutput, to: UInt32(0)) }
        readVolume()
    }

    func toggleMute() {
        AudioObject.set(output, kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeOutput, to: UInt32(isMuted ? 0 : 1))
        readVolume()
    }

    func setOutput(_ id: AudioObjectID) {
        AudioObject.set(AudioObject.system, kAudioHardwarePropertyDefaultOutputDevice, to: id)
        refresh()
    }

    // MARK: Apps

    func refreshApps() {
        let me = ProcessInfo.processInfo.processIdentifier
        // Only looked up once something plays: this runs every two seconds.
        lazy var running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy != .prohibited && $0.bundleIdentifier != nil }
        var found: [String: App] = [:]
        for process in AudioObject.list(AudioObject.system, kAudioHardwarePropertyProcessObjectList) {
            guard let pid = AudioObject.get(process, kAudioProcessPropertyPID, or: pid_t(0)), pid != me else { continue }
            let plays = AudioObject.get(process, kAudioProcessPropertyIsRunningOutput, or: UInt32(0)) == 1
            guard plays || !gains.isEmpty else { continue }
            let bundle = AudioObject.string(process, kAudioProcessPropertyBundleID) ?? ""
            // Browsers play from a helper: "net.example.browser.helper" belongs to "net.example.browser".
            // Safari's sound comes from a helper with a name and a place of its own.
            let safari = bundle.hasPrefix("com.apple.WebKit") ? running.first { $0.bundleIdentifier == "com.apple.Safari" } : nil
            let owner = safari ?? running.first { $0.processIdentifier == pid }
                ?? running.filter { bundle.hasPrefix($0.bundleIdentifier! + ".") }.max { $0.bundleIdentifier!.count < $1.bundleIdentifier!.count }
            guard let owner, let id = owner.bundleIdentifier else { continue }
            guard plays || gains[id] != nil else { continue }
            found[id, default: App(id: id, name: owner.localizedName ?? id, icon: apps.first { $0.id == id }?.icon ?? owner.icon, processes: [])].processes.append(process)
            if plays { found[id]?.isPlaying = true }
        }
        for id in found.keys { found[id]?.processes.sort() }
        let sorted = found.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        if sorted != apps { apps = sorted }
        for id in gains.keys where found[id] == nil { gains[id] = nil }
        syncTaps()
        silent = Set(taps.filter { !$0.value.heard && Date().timeIntervalSince($0.value.started) > 3 }.keys)
    }

    func gain(_ app: App) -> Float { gains[app.id] ?? 1 }

    /// At full volume the app is left alone: no tap, no permission, no indicator.
    func setGain(_ gain: Float, for app: App) {
        guard !Permissions.shared.isOff(.audio) else { return }
        if gain < 0.995 { Permissions.shared.want(.audio) }
        gains[app.id] = gain >= 0.995 ? nil : max(gain, 0)
        syncTaps()
    }

    /// Every app back to its own volume.
    func letGo() {
        gains = [:]
        syncTaps()
    }

    private func syncTaps() {
        guard let uid = AudioObject.string(output, kAudioDevicePropertyDeviceUID) else { return taps = [:] }
        for id in taps.keys where gains[id] == nil { taps[id] = nil }
        for app in apps {
            guard let gain = gains[app.id] else { continue }
            if let tap = taps[app.id], tap.processes == app.processes, tap.output == uid {
                tap.gain = gain
                continue
            }
            // Released first: two taps on one app would play it twice.
            taps[app.id] = nil
            do { taps[app.id] = try AppTap(processes: app.processes, output: uid, gain: gain) } catch {
                gains[app.id] = nil
                let failed = error as? AppTap.Failed
                Store.shared.problem = "The volume of \(app.name) can’t be changed (\(failed?.step ?? "sound"), \(failed?.status ?? 0)). It stays at full volume."
            }
        }
    }
}
