import SwiftUI

struct IslandSettings: View {
    @Bindable private var island = Island.shared

    var body: some View {
        Card(title: "Dynamic Island", symbol: Glyph.island) {
            OffOn(isOn: $island.isOn)
            HStack(spacing: 5) {
                Text("Opens").font(.callout).frame(width: 50, alignment: .leading)
                Tile(title: "When pointed at", isOn: !island.opensOnClick) { island.opensOnClick = false }
                Tile(title: "With a click", isOn: island.opensOnClick) { island.opensOnClick = true }
            }
            .disabled(!island.isOn)
            .opacity(island.isOn ? 1 : 0.5)
            AppShortcutRow(action: .island, title: "Shortcut to open it")
            Text("A black pill at the top of the screen. With nothing to show, or over a full screen app, it goes away. It is always solid black and never sees your screen.")
                .explains(.callout)
        }
        Card(title: "What it shows", symbol: "checklist") {
            part("Music and sound", "The song in Music or Spotify, and any other app that is playing, such as Safari. macOS asks before Taboret can pause a song or show its cover.", $island.showsMusic)
            if island.showsMusic, NowPlaying.shared.isRefused || Permissions.shared.isOff(.automation) {
                BlockedNote(text: "macOS is blocking the controls and the cover.", permission: .automation)
            }
            part("Taboret", "The colours you pick and, while the clipboard history is on, what you copy.", $island.showsTaboret)
            part("Claude", "How many Claude Code sessions are working on this Mac, and for how long. Reads their name and state, never the conversations.", $island.showsClaude)
            part("Calendar", "Today’s next event with its time, the month and each day’s events, from the Mac’s Calendar. Only reads.", $island.showsCalendar)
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
            Text(text).explains().padding(.trailing, 50)
        }
        .padding(.vertical, 3)
    }
}
