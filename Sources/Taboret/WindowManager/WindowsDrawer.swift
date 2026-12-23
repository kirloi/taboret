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
                group("Halves", [.leftHalf, .rightHalf, .topHalf, .bottomHalf])
                group("Quarters", [.topLeft, .topRight, .bottomLeft, .bottomRight])
                group("Thirds", [.leftThird, .centreThird, .rightThird, .leftTwoThirds, .rightTwoThirds])
                HStack(alignment: .bottom, spacing: 5) {
                    ForEach([WindowLayout.maximise, .centre], id: \.self) { LayoutTile(layout: $0) }
                    ActionTile(title: "Next screen", symbol: "rectangle.on.rectangle", keys: "⌃⌥⌘→") { manager.nextScreen() }
                    ActionTile(title: "Put it back", symbol: "arrow.uturn.backward", keys: "⌃⌥⌫") { manager.restore() }
                }
                options
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
    }

    private func group(_ title: String, _ layouts: [WindowLayout]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            HStack(spacing: 5) { ForEach(layouts, id: \.self) { LayoutTile(layout: $0) } }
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

/// A small screen with the window's place filled in.
private struct LayoutTile: View {
    let layout: WindowLayout
    @State private var hovers = false

    var body: some View {
        let part = layout.part ?? CGRect(x: 0.22, y: 0.2, width: 0.56, height: 0.6)
        let keys = "⌃⌥" + WindowManager.key(for: layout).label
        Button { WindowManager.shared.apply(layout) } label: {
            VStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 4).strokeBorder(.secondary.opacity(0.6))
                    .background(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: 2.5).fill(hovers ? Brand.red : Brand.ink)
                            .frame(width: 38 * part.width - 2, height: 24 * part.height - 2)
                            .offset(x: 2 + 38 * part.minX + 1, y: 2 + 24 * part.minY + 1)
                    }
                    .frame(width: 42, height: 28)
                Text(keys).font(.system(size: 10)).foregroundStyle(.secondary)
            }
            .tileBack(hovers)
        }
        .buttonStyle(.plain)
        .onHover { hovers = $0 }
        .help("\(layout.title) (\(keys))")
        .accessibilityLabel(layout.title)
    }
}

private struct ActionTile: View {
    let title: String, symbol: String, keys: String
    let action: () -> Void
    @State private var hovers = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 16)).foregroundStyle(hovers ? Brand.red : Brand.ink).frame(height: 28)
                Text(keys).font(.system(size: 10)).foregroundStyle(.secondary)
            }
            .tileBack(hovers)
        }
        .buttonStyle(.plain)
        .onHover { hovers = $0 }
        .help("\(title) (\(keys))")
        .accessibilityLabel(title)
    }
}

private extension View {
    func tileBack(_ hovers: Bool) -> some View {
        padding(.vertical, 7).frame(maxWidth: .infinity)
            .background(hovers ? Brand.tileHover : Brand.tile, in: .rect(cornerRadius: 9)).contentShape(.rect)
    }
}
