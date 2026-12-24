import SwiftUI
import TaboretKit

/// What a strip in the drawer stands for.
enum ColourSet: Hashable {
    case history
    case palette(Palette.ID)
}

enum ColourTool { case contrast, board }

struct ColourDrawer: View {
    @Environment(Store.self) private var store

    var body: some View {
        content.dropDestination(for: URL.self) { urls, _ in
            store.addPalettes(from: urls)
            return true
        }
    }

    @ViewBuilder private var content: some View {
        switch store.tool {
        case .contrast: ContrastView()
        case .board: BoardView()
        case nil: palettes
        }
    }

    /// What the hero shows: the colour in hand, or the nearest thing to it.
    private var current: Colour? {
        store.chosen ?? store.library.history.first ?? store.library.palettes.first { !$0.swatches.isEmpty }?.swatches.first?.colour
    }

    private var palettes: some View {
        VStack(spacing: 0) {
            if let current {
                ColourHero(colour: current) {
                    IconButton(title: "Copy", symbol: "doc.on.doc", size: 22) { store.copy(current) }
                    IconButton(title: "Open on the board", symbol: "slider.horizontal.3", size: 22) { store.showOnBoard(current) }
                    IconButton(title: "Use as text in contrast", symbol: "circle.lefthalf.filled", size: 22) {
                        store.text = current
                        store.tool = .contrast
                    }
                }
            }
            ScrollView {
                VStack(spacing: 4) {
                    SetRow(set: .history, title: "History", colours: Array(store.library.history.prefix(24)))
                    ForEach(store.library.palettes) { palette in
                        SetRow(set: .palette(palette.id), title: palette.name, colours: palette.swatches.map(\.colour))
                    }
                    footer
                }
                // With the row’s own 8, everything lines up with the title at 12.
                .padding(.horizontal, 4)
                .padding(.vertical, 8)
            }
        }
    }

    private var footer: some View {
        HStack {
            Button("New Palette", systemImage: "plus") { store.addPalette() }
            Button("New Palette", systemImage: "photo") { store.choosePicture() }
                .help("Make a palette from a picture")
                .accessibilityLabel("New palette from a picture")
            Spacer()
            Button("Import…") { store.importPalettes() }
        }
        .padding(.horizontal, 8)
        .padding(.top, 6)
    }
}

/// A colour with its best contrast, against black or white text, filling the top of the drawer.
struct ColourHero<Actions: View>: View {
    let colour: Colour
    var height: CGFloat = 104
    @ViewBuilder let actions: Actions

    var body: some View {
        let scheme = ColorScheme(over: colour)
        let ratio = Contrast.ratio(colour, scheme == .dark ? Colour(red: 1, green: 1, blue: 1) : Colour(red: 0, green: 0, blue: 0))
        Hero(scheme: scheme, height: height) { Color(colour) } content: {
            HStack(alignment: .bottom, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 9) {
                        HeroTitle(text: Contrast.grade(ratio)).fixedSize()
                        Text(Contrast.shown(ratio)).font(.system(size: 34, weight: .light)).monospacedDigit().tracking(-0.7)
                    }
                    .help("\(scheme == .dark ? "White" : "Black") text on this colour")
                    Text("#" + colour.hex).font(.system(size: 13, weight: .medium, design: .monospaced)).textSelection(.enabled)
                }
                Spacer(minLength: 8)
                actions
            }
            .foregroundStyle(scheme.ink)
        }
    }
}

/// A strip with its name. Open, it unfolds into swatches and the chosen colour's formats.
private struct SetRow: View {
    @Environment(Store.self) private var store
    let set: ColourSet
    let title: String
    let colours: [Colour]

    private var isOpen: Bool { store.openSet == set }
    private var palette: Palette? {
        if case .palette(let id) = set { store.palette(id) } else { nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { store.open(isOpen ? nil : set) } label: {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 4) {
                        Text(title.isEmpty ? "Untitled" : title).fontWeight(isOpen ? .bold : .regular).lineLimit(1)
                        if palette?.isLocked == true { Image(systemName: "lock").foregroundStyle(.secondary) }
                        if let palette, store.library.activePalette == palette.id {
                            Image(systemName: "eyedropper").foregroundStyle(Brand.red).help("Picked colours go here")
                        }
                        Spacer()
                        if isOpen { Text("\(colours.count) colours").font(.caption).foregroundStyle(.secondary) }
                    }
                    .font(.callout)
                    Strip(colours: colours, height: 30)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if isOpen { Unfolded(palette: palette) }
        }
        .padding(8)
        .background(isOpen ? Brand.tile : .clear, in: .rect(cornerRadius: 12))
    }
}

