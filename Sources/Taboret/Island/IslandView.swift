import SwiftUI
import TaboretKit

/// White on black whatever the Mac's appearance, as the camera's housing would be.
///
/// It opens like a drop: height leads, width follows, and both swing a little past their size.
/// What is inside comes in later, small and out of focus. Closing is quicker and never swings.
struct IslandView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let island = Island.shared
    @State private var width: CGFloat = 0
    @State private var height: CGFloat = 0
    @State private var closedSize = CGSize.zero
    @State private var openSize = CGSize.zero
    /// The open side stays a moment after closing, to fade out.
    @State private var holdsOpen = false
    /// Whether the open side has come in.
    @State private var isIn = false

    var body: some View {
        ZStack(alignment: .top) {
            ClosedIsland()
                .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
                    let isFirst = closedSize == .zero
                    closedSize = size
                    if !island.isOpen { fit(size, isFirst ? nil : .spring(duration: 0.5, bounce: 0), isFirst ? nil : .spring(duration: 0.5, bounce: 0)) }
                }
                .blur(radius: island.isOpen ? 6 : 0)
                .opacity(island.isOpen ? 0 : 1)
                .animation(island.isOpen ? .easeIn(duration: 0.14) : .easeOut(duration: 0.22).delay(0.12), value: island.isOpen)
                .accessibilityHidden(island.isOpen)
            if holdsOpen {
                OpenIsland()
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
                        openSize = size
                        if island.isOpen { grow(size) }
                    }
                    .scaleEffect(isIn || reduceMotion ? 1 : 0.86, anchor: .top)
                    .blur(radius: isIn || reduceMotion ? 0 : 12)
                    .opacity(isIn ? 1 : 0)
                    .allowsHitTesting(island.isOpen)
            }
        }
        .frame(width: width, height: height, alignment: .top)
        .background(.black)
        .clipShape(IslandShape(isBesideCamera: Island.notch > 0))
        .overlay { IslandShape(isBesideCamera: Island.notch > 0).stroke(.white.opacity(isIn ? 0.12 : 0)) }
        .contentShape(IslandShape(isBesideCamera: Island.notch > 0))
        .onTapGesture { island.open() }
        // Beside a camera it grows from the very top; without one it floats inside the menu bar.
        .padding(.top, Island.notch > 0 ? 0 : 3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(.white)
        .onChange(of: island.isOpen, initial: true) { island.isOpen ? open() : close() }
    }

    private func open() {
        holdsOpen = true
        // Reopened while still closing, its size is already known and won't be told again.
        if openSize != .zero { grow(openSize) }
        // Late, so the shape has a head start on what it holds.
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .timingCurve(0.22, 1, 0.36, 1, duration: 0.5).delay(0.13)) { isIn = true }
    }

    private func close() {
        guard holdsOpen else { return }
        withAnimation(.easeIn(duration: 0.14)) { isIn = false }
        fit(closedSize, .spring(duration: 0.30, bounce: 0), .spring(duration: 0.26, bounce: 0))
        Task {
            try? await Task.sleep(for: .milliseconds(320))
            if !island.isOpen { holdsOpen = false; openSize = .zero }
        }
    }

    private func grow(_ size: CGSize) {
        // Beside a camera the closed pill can be the wider one, and opening never narrows it.
        let size = CGSize(width: max(size.width, closedSize.width), height: size.height)
        // Room for the swing, or the window would cut it.
        fit(size, .spring(duration: 0.44, bounce: 0.26), .spring(duration: 0.38, bounce: 0.22), room: 24)
    }

    /// Each side has a spring of its own.
    private func fit(_ size: CGSize, _ across: Animation?, _ down: Animation?, room: CGFloat = 0) {
        island.makeRoom(for: CGSize(width: size.width + room, height: size.height + (Island.notch > 0 ? 0 : 3) + room))
        withAnimation(reduceMotion ? nil : across) { width = size.width }
        withAnimation(reduceMotion ? nil : down) { height = size.height }
    }
}

/// A pill while it is low and a rounded card when tall, at every height between the two.
private struct IslandShape: Shape {
    let isBesideCamera: Bool

    func path(in rect: CGRect) -> Path {
        let radius = max(0, min(26, rect.height / 2, rect.width / 2)), top = isBesideCamera ? 0 : radius
        return Path(roundedRect: rect, cornerRadii: .init(topLeading: top, bottomLeading: radius, bottomTrailing: radius, topTrailing: top), style: .continuous)
    }
}

// MARK: Closed

/// First the calendar, which never leaves while it is on, then sound, then Claude.
private struct ClosedIsland: View {
    private let island = Island.shared
    private let playing = NowPlaying.shared
    private let claude = ClaudeWatch.shared

