import SwiftUI

struct SoundDrawer: View {
    private let sound = SoundStore.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                output
                apps
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
        // macOS doesn't say when an app starts or stops playing; asked only while this is open.
        .task {
            sound.refresh()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                sound.refreshApps()
            }
        }
    }

    private var output: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Output", selection: Binding(get: { sound.output }, set: { sound.setOutput($0) })) {
                ForEach(sound.devices) { Text($0.name).tag($0.id) }
            }
            .labelsHidden()
            if let volume = sound.volume {
                HStack(spacing: 8) {
                    IconButton(title: sound.isMuted ? "Unmute" : "Mute", symbol: sound.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", size: 22) {
                        sound.toggleMute()
                    }
                    Slider(value: Binding(get: { sound.isMuted ? 0 : volume }, set: { sound.setVolume($0) }))
                        .accessibilityLabel("Volume")
                    percent(sound.isMuted ? 0 : volume)
                }
            } else {
                Text("This output has no volume that macOS can change.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var apps: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Apps playing").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            if sound.apps.isEmpty {
                Text("Play something and the app shows up here.").font(.callout).foregroundStyle(.secondary)
            }
            ForEach(sound.apps) { app in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        if let icon = app.icon {
                            Image(nsImage: icon).resizable().frame(width: 26, height: 26).accessibilityHidden(true)
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            Text(app.name).font(.callout).lineLimit(1)
                            Slider(value: Binding(get: { sound.gain(app) }, set: { sound.setGain($0, for: app) }))
                                .controlSize(.small)
                                .accessibilityLabel("Volume of \(app.name)")
                        }
                        percent(sound.gain(app))
                    }
                    if sound.silent.contains(app.id), sound.gain(app) > 0 { silence(app) }
                }
            }
            Text("Lowering an app passes its sound through Taboret, so macOS asks for permission and shows its recording dot. Nothing is recorded or kept. At 100% the app is left alone.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func silence(_ app: SoundStore.App) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("No sound is coming from \(app.name). If it should be playing, allow Taboret in System Settings, Privacy & Security, Screen & System Audio Recording.")
                .fixedSize(horizontal: false, vertical: true)
            Button("Back to 100%") { sound.setGain(1, for: app) }
        }
        .noteBox()
    }

    private func percent(_ value: Float) -> some View {
        Text("\(Int((value * 100).rounded()))%").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            .frame(width: 36, alignment: .trailing)
    }
}
