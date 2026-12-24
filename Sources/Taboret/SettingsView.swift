import SwiftUI
import TaboretKit
import UniformTypeIdentifiers

enum SettingsPage: String, CaseIterable {
    case general = "General", formats = "Formats", apps = "Smart Formats", clipboard = "Clipboard", windows = "Windows", mouse = "Mouse", island = "Island"

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .formats: "number"
        case .apps: "app.badge"
        case .clipboard: "list.clipboard"
        case .windows: "macwindow.on.rectangle"
        case .mouse: "computermouse"
        case .island: Glyph.island
        }
    }
}

/// The settings, drawn like the cabinet: tabs on top, white cards below.
struct SettingsView: View {
    @Environment(Store.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Settings").font(.title3.bold()).padding(.leading, 6)
            HStack(spacing: 5) {
                ForEach(SettingsPage.allCases, id: \.self) { item in
                    PageTab(title: item.rawValue, symbol: item.symbol, isOn: store.settingsPage == item) { store.settingsPage = item }
                }
            }
            .padding(5)
            .background(Brand.card, in: .rect(cornerRadius: 12))
            switch store.settingsPage {
            case .general: GeneralSettings()
            case .formats: FormatSettings()
            case .apps: AppFormatSettings()
            case .clipboard: ClipboardSettings()
            case .windows: WindowSettings()
            case .mouse: MouseSettings()
            case .island: IslandSettings()
            }
        }
        .padding(12)
        .frame(width: 580)
        .buttonStyle(TileButton())
        .tint(Brand.ink)
    }
}

