import SwiftUI
import TaboretKit

enum SettingsPage: String, CaseIterable {
    case general = "General", formats = "Formats", apps = "Smart Formats", clipboard = "Clipboard", windows = "Windows", mouse = "Mouse", island = "Island"
    case shortcuts = "Shortcuts"

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .formats: "number"
        case .apps: "app.badge"
        case .clipboard: "list.clipboard"
        case .windows: "macwindow.on.rectangle"
        case .mouse: "computermouse"
        case .island: Glyph.island
        case .shortcuts: "keyboard"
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
            case .shortcuts: ShortcutSettings()
            }
        }
        .padding(12)
        .frame(width: 660)
        .buttonStyle(TileButton())
        .tint(Brand.ink)
    }
}

/// A tab with its icon above its name, so eight fit in a row.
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
    @Bindable private var mouse = MouseStore.shared

    var body: some View {
        Card(title: "Smooth scrolling", symbol: "computermouse") {
            OffOn(isOn: $mouse.isOn)
            AppShortcutRow(action: .scroll, title: "Shortcut to turn it on or off")
            Text("For a mouse with a wheel. Trackpads and the Magic Mouse are already smooth, and are left alone. With ⌘ or ⌃ held the wheel zooms as usual.")
                .explains(.callout)
            if mouse.isOn {
                if !Accessibility.shared.isGranted { AccessNote() }
                RivalNote(names: Rivals.open(Rivals.mouse), job: "the wheel")
            }
        }
        Card(title: "Feel", symbol: "slider.horizontal.3") {
            FeelRows(speed: $mouse.speed, glide: $mouse.glide)
            SwitchRow(title: "Turn the wheel’s direction around, for the mouse only", isOn: $mouse.reversed)
        }
        .disabled(!mouse.isOn)
        Card(title: "Smooth in", symbol: "hand.raised") {
            HStack(spacing: 5) {
                Tile(title: "Every app except…", isOn: !mouse.rules.onlyListed) { mouse.rules.onlyListed = false }
                Tile(title: "Only these apps", isOn: mouse.rules.onlyListed) { mouse.rules.onlyListed = true }
            }
            if mouse.rules.apps.isEmpty {
                Text(mouse.rules.onlyListed ? "No apps yet, so nothing is smoothed." : "No exceptions yet, so every app is smoothed.").explains()
            }
            // The window is as tall as its content, and a long list would take it off the screen.
            if mouse.rules.apps.count > 4 { ScrollView { exceptions }.frame(height: 330) } else { exceptions }
            HStack {
                Menu("Add a Running App", systemImage: "plus") {
                    ForEach(running, id: \.self) { id in
                        Button(AppLabel.name(id)) { mouse.rules.add(id, feel: mouse.feel) }
                    }
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .fixedSize()
                Button("Choose an App…") { if let id = FileChooser.app() { mouse.rules.add(id, feel: mouse.feel) } }
                Spacer()
            }
            Text("The app under the pointer counts, even with another one in front.").explains()
        }
        .disabled(!mouse.isOn)
    }

    private var exceptions: some View {
        VStack(spacing: 8) {
            ForEach(mouse.rules.apps) { app in
                // Not by position, which is another app's, or no one's, the moment one is removed.
                exception(Binding(get: { mouse.rules.apps.first { $0.id == app.id } ?? app }, set: { new in
                    if let i = mouse.rules.apps.firstIndex(where: { $0.id == app.id }) { mouse.rules.apps[i] = new }
                }))
            }
        }
    }

    /// Open now, with a place in the Dock, and not in the list yet.
    private var running: [String] {
        let ids = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.compactMap(\.bundleIdentifier)
        return Set(ids).subtracting(mouse.rules.apps.map(\.id)).sorted { AppLabel.name($0).localizedStandardCompare(AppLabel.name($1)) == .orderedAscending }
    }

    private func exception(_ app: Binding<ScrollRules.App>) -> some View {
        let id = app.wrappedValue.id, way = app.wrappedValue.way, name = AppLabel.name(id)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                AppLabel(id: id)
                Spacer()
                Picker(name, selection: app.way) {
                    ForEach(ScrollRules.Way.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden()
                .frame(width: 140)
                IconButton(title: "Remove \(name)", symbol: "trash", size: 20) { mouse.rules.apps.removeAll { $0.id == id } }
            }
            if way != .same {
                VStack(spacing: 8) {
                    if way == .own { FeelRows(speed: app.feel.speed, glide: app.feel.glide) }
                    SwitchRow(title: "Turn the wheel’s direction around here", isOn: app.feel.reversed)
                }
                .padding(10)
                .background(Brand.tile, in: .rect(cornerRadius: 10))
            }
        }
    }
}

private struct FeelRows: View {
    @Binding var speed: Double
    @Binding var glide: Double

    var body: some View {
        row("Distance", "Short", "Long", $speed, 1...5)
        row("Glide", "Crisp", "Soft", $glide, 0.04...0.3)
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
        UpdateSettings()
        Card(title: "Privacy", symbol: "lock.shield") {
            PermissionList()
            Text("Turning one off stops Taboret using it at once and gives it back to macOS. Taboret never sees your screen: macOS draws the loupe and hands over only the colour you choose.")
                .explains()
        }
    }
}

private struct FormatSettings: View {
    @Environment(Store.self) private var store
    @State private var name = ""
    @State private var template = ""

    var body: some View {
        Card(title: "Copy colours as", symbol: "doc.on.doc") {
            LazyVGrid(columns: .equal(2), spacing: 5) {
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
                .explains()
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
                .explains(.callout)
            ForEach(store.library.appFormats.keys.sorted(), id: \.self) { app in row(app) }
            Button("Add App…", systemImage: "plus") {
                if let id = FileChooser.app(), store.library.appFormats[id] == nil { store.library.appFormats[id] = store.library.defaultFormat }
            }
        }
    }

    private func row(_ app: String) -> some View {
        let name = AppLabel.name(app)
        return HStack {
            AppLabel(id: app)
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
}

private struct ClipboardSettings: View {
    @Bindable private var clips = ClipStore.shared

    var body: some View {
        Card(title: "History", symbol: "list.clipboard") {
            OffOn(isOn: $clips.isOn)
            AppShortcutRow(action: .history, title: "Shortcut")
        }
        Card(title: "How many to keep", symbol: "number") {
            LazyVGrid(columns: .equal(5), spacing: 5) {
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
            Button("Add App…", systemImage: "plus") {
                if let id = FileChooser.app(), !clips.excluded.contains(id) { clips.excluded.append(id) }
            }
        }
    }
}
