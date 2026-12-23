import SwiftUI
import TaboretKit

struct WindowsDrawer: View {
    private let manager = WindowManager.shared
    private let access = Accessibility.shared

    var body: some View {
        if manager.isOn { layouts } else {
            Welcome(symbol: "macwindow.on.rectangle", title: "Put windows in their place",
                    text: "By shortcut, by a click here, or by dragging one to an edge of the screen. macOS asks you to allow Accessibility, which is what lets one app move another’s windows.",
                    action: "Turn On") { manager.isOn = true }
        }
    }

    private var layouts: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if !access.isGranted { AccessNote() }
                RivalNote(names: Rivals.open(Rivals.windows), job: "windows")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 4), spacing: 5) {
                    ForEach(manager.plan.zones) { zone in
                        ActionTile(action: .zone(zone.id)) { ZonePicture(zone: zone, colour: $0) }
                    }
                    ActionTile(action: .nextScreen) { Image(systemName: "rectangle.on.rectangle").font(.system(size: 16)).foregroundStyle($0) }
                    ActionTile(action: .putBack) { Image(systemName: "arrow.uturn.backward").font(.system(size: 16)).foregroundStyle($0) }
                }
                Button("Edit Layouts and Shortcuts…") { Windows.showSettings(.windows) }.buttonStyle(.borderless).font(.callout)
                options
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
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
            Button("Turn Off") { manager.isOn = false }.buttonStyle(.borderless).font(.callout)
        }
        .padding(.top, 4)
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
        .onHover { hovers = $0 }
        .help(plan.name(of: action) + (keys.map { " (\($0))" } ?? ""))
        .accessibilityLabel(plan.name(of: action))
    }
}
