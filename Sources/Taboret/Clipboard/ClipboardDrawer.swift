import SwiftUI
import TaboretKit

struct ClipboardDrawer: View {
    @Environment(Store.self) private var store
    @State private var query = ""
    @State private var kind: Clip.Kind?
    @State private var selected = 0
    @State private var previewed: Clip?
    @FocusState private var searching: Bool
    private let clips = ClipStore.shared

    private var found: [Clip] { clips.history.matching(query, kind: kind) }

    var body: some View {
        if clips.isOn {
            history.overlay {
                if let clip = previewed {
                    ClipPreview(clip: clip) { previewed = nil } copy: { previewed = nil; use(clip) }
                }
            }
        } else {
            Welcome(symbol: "list.clipboard", title: "Keep what you copy",
                    text: "It stays on this Mac, readable only by you. What password managers mark as secret is never kept. macOS may ask you to allow it.",
                    action: "Start Keeping History") { clips.isOn = true }
        }
    }

    private var history: some View {
        VStack(spacing: 8) {
            RivalNote(names: Rivals.open(Rivals.clipboard), job: "the clipboard")
            if clips.isBlocked {
                Text("macOS is blocking the clipboard. Allow Taboret in System Settings, Privacy & Security, Paste from Other Apps.")
                    .font(.caption)
                    .foregroundStyle(Brand.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            TextField("Search", text: $query)
                .textFieldStyle(.plain)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(Brand.tile, in: .rect(cornerRadius: 8))
                .focused($searching)
                .onKeyPress(.downArrow) { move(1) }
                .onKeyPress(.upArrow) { move(-1) }
                .onKeyPress(.space) {
                    // While searching, a space is a space.
                    guard query.isEmpty || previewed != nil else { return .ignored }
                    return togglePreview()
                }
                .onKeyPress(.escape) {
                    guard previewed != nil else { return .ignored }
                    previewed = nil
                    return .handled
                }
                .onKeyPress(.return, phases: .down) { press in
                    guard found.indices.contains(selected) else { return .ignored }
                    previewed = nil
                    use(found[selected], plain: press.modifiers.contains(.option))
                    return .handled
                }
            chips
            if found.isEmpty {
                ContentUnavailableView(query.isEmpty && kind == nil ? "Nothing copied yet" : "No matches",
                                       systemImage: "list.clipboard")
            } else {
                list
            }
            Text("space preview   ↩ copy   ⌥↩ plain   ⌘P pin   ⌘1–9")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
        .background { shortcuts }
        .onAppear { searching = true }
        .onChange(of: query) { selected = 0 }
        .onChange(of: kind) { selected = 0 }
    }

    private var chips: some View {
        HStack(spacing: 4) {
            chip("All", nil)
            chip("Text", .text)
            chip("Links", .link)
            chip("Images", .image)
            chip("Colours", .colour)
            chip("Files", .files)
        }
    }

    private func chip(_ title: String, _ value: Clip.Kind?) -> some View {
        Button { kind = value } label: {
            Text(title)
                .font(.caption.weight(kind == value ? .semibold : .regular))
                .foregroundStyle(kind == value ? Brand.onInk : Brand.ink)
                .frame(maxWidth: .infinity, minHeight: 24)
                .background(kind == value ? Brand.ink : Brand.tile, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(kind == value ? .isSelected : [])
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(found.enumerated()), id: \.element.id) { index, clip in
                        ClipRow(clip: clip, number: index < 9 ? index + 1 : nil, isSelected: index == selected) {
                            selected = index
                            use(clip)
                        } preview: {
                            selected = index
                            previewed = clip
                        }
                        .id(clip.id)
                    }
                }
            }
            .onChange(of: selected) {
                if found.indices.contains(selected) { proxy.scrollTo(found[selected].id) }
            }
        }
    }

    /// Invisible buttons that carry the keyboard shortcuts.
    private var shortcuts: some View {
        ZStack {
            ForEach(1...9, id: \.self) { n in
                Button("") { if found.indices.contains(n - 1) { use(found[n - 1]) } }
                    .keyboardShortcut(KeyEquivalent(Character("\(n)")), modifiers: .command)
            }
            Button("") { if found.indices.contains(selected) { clips.togglePin(found[selected]) } }
                .keyboardShortcut("p", modifiers: .command)
        }
        .opacity(0)
        .accessibilityHidden(true)
    }

    private func move(_ step: Int) -> KeyPress.Result {
        guard !found.isEmpty else { return .ignored }
        selected = min(max(selected + step, 0), found.count - 1)
        // As in Quick Look, the arrows walk through the previews.
        if previewed != nil { previewed = found[selected] }
        return .handled
    }

    private func togglePreview() -> KeyPress.Result {
        guard found.indices.contains(selected) else { return .ignored }
        previewed = previewed == nil ? found[selected] : nil
        return .handled
    }

    private func use(_ clip: Clip, plain: Bool = false) {
        clips.copy(clip, plain: plain)
        selected = 0
        store.clipboardUsed()
    }
}

private struct ClipRow: View {
    let clip: Clip
    let number: Int?
    let isSelected: Bool
    let copy: () -> Void
    let preview: () -> Void
    @State private var hovers = false
    private let clips = ClipStore.shared

