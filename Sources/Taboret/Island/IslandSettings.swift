import SwiftUI

struct IslandSettings: View {
    private let island = Island.shared

    var body: some View {
        Card(title: "Dynamic Island", symbol: Glyph.island) {
            HStack(spacing: 5) {
                Tile(title: "Off", isOn: !island.isOn) { island.isOn = false }
                Tile(title: "On", isOn: island.isOn) { island.isOn = true }
            }
            HStack(spacing: 5) {
                Text("Opens").font(.callout).frame(width: 50, alignment: .leading)
                Tile(title: "When pointed at", isOn: !island.opensOnClick) { island.opensOnClick = false }
                Tile(title: "With a click", isOn: island.opensOnClick) { island.opensOnClick = true }
            }
            .disabled(!island.isOn)
            .opacity(island.isOn ? 1 : 0.5)
            AppShortcutRow(action: .island, title: "Shortcut to open it")
            Text("A black pill at the top of the screen. With nothing to show, it goes away. It is always solid black and never sees your screen.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        Card(title: "What it shows", symbol: "checklist") {
            part("Music and sound", "The song in Music or Spotify, and any other app that is playing, such as Safari. macOS asks before Taboret can pause a song or show its cover.",
                 Binding(get: { island.showsMusic }, set: { island.showsMusic = $0 }))
            if island.showsMusic, NowPlaying.shared.isRefused || Permissions.shared.isOff(.automation) {
                BlockedNote(text: "macOS is blocking the controls and the cover.", permission: .automation)
            }
            part("Taboret", "The colours you pick and, while the clipboard history is on, what you copy.",
                 Binding(get: { island.showsTaboret }, set: { island.showsTaboret = $0 }))
            part("Claude", "How many Claude Code sessions are working on this Mac, and for how long. Reads their name and state, never the conversations.",
                 Binding(get: { island.showsClaude }, set: { island.showsClaude = $0 }))
            part("Calendar", "Today’s next event with its time, the month and each day’s events, from the Mac’s Calendar. Only reads.",
                 Binding(get: { island.showsCalendar }, set: { island.showsCalendar = $0 }))
            if island.showsCalendar, AgendaStore.shared.isRefused {
                BlockedNote(text: "macOS is blocking the calendar. Taboret needs full access to read it.", permission: .calendars)
            }
        }
        .disabled(!island.isOn)
        .opacity(island.isOn ? 1 : 0.5)
    }

    private func part(_ title: String, _ text: String, _ isOn: Binding<Bool>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            SwitchRow(title: title, isOn: isOn)
            Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.trailing, 50)
        }
        .padding(.vertical, 3)
    }
}
