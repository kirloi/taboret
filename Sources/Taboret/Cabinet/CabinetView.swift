import SwiftUI
import TaboretKit

enum Drawer: String, CaseIterable {
    case colour = "Colour", clipboard = "Clipboard", windows = "Windows", renamer = "Renamer", sound = "Sound"

    var symbol: String {
        switch self {
        case .colour: "paintpalette"
        case .clipboard: "list.clipboard"
        case .windows: "macwindow.on.rectangle"
        case .renamer: "character.cursor.ibeam"
        case .sound: "speaker.wave.2"
        }
    }
}

/// The whole app: quick colour tools, one drawer per tool with one open at a time, and the app's own buttons.
/// In the menu bar the drawers are stacked; in the window they stand side by side.
struct CabinetView: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var isWindow = false
    @Bindable private var clips = ClipStore.shared
    @Bindable private var manager = WindowManager.shared
    @Bindable private var mouse = MouseStore.shared
    @Bindable private var island = Island.shared
    private let updates = Updates.shared

    var body: some View {
        VStack(spacing: 6) {
            quickTools
            if let problem = store.problem {
                banner(problem) { Button("OK") { store.problem = nil } }
            }
            if let version = updates.available {
                banner("Taboret \(version) is available.") {
                    Button("Later") { updates.later() }
                    Button("Download…") { updates.download() }.help("Opens the download page in your browser")
                }
            }
            if isWindow { HStack(spacing: 6) { drawers } } else { drawers }
            footer
        }
        .padding(12)
        .frame(width: width)
        .tint(Brand.ink)
        .buttonStyle(TileButton())
        // With a mouse, macOS gives the bar a column of its own and everything beside it shifts.
        .scrollIndicators(.never)
    }

    private var drawers: some View {
        ForEach(Drawer.allCases, id: \.self) { drawer in
            DrawerView(drawer: drawer, isOpen: store.openDrawer == drawer, standsUp: isWindow) {
                withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82)) {
                    store.openDrawer = store.openDrawer == drawer ? nil : drawer
                }
            }
        }
    }

    /// Said outright: left to itself, a long message in the banner would widen the window.
    private var width: CGFloat {
        guard isWindow else { return 420 }
        let count = CGFloat(Drawer.allCases.count), closed = DrawerView.closedWidth
        return 24 + 6 * (count - 1) + closed * count + (store.openDrawer == nil ? 0 : DrawerView.openWidth - closed)
    }

    /// Shortcuts only: the way around the colour drawer is in its banner.
    private var quickTools: some View {
        HStack(spacing: 4) {
            Button { store.show(.board) } label: {
                Circle().fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
                    .frame(width: 18, height: 18)
                    .padding(8)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .help("Colour board")
            .accessibilityLabel("Colour board")
            IconButton(title: Shortcuts.shared.tip("Pick a colour", .pick), symbol: "eyedropper") { store.pick() }
            IconButton(title: "Contrast", symbol: "circle.lefthalf.filled") { store.show(.contrast) }
            Spacer()
        }
    }

    /// The app's own buttons, with the tools that work by themselves: red while they are on.
    private var footer: some View {
        HStack(spacing: 2) {
            IconButton(title: "Settings", symbol: "gearshape") { Windows.showSettings() }
            SwitchIcon(title: "Clipboard history", symbol: "list.clipboard", page: .clipboard, isOn: $clips.isOn)
            SwitchIcon(title: "Window layouts", symbol: "macwindow.on.rectangle", page: .windows, isOn: $manager.isOn)
            SwitchIcon(title: "Smooth scrolling", symbol: "computermouse", page: .mouse, isOn: $mouse.isOn)
            SwitchIcon(title: "Dynamic Island", symbol: Glyph.island, page: .island, isOn: $island.isOn)
            Spacer()
            if isWindow {
                IconButton(title: "Keep on top of other windows", symbol: "macwindow.on.rectangle.dashed", isOn: store.floats) { store.floats.toggle() }
            } else {
                IconButton(title: "Open as a window", symbol: "macwindow") { Windows.showCabinet() }
            }
            IconButton(title: "Quit Taboret", symbol: "power") { NSApp.terminate(nil) }
        }
    }

    // Shown in the panel: an alert would close the menu bar window under it.
    private func banner(_ text: String, @ViewBuilder buttons: () -> some View) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).font(.callout).frame(maxWidth: .infinity, alignment: .leading)
            buttons()
        }
        .padding(10)
        .background(Brand.card, in: .rect(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Brand.red))
    }
}

/// A white drawer with its pull handle. Closed, it shows a preview of what is inside.
/// Standing up, it is a narrow column that opens sideways.
struct DrawerView: View {
    @Environment(Store.self) private var store
    @Environment(\.colorScheme) private var systemScheme
    let drawer: Drawer
    let isOpen: Bool
    var standsUp = false
    let toggle: () -> Void
    static let closedWidth: CGFloat = 66, openWidth: CGFloat = 420, standingHeight: CGFloat = 530, contentHeight: CGFloat = 470
    @State private var hovers = false
    @State private var clearing = false
    /// Set by a hero that has a colour of its own, which runs up behind the title.
    @State private var heroScheme: ColorScheme?

    var body: some View {
        Group {
            if standsUp {
                if isOpen {
                    opened.frame(width: Self.openWidth, height: Self.standingHeight, alignment: .top)
                        .overlay(alignment: .bottom) { bottomHandle(Brand.red) }
                } else {
                    column
                }
            } else {
                opened
            }
        }
        .background(Brand.card, in: .rect(cornerRadius: 14))
        .clipShape(.rect(cornerRadius: 14))
    }

