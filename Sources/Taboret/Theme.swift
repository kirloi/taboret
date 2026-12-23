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
