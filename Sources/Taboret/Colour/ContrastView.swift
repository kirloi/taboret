import SwiftUI
import TaboretKit

/// The pair at work: its grade written in the two colours, and a set of sliders for each.
struct ContrastView: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        let ratio = Contrast.ratio(store.text, store.background)
        VStack(spacing: 0) {
            hero(ratio)
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 6) {
                    PairColumn(label: "Text", colour: $store.text, other: store.background)
                    IconButton(title: "Swap", symbol: "arrow.left.arrow.right", size: 20) {
                        (store.text, store.background) = (store.background, store.text)
                    }
                    PairColumn(label: "Background", colour: $store.background, other: store.text)
                }
                vision
            }
            .padding(.horizontal, 12)
            .padding(.top, 14)
            Spacer(minLength: 0)
        }
    }

    private func hero(_ ratio: Double) -> some View {
        let scheme = ColorScheme(over: store.background), text = Color(store.text), back = Color(store.background)
        // Below 3 the pair itself can't be read, so the score is written in plain black or white.
        let isReadable = ratio >= Contrast.Level.large.rawValue
        return Hero(scheme: scheme, height: 156) { back } content: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    HeroTitle(text: Contrast.grade(ratio), size: 56)
                    Spacer()
                    Text(Contrast.shown(ratio))
                        .font(.title3.bold().monospacedDigit())
                        .foregroundStyle(isReadable ? back : scheme == .dark ? .black : .white)
                        .padding(.horizontal, 12)
                        .frame(height: 34)
                        .background(isReadable ? text : scheme.ink, in: .rect(cornerRadius: 11))
                        .accessibilityLabel("Contrast")
                }
                Text(meaning(ratio)).font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(text)
        }
    }

    private func meaning(_ ratio: Double) -> String {
        ratio >= 7 ? "Enhanced contrast: 7 or more. Good for any text."
            : ratio >= 4.5 ? "Good for body text: 4.5 or more. AAA asks for 7."
            : ratio >= 3 ? "Only for text of 24 px or more, and for icons."
            : "Under 3. Too close to read at any size."
    }

    /// The same pair as people with each kind of colour blindness see it.
    private var vision: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("How others see it").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            HStack(spacing: 4) {
                ForEach(ColourVision.allCases.filter { $0 != .normal }, id: \.self) { kind in
                    let text = kind.see(store.text), background = kind.see(store.background)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Aa").font(.system(size: 24, weight: .bold))
                        Text(kind.rawValue).font(.system(size: 10)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(Color(text))
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, minHeight: 66, alignment: .leading)
                    .background(Color(background), in: .rect(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.primary.opacity(0.1)))
                    .help("\(Contrast.shown(Contrast.ratio(text, background))) : 1")
                }
            }
        }
    }
}

/// One colour of the pair: typed, picked, moved by its sliders, or fixed against the other.
private struct PairColumn: View {
    @Environment(Store.self) private var store
    let label: String
    @Binding var colour: Colour
    let other: Colour
    @State private var typed = ""
    /// Kept beside the colour, which forgets its hue in greys.
    @State private var hsl = HSL(hue: 0, saturation: 0, lightness: 0)

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 6) {
                Circle().fill(Color(colour)).strokeBorder(.primary.opacity(0.15)).frame(width: 28, height: 28)
                TextField(label, text: $typed)
                    .font(.system(size: 12, design: .monospaced))
                    .padding(.trailing, 20)
                    .fieldBox()
                    .overlay(alignment: .trailing) {
                        IconButton(title: "Pick \(label)", symbol: "eyedropper", size: 20) { store.pick { colour = $0 } }
                    }
                    .onSubmit {
                        if let new = Colour(hex: typed) { colour = new } else { typed = "#" + colour.hex }
                    }
                    .accessibilityLabel("\(label) colour")
                Button("Fix") { if let fixed { colour = fixed } }
                    .disabled(fixed == nil)
                    .help(fixed.map { "Change it to #\($0.hex), which reaches \(goal == .aa ? "AA" : "AAA")" } ?? "Nothing to fix here")
            }
            slider("Hue", \.hue, top: 360, stops: stride(from: 0.0, through: 360, by: 60).map { HSL(hue: $0, saturation: 1, lightness: 0.5) })
            slider("Saturation", \.saturation, top: 1, stops: [0.0, 1].map { HSL(hue: hsl.hue, saturation: $0, lightness: hsl.lightness) })
            slider("Lightness", \.lightness, top: 1, stops: [0.0, 0.25, 0.5, 0.75, 1].map { HSL(hue: hsl.hue, saturation: hsl.saturation, lightness: $0) })
        }
        .onAppear(perform: follow)
        .onChange(of: colour) { follow() }
    }

    /// The next grade up.
    private var goal: Contrast.Level { Contrast.ratio(colour, other) < Contrast.Level.aa.rawValue ? .aa : .aaa }
    private var fixed: Colour? {
        Contrast.ratio(colour, other) >= Contrast.Level.aaa.rawValue ? nil : Contrast.fix(colour, on: other, level: goal)
    }

    private func follow() {
        typed = "#" + colour.hex
        if hsl.colour != colour { hsl = HSL(colour, keeping: hsl) }
    }

    private func slider(_ name: String, _ part: WritableKeyPath<HSL, Double>, top: Double, stops: [HSL]) -> some View {
        GradientSlider(name: "\(label) \(name)", value: Binding(get: { hsl[keyPath: part] }, set: { new in
            hsl[keyPath: part] = new
            colour = hsl.colour
        }), top: top, colours: stops.map(\.colour), thumb: colour)
    }
}