    var body: some View {
        // The time to an event changes by itself, so this is drawn again twice a minute.
        TimelineView(.periodic(from: .now, by: 30)) { time in
            BesideCamera(gap: Island.notch) {
                HStack(spacing: 8) { if island.showsCalendar { agenda(time.date) } else { first } }
                HStack(spacing: 8) { if island.showsCalendar { first }; second }
            }
            .font(.system(size: 12, weight: .medium))
            .lineLimit(1)
            .padding(.horizontal, 10)
            .frame(height: Island.notch > 0 ? Island.barHeight : Island.barHeight - 6)
            .fixedSize()
        }
    }

    /// What has just happened takes the place of what goes on, but never the calendar's.
    @ViewBuilder private var first: some View {
        if let flash = island.flash { flashing(flash) } else { sound }
    }

    @ViewBuilder private var second: some View {
        if island.flash == nil, let longest = claude.tasks.first {
            HStack(spacing: 5) {
                ClaudeMark(isWaiting: claude.tasks.contains(where: \.isWaiting))
                if claude.tasks.count > 1 { Text("\(claude.tasks.count)") }
                Running(since: longest.since)
            }
        }
    }

    @ViewBuilder private func flashing(_ flash: Island.Flash) -> some View {
        switch flash {
        case .colour(let colour, let text):
            Circle().fill(Color(colour)).strokeBorder(.white.opacity(0.3)).frame(width: 14, height: 14)
            Text(text).font(.system(size: 12, weight: .medium, design: .monospaced)).frame(maxWidth: 200)
        case .clip(let text, let symbol):
            Image(systemName: symbol)
            Text(text).frame(maxWidth: 200)
        }
    }

    /// The event about to start, or today's next, or just the day.
    @ViewBuilder private func agenda(_ now: Date) -> some View {
        let events = AgendaStore.shared.events
        if let soon = Agenda.soon(events, now: now) {
            Circle().fill(Color(soon.colour)).frame(width: 8, height: 8)
            Text(soon.title).frame(maxWidth: 160)
            Text("in \(max(1, Int((soon.start.timeIntervalSince(now) / 60).rounded(.up)))) min").monospacedDigit().foregroundStyle(.secondary)
        } else if let next = Agenda.next(events, now: now, calendar: .current) {
            Circle().fill(Color(next.colour)).frame(width: 8, height: 8)
            Text(next.start.formatted(date: .omitted, time: .shortened)).monospacedDigit().foregroundStyle(.secondary)
            Text(next.title).frame(maxWidth: 160)
        } else {
            Text(now.formatted(.dateTime.weekday(.abbreviated).day()))
        }
    }

    /// Beside the calendar there is only room for who is playing.
    @ViewBuilder private var sound: some View {
        if let track = playing.track {
            Cover(size: 18)
            Text(track.title).frame(maxWidth: island.showsCalendar ? 110 : 160)
            SoundMark(isPlaying: track.isPlaying)
        } else if let other = playing.others.first {
            if let icon = other.icon { Image(nsImage: icon).resizable().frame(width: 18, height: 18).accessibilityLabel(other.name) }
            if !island.showsCalendar { Text(other.name) }
            SoundMark(isPlaying: other.isPlaying)
        }
    }
}

/// Two groups in a row. Where the screen has a camera both get the same width, so that the
/// gap between them falls on it.
private struct BesideCamera: Layout {
    let gap: CGFloat

    private func widths(_ subviews: Subviews) -> [CGFloat] {
        let own = subviews.map { $0.sizeThatFits(.unspecified).width }
        return gap > 0 ? own.map { _ in own.max() ?? 0 } : own
    }
    private func space(_ widths: [CGFloat]) -> CGFloat { gap > 0 ? gap + 16 : widths.contains(0) ? 0 : 10 }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let widths = widths(subviews)
        return CGSize(width: widths.reduce(0, +) + space(widths), height: subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: .unspecified)
        subviews[1].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: .unspecified)
    }
}

private struct SoundMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isPlaying: Bool

    var body: some View {
        Group {
            if isPlaying {
                // Drawn three times a second. The symbol's own animation draws sixty, for as long as the music lasts.
                TimelineView(.periodic(from: .now, by: reduceMotion ? 3600 : 0.3)) { time in
                    let step = Int((time.date.timeIntervalSinceReferenceDate / 0.3).rounded()) % 5
                    Image(systemName: "waveform", variableValue: reduceMotion ? 1 : Double(step + 1) / 5)
                        // Or the symbol fades from step to step by itself, at sixty again.
                        .transaction { $0.disablesAnimations = true; $0.animation = nil }
                }
            } else {
                Image(systemName: "pause.fill")
            }
        }
        .foregroundStyle(.secondary)
        .accessibilityLabel(isPlaying ? "Playing" : "Quiet")
    }
}

