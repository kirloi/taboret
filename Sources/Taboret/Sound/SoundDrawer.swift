import SwiftUI

struct SoundDrawer: View {
    private let sound = SoundStore.shared

    var body: some View {
        VStack(spacing: 0) {
            hero
            ScrollView { apps.padding(12) }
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

    private var hero: some View {
        Hero(height: sound.volume == nil ? 104 : 168) { Brand.hero } content: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .bottom) {
                    if let volume = sound.volume {
                        HeroTitle(text: sound.isMuted ? "Muted" : "\(percent(volume))%", size: 56).monospacedDigit()
                    } else {
                        HeroTitle(text: sound.devices.first { $0.id == sound.output }?.name ?? "No output")
                    }
                    Spacer()
                    if sound.volume != nil {
                        IconButton(title: sound.isMuted ? "Unmute" : "Mute", symbol: sound.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", isOn: sound.isMuted) {
                            sound.toggleMute()
                        }
                    }
                }
                if let volume = sound.volume {
                    Slider(value: Binding(get: { sound.isMuted ? 0 : volume }, set: { sound.setVolume($0) })).tint(Brand.red).accessibilityLabel("Volume")
                }
                HStack {
                    if sound.volume == nil { Text("Its volume can’t be changed from the Mac.").font(.caption).foregroundStyle(.secondary) }
                    Spacer()
                    Picker("Output", selection: Binding(get: { sound.output }, set: { sound.setOutput($0) })) {
                        ForEach(sound.devices) { Text($0.name).tag($0.id) }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .fixedSize()
                }
            }
        }
    }

    private var apps: some View {
        VStack(alignment: .leading, spacing: 8) {
            if sound.apps.isEmpty {
                Text("Nothing is playing").font(.title2.bold())
                Text("Play something and the app shows up here, with a fader of its own.").font(.callout).foregroundStyle(.secondary)
            }
            if !sound.apps.isEmpty, Permissions.shared.isOff(.audio) {
                BlockedNote(text: "", permission: .audio)
            }
            ForEach(sound.apps) { app in
                Fader(name: "Volume of \(app.name)", value: Binding(get: { sound.gain(app) }, set: { sound.setGain($0, for: app) }), height: 56) {
                    HStack(spacing: 10) {
                        if let icon = app.icon { Image(nsImage: icon).resizable().frame(width: 32, height: 32) }
                        Text(app.name).font(.body.weight(.semibold)).lineLimit(1)
                        Spacer()
                        Text("\(percent(sound.gain(app)))").font(.system(size: 26, weight: .bold)).monospacedDigit()
                    }
                }
                if sound.silent.contains(app.id), sound.gain(app) > 0 { silence(app) }
            }
            Text("Lowering an app passes its sound through Taboret, so macOS asks for permission and shows its recording dot. Nothing is recorded or kept. At 100 the app is left alone.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func silence(_ app: SoundStore.App) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("No sound is coming from \(app.name). If it should be playing, macOS may not have allowed it.")
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Open Audio Settings") { Permission.audio.open() }
                Button("Back to 100") { sound.setGain(1, for: app) }
            }
        }
        .noteBox()
    }

    private func percent(_ value: Float) -> Int { Int((value * 100).rounded()) }
}
