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
        resetRule()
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
            resetRule()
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

    /// Empties the fields and stays in the same mode.
    private func resetRule() {
        var empty = RenameRule()
        empty.mode = rule.mode
        rule = empty
    }

    private func plan() { items = Rename.plan(files, rule: rule) }
}

struct RenamerDrawer: View {
    private let store = RenameStore.shared
    @State private var isTarget = false

    var body: some View {
        VStack(spacing: 0) {
            hero
            VStack(spacing: 10) {
                modes
                options.frame(minHeight: 28).fixedSize(horizontal: false, vertical: true)
                if store.files.isEmpty { empty } else { list }
                footer
            }
            .padding(12)
        }
        .dropDestination(for: URL.self) { urls, _ in
            store.add(urls)
            return true
        } isTargeted: { isTarget = $0 }
    }

    /// The first file before and after, or an example to try the modes on.
    private var hero: some View {
        let first = store.items.first { $0.changes } ?? store.items.first
        let old = first?.from.lastPathComponent ?? "Holiday photo.jpg"
        let new = first?.to.lastPathComponent ?? store.rule.example("Holiday photo", ext: "jpg")
        return Hero(height: 84) { Brand.hero } content: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    if first == nil { Text("Example").fontWeight(.semibold) }
                    Text(old).strikethrough(old != new).lineLimit(1).truncationMode(.middle)
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                Text(new).font(.system(size: 28, weight: .bold)).tracking(-0.5)
                    .lineLimit(2).minimumScaleFactor(0.5).truncationMode(.middle)
                    .foregroundStyle(first?.problem == nil ? Brand.ink : Brand.red)
                    .contentTransition(.numericText())
            }
        }
    }

    // MARK: Modes

    private var modes: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 5), spacing: 5) {
            ForEach(RenameRule.Mode.allCases, id: \.self) { mode in
                ModeTile(mode: mode, isOn: store.rule.mode == mode) { store.rule.mode = mode }
            }
        }
    }

    @ViewBuilder private var options: some View {
        @Bindable var store = store
        switch store.rule.mode {
        case .find: findRow
        case .sequence:
            HStack(spacing: 10) {
                TextField("Name before the number", text: $store.rule.text).fieldBox()
                numbers
            }
        case .compose: composeRows
        case .prefix: TextField("Text before the name", text: $store.rule.text).fieldBox()
        case .suffix: TextField("Text after the name", text: $store.rule.text).fieldBox()
        case .insert:
            HStack(spacing: 10) {
                TextField("Text to insert", text: $store.rule.text).fieldBox()
                Stepper("After \(store.rule.position)", value: $store.rule.position, in: 0...255).fixedSize()
                side
            }
            .font(.callout)
        case .remove:
            HStack(spacing: 10) {
                Stepper("Remove \(store.rule.count)", value: $store.rule.count, in: 1...255).fixedSize()
                Stepper("after \(store.rule.position)", value: $store.rule.position, in: 0...255).fixedSize()
                Spacer(minLength: 0)
                side
            }
            .font(.callout)
        case .letters: letters
        case .ext: TextField("New extension, such as png", text: $store.rule.newExtension).fieldBox()
        case .advanced:
            VStack(spacing: 6) {
                findRow
                letters
                composeRows
            }
        }
    }

    private var findRow: some View {
        @Bindable var store = store
        return HStack(spacing: 6) {
            TextField("Find", text: $store.rule.find).fieldBox()
            Image(systemName: "arrow.right").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
            TextField("Replace with", text: $store.rule.replace).fieldBox()
            Tile(title: ".*", isOn: store.rule.usesRegex) { store.rule.usesRegex.toggle() }
                .frame(width: 34)
                .help("Find with a regular expression")
                .accessibilityLabel("Regular expression")
        }
    }

    private var composeRows: some View {
        @Bindable var store = store
        return VStack(spacing: 6) {
            HStack(spacing: 6) {
                TextField("Name pattern", text: $store.rule.pattern).fieldBox()
                    .help("{name} is the name, {n} the number and {date} the day the file was last changed")
                ForEach(["{name}", "{n}", "{date}"], id: \.self) { part in
                    Button(part) { store.rule.pattern += part }.help("Add \(part) to the pattern")
                }
            }
            if store.rule.pattern.contains("{n}") { HStack { Spacer(); numbers } }
        }
    }

    private var numbers: some View {
        @Bindable var store = store
        return HStack(spacing: 10) {
            Stepper("From \(store.rule.start)", value: $store.rule.start, in: 0...99_999)
            Stepper("Digits \(store.rule.digits)", value: $store.rule.digits, in: 1...6)
        }
        .font(.callout)
        .fixedSize()
    }

    private var letters: some View {
        HStack(spacing: 5) {
            ForEach(RenameRule.Case.allCases, id: \.self) { item in
                CaseChip(title: item.rawValue, isOn: store.rule.letters == item) { store.rule.letters = item }
            }
        }
    }

    private var side: some View {
        HStack(spacing: 4) {
            CaseChip(title: "From start", isOn: !store.rule.fromEnd) { store.rule.fromEnd = false }
            CaseChip(title: "From end", isOn: store.rule.fromEnd) { store.rule.fromEnd = true }
        }
        .frame(width: 140)
    }

    // MARK: Files

    private var empty: some View {
        Button { store.choose() } label: {
            VStack(spacing: 4) {
                Text("Drop files here").font(.title2.bold())
                Text("or click to choose. You see every new name first, and you can undo it.")
                    .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(isTarget ? Brand.red : .secondary.opacity(0.4), style: StrokeStyle(lineWidth: isTarget ? 2 : 1, dash: [6, 5]))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private var list: some View {
        ScrollView {
            LazyVStack(spacing: 2) { ForEach(store.items) { RenameRow(item: $0) } }
        }
        .overlay { if isTarget { RoundedRectangle(cornerRadius: 10).strokeBorder(Brand.red, lineWidth: 2) } }
    }

    @ViewBuilder private var footer: some View {
        if !store.files.isEmpty || !store.undo.isEmpty {
            HStack {
                if !store.files.isEmpty {
                    Button("Add…") { store.choose() }
                    Button("Clear") { store.clear() }
                }
                if !store.undo.isEmpty { Button("Undo the Last Rename") { store.undoLast() } }
                Spacer()
                if let message = store.message, store.changes == 0 {
                    Text(message).font(.caption).foregroundStyle(.secondary)
                }
                if !store.files.isEmpty {
                    Button { store.run() } label: {
                        Text(store.changes == 0 ? "Rename" : "Rename \(store.changes)").font(.callout.bold()).foregroundStyle(.white)
                            .padding(.horizontal, 14).frame(height: 28).background(Brand.solidRed, in: .rect(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                    .disabled(!store.canRun)
                    .opacity(store.canRun ? 1 : 0.4)
                }
            }
        }
    }
}

/// A mode, drawn as what it does to a name.
private struct ModeTile: View {
    let mode: RenameRule.Mode
    let isOn: Bool
    let action: () -> Void
    @State private var hovers = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                sign.font(.system(size: 15, weight: .bold)).frame(height: 20)
                Text(mode == .find ? "Find & Replace" : mode.rawValue).font(.system(size: 9.5)).lineLimit(1).minimumScaleFactor(0.85)
            }
            .foregroundStyle(isOn ? Brand.onInk : Brand.ink)
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(isOn ? Brand.ink : hovers ? Brand.tileHover : Brand.tile, in: .rect(cornerRadius: 9))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovers = $0 }
        .help(mode.rawValue)
        .accessibilityLabel(mode.rawValue)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// The part that changes is red.
    private var sign: Text {
        func red(_ text: String) -> Text { Text(text).foregroundStyle(Brand.red) }
        return switch mode {
        case .find: Text("a\(red("→b"))")
        case .sequence: Text("0\(red("1"))")
        case .compose: red("{ }")
        case .prefix: Text("\(red("+"))ab")
        case .suffix: Text("ab\(red("+"))")
        case .insert: Text("a\(red("+"))b")
        case .remove: Text("a\(red("b").strikethrough())c")
        case .letters: Text("A\(red("a"))")
        case .ext: Text("a\(red(".b"))")
        case .advanced: red("•••")
        }
    }
}

private struct CaseChip: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 10.5, weight: isOn ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.85)
                .foregroundStyle(isOn ? Brand.onInk : Brand.ink)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, minHeight: 28)
                .background(isOn ? Brand.ink : Brand.tile, in: .rect(cornerRadius: 7))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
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