    private var column: some View {
        Button(action: toggle) {
            VStack(spacing: 8) {
                Text(drawer.rawValue).font(.system(size: 10, weight: .semibold)).lineLimit(1).fixedSize()
                    .foregroundStyle(hovers ? Brand.ink : .secondary)
                Image(systemName: drawer.symbol).font(.system(size: 17)).frame(height: 24)
                Spacer()
                columnPreview
            }
            .foregroundStyle(Brand.ink)
            .padding(.top, 16)
            .padding(.bottom, 24)
            .frame(width: Self.closedWidth, height: Self.standingHeight)
            .overlay(alignment: .bottom) { bottomHandle(hovers ? .secondary : Brand.tileHover) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovers = $0 }
        .help("Open \(drawer.rawValue)")
        .accessibilityLabel(drawer.rawValue)
        .accessibilityValue("Closed")
    }

    /// Standing up, the handle is at the foot of the drawer.
    private func bottomHandle(_ colour: Color) -> some View {
        Capsule().fill(colour).frame(width: 36, height: 4).padding(.bottom, 8).allowsHitTesting(false)
    }

    @ViewBuilder private var columnPreview: some View {
        switch drawer {
        case .colour:
            VStack(spacing: 0) {
                ForEach(Array(latestColours.enumerated()), id: \.offset) { Rectangle().fill(Color($1)) }
            }
            .frame(width: 22, height: 150)
            .clipShape(.rect(cornerRadius: 8))
        case .clipboard: count(ClipStore.shared.isOn ? "\(ClipStore.shared.history.clips.count)" : "Off")
        case .renamer: count(RenameStore.shared.files.isEmpty ? "" : "\(RenameStore.shared.files.count)")
        case .windows: count(WindowManager.shared.isOn ? "On" : "Off")
        case .sound: count(volume)
        }
    }

    private func count(_ text: String) -> some View { Text(text).font(.caption).foregroundStyle(.secondary).lineLimit(1) }

    private var volume: String {
        let sound = SoundStore.shared
        return sound.isMuted ? "Muted" : sound.volume.map { "\(Int(($0 * 100).rounded()))%" } ?? ""
    }

    private var latestColours: [Colour] {
        let latest = store.library.palettes.first { $0.id == store.library.activePalette } ?? store.library.palettes.last
        return latest?.swatches.map(\.colour) ?? Array(store.library.history.prefix(8))
    }

    private var titleColour: Color { heroScheme?.ink ?? Brand.red }

    private var opened: some View {
        VStack(spacing: 0) {
            Button(action: toggle) {
                VStack(spacing: 6) {
                    Capsule().fill(isOpen ? titleColour : hovers ? .secondary : Brand.tileHover).frame(width: 36, height: 4)
                        .opacity(standsUp ? 0 : 1)
                        .frame(height: standsUp ? 0 : 4)
                    HStack {
                        // Centred over a column. Colour has too much beside it for that.
                        if standsUp, !(isOpen && drawer == .colour) { Spacer() }
                        Text(drawer.rawValue)
                            .font(.body.bold())
                            .foregroundStyle(isOpen ? titleColour : Brand.ink)
                        Spacer()
                        if !isOpen { preview }
                    }
                    .frame(height: 22)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .onHover { hovers = $0 }
            .accessibilityValue(isOpen ? "Open" : "Closed")
            // Over the button, not inside it: a menu inside a button can't be clicked.
            .overlay(alignment: .bottomTrailing) {
                if isOpen {
                    accessory.frame(height: 22).padding(.trailing, 12).padding(.bottom, 8)
                        .environment(\.colorScheme, heroScheme ?? systemScheme)
                }
            }
            // Over the hero, which comes after it.
            .zIndex(1)

            if isOpen {
                Group {
                    switch drawer {
                    case .colour: ColourDrawer()
                    case .clipboard: ClipboardDrawer()
                    case .windows: WindowsDrawer()
                    case .renamer: RenamerDrawer()
                    case .sound: SoundDrawer()
                    }
                }
                .frame(height: Self.contentHeight, alignment: .top)
                .transition(.opacity)
                .onPreferenceChange(HeroScheme.self) { scheme in MainActor.assumeIsolated { heroScheme = scheme } }
            }
        }
    }

    @ViewBuilder private var accessory: some View {
        if drawer == .colour {
            ColourViews()
        } else if drawer == .clipboard, ClipStore.shared.isOn {
            if clearing {
                HStack {
                    Text("Clear all but pinned?").font(.caption)
                    Button("Clear", role: .destructive) { ClipStore.shared.clear(); clearing = false }
                    Button("Cancel") { clearing = false }
                }
            } else {
                Button("Clear…") { clearing = true }
                    .disabled(!ClipStore.shared.history.clips.contains { !$0.pinned })
            }
        }
    }

    @ViewBuilder private var preview: some View {
        switch drawer {
        case .colour:
            Strip(colours: latestColours, height: 20)
                .frame(width: 150)
                .allowsHitTesting(false)
        case .clipboard:
            let latest = ClipStore.shared.history.clips.first
            note(ClipStore.shared.isOn ? latest.map { String($0.text.prefix(60)) } ?? "Nothing yet" : "Off")
        case .windows: note(WindowManager.shared.isOn ? "On" : "Off")
        case .renamer:
            let count = RenameStore.shared.files.count
            note(count == 0 ? "" : count == 1 ? "1 file" : "\(count) files")
        case .sound: note(volume)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary).lineLimit(1).frame(maxWidth: 200, alignment: .trailing)
    }
}
