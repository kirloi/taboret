import SwiftUI

/// What a drawer shows before its tool is turned on: a poster for it.
struct Welcome: View {
    let symbol: String, title: String, text: String, action: String
    let start: () -> Void

    var body: some View {
        Hero(scheme: .dark, height: DrawerView.contentHeight) { Brand.solidRed } content: {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: symbol).font(.system(size: 64, weight: .light)).accessibilityHidden(true)
                Spacer()
                Text(title).font(.system(size: 40, weight: .bold)).tracking(-0.8).fixedSize(horizontal: false, vertical: true)
                Text(text).font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
                Button(action: start) {
                    Text(action).font(.body.bold()).foregroundStyle(Brand.solidRed)
                        .padding(.horizontal, 16).frame(height: 36).background(.white, in: .rect(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
            .foregroundStyle(.white)
            .padding(.top, 16)
            .padding(.bottom, 18)
        }
    }
}

/// Says that Accessibility is still missing, and opens the right page.
struct AccessNote: View {
    var body: some View {
        BlockedNote(text: "Allow Taboret in System Settings, Privacy & Security, Accessibility. If it is on there and this stays, remove it from that list with − and add it again.", permission: .accessibility)
            .onAppear { Accessibility.shared.wait() }
    }
}

/// Says what macOS is blocking, or was turned off here, with a way to the page that allows it.
struct BlockedNote: View {
    let text: String
    let permission: Permission

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if Permissions.shared.isOff(permission) {
                Text("\(permission.rawValue) is turned off in Taboret’s settings.").fixedSize(horizontal: false, vertical: true)
                Button("Turn On") { Permissions.shared.turnOn(permission) }
            } else {
                Text(text).fixedSize(horizontal: false, vertical: true)
                Button("Open \(permission.rawValue) Settings") { permission.open() }
            }
        }
        .noteBox()
    }
}

/// Two apps doing one job fight over it, and the result looks like a bug in both.
struct RivalNote: View {
    let names: [String]
    let job: String

    var body: some View {
        if !names.isEmpty {
            Text("\(names.formatted(.list(type: .and))) may be handling \(job) too. Turn that off there, or quit it, before trying this one.")
                .fixedSize(horizontal: false, vertical: true)
                .noteBox()
        }
    }
}

struct SwitchRow: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) { Text(title).font(.callout).frame(maxWidth: .infinity, alignment: .leading) }
            .toggleStyle(.switch)
            .controlSize(.mini)
            .tint(Brand.red)
    }
}

/// An app's icon and name.
struct AppLabel: View {
    let id: String

    static func name(_ id: String) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)?.deletingPathExtension().lastPathComponent ?? id
    }

    var body: some View {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 22, height: 22)
                .accessibilityHidden(true)
        }
        Text(Self.name(id)).lineLimit(1)
    }
}

/// The two tiles that turn a tool off and on.
struct OffOn: View {
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 5) {
            Tile(title: "Off", isOn: !isOn) { isOn = false }
            Tile(title: "On", isOn: isOn) { isOn = true }
        }
    }
}

extension [GridItem] {
    /// Columns that share the width.
    static func equal(_ count: Int, spacing: CGFloat = 5) -> Self { Array(repeating: GridItem(.flexible(), spacing: spacing), count: count) }
}

extension View {
    /// Quiet text that explains, on as many lines as it takes.
    func explains(_ font: Font = .caption) -> some View {
        self.font(font).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }

    func noteBox() -> some View {
        font(.caption).frame(maxWidth: .infinity, alignment: .leading).padding(10)
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Brand.red.opacity(0.7)))
    }

    /// A text field in the cabinet's look.
    func fieldBox(height: CGFloat = 28) -> some View {
        textFieldStyle(.plain).padding(.horizontal, 8).frame(height: height)
            .background(Brand.tile, in: .rect(cornerRadius: 7))
    }
}
