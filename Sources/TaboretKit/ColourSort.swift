/// How a palette is shown. The saved order is never changed.
public enum ColourSort: String, CaseIterable, Sendable {
    case manual, hue, lightness, name

    public var title: String {
        switch self {
        case .manual: "My order"
        case .hue: "Hue"
        case .lightness: "Light to dark"
        case .name: "Name"
        }
    }

    public func apply(_ swatches: [Swatch]) -> [Swatch] {
        switch self {
        case .manual: swatches
        // Greys have no hue: they go last, instead of mixing in with the reds.
        case .hue: swatches.sorted { key($0.colour) < key($1.colour) }
        case .lightness: swatches.sorted { $0.colour.oklch.lightness > $1.colour.oklch.lightness }
        case .name: swatches.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
    }

    private func key(_ colour: Colour) -> Double {
        let ok = colour.oklch
        return ok.chroma < 0.02 ? 1000 - ok.lightness : ok.hue
    }
}
