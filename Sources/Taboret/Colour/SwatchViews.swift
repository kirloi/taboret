import SwiftUI
import TaboretKit

extension Color {
    init(_ colour: Colour) {
        self.init(.sRGB, red: colour.red, green: colour.green, blue: colour.blue, opacity: 1)
    }
}

/// A palette drawn as one rounded band of its colours.
struct Strip: View {
    let colours: [Colour]
    var height: CGFloat = 32
    /// With this, each segment is a button.
    var pick: ((Colour) -> Void)?

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(colours.enumerated()), id: \.offset) { _, colour in
                if let pick {
                    Button { pick(colour) } label: { Rectangle().fill(Color(colour)) }
                        .buttonStyle(.plain)
                        .help("Copy #\(colour.hex)")
                        .accessibilityLabel("Copy #\(colour.hex)")
                } else {
                    Rectangle().fill(Color(colour))
                }
            }
            if colours.isEmpty { Rectangle().fill(Brand.tile) }
        }
        .frame(height: height)
        .clipShape(.rect(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.primary.opacity(0.08)).allowsHitTesting(false))
    }
}

/// The format colours are copied in.
struct FormatMenu: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        Picker("Copy as", selection: $store.library.defaultFormat) {
            ForEach(store.library.formats) { Text($0.name).tag($0.id) }
        }
        .labelsHidden()
        .help("The format colours are copied in. Apps with a smart format keep theirs.")
    }
}
