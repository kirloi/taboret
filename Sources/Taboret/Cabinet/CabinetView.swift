import SwiftUI
import TaboretKit

enum Drawer: String, CaseIterable {
    case colour = "Colour", clipboard = "Clipboard", windows = "Windows", files = "Files", sound = "Sound"

    var symbol: String {
        switch self {
        case .colour: "paintpalette"
        case .clipboard: "list.clipboard"
        case .windows: "macwindow.on.rectangle"
        case .files: "character.cursor.ibeam"
        case .sound: "speaker.wave.2"
        }
    }
}

/// In the menu bar the drawers are stacked; in the window they stand side by side.
/// The whole app: quick colour tools, one drawer per tool with one open at a time, and the app's own buttons.
struct CabinetView: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var isWindow = false

    var body: some View {
        VStack(spacing: 6) {
            quickTools
            if let problem = store.problem { banner(problem) }
            if isWindow { HStack(spacing: 6) { drawers } } else { drawers }
            footer
        }
        .padding(12)
        .frame(width: width)
        .tint(Brand.ink)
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
        guard isWindow else { return 380 }
        let count = CGFloat(Drawer.allCases.count), closed = DrawerView.closedWidth
        return 24 + 6 * (count - 1) + closed * count + (store.openDrawer == nil ? 0 : DrawerView.openWidth - closed)
    }

    private var quickTools: some View {
        HStack(spacing: 22) {
            IconButton(title: "Pick a colour (⌃⌥⌘P)", symbol: "eyedropper") { store.pick() }
            IconButton(title: "Contrast", symbol: "circle.lefthalf.filled", isOn: isShowing(.contrast)) { store.toggle(.contrast) }
            IconMenu(title: "Add a palette", symbol: "plus") {
                Button("New Palette") { store.addPalette() }
                Button("From a Picture…") { store.choosePicture() }
                Button("Import…") { store.importPalettes() }
            }
            Button { store.toggle(.board) } label: {
                Circle().fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
                    .frame(width: 18, height: 18)
                    .padding(8)
                    .overlay { if isShowing(.board) { Circle().strokeBorder(Brand.ink, lineWidth: 2) } }
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .help("Colour board")
            .accessibilityLabel("Colour board")
        }
        .frame(maxWidth: .infinity)
    }

    private func isShowing(_ tool: ColourTool) -> Bool { store.tool == tool && store.openDrawer == .colour }

    private var footer: some View {
        HStack {
            IconButton(title: "Settings", symbol: "gearshape") { Windows.showSettings() }
            Spacer()
            IconMenu(title: "Go to a palette", symbol: "paintpalette") {
                Button("History") { store.open(.history) }
                Divider()
                ForEach(store.library.palettes) { palette in
                    Button(palette.name.isEmpty ? "Untitled" : palette.name) { store.open(.palette(palette.id)) }
                }
            }
            Spacer()
            if isWindow {
                IconButton(title: "Keep on top of other windows", symbol: "pin", isOn: store.floats) { store.floats.toggle() }
            } else {
                IconButton(title: "Open as a window", symbol: "macwindow") { Windows.showCabinet() }
            }
            Spacer()
            IconButton(title: "Quit Taboret", symbol: "power") { NSApp.terminate(nil) }
        }
        .padding(.horizontal, 6)
    }

    // Shown in the panel: an alert would close the menu bar window under it.
    private func banner(_ text: String) -> some View {
        HStack(alignment: .top) {
            Text(text).font(.callout).frame(maxWidth: .infinity, alignment: .leading)
            Button("OK") { store.problem = nil }
        }
        .padding(10)
        .background(Brand.card, in: .rect(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Brand.red))
    }
}

/// A white drawer with its pull handle. Closed, it shows a preview of what is inside.
/// Standing up, it is a narrow column that opens sideways.
private struct DrawerView: View {
    @Environment(Store.self) private var store
    let drawer: Drawer
    let isOpen: Bool
    var standsUp = false
    let toggle: () -> Void
    static let closedWidth: CGFloat = 60, openWidth: CGFloat = 356
    @State private var hovers = false
    @State private var clearing = false

    var body: some View {
        Group {
            if standsUp {
                if isOpen {
                    opened.frame(width: Self.openWidth).overlay(alignment: .trailing) { sideHandle(Brand.red) }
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
            .padding(.vertical, 16)
            .frame(width: Self.closedWidth, height: 498)
            .overlay(alignment: .trailing) { sideHandle(hovers ? .secondary : Brand.tileHover) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovers = $0 }
        .help("Open \(drawer.rawValue)")
        .accessibilityLabel(drawer.rawValue)
        .accessibilityValue("Closed")
    }

    /// Standing up, a drawer is pulled to the side.
    private func sideHandle(_ colour: Color) -> some View {
        Capsule().fill(colour).frame(width: 4, height: 36).padding(.trailing, 4).allowsHitTesting(false)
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
        case .files: count(RenameStore.shared.files.isEmpty ? "" : "\(RenameStore.shared.files.count)")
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

    private var opened: some View {
        VStack(spacing: 0) {
            Button(action: toggle) {
                VStack(spacing: 6) {
                    Capsule().fill(isOpen ? Brand.red : hovers ? .secondary : Brand.tileHover).frame(width: 36, height: 4)
                        .opacity(standsUp ? 0 : 1)
                    HStack {
                        Text(drawer.rawValue)
                            .font(.body.bold())
                            .foregroundStyle(isOpen ? Brand.red : Brand.ink)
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
                if isOpen { accessory.frame(height: 22).padding(.trailing, 12).padding(.bottom, 8) }
            }

            if isOpen {
                Group {
                    switch drawer {
                    case .colour: ColourDrawer()
                    case .clipboard: ClipboardDrawer()
                    case .windows: WindowsDrawer()
                    case .files: FilesDrawer()
                    case .sound: SoundDrawer()
                    }
                }
                .frame(height: 450)
                .transition(.opacity)
            }
        }
    }

    @ViewBuilder private var accessory: some View {
        if drawer == .colour {
            FormatMenu().fixedSize().controlSize(.small)
        } else if drawer == .clipboard, ClipStore.shared.isOn {
            if clearing {
                HStack {
                    Text("Clear all but pinned?").font(.caption)
                    Button("Clear") { ClipStore.shared.clear(); clearing = false }.foregroundStyle(Brand.red)
                    Button("Cancel") { clearing = false }
                }
                .buttonStyle(.borderless)
            } else {
                Button("Clear…") { clearing = true }.buttonStyle(.borderless)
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
        case .files:
            let count = RenameStore.shared.files.count
            note(count == 0 ? "Rename" : count == 1 ? "1 file" : "\(count) files")
        case .sound: note(volume)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary).lineLimit(1).frame(maxWidth: 200, alignment: .trailing)
    }
}
