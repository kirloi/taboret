import SwiftUI

enum Drawer: String, CaseIterable {
    case colour = "Colour", clipboard = "Clipboard", windows = "Windows", files = "Files", sound = "Sound"

    /// The others are drawn closed until they are built.
    var isReady: Bool { self == .colour || self == .clipboard }
}

/// The whole app: a header and one drawer per tool, one open at a time.
struct CabinetView: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var isWindow = false

    var body: some View {
        VStack(spacing: 6) {
            header
            if let problem = store.problem { banner(problem) }
            ForEach(Drawer.allCases, id: \.self) { drawer in
                DrawerView(drawer: drawer, isOpen: store.openDrawer == drawer) {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82)) {
                        store.openDrawer = store.openDrawer == drawer ? nil : drawer
                    }
                }
            }
        }
        .padding(12)
        .frame(width: 380)
        .tint(Brand.ink)
    }

    private var header: some View {
        HStack(spacing: 4) {
            Text("Taboret").font(.title3.bold()).padding(.leading, 6)
            Spacer()
            IconButton(title: "Pick a colour (⌃⌥⌘P)", symbol: "eyedropper") { store.pick() }
            IconButton(title: "Contrast", symbol: "circle.lefthalf.filled", isOn: store.showsContrast && store.openDrawer == .colour) {
                store.showsContrast = !(store.showsContrast && store.openDrawer == .colour)
                store.openDrawer = .colour
            }
            if isWindow {
                IconButton(title: "Keep on top of other windows", symbol: "pin", isOn: store.floats) { store.floats.toggle() }
            } else {
                IconButton(title: "Open as a window", symbol: "macwindow") { Windows.showCabinet() }
            }
            Menu {
                Button("Settings…") { Windows.showSettings() }
                Divider()
                Button("Quit Taboret") { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "slider.horizontal.3").font(.system(size: 15))
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .frame(width: 34)
            .accessibilityLabel("More")
        }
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
private struct DrawerView: View {
    @Environment(Store.self) private var store
    let drawer: Drawer
    let isOpen: Bool
    let toggle: () -> Void
    @State private var hovers = false
    @State private var clearing = false

    var body: some View {
        VStack(spacing: 0) {
            Button(action: toggle) {
                VStack(spacing: 6) {
                    Capsule().fill(isOpen ? Brand.red : hovers ? .secondary : Brand.tileHover).frame(width: 36, height: 4)
                    HStack {
                        Text(drawer.rawValue)
                            .font(.body.bold())
                            .foregroundStyle(isOpen ? Brand.red : drawer.isReady ? Brand.ink : .secondary)
                        Spacer()
                        if !isOpen { preview }
                    }
                    .frame(height: 22)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            // Not .disabled, which would dim the whole front on top of its grey text.
            .allowsHitTesting(drawer.isReady)
            .onHover { hovers = $0 && drawer.isReady }
            .accessibilityValue(drawer.isReady ? (isOpen ? "Open" : "Closed") : "Not available yet")
            // Over the button, not inside it: a menu inside a button can't be clicked.
            .overlay(alignment: .bottomTrailing) {
                if isOpen { accessory.padding(.trailing, 14).padding(.bottom, 9) }
            }

            if isOpen {
                Group {
                    if drawer == .clipboard { ClipboardDrawer() } else { ColourDrawer() }
                }
                    .frame(height: 450)
                    .transition(.opacity)
            }
        }
        .background(Brand.card, in: .rect(cornerRadius: 14))
        .clipShape(.rect(cornerRadius: 14))
    }

    @ViewBuilder private var accessory: some View {
        if drawer == .colour {
            FormatMenu().frame(width: 150).controlSize(.small)
        } else if ClipStore.shared.isOn {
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
        if !drawer.isReady {
            Text("Soon").font(.caption).foregroundStyle(.secondary)
        } else if drawer == .clipboard {
            let latest = ClipStore.shared.history.clips.first
            Text(ClipStore.shared.isOn ? latest.map { String($0.text.prefix(60)) } ?? "Nothing yet" : "Off")
                .font(.caption).foregroundStyle(.secondary).lineLimit(1).frame(maxWidth: 200, alignment: .trailing)
        } else {
            let latest = store.library.palettes.first { $0.id == store.library.activePalette } ?? store.library.palettes.last
            Strip(colours: latest?.swatches.map(\.colour) ?? Array(store.library.history.prefix(8)), height: 20)
                .frame(width: 150)
                .allowsHitTesting(false)
        }
    }
}
