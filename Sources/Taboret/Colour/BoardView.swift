import SwiftUI
import TaboretKit

/// Tries colours out: a square, the three HSL sliders and every value as text.
struct BoardView: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        let value = store.board
        VStack(spacing: 12) {
            HStack(spacing: 0) {
                Rectangle().fill(Color(value.colour)).frame(width: 96)
                ColourSquare(value: $store.board)
            }
            .frame(height: 140)
            // The marker may stand out at the edges, so only the fills are rounded.
            .background(Color(value.colour), in: .rect(cornerRadius: 10))
            .clipShape(.rect(cornerRadius: 10))

            VStack(spacing: 7) {
                slider("H", "Hue", $store.board.hue, top: 360, stops: stride(from: 0.0, through: 360, by: 60).map {
                    HSL(hue: $0, saturation: 1, lightness: 0.5)
                })
                slider("S", "Saturation", $store.board.saturation, top: 1, stops: [0.0, 1].map {
                    HSL(hue: value.hue, saturation: $0, lightness: value.lightness)
                })
                slider("L", "Lightness", $store.board.lightness, top: 1, stops: [0.0, 0.25, 0.5, 0.75, 1].map {
                    HSL(hue: value.hue, saturation: value.saturation, lightness: $0)
                })
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), alignment: .leading, spacing: 8) {
                ForEach(BoardField.allCases, id: \.self) { ValueField(field: $0) }
                actions
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("Shades").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    Button("Save as Palette") {
                        store.addPalette(Palette(name: ColourNames.name(for: value.colour) + " shades", swatches: ColourScale.make(from: value.colour)))
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                }
                Strip(colours: ColourScale.make(from: value.colour).map(\.colour), height: 24) { store.copy($0) }
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
    }

    private func slider(_ letter: String, _ name: String, _ value: Binding<Double>, top: Double, stops: [HSL]) -> some View {
        HStack(spacing: 8) {
            Text(letter).font(.callout.monospaced()).foregroundStyle(.secondary).accessibilityHidden(true)
            GradientSlider(name: name, value: value, top: top, colours: stops.map(\.colour), thumb: store.board.colour)
            NumberField(name: name, value: value, scale: top == 1 ? 100 : 1)
        }
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(ColourNames.name(for: store.board.colour))
                .font(.caption2.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
            HStack(spacing: 2) {
                IconButton(title: "Copy", symbol: "doc.on.doc", size: 20) {
                    store.library.remember(store.board.colour)
                    store.copy(store.board.colour)
                }
                IconButton(title: "Pick from the screen", symbol: "eyedropper", size: 20) {
                    store.pick { store.board = HSL($0, keeping: store.board) }
                }
                Menu {
                    ForEach(store.library.palettes.filter { !$0.isLocked }) { palette in
                        Button(palette.name) { store.add(store.board.colour, to: palette.id) }
                    }
                    Divider()
                    Button("New Palette") {
                        let colour = store.board.colour
                        store.addPalette(Palette(name: "New palette", swatches: [Swatch(name: ColourNames.name(for: colour), colour: colour)]))
                    }
                } label: {
                    Image(systemName: "plus").font(.system(size: 12)).frame(width: 26, height: 26).contentShape(.circle)
                }
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .help("Add to a palette")
                .accessibilityLabel("Add to a palette")
            }
            .frame(height: 26)
        }
    }
}

/// White to the hue across, black at the bottom.
private struct ColourSquare: View {
    @Binding var value: HSL

    var body: some View {
        GeometryReader { box in
            let at = value.square
            ZStack {
                Color(HSL(hue: value.hue, saturation: 1, lightness: 0.5).colour)
                LinearGradient(colors: [.white, .white.opacity(0)], startPoint: .leading, endPoint: .trailing)
                LinearGradient(colors: [.black.opacity(0), .black], startPoint: .top, endPoint: .bottom)
                // Kept inside by its own radius, so it is never cut at a corner.
                Thumb(colour: value.colour, size: 18)
                    .position(x: min(max(at.across * box.size.width, 10), box.size.width - 10),
                              y: min(max((1 - at.up) * box.size.height, 10), box.size.height - 10))
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                value = HSL(hue: value.hue, across: drag.location.x / box.size.width,
                            up: 1 - drag.location.y / box.size.height, keeping: value)
            })
        }
        // The sliders under it do the same, one value at a time.
        .accessibilityHidden(true)
    }
}

private struct GradientSlider: View {
    let name: String
    @Binding var value: Double
    let top: Double
    let colours: [Colour]
    let thumb: Colour
    private let size: CGFloat = 18

    var body: some View {
        GeometryReader { box in
            let room = max(box.size.width - size, 1)
            ZStack(alignment: .leading) {
                Capsule().fill(LinearGradient(colors: colours.map { Color($0) }, startPoint: .leading, endPoint: .trailing))
                    .strokeBorder(.primary.opacity(0.12))
                    .frame(height: 12)
                Thumb(colour: thumb, size: size).offset(x: value / top * room)
            }
            .frame(height: box.size.height)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { value = ($0.location.x - size / 2) / room * top })
        }
        .frame(height: 20)
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityValue("\(Int((value / top * 100).rounded())) percent")
        .accessibilityAdjustableAction { value += ($0 == .increment ? 1 : -1) * top / 100 }
    }
}

private struct Thumb: View {
    let colour: Colour
    let size: CGFloat

    var body: some View {
        Circle().fill(Color(colour)).strokeBorder(.white, lineWidth: 2.5).frame(width: size, height: size)
            .shadow(color: .black.opacity(0.45), radius: 1.5)
    }
}

private struct NumberField: View {
    let name: String
    @Binding var value: Double
    let scale: Double
    @State private var typed = ""

    private var shown: String { "\(Int((value * scale).rounded()))" }

    var body: some View {
        TextField(name, text: $typed)
            .multilineTextAlignment(.trailing)
            .font(.callout.monospacedDigit())
            .fieldBox(height: 22)
            .frame(width: 46)
            .onSubmit {
                if let number = Double(typed) { value = number / scale }
                typed = shown
            }
            .onAppear { typed = shown }
            .onChange(of: shown) { typed = shown }
    }
}

/// One value as text: type a new one and press ↩, or copy it.
private struct ValueField: View {
    @Environment(Store.self) private var store
    let field: BoardField
    @State private var typed = ""
    @State private var hovers = false

    private var shown: String { field.string(store.board) }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(field.rawValue).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            TextField(field.rawValue, text: $typed)
                .font(.system(size: 11, design: .monospaced))
                .fieldBox(height: 26)
                .overlay(alignment: .trailing) {
                    if hovers {
                        IconButton(title: "Copy \(field.rawValue)", symbol: "doc.on.doc", size: 16) { store.copy(shown) }
                            .background(Brand.tile, in: .circle)
                            .padding(.trailing, 2)
                    }
                }
                .onSubmit {
                    if let new = field.read(typed, keeping: store.board) { store.board = new }
                    typed = shown
                }
        }
        .onHover { hovers = $0 }
        .onAppear { typed = shown }
        .onChange(of: shown) { typed = shown }
    }
}
