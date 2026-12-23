import SwiftUI

/// Shekel's look: white cards on light grey, one red for headings, ink for what is selected.
enum Brand {
    static let page = adaptive(light: 0xF2F2F5, dark: 0x161617)
    static let card = adaptive(light: 0xFFFFFF, dark: 0x242426)
    static let tile = adaptive(light: 0xF2F2F5, dark: 0x343437)
    static let tileHover = adaptive(light: 0xE5E5EA, dark: 0x444448)
    static let ink = adaptive(light: 0x1D1D1F, dark: 0xF5F5F7)
    static let onInk = adaptive(light: 0xFFFFFF, dark: 0x1D1D1F)
    static let red = adaptive(light: 0xE62B21, dark: 0xFF453A)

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
            Label(title, systemImage: symbol)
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

/// A round icon that opens a menu.
struct IconMenu<Items: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder let items: Items

    var body: some View {
        Menu { items } label: {
            Image(systemName: symbol).font(.system(size: 15)).frame(width: 34, height: 34).contentShape(.circle)
        }
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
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
