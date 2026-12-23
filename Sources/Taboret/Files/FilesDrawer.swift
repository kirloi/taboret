import Observation
import SwiftUI
import TaboretKit

/// The files waiting to be renamed. Kept apart from the view, which goes away with the panel.
@MainActor @Observable
final class RenameStore {
    static let shared = RenameStore()

    private(set) var files: [URL] = [] { didSet { plan() } }
    var rule = RenameRule() { didSet { plan() } }
    private(set) var items: [RenameItem] = []
    private(set) var undo: [(from: URL, to: URL)] = []
    private(set) var message: String?

    var changes: Int { items.count { $0.changes } }
    var canRun: Bool { changes > 0 && items.allSatisfy { $0.problem == nil } }

    func add(_ urls: [URL]) {
        let new = urls.filter { url in url.isFileURL && !files.contains(url) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        guard !new.isEmpty else { return }
        message = nil
        files += new
    }

    func remove(_ url: URL) { files.removeAll { $0 == url } }

    func clear() {
        files = []
        rule = RenameRule()
        message = nil
    }

    func choose() {
        NSApp.activate()
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        if panel.runModal() == .OK { add(panel.urls) }
    }

    func run() {
        // Again: the folder may have changed since the preview was made.
        plan()
        guard canRun else { return }
        let changed = items.filter(\.changes)
        do {
            undo = try Rename.run(changed.map { ($0.from, $0.to) })
            message = "\(changed.count) renamed"
            files = items.map(\.to)
            // The names are already changed: the same rule would change them twice.
            rule = RenameRule()
        } catch { Store.shared.problem = error.localizedDescription }
    }

    func undoLast() {
        do {
            let back = undo
            try Rename.run(back)
            let old = Dictionary(uniqueKeysWithValues: back.map { ($0.from, $0.to) })
            undo = []
            message = "The old names are back"
            files = files.map { old[$0] ?? $0 }
        } catch { Store.shared.problem = error.localizedDescription }
    }

    private func plan() { items = Rename.plan(files, rule: rule) }
}

struct FilesDrawer: View {
    private let store = RenameStore.shared
    @State private var isTarget = false

    var body: some View {
        Group { if store.files.isEmpty { empty } else { batch } }
            .dropDestination(for: URL.self) { urls, _ in
                store.add(urls)
                return true
            } isTargeted: { isTarget = $0 }
    }

    private var empty: some View {
        VStack(spacing: 12) {
            Image(systemName: "character.cursor.ibeam").font(.system(size: 34)).foregroundStyle(.secondary)
            Text("Rename many files at once").font(.title3.bold())
            Text("Drop files or folders here. You see every new name before anything changes, and you can undo it.")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button("Choose Files…") { store.choose() }.buttonStyle(.borderedProminent).tint(Brand.red)
            if !store.undo.isEmpty { Button("Undo the Last Rename") { store.undoLast() }.buttonStyle(.borderless) }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(isTarget ? Brand.red : .secondary.opacity(0.4), style: StrokeStyle(lineWidth: isTarget ? 2 : 1, dash: [6, 5]))
        }
        .padding([.horizontal, .bottom], 12)
    }

    private var batch: some View {
        VStack(spacing: 8) {
            rules
            ScrollView {
                LazyVStack(spacing: 2) { ForEach(store.items) { RenameRow(item: $0) } }
            }
            .overlay { if isTarget { RoundedRectangle(cornerRadius: 10).strokeBorder(Brand.red, lineWidth: 2) } }
            HStack {
                Button("Add…") { store.choose() }
                Button("Clear") { store.clear() }
                if !store.undo.isEmpty { Button("Undo") { store.undoLast() } }
                Spacer()
                if let message = store.message, store.changes == 0 {
                    Text(message).font(.caption).foregroundStyle(.secondary)
                }
                Button(store.changes == 0 ? "Rename" : "Rename \(store.changes)") { store.run() }
                    .buttonStyle(.borderedProminent).tint(Brand.red).disabled(!store.canRun)
            }
            .buttonStyle(.borderless)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
    }

    private var rules: some View {
        @Bindable var store = store
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                TextField("Find", text: $store.rule.find).fieldBox()
                Image(systemName: "arrow.right").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
                TextField("Replace with", text: $store.rule.replace).fieldBox()
                Toggle(".*", isOn: $store.rule.usesRegex).toggleStyle(.button).font(.callout.monospaced())
                    .help("Find with a regular expression").accessibilityLabel("Regular expression")
            }
            HStack(spacing: 6) {
                TextField("Name pattern", text: $store.rule.pattern).fieldBox()
                    .help("{name} is the name, {n} the number and {date} the day the file was last changed")
                insert("{name}")
                insert("{n}")
                insert("{date}")
            }
            HStack(spacing: 8) {
                Picker("Letters", selection: $store.rule.letters) {
                    ForEach(RenameRule.Case.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
                Spacer(minLength: 0)
                Stepper("From \(store.rule.start)", value: $store.rule.start, in: 0...99_999)
                Stepper("Digits \(store.rule.digits)", value: $store.rule.digits, in: 1...6)
            }
            .font(.callout)
            .controlSize(.small)
        }
    }

    private func insert(_ part: String) -> some View {
        Button(part) { store.rule.pattern += part }
            .buttonStyle(.plain)
            .font(.caption.monospaced())
            .padding(.horizontal, 7)
            .frame(height: 24)
            .background(Brand.tile, in: .capsule)
            .help("Add \(part) to the pattern")
    }
}

private struct RenameRow: View {
    let item: RenameItem
    @State private var hovers = false

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(item.to.lastPathComponent)
                    .font(.callout.weight(item.changes ? .semibold : .regular))
                    .foregroundStyle(item.problem == nil ? Brand.ink : Brand.red)
                Text(item.problem ?? (item.changes ? item.from.lastPathComponent : "No change"))
                    .font(.caption2).foregroundStyle(item.problem == nil ? Color.secondary : Brand.red)
            }
            .lineLimit(1)
            .truncationMode(.middle)
            Spacer(minLength: 4)
            if hovers {
                IconButton(title: "Leave this file out", symbol: "xmark", size: 16) { RenameStore.shared.remove(item.from) }
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 38)
        .background(hovers ? Brand.tile : .clear, in: .rect(cornerRadius: 8))
        .onHover { hovers = $0 }
    }
}
