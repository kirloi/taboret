import SwiftUI

/// Shekel's look: white cards on light grey, one red for headings, ink for what is selected.
enum Brand {
    static let page = adaptive(light: 0xF2F2F5, dark: 0x161617)
    static let card = adaptive(light: 0xFFFFFF, dark: 0x242426)
    static let tile = adaptive(light: 0xF2F2F5, dark: 0x343437)
    static let tileHover = adaptive(light: 0xE5E5EA, dark: 0x444448)
    /// Behind the large type of a drawer with no colour of its own. Apart from the page, or the drawer seems cut.
    static let hero = adaptive(light: 0xE3E3E8, dark: 0x343437)
    static let ink = adaptive(light: 0x1D1D1F, dark: 0xF5F5F7)
    static let onInk = adaptive(light: 0xFFFFFF, dark: 0x1D1D1F)
    static let red = adaptive(light: 0xE62B21, dark: 0xFF453A)
    /// Dark enough for white text on it, in both appearances.
    static let solidRed = adaptive(light: 0xE0271D, dark: 0xE0271D)

    private static func adaptive(light: Int, dark: Int) -> Color {
        func color(_ hex: Int) -> NSColor {
            NSColor(srgbRed: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255,
                    blue: Double(hex & 255) / 255, alpha: 1)
        }
        return Color(nsColor: NSColor(name: nil) {
            $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? color(dark) : color(light)
        })
    }
}

/// A white drawer under a red heading.
struct Card<Content: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label { Text(title) } icon: { Glyph(name: symbol) }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Brand.red)
                .accessibilityAddTraits(.isHeader)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Brand.card, in: .rect(cornerRadius: 14))
    }
}

/// One of a few options in view; the chosen one is solid ink.
struct Tile: View {
    let title: String
    var symbol: String?
    let isOn: Bool
    let action: () -> Void
    @State private var hovers = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol) }
                Text(title).lineLimit(1)
            }
            .font(.callout.weight(isOn ? .semibold : .regular))
            .foregroundStyle(isOn ? Brand.onInk : Brand.ink)
            .frame(maxWidth: .infinity, minHeight: 30)
            .background(isOn ? Brand.ink : hovers ? Brand.tileHover : Brand.tile, in: .rect(cornerRadius: 8))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovers = $0 }
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Every button with words: a grey tile, so it never reads as a label. Red when it takes something away.
struct TileButton: ButtonStyle {
    /// Over a grey tile, a grey button would vanish: there it takes the card's colour.
    var isOnTile = false

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, isOnTile: isOnTile) }

    private struct Face: View {
        let configuration: Configuration
        let isOnTile: Bool
        @Environment(\.isEnabled) private var isEnabled
        @State private var hovers = false

        var body: some View {
            configuration.label
                .font(.callout.weight(.medium))
                .lineLimit(1)
                .foregroundStyle(configuration.role == .destructive ? Brand.red : Brand.ink)
                .padding(.horizontal, 10)
                .frame(minHeight: 24)
                .background(configuration.isPressed || hovers ? Brand.tileHover : isOnTile ? Brand.card : Brand.tile, in: .rect(cornerRadius: 7))
                .contentShape(.rect)
                .opacity(isEnabled ? 1 : 0.4)
                .onHover { hovers = $0 && isEnabled }
        }
    }
}

/// A system symbol, or the one Taboret draws itself.
struct Glyph: View {
    static let island = "taboret.island"
    let name: String

    var body: some View {
        if name == Self.island {
            // From design/Taboret.sketch, with a line as heavy as the symbols beside it.
            Capsule().strokeBorder(lineWidth: 1.3)
                .overlay(alignment: .trailing) { Circle().strokeBorder(lineWidth: 1.1).frame(width: 3.6, height: 3.6).padding(.trailing, 2.2) }
                .frame(width: 21, height: 8)
        } else {
            Image(systemName: name)
        }
    }
}

/// Turns a tool that works in the background on or off: white on red while it is on, dimmed while it isn't.
struct SwitchIcon: View {
    let title: String
    let symbol: String
    let page: SettingsPage
    @Binding var isOn: Bool
    @State private var hovers = false

    var body: some View {
        Button { isOn.toggle() } label: {
            Glyph(name: symbol)
                .font(.system(size: 14))
                .foregroundStyle(isOn ? .white : hovers ? Brand.ink : .secondary)
                .frame(width: 28, height: 28)
                .background(isOn ? Brand.solidRed : hovers ? Brand.tileHover : .clear, in: .rect(cornerRadius: 7))
                // The same room as the round buttons beside it, so all are equally apart.
                .frame(width: 34, height: 34)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovers = $0 }
        .contextMenu { Button("\(title) Settings…") { Windows.showSettings(page) } }
        .help("\(title): \(isOn ? "on" : "off"). Right-click for its settings.")
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "On" : "Off")
    }
}

/// A round icon button with a grey disc on hover.
struct IconButton: View {
    let title: String
    let symbol: String
    var isOn = false
    var size: CGFloat = 28
    let action: () -> Void
    @State private var hovers = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.52))
                .foregroundStyle(isOn ? Brand.onInk : Brand.ink)
                .frame(width: size + 6, height: size + 6)
                .background(isOn ? Brand.ink : hovers ? Brand.tileHover : .clear, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .onHover { hovers = $0 }
        .help(title)
        .accessibilityLabel(title)
    }
}

enum MenuBarIcon: String, CaseIterable {
    case colour = "Colour", mono = "Black and white"

    /// Nil under `swift run`, which has no bundle to find it in.
    var image: NSImage? {
        guard let url = Bundle.main.url(forResource: self == .colour ? "menubar" : "menubar-mono", withExtension: "svg"),
              let image = NSImage(contentsOf: url) else { return nil }
        // A template: macOS paints it black or white to suit the menu bar.
        image.isTemplate = self == .mono
        return image
    }
}

enum Appearance: String, CaseIterable {
    case system, light, dark

    var title: String { self == .system ? "Same as the Mac" : rawValue.capitalized }

    @MainActor func apply() {
        NSApp.appearance = switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}
