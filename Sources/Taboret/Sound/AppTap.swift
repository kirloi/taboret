import CoreAudio
import Foundation
import TaboretKit

/// Takes one app's sound out of the mix and plays it back at another volume.
/// macOS mutes the app only while this is running, so if Taboret quits the sound returns.
final class AppTap {
    struct Failed: Error { let step: String, status: OSStatus }

    let processes: [AudioObjectID]
    let output: String
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var proc: AudioDeviceIOProcID?
    private let state: UnsafeMutablePointer<GainMixer.State>
    let started = Date()

    var gain: Float {
        get { state.pointee.target }
        set { state.pointee.target = min(max(newValue, 0), 1) }
    }
    /// False while nothing but silence has come through, as when macOS hasn't allowed it.
    var heard: Bool { state.pointee.heard }

    /// `output` is the UID of the device to play on.
    init(processes: [AudioObjectID], output: String, gain: Float) throws {
        self.processes = processes
        self.output = output
        state = .allocate(capacity: 1)
        state.initialize(to: GainMixer.State(gain: min(max(gain, 0), 1)))
        do { try start() } catch {
            stop()
            state.deallocate()
            throw error
        }
    }

    deinit {
        stop()
        state.deallocate()
    }

    private func start() throws {
        let description = CATapDescription(stereoMixdownOfProcesses: processes)
        description.uuid = UUID()
        description.muteBehavior = .mutedWhenTapped
        description.isPrivate = true
        try check("tap", AudioHardwareCreateProcessTap(description, &tap))

        // A private device that joins the tap, as input, to the real output.
        let settings: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Taboret",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: output,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: output]],
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapUIDKey: description.uuid.uuidString,
                kAudioSubTapDriftCompensationKey: true,
            ]],
        ]
        try check("device", AudioHardwareCreateAggregateDevice(settings as CFDictionary, &device))
        let state = state
        try check("callback", AudioDeviceCreateIOProcIDWithBlock(&proc, device, nil) { _, input, _, output, _ in
            GainMixer.render(input, output, state)
        })
        try check("start", AudioDeviceStart(device, proc))
    }

    private func stop() {
        if let proc {
            // Returns once the callback has finished, so the state can be freed after it.
            AudioDeviceStop(device, proc)
            AudioDeviceDestroyIOProcID(device, proc)
        }
        proc = nil
        if device != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(device) }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        device = AudioObjectID(kAudioObjectUnknown)
        tap = AudioObjectID(kAudioObjectUnknown)
    }

    private func check(_ step: String, _ status: OSStatus) throws {
        if status != noErr { throw Failed(step: step, status: status) }
    }
}
