import SwiftUI
import TaboretKit

struct WindowsDrawer: View {
    private let manager = WindowManager.shared
    private let access = Accessibility.shared
    @Environment(Store.self) private var store
    /// The layout under the pointer, drawn large.
    @State private var pointed: WindowAction?

    var body: some View {
        if manager.isOn { layouts } else {
            Welcome(symbol: "macwindow.on.rectangle", title: "Put windows in their place",
                    text: "By shortcut, by a click here, or by dragging one to an edge of the screen. macOS asks you to allow Accessibility, which is what lets one app move another’s windows.",
                    action: "Turn On") { manager.isOn = true }
        }
    }

    private var layouts: some View {
        VStack(spacing: 0) {
            hero
            ScrollView { controls }
        }
    }

    private var hero: some View {
        let plan = manager.plan, app = store.otherPID.flatMap { NSRunningApplication(processIdentifier: $0) }
        return Hero(height: 118) { Brand.hero } content: {
            HStack(alignment: .bottom, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    HeroTitle(text: pointed.map { plan.name(of: $0) } ?? app?.localizedName ?? "No window yet", size: 28)
                    Text(pointed.map { plan[shortcut: $0]?.label ?? "No shortcut yet" } ?? (app == nil ? "Click a window first, then choose its place." : "is the one that moves. Choose its place."))
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                ScreenPicture(zone: { if case .zone(let id) = pointed { plan.zone(id) } else { nil } }(), icon: app?.icon)
            }
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !access.isGranted { AccessNote() }
            RivalNote(names: Rivals.open(Rivals.windows), job: "windows")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 4), spacing: 5) {
                ForEach(manager.plan.zones) { zone in
                    ActionTile(action: .zone(zone.id), pointed: $pointed) { ZonePicture(zone: zone, colour: $0) }
                }
                ActionTile(action: .nextScreen, pointed: $pointed) { Image(systemName: "rectangle.on.rectangle").font(.system(size: 16)).foregroundStyle($0) }
                ActionTile(action: .putBack, pointed: $pointed) { Image(systemName: "arrow.uturn.backward").font(.system(size: 16)).foregroundStyle($0) }
            }
            Button("Edit Layouts and Shortcuts…") { Windows.showSettings(.windows) }
            options
        }
        .padding(12)
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 8) {
            SwitchRow(title: "Snap when dragged to an edge",
                      isOn: Binding(get: { manager.snaps }, set: { manager.snaps = $0 }))
            HStack(spacing: 5) {
                Text("Gap").font(.callout).frame(width: 40, alignment: .leading)
                ForEach(WindowManager.gaps, id: \.self) { gap in
                    Tile(title: gap == 0 ? "None" : "\(gap) px", isOn: manager.gap == gap) { manager.gap = gap }
                }
            }
            Button("Turn Off") { manager.isOn = false }
        }
        .padding(.top, 4)
    }
}

/// This Mac's screen in its own proportions, with the window where it would go.
private struct ScreenPicture: View {
    let zone: WindowZone?
    let icon: NSImage?

    var body: some View {
        let screen = NSScreen.main?.frame.size ?? CGSize(width: 16, height: 10)
        let width: CGFloat = 176, height = min(width * screen.height / max(screen.width, 1), 104)
        // Asked of the layout itself, so the picture can't disagree with what happens.
        let scale = width / max(screen.width, 1)
        let window = CGRect(x: screen.width * 0.3, y: screen.height * 0.25, width: screen.width * 0.4, height: screen.height * 0.5)
        let frame = zone?.frame(for: window, in: CGRect(origin: .zero, size: screen)) ?? window
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 9).fill(Brand.card).strokeBorder(.primary.opacity(0.15))
            RoundedRectangle(cornerRadius: 6)
                .fill(zone == nil ? Brand.tileHover : Brand.red)
                .overlay { if let icon { Image(nsImage: icon).resizable().frame(width: 24, height: 24) } }
                .padding(3)
                .frame(width: frame.width * scale, height: frame.height * scale)
                .offset(x: frame.minX * scale, y: frame.minY * scale)
        }
        .frame(width: width, height: height)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: zone)
        .accessibilityHidden(true)
    }
}

/// A small screen with the zone filled in.
struct ZonePicture: View {
    /// Nil draws an empty screen.
    let zone: WindowZone?
    var colour = Brand.ink

    var body: some View {
        RoundedRectangle(cornerRadius: 4).strokeBorder(.secondary.opacity(0.6))
            .background(alignment: .topLeading) {
                if let zone {
                    // A centred window has no cells of its own; this only suggests it.
                    let cells = zone.cells ?? .init(column: 3, row: 1, width: 6, height: 4)
                    let x = 38 / CGFloat(WindowZone.columns), y = 24 / CGFloat(WindowZone.rows)
                    RoundedRectangle(cornerRadius: 2.5).fill(colour)
                        .frame(width: x * CGFloat(cells.width) - 2, height: y * CGFloat(cells.height) - 2)
                        .offset(x: 3 + x * CGFloat(cells.column), y: 3 + y * CGFloat(cells.row))
                }
            }
            .frame(width: 42, height: 28)
    }
}

/// Does its action on the window in use. Shows the shortcut when there is one, otherwise the name.
private struct ActionTile<Picture: View>: View {
    let action: WindowAction
    @Binding var pointed: WindowAction?
    @ViewBuilder let picture: (Color) -> Picture
    @State private var hovers = false

    var body: some View {
        let plan = WindowManager.shared.plan, keys = plan[shortcut: action]?.label
        Button { WindowManager.shared.perform(action) } label: {
            VStack(spacing: 4) {
                picture(hovers ? Brand.red : Brand.ink).frame(height: 28)
                Text(keys ?? plan.name(of: action)).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(.vertical, 7)
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity)
            .background(hovers ? Brand.tileHover : Brand.tile, in: .rect(cornerRadius: 9))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { inside in
            hovers = inside
            if inside { pointed = action } else if pointed == action { pointed = nil }
        }
        .help(plan.name(of: action) + (keys.map { " (\($0))" } ?? ""))
        .accessibilityLabel(plan.name(of: action))
    }
}