    var body: some View {
        HStack(spacing: 10) {
            Button(action: copy) {
                HStack(spacing: 10) {
                    thumbnail
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.callout).lineLimit(1).truncationMode(.middle)
                        Text(detail).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if hovers { IconButton(title: "Preview (space)", symbol: "eye", size: 18, action: preview) }
            if hovers || clip.pinned {
                IconButton(title: clip.pinned ? "Unpin" : "Pin", symbol: clip.pinned ? "pin.fill" : "pin", size: 18) {
                    clips.togglePin(clip)
                }
            }
            if let number { Text("⌘\(number)").font(.caption2).foregroundStyle(.secondary).frame(width: 22) }
        }
        .padding(.horizontal, 8)
        .frame(height: clip.kind == .image ? 64 : 44)
        .background(isSelected ? Brand.tileHover : hovers ? Brand.tile : .clear, in: .rect(cornerRadius: 10))
        .onHover { hovers = $0 }
        .contextMenu {
            Button("Copy", action: copy)
            Button("Preview", action: preview)
            if clip.kind == .image { Button("Make a Palette from It") { clips.addPalette(from: clip) } }
            Button("Copy as Plain Text") { clips.copy(clip, plain: true) }
            if clip.kind == .link, let url = URL(string: clip.text.trimmingCharacters(in: .whitespacesAndNewlines)) {
                Button("Open in Browser") { NSWorkspace.shared.open(url) }
            }
            Button(clip.pinned ? "Unpin" : "Pin") { clips.togglePin(clip) }
            Divider()
            Button("Delete", role: .destructive) { clips.remove(clip) }
        }
    }

    private var title: String {
        switch clip.kind {
        case .files:
            let paths = clip.text.split(separator: "\n")
            let first = paths.first.map { ($0 as Substring).split(separator: "/").last.map(String.init) ?? "" } ?? ""
            return paths.count == 1 ? first : "\(first) and \(paths.count - 1) more"
        default:
            // Enough for one line; a megabyte of text would stall the list.
            return clip.text.prefix(200).split(whereSeparator: \.isNewline).joined(separator: " ")
        }
    }

    private var detail: String {
        [clip.app, clip.date.formatted(.relative(presentation: .numeric, unitsStyle: .narrow)), clip.pinned ? "pinned" : nil]
            .compactMap { $0 }.joined(separator: " · ")
    }

    @ViewBuilder private var thumbnail: some View {
        if clip.kind == .colour, let colour = Colour(hex: clip.text.trimmingCharacters(in: .whitespacesAndNewlines)) {
            Circle().fill(Color(colour)).strokeBorder(.primary.opacity(0.1)).frame(width: 30, height: 30)
        } else if clip.kind == .image, let image = clips.thumbnail(clip) {
            Image(nsImage: image).resizable().scaledToFill().frame(width: 80, height: 52).clipShape(.rect(cornerRadius: 7))
        } else {
            Image(systemName: symbol)
                .frame(width: 30, height: 30)
                .background(Brand.tile, in: .rect(cornerRadius: 7))
        }
    }

    private var symbol: String {
        switch clip.kind {
        case .text: "text.alignleft"
        case .link: "link"
        case .colour: "paintpalette"
        case .image: "photo"
        case .files: "doc"
        }
    }
}
