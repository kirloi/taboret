import SwiftUI
import TaboretKit

/// The large block every drawer opens with. It runs up behind the drawer's title, so the
/// title has to know whether it is over something dark or light.
struct Hero<Back: View, Content: View>: View {
    /// Nil keeps the Mac's own appearance, for a hero with no colour of its own.
    var scheme: ColorScheme?
    var height: CGFloat = 104
    @ViewBuilder let back: Back
    @ViewBuilder let content: Content
    @Environment(\.colorScheme) private var systemScheme

    var body: some View {
        content
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .bottomLeading)
            // More than the title needs: the drawer cuts what is left over.
            .background { back.padding(.top, -60) }
            .environment(\.colorScheme, scheme ?? systemScheme)
            .preference(key: HeroScheme.self, value: scheme)
    }
}

struct HeroScheme: PreferenceKey {
    static let defaultValue: ColorScheme? = nil
    static func reduce(value: inout ColorScheme?, nextValue: () -> ColorScheme?) { value = value ?? nextValue() }
}

extension ColorScheme {
    /// The one whose text reads best over a colour.
    init(over colour: Colour) {
        let white = Colour(red: 1, green: 1, blue: 1), black = Colour(red: 0, green: 0, blue: 0)
        self = Contrast.ratio(white, colour) >= Contrast.ratio(black, colour) ? .dark : .light
    }

    var ink: Color { self == .dark ? .white : .black }
}

/// The heroes' large type.
struct HeroTitle: View {
    let text: String
    var size: CGFloat = 34

    var body: some View {
        Text(text).font(.system(size: size, weight: .bold)).tracking(-size * 0.02).lineLimit(1).minimumScaleFactor(0.5)
    }
}

/// A slider as large as its row: the fill is the value.
struct Fader<Label: View>: View {
    let name: String
    /// 0...1
    @Binding var value: Float
    var height: CGFloat = 48
    @ViewBuilder let label: Label

    var body: some View {
        GeometryReader { box in
            let shown = CGFloat(min(max(value, 0), 1)) * box.size.width
            ZStack(alignment: .leading) {
                Brand.tile
                Brand.tileHover.frame(width: shown)
                Brand.red.frame(width: 3).offset(x: min(max(shown - 3, 0), box.size.width - 3))
                label.padding(.horizontal, 12).allowsHitTesting(false)
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { value = Float(min(max($0.location.x / max(box.size.width, 1), 0), 1)) })
        }
        .frame(height: height)
        .clipShape(.rect(cornerRadius: 11))
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityValue("\(Int((value * 100).rounded())) percent")
        .accessibilityAdjustableAction { value = min(max(value + ($0 == .increment ? 0.05 : -0.05), 0), 1) }
    }
}