/// A tab with its icon above its name, so seven fit in a row.
private struct PageTab: View {
    let title: String, symbol: String, isOn: Bool
    let action: () -> Void
    @State private var hovers = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Glyph(name: symbol).font(.system(size: 16)).frame(height: 18)
                Text(title).font(.caption.weight(isOn ? .semibold : .regular)).lineLimit(1)
            }
            .foregroundStyle(isOn ? Brand.onInk : Brand.ink)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(isOn ? Brand.ink : hovers ? Brand.tileHover : .clear, in: .rect(cornerRadius: 8))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovers = $0 }
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct MouseSettings: View {
    private let mouse = MouseStore.shared

    var body: some View {
        Card(title: "Smooth scrolling", symbol: "computermouse") {
            HStack(spacing: 5) {
                Tile(title: "Off", isOn: !mouse.isOn) { mouse.isOn = false }
                Tile(title: "On", isOn: mouse.isOn) { mouse.isOn = true }
            }
            Text("For a mouse with a wheel. Trackpads and the Magic Mouse are already smooth, and are left alone. With ⌘ or ⌃ held the wheel zooms as usual.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if mouse.isOn {
                if !Accessibility.shared.isGranted { AccessNote() }
                RivalNote(names: Rivals.open(Rivals.mouse), job: "the wheel")
            }
        }
        Card(title: "Feel", symbol: "slider.horizontal.3") {
            row("Distance", "Short", "Long", Binding(get: { mouse.speed }, set: { mouse.speed = $0 }), 1...5)
            row("Glide", "Crisp", "Soft", Binding(get: { mouse.glide }, set: { mouse.glide = $0 }), 0.04...0.3)
            SwitchRow(title: "Turn the wheel’s direction around, for the mouse only",
                      isOn: Binding(get: { mouse.reversed }, set: { mouse.reversed = $0 }))
        }
        .disabled(!mouse.isOn)
    }

    private func row(_ name: String, _ low: String, _ high: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        HStack {
            Text(name).frame(width: 70, alignment: .leading)
            Text(low).font(.caption).foregroundStyle(.secondary)
            Slider(value: value, in: range).accessibilityLabel(name)
            Text(high).font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct GeneralSettings: View {
    @Environment(Store.self) private var store

    var body: some View {
        Card(title: "Appearance", symbol: "circle.lefthalf.filled") {
            HStack(spacing: 5) {
                ForEach(Appearance.allCases, id: \.self) { item in
                    Tile(title: item == .system ? "System" : item.title, isOn: store.appearance == item) {
                        store.appearance = item
                    }
                }
            }
            Text("Icon in the menu bar").font(.callout).padding(.top, 4)
            HStack(spacing: 5) {
                ForEach(MenuBarIcon.allCases, id: \.self) { icon in
                    Tile(title: icon.rawValue, isOn: store.menuBarIcon == icon) { store.menuBarIcon = icon }
                }
            }
        }
        Card(title: "Startup", symbol: "power") {
            LoginSwitch()
            Text("Starts in the menu bar, without opening the window.").font(.caption).foregroundStyle(.secondary)
        }
        Card(title: "Shortcuts", symbol: "keyboard") {
            shortcut("Pick a colour", "⌃⌥⌘P")
            shortcut("Pick several, until Esc", "⌃⌥⌘O")
            shortcut("Clipboard history", "⌃⌥⌘V")
        }
        Card(title: "Privacy", symbol: "lock.shield") {
            PermissionList()
            Text("Each is asked for only when you turn on what needs it. No network, and Taboret never sees your screen: macOS draws the loupe and hands over only the colour you choose.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func shortcut(_ name: String, _ keys: String) -> some View {
        HStack {
            Text(name)
            Spacer()
            Text(keys)
                .font(.callout.monospaced())
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Brand.tile, in: .rect(cornerRadius: 6))
        }
    }
}

private struct FormatSettings: View {
    @Environment(Store.self) private var store
    @State private var name = ""
    @State private var template = ""

    var body: some View {
        Card(title: "Copy colours as", symbol: "doc.on.doc") {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 5), GridItem(.flexible())], spacing: 5) {
                ForEach(store.library.formats) { format in
                    Tile(title: format.name, isOn: store.library.defaultFormat == format.id) {
                        store.library.defaultFormat = format.id
                    }
                }
            }
        }
        Card(title: "Your formats", symbol: "plus.square") {
            ForEach(store.library.customFormats) { format in
                HStack {
                    Text(format.name)
                    Spacer()
                    Text(format.template).font(.caption.monospaced()).lineLimit(1)
                    IconButton(title: "Delete \(format.name)", symbol: "trash", size: 20) { delete(format.id) }
                }
            }
            HStack {
                TextField("Name", text: $name).frame(width: 110)
                TextField("Template", text: $template)
                Button("Add") {
                    store.library.customFormats.append(ColourFormat(name: name, template: template))
                    name = ""
                    template = ""
                }
                .disabled(name.isEmpty || template.isEmpty)
            }
            .textFieldStyle(.roundedBorder)
            Text("Placeholders: " + ColourFormat.placeholders)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func delete(_ id: String) {
        store.library.customFormats.removeAll { $0.id == id }
        store.library.appFormats = store.library.appFormats.filter { $0.value != id }
        if store.library.defaultFormat == id { store.library.defaultFormat = "hex" }
    }
}

private struct AppFormatSettings: View {
    @Environment(Store.self) private var store

    var body: some View {
        Card(title: "A format for each app", symbol: "app.badge") {
            Text("When one of these apps is in front, colours are copied in its format.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(store.library.appFormats.keys.sorted(), id: \.self) { app in row(app) }
            Button("Add App…", systemImage: "plus", action: addApp)
        }
    }

    private func row(_ app: String) -> some View {
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app)
        let name = url?.deletingPathExtension().lastPathComponent ?? app
        return HStack {
            if let url {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 22, height: 22)
                    .accessibilityHidden(true)
            }
            Text(name).lineLimit(1)
            Spacer()
            Picker(name, selection: Binding(
                get: { store.library.appFormats[app] ?? "hex" },
                set: { store.library.appFormats[app] = $0 })
            ) {
                ForEach(store.library.formats) { Text($0.name).tag($0.id) }
            }
            .labelsHidden()
            .frame(width: 140)
            IconButton(title: "Remove \(name)", symbol: "trash", size: 20) { store.library.appFormats[app] = nil }
        }
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(filePath: "/Applications")
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else { return }
        if store.library.appFormats[id] == nil { store.library.appFormats[id] = store.library.defaultFormat }
    }
}

private struct ClipboardSettings: View {
    private let clips = ClipStore.shared

    var body: some View {
        Card(title: "History", symbol: "list.clipboard") {
            HStack(spacing: 5) {
                Tile(title: "Off", isOn: !clips.isOn) { clips.isOn = false }
                Tile(title: "On", isOn: clips.isOn) { clips.isOn = true }
            }
        }
        Card(title: "How many to keep", symbol: "number") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 5), spacing: 5) {
                ForEach(ClipHistory.limits, id: \.self) { limit in
                    Tile(title: "\(limit)", isOn: clips.history.limit == limit) { clips.setLimit(limit) }
                }
            }
            Text("Pinned items are never removed and don’t count. Choosing fewer removes the oldest.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        Card(title: "Never keep from", symbol: "hand.raised") {
            ForEach(clips.excluded, id: \.self) { id in
                HStack {
                    Text(NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)?.deletingPathExtension().lastPathComponent ?? id)
                    Spacer()
                    IconButton(title: "Keep from this app again", symbol: "trash", size: 20) { clips.excluded.removeAll { $0 == id } }
                }
            }
            Button("Add App…", systemImage: "plus", action: addApp)
        }
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(filePath: "/Applications")
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else { return }
        if !clips.excluded.contains(id) { clips.excluded.append(id) }
    }
}
