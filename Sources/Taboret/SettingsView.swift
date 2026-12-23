import SwiftUI
import TaboretKit
import UniformTypeIdentifiers

struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") { GeneralSettings() }
            Tab("Formats", systemImage: "number") { FormatSettings() }
            Tab("Smart Formats", systemImage: "app.badge") { AppFormatSettings() }
        }
        .frame(width: 560, height: 420)
    }
}

private struct GeneralSettings: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        Form {
            Picker("Appearance", selection: $store.appearance) {
                ForEach(Appearance.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            LabeledContent("Pick a colour", value: "⌃⌥⌘P")
            LabeledContent("Pick several, until Esc", value: "⌃⌥⌘O")
        }
        .formStyle(.grouped)
    }
}

private struct FormatSettings: View {
    @Environment(Store.self) private var store
    @State private var name = ""
    @State private var template = ""

    var body: some View {
        @Bindable var store = store
        Form {
            Picker("Copy colours as", selection: $store.library.defaultFormat) {
                ForEach(store.library.formats) { Text($0.name).tag($0.id) }
            }
            Section("Your formats") {
                ForEach(store.library.customFormats) { format in
                    LabeledContent(format.name) {
                        Text(format.template).font(.caption.monospaced())
                        Button("Delete", systemImage: "trash") { delete(format.id) }.labelStyle(.iconOnly)
                    }
                }
                TextField("Name", text: $name)
                TextField("Template", text: $template, prompt: Text("Template"))
                Text("Placeholders: " + ColourFormat.placeholders).font(.caption).foregroundStyle(.secondary)
                Button("Add Format") {
                    store.library.customFormats.append(ColourFormat(name: name, template: template))
                    name = ""
                    template = ""
                }
                .disabled(name.isEmpty || template.isEmpty)
            }
        }
        .formStyle(.grouped)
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
        Form {
            Section {
                ForEach(store.library.appFormats.keys.sorted(), id: \.self) { app in
                    HStack {
                        Picker(name(of: app), selection: Binding(
                            get: { store.library.appFormats[app] ?? "hex" },
                            set: { store.library.appFormats[app] = $0 })
                        ) {
                            ForEach(store.library.formats) { Text($0.name).tag($0.id) }
                        }
                        Button("Remove", systemImage: "trash") { store.library.appFormats[app] = nil }
                            .labelStyle(.iconOnly)
                    }
                }
                Button("Add App…", action: addApp)
            } footer: {
                Text("When one of these apps is in front, colours are copied in its format.")
            }
        }
        .formStyle(.grouped)
    }

    private func name(of bundleID: String) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)?
            .deletingPathExtension().lastPathComponent ?? bundleID
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(filePath: "/Applications")
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else { return }
        if store.library.appFormats[id] == nil { store.library.appFormats[id] = store.library.defaultFormat }
    }
}