/// Counts up by itself.
private struct Running: View {
    let since: Date

    var body: some View {
        TimelineView(.periodic(from: since, by: 1)) { time in
            Text(Elapsed.string(time.date.timeIntervalSince(since))).monospacedDigit().foregroundStyle(.secondary)
        }
    }
}

private struct ClaudeMark: View {
    let isWaiting: Bool

    var body: some View {
        Image(systemName: isWaiting ? "exclamationmark.bubble.fill" : "sparkle")
            .foregroundStyle(isWaiting ? Color(Colour(hex: "FF453A")!) : Color(Colour(hex: "D97757")!))
            .accessibilityLabel(isWaiting ? "Claude is waiting for you" : "Claude is working")
    }
}

/// The song's cover, or its player's icon.
private struct Cover: View {
    let size: CGFloat

    var body: some View {
        let playing = NowPlaying.shared
        Group {
            if let cover = playing.cover {
                Image(nsImage: cover).resizable().scaledToFill()
            } else if let id = playing.player?.rawValue, let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: app.path)).resizable()
            } else {
                Image(systemName: "music.note")
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: size * 0.2))
        .accessibilityHidden(true)
    }
}

// MARK: Open

private struct OpenIsland: View {
    @Environment(Store.self) private var store
    private let island = Island.shared
    private let playing = NowPlaying.shared
    private let claude = ClaudeWatch.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if Island.notch > 0 { Color.clear.frame(height: Island.barHeight - 14) }
            if island.showsCalendar { MonthView() }
            if let track = playing.track { music(track) }
            ForEach(playing.others.prefix(3)) { sound($0) }
            if !claude.tasks.isEmpty { tasks }
            if island.showsTaboret { taboret }
        }
        .padding(16)
        .frame(width: Island.openWidth)
    }

    private func music(_ track: Track) -> some View {
        HStack(spacing: 12) {
            Cover(size: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Text(track.artist).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            if !Permissions.shared.isOff(.automation) {
                IslandButton(title: "Previous", symbol: "backward.fill") { playing.send(.previous) }
                IslandButton(title: track.isPlaying ? "Pause" : "Play", symbol: track.isPlaying ? "pause.fill" : "play.fill", size: 20) { playing.send(.playPause) }
                IslandButton(title: "Next", symbol: "forward.fill") { playing.send(.next) }
            }
        }
    }

    private func sound(_ other: SoundStore.App) -> some View {
        HStack(spacing: 12) {
            if let icon = other.icon { Image(nsImage: icon).resizable().frame(width: 36, height: 36).accessibilityHidden(true) }
            VStack(alignment: .leading, spacing: 2) {
                Text(other.name).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                Text(other.isPlaying ? "Playing sound" : "Quiet").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            SoundMark(isPlaying: other.isPlaying)
            // One key for whichever app played last, so only beside the first.
            if Accessibility.shared.isGranted, other.id == playing.others.first?.id, playing.track?.isPlaying != true {
                IslandButton(title: other.isPlaying ? "Pause" : "Play", symbol: other.isPlaying ? "pause.fill" : "play.fill", size: 20) { playing.pressPlayKey() }
            }
        }
    }

    private var tasks: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(claude.tasks.prefix(5)) { task in
                HStack(spacing: 8) {
                    ClaudeMark(isWaiting: task.isWaiting)
                    Text(task.name).lineLimit(1)
                    Spacer(minLength: 8)
                    if task.isWaiting { Text("needs you").foregroundStyle(.secondary) }
                    Running(since: task.since)
                }
            }
            if claude.tasks.count > 5 { Text("and \(claude.tasks.count - 5) more").foregroundStyle(.secondary) }
        }
        .font(.system(size: 12))
        .padding(10)
        .background(.white.opacity(0.08), in: .rect(cornerRadius: 12))
    }

    private var taboret: some View {
        HStack(spacing: 4) {
            IslandButton(title: "Pick a colour", symbol: "eyedropper") {
                island.close()
                store.pick()
            }
            ForEach(Array(store.library.history.prefix(8)), id: \.self) { colour in
                Button { store.copy(colour) } label: {
                    Circle().fill(Color(colour)).strokeBorder(.white.opacity(0.25)).frame(width: 20, height: 20).padding(3).contentShape(.circle)
                }
                .buttonStyle(.plain)
                .help("Copy #\(colour.hex)")
                .accessibilityLabel("Copy #\(colour.hex)")
            }
            Spacer(minLength: 0)
            IslandButton(title: "Clipboard", symbol: "list.clipboard") {
                island.close()
                store.summonClipboard()
            }
            IslandButton(title: "Open Taboret", symbol: "macwindow") {
                island.close()
                Windows.showCabinet()
            }
        }
    }
}

