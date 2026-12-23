import SwiftUI
import TaboretKit

struct ContrastView: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        let ratio = Contrast.ratio(store.text, store.background)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ColourInput(label: "Text", colour: $store.text)
                IconButton(title: "Swap", symbol: "arrow.left.arrow.right", size: 20) {
                    (store.text, store.background) = (store.background, store.text)
                }
                ColourInput(label: "Background", colour: $store.background)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Large text, 24 px or more").font(.system(size: 24, weight: .semibold))
                Text("Body text at the usual size, the one that has to be read without effort.")
            }
            .foregroundStyle(Color(store.text))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Color(store.background), in: .rect(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator))
            // Truncated, never rounded up: 4.499 must not read as 4.50 and fail.
            Text(String(format: "%.2f : 1", (ratio * 100).rounded(.down) / 100))
                .font(.title.bold().monospacedDigit())
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                row("Large text (AA)", .large, ratio)
                row("Body text (AA)", .aa, ratio)
                row("Body text (AAA)", .aaa, ratio)
            }
            .font(.callout)
        }
        .padding(16)
    }

    private func row(_ title: String, _ level: Contrast.Level, _ ratio: Double) -> some View {
        let passes = ratio >= level.rawValue
        let fixed = passes ? nil : Contrast.fix(store.text, on: store.background, level: level)
        return GridRow {
            Text(title)
            Label(passes ? "Passes" : "Fails", systemImage: passes ? "checkmark.circle.fill" : "xmark.circle")
                .foregroundStyle(passes ? Brand.ink : Brand.red)
            if let fixed {
                Button("Fix text to #\(fixed.hex)") { store.text = fixed }
            } else {
                Text(passes ? "" : "Change the background").foregroundStyle(.secondary)
            }
        }
    }
}

private struct ColourInput: View {
    @Environment(Store.self) private var store
    let label: String
    @Binding var colour: Colour
    @State private var typed = ""

    var body: some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 6).fill(Color(colour)).strokeBorder(.separator).frame(width: 28, height: 28)
            TextField(label, text: $typed)
                .frame(width: 80)
                .font(.body.monospaced())
                .onSubmit {
                    if let new = Colour(hex: typed) { colour = new } else { typed = "#" + colour.hex }
                }
                .accessibilityLabel("\(label) colour")
            Button("Pick \(label)", systemImage: "eyedropper") { store.pick { colour = $0 } }
                .labelStyle(.iconOnly)
        }
        .onAppear { typed = "#" + colour.hex }
        .onChange(of: colour) { typed = "#" + colour.hex }
    }
}
