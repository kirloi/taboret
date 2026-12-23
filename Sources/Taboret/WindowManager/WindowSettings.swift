import SwiftUI
import TaboretKit

/// Draw the layouts, give them shortcuts and say what each edge of the screen does.
struct WindowSettings: View {
    private let manager = WindowManager.shared
    @State private var selected: UUID?

    var body: some View {
        if !manager.isOn {
            Card(title: "Windows", symbol: "macwindow.on.rectangle") {
                HStack {
                    Text("The window manager is off. You can still prepare everything here.").font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Button("Turn On") { manager.isOn = true }
                }
            }
        }
        Card(title: "Layouts", symbol: "rectangle.split.2x1") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 6), spacing: 5) {
                ForEach(manager.plan.zones) { choice($0) }
                add
            }
            if let zone = current { editor(zone) }
        }
        Card(title: "Dragging a window to", symbol: "cursorarrow.motionlines") {
            SwitchRow(title: "Snap when dragged to an edge or corner", isOn: Binding(get: { manager.snaps }, set: { manager.snaps = $0 }))
            edges.disabled(!manager.snaps).opacity(manager.snaps ? 1 : 0.4)
        }
        Card(title: "Other shortcuts", symbol: "keyboard") {
            row(.nextScreen)
            row(.putBack)
        }
    }

    /// The one being edited: the first until another is clicked.
    private var current: WindowZone? { manager.plan.zone(selected) ?? manager.plan.zones.first }

    private func choice(_ zone: WindowZone) -> some View {
        let isOn = current?.id == zone.id
        return Button { selected = zone.id } label: {
            VStack(spacing: 4) {
                ZonePicture(zone: zone, colour: isOn ? Brand.red : Brand.ink)
                Text(zone.name.isEmpty ? "Untitled" : zone.name).font(.system(size: 10)).lineLimit(1)
            }
            .padding(.vertical, 7)
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity)
            .background(Brand.tile, in: .rect(cornerRadius: 9))
            .overlay { if isOn { RoundedRectangle(cornerRadius: 9).strokeBorder(Brand.red, lineWidth: 1.5) } }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(zone.name)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var add: some View {
        Menu {
            Button("Draw a New One") { insert(WindowZone(name: "New layout", cells: .init(column: 3, row: 1, width: 6, height: 4))) }
            Divider()
            ForEach(WindowZone.ready.filter { ready in !manager.plan.zones.contains { $0.isSamePlace(as: ready) } }) { zone in
                Button(zone.name) { insert(zone) }
            }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: "plus").font(.system(size: 15)).frame(height: 28)
                Text("Add").font(.system(size: 10))
            }
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity)
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.secondary.opacity(0.5), style: StrokeStyle(dash: [4, 4])))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .accessibilityLabel("Add a layout")
    }

    private func insert(_ zone: WindowZone) {
        manager.plan.zones.append(zone)
        selected = zone.id
    }

    private func editor(_ zone: WindowZone) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZoneCanvas(cells: zone.cells) { cells in change(zone.id) { $0.cells = cells; $0.size = nil } }
            VStack(alignment: .leading, spacing: 8) {
                TextField("Name", text: Binding(get: { zone.name }, set: { new in change(zone.id) { $0.name = new } })).fieldBox()
                field(.zone(zone.id))
                if zone.cells == nil, let size = zone.size {
                    HStack(spacing: 5) {
                        SizeField(name: "Width", value: size.width) { new in change(zone.id) { $0.size = .init(width: new, height: size.height) } }
                        Text("×").foregroundStyle(.secondary)
                        SizeField(name: "Height", value: size.height) { new in change(zone.id) { $0.size = .init(width: size.width, height: new) } }
                        Text("px").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text(zone.cells.map(Self.size) ?? (zone.size == nil ? "Centred, at the size it has. Drag on the screen to give it a place instead." : "Centred, at this size."))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button("Delete") {
                    manager.plan.remove(zone.id)
                    selected = nil
                }
                .buttonStyle(.borderless)
                .foregroundStyle(Brand.red)
            }
        }
        .frame(height: 150)
        .padding(.top, 6)
        // A new field for each layout, or a half-chosen shortcut would go to the next one.
        .id(zone.id)
    }

    private static func size(_ cells: WindowZone.Cells) -> String {
        func percent(_ part: Int, _ whole: Int) -> Int { Int((Double(part) / Double(whole) * 100).rounded()) }
        return "\(percent(cells.width, WindowZone.columns))% wide, \(percent(cells.height, WindowZone.rows))% high. Drag on the screen to draw it."
    }

    private func change(_ id: UUID, _ edit: (inout WindowZone) -> Void) {
        guard let i = manager.plan.zones.firstIndex(where: { $0.id == id }) else { return }
        var zone = manager.plan.zones[i]
        edit(&zone)
        manager.plan.zones[i] = zone
    }

    // MARK: Shortcuts

    private func row(_ action: WindowAction) -> some View {
        HStack {
            Text(manager.plan.name(of: action))
            Spacer()
            field(action)
        }
    }

    private func field(_ action: WindowAction) -> some View {
        VStack(alignment: .trailing, spacing: 3) {
            ShortcutField(name: manager.plan.name(of: action), shortcut: manager.plan[shortcut: action]) { new in
                if let new, let user = manager.plan.user(of: new, besides: action) {
                    return "\(new.label) is already used by \(manager.plan.name(of: user))"
                }
                manager.plan[shortcut: action] = new
                return nil
            }
            if manager.refused.contains(action) {
                Text("Something else has these keys").font(.caption).foregroundStyle(Brand.red)
            }
        }
    }

    // MARK: Edges

    /// The screen's eight edges and corners, each where it is.
    private var edges: some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow { edge(.topLeft); edge(.top); edge(.topRight) }
            GridRow {
                edge(.left)
                Text("A corner left empty does what its edge does.")
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                edge(.right)
            }
            GridRow { edge(.bottomLeft); edge(.bottom); edge(.bottomRight) }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 12).strokeBorder(.secondary.opacity(0.4)))
    }

    private func edge(_ edge: ScreenEdge) -> some View {
        let zone = manager.plan.zone(manager.plan[edge])
        return Menu {
            Button("Nothing") { manager.plan[edge] = nil }
            Divider()
            ForEach(manager.plan.zones) { zone in
                Button(zone.name.isEmpty ? "Untitled" : zone.name) { manager.plan[edge] = zone.id }
            }
        } label: {
            HStack(spacing: 8) {
                ZonePicture(zone: zone)
                Text(zone?.name ?? "Nothing").font(.caption).foregroundStyle(zone == nil ? .secondary : Brand.ink).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(6)
            .frame(maxWidth: .infinity)
            .background(Brand.tile, in: .rect(cornerRadius: 9))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .help(edge.title)
        .accessibilityLabel(edge.title)
        .accessibilityValue(zone?.name ?? "Nothing")
    }
}

private struct SizeField: View {
    let name: String
    let value: Int
    let set: (Int) -> Void
    @State private var typed = ""

    var body: some View {
        TextField(name, text: $typed)
            .font(.callout.monospacedDigit())
            .fieldBox(height: 26)
            .frame(width: 58)
            .onSubmit {
                if let number = Int(typed) { set(number) }
                typed = "\(value)"
            }
            .onAppear { typed = "\(value)" }
            .onChange(of: value) { typed = "\(value)" }
            .accessibilityLabel(name)
    }
}

/// A screen divided in cells: drag from one to another to draw the layout.
private struct ZoneCanvas: View {
    let cells: WindowZone.Cells?
    let draw: (WindowZone.Cells) -> Void
    private let cell: CGFloat = 21

    var body: some View {
        let width = cell * CGFloat(WindowZone.columns), height = cell * CGFloat(WindowZone.rows)
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 8).fill(Brand.tile)
            if let cells {
                RoundedRectangle(cornerRadius: 5).fill(Brand.red.opacity(0.85))
                    .frame(width: cell * CGFloat(cells.width) - 2, height: cell * CGFloat(cells.height) - 2)
                    .offset(x: cell * CGFloat(cells.column) + 1, y: cell * CGFloat(cells.row) + 1)
            } else {
                // Centred: its size is in points, so this only suggests the place.
                RoundedRectangle(cornerRadius: 5).fill(Brand.red.opacity(0.85)).padding(.horizontal, cell * 3).padding(.vertical, cell)
            }
            Path { path in
                for column in 1..<WindowZone.columns {
                    path.move(to: CGPoint(x: cell * CGFloat(column), y: 0))
                    path.addLine(to: CGPoint(x: cell * CGFloat(column), y: height))
                }
                for row in 1..<WindowZone.rows {
                    path.move(to: CGPoint(x: 0, y: cell * CGFloat(row)))
                    path.addLine(to: CGPoint(x: width, y: cell * CGFloat(row)))
                }
            }
            .stroke(.secondary.opacity(0.25), lineWidth: 1)
        }
        .frame(width: width, height: height)
        .clipShape(.rect(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.secondary.opacity(0.5)))
        .contentShape(.rect)
        .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
            func at(_ point: CGPoint) -> (column: Int, row: Int) { (Int((point.x / cell).rounded(.down)), Int((point.y / cell).rounded(.down))) }
            draw(.init(from: at(drag.startLocation), to: at(drag.location)))
        })
        .help("Drag from one cell to another")
        .accessibilityHidden(true)
    }
}