/// The swatches, the chosen one's details and what can be done with the set.
private struct Unfolded: View {
    @Environment(Store.self) private var store
    /// Nil for the history.
    let palette: Palette?
    @AppStorage("sort") private var sort = ColourSort.manual
    @State private var deleting = false
    @State private var editing = false
    @State private var typed = ""
    @AppStorage("allFormats") private var allFormats = false

    private var swatches: [Swatch] { sort.apply(palette?.swatches ?? store.historySwatches) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 34), spacing: 3)], spacing: 6) {
                ForEach(swatches) { dot($0) }
            }
            if let swatch = swatches.first(where: { $0.colour == store.chosen }) { detail(swatch) }
            if editing, let palette, !palette.isLocked { editor(palette) }
            if deleting, let palette { confirmation(palette) }
            actions
        }
    }

    private func dot(_ swatch: Swatch) -> some View {
        let isChosen = store.chosen == swatch.colour
        return Button {
            store.chosen = swatch.colour
            store.copy(swatch.colour)
        } label: {
            Circle()
                .fill(Color(swatch.colour))
                .strokeBorder(.primary.opacity(0.1))
                .padding(3)
                .overlay { if isChosen { Circle().strokeBorder(Brand.red, lineWidth: 2) } }
                .frame(width: 34, height: 34)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .help("\(swatch.name), copy")
        .accessibilityLabel("Copy \(swatch.name), #\(swatch.colour.hex)")
        .draggable("#" + swatch.colour.hex)
        .contextMenu { menu(swatch) }
    }

    @ViewBuilder private func menu(_ swatch: Swatch) -> some View {
        Button("Open on the Board") { store.showOnBoard(swatch.colour) }
        Button("Use as Text in Contrast") { store.text = swatch.colour; store.tool = .contrast }
        Button("Use as Background in Contrast") { store.background = swatch.colour; store.tool = .contrast }
        Menu("Add to Palette") {
            ForEach(store.library.palettes.filter { !$0.isLocked }) { other in
                Button(other.name) { store.add(swatch.colour, to: other.id) }
            }
        }
        if let palette, !palette.isLocked {
            if sort == .manual {
                Button("Move Left") { move(swatch, by: -1, in: palette.id) }
                Button("Move Right") { move(swatch, by: 1, in: palette.id) }
            }
            Button("Remove", role: .destructive) {
                store.change(palette.id) { $0.swatches.removeAll { $0.id == swatch.id } }
            }
        } else if palette == nil {
            Button("Remove from History") { store.library.history.removeAll { $0 == swatch.colour } }
        }
    }

    private func detail(_ swatch: Swatch) -> some View {
        VStack(spacing: 4) {
            HStack {
                if let palette, !palette.isLocked {
                    TextField("Colour name", text: Binding(
                        get: { swatch.name },
                        set: { new in
                            store.change(palette.id) { p in
                                if let i = p.swatches.firstIndex(where: { $0.id == swatch.id }) { p.swatches[i].name = new }
                            }
                        }))
                        .textFieldStyle(.plain)
                        .font(.body.bold())
                } else {
                    Text(swatch.name).font(.body.bold())
                    Spacer()
                }
                Text("#" + swatch.colour.hex).font(.callout.monospaced()).foregroundStyle(.secondary)
            }
            ForEach(shownFormats) { format in
                FormatLine(name: format.name, value: format.string(for: swatch.colour)) {
                    store.copy(swatch.colour, as: format)
                }
            }
            Button(allFormats ? "Fewer Formats" : "All Formats") { allFormats.toggle() }
        }
        .padding(8)
        .background(Brand.card, in: .rect(cornerRadius: 10))
    }

    /// Three by default, so the actions under them stay in view: the one being
    /// copied first, then the usual ones.
    private var shownFormats: [ColourFormat] {
        if allFormats { return store.library.formats }
        var seen: Set<String> = []
        let wanted = [store.library.defaultFormat, "hex", "rgb", "swiftui"]
        let found = wanted.compactMap { id in store.library.formats.first { $0.id == id } }
        return Array(found.filter { seen.insert($0.id).inserted }.prefix(3))
    }

    private func editor(_ palette: Palette) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Palette name", text: Binding(
                get: { palette.name }, set: { new in store.change(palette.id) { $0.name = new } }))
            TextField("Description", text: Binding(
                get: { palette.notes ?? "" },
                set: { new in store.change(palette.id) { $0.notes = new.isEmpty ? nil : new } }), axis: .vertical)
                .lineLimit(2...4)
            HStack {
                TextField("Hex colour", text: $typed).onSubmit { addTyped(palette.id) }
                Button("Add") { addTyped(palette.id) }.disabled(Colour(hex: typed) == nil)
            }
        }
        .textFieldStyle(.roundedBorder)
    }

    private func confirmation(_ palette: Palette) -> some View {
        HStack {
            Text("Delete “\(palette.name)” and its \(palette.swatches.count) colours?").font(.callout)
            Spacer()
            Button("Delete", role: .destructive) { store.delete(palette.id) }
            Button("Cancel") { deleting = false }
        }
    }

    private var actions: some View {
        HStack {
            if let palette {
                Button("Pick into Palette") { store.pick(several: true) { store.add($0, to: palette.id) } }
                    .disabled(palette.isLocked)
                Spacer()
                Menu("Export") {
                    ForEach(PaletteFile.allCases, id: \.self) { kind in
                        Button(kind.name) { store.export(palette, as: kind) }
                    }
                }
                .disabled(palette.swatches.isEmpty)
                .fixedSize()
                more(palette)
            } else {
                Button("Pick Several") { store.pick(several: true) }
                Spacer()
                Button("Clear History", role: .destructive) { store.library.history = []; store.chosen = nil }
                    .disabled(store.library.history.isEmpty)
            }
        }
        .menuStyle(.button)
        .buttonStyle(TileButton(isOnTile: true))
    }

    private func more(_ palette: Palette) -> some View {
        Menu {
            Button(editing ? "Done Editing" : "Edit…") { editing.toggle() }.disabled(palette.isLocked)
            Button(store.library.activePalette == palette.id ? "Stop Sending Picks Here" : "Send Picks Here") {
                store.library.activePalette = store.library.activePalette == palette.id ? nil : palette.id
            }
            Button(palette.isLocked ? "Unlock" : "Lock") { store.setLocked(!palette.isLocked, palette.id) }
            Picker("Sort", selection: $sort) {
                ForEach(ColourSort.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Divider()
            Button("Move Up") { movePalette(palette.id, by: -1) }
            Button("Move Down") { movePalette(palette.id, by: 1) }
            Button("Duplicate") { store.addPalette(palette.duplicate()) }
            Button("Delete…", role: .destructive) { deleting = true }.disabled(palette.isLocked)
        } label: {
            Image(systemName: "ellipsis")
        }
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("More")
    }

    private func move(_ swatch: Swatch, by step: Int, in id: Palette.ID) {
        store.change(id) { p in
            guard let i = p.swatches.firstIndex(of: swatch), p.swatches.indices.contains(i + step) else { return }
            p.swatches.swapAt(i, i + step)
        }
    }

    private func movePalette(_ id: Palette.ID, by step: Int) {
        var all = store.library.palettes
        guard let i = all.firstIndex(where: { $0.id == id }), all.indices.contains(i + step) else { return }
        all.swapAt(i, i + step)
        store.library.palettes = all
    }

    private func addTyped(_ id: Palette.ID) {
        guard let colour = Colour(hex: typed) else { return }
        store.add(colour, to: id)
        store.chosen = colour
        typed = ""
    }
}

private struct FormatLine: View {
    let name: String
    let value: String
    let copy: () -> Void
    @State private var hovers = false

    var body: some View {
        Button(action: copy) {
            HStack {
                Text(name).foregroundStyle(.secondary)
                Spacer()
                Text(value).font(.caption.monospaced()).lineLimit(1).truncationMode(.middle)
            }
            .font(.caption)
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(hovers ? Brand.tileHover : Brand.tile, in: .rect(cornerRadius: 7))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovers = $0 }
        .help("Copy \(value)")
    }
}