private struct IslandButton: View {
    let title: String
    let symbol: String
    var size: CGFloat = 15
    let action: () -> Void
    @State private var hovers = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size)).frame(width: 32, height: 32)
                .background(.white.opacity(hovers ? 0.18 : 0), in: .circle).contentShape(.circle)
        }
        .buttonStyle(.plain)
        .onHover { hovers = $0 }
        .help(title)
        .accessibilityLabel(title)
    }
}

/// The month, and what the chosen day holds.
private struct MonthView: View {
    private let agenda = AgendaStore.shared
    private let calendar = Calendar.current

    var body: some View {
        if agenda.isRefused {
            Text("Allow Taboret in System Settings, Privacy & Security, Calendars, to see your events here.")
                .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        } else {
            HStack(alignment: .top, spacing: 16) {
                month.frame(width: 196)
                day.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var month: some View {
        VStack(spacing: 4) {
            HStack(spacing: 0) {
                Button { agenda.showToday() } label: {
                    Text(agenda.month.formatted(.dateTime.month(.wide).year())).font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(.plain)
                .help("Back to today")
                Spacer()
                arrow("Previous month", "chevron.left", -1)
                arrow("Next month", "chevron.right", 1)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(28), spacing: 0), count: 7), spacing: 1) {
                let first = calendar.firstWeekday - 1
                ForEach(0..<7, id: \.self) { i in
                    Text(calendar.veryShortStandaloneWeekdaySymbols[(first + i) % 7]).font(.system(size: 9)).foregroundStyle(.secondary)
                }
                ForEach(Array(Agenda.month(of: agenda.month, calendar: calendar).enumerated()), id: \.offset) { _, date in
                    if let date { cell(date) } else { Color.clear.frame(height: 24) }
                }
            }
        }
    }

    private func arrow(_ title: String, _ symbol: String, _ step: Int) -> some View {
        Button { agenda.move(months: step) } label: {
            Image(systemName: symbol).font(.system(size: 10, weight: .semibold)).frame(width: 24, height: 20).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private func cell(_ date: Date) -> some View {
        let isToday = calendar.isDateInToday(date), isChosen = calendar.isDate(date, inSameDayAs: agenda.day)
        let events = Agenda.on(date, agenda.events, calendar: calendar)
        return Button { agenda.day = date } label: {
            VStack(spacing: 1) {
                Text("\(calendar.component(.day, from: date))")
                    .font(.system(size: 11, weight: isToday ? .bold : .regular))
                    .foregroundStyle(isToday ? Color(Colour(hex: "FF453A")!) : .white)
                HStack(spacing: 2) {
                    ForEach(events.prefix(3)) { Circle().fill(Color($0.colour)).frame(width: 3, height: 3) }
                }
                .frame(height: 3)
            }
            .frame(width: 26, height: 24)
            .background(.white.opacity(isChosen ? 0.2 : 0), in: .rect(cornerRadius: 7))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
        .accessibilityValue(events.isEmpty ? "" : "\(events.count) events")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    /// The day by the hour. A full today leaves out what is over.
    private var day: some View {
        let isToday = calendar.isDateInToday(agenda.day), now = Date(), all = Agenda.on(agenda.day, agenda.events, calendar: calendar)
        let events = isToday && all.count > 6 ? all.filter { $0.end > now } : all
        let next = isToday ? Agenda.next(events, now: now, calendar: calendar) : nil
        return VStack(alignment: .leading, spacing: 6) {
            Text(isToday ? "Today" : agenda.day.formatted(.dateTime.weekday(.wide).day()))
                .font(.system(size: 12, weight: .semibold)).frame(height: 20)
            if events.isEmpty { Text("Nothing").font(.system(size: 12)).foregroundStyle(.secondary) }
            ForEach(events.prefix(6)) { event in
                HStack(spacing: 7) {
                    Text(event.isAllDay ? "All day" : event.start.formatted(date: .omitted, time: .shortened))
                        .font(.system(size: 11)).monospacedDigit().foregroundStyle(.secondary).frame(width: 42, alignment: .leading)
                    Capsule().fill(Color(event.colour)).frame(width: 3, height: 16)
                    Text(event.title).font(.system(size: 12, weight: event == next ? .bold : .regular)).lineLimit(1)
                }
                .opacity(isToday && event.end <= now ? 0.45 : 1)
                .help(event.isAllDay ? event.title : "\(event.title), until \(event.end.formatted(date: .omitted, time: .shortened))")
            }
            if events.count > 6 { Text("and \(events.count - 6) more").font(.system(size: 10)).foregroundStyle(.secondary) }
        }
    }
}
