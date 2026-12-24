import Foundation

/// What a music app says about its song, in the notice it sends when something changes.
public struct Track: Equatable, Sendable {
    public var title: String
    public var artist: String
    public var isPlaying: Bool

    public init(title: String, artist: String, isPlaying: Bool) {
        self.title = title
        self.artist = artist
        self.isPlaying = isPlaying
    }

    /// Music and Spotify use the same words. Nil when nothing is loaded.
    public init?(notice: [AnyHashable: Any]) {
        guard let state = notice["Player State"] as? String, state != "Stopped",
              let title = notice["Name"] as? String, !title.isEmpty else { return nil }
        self.init(title: title, artist: notice["Artist"] as? String ?? "", isPlaying: state == "Playing")
    }

    /// AppleScript prints a picture as `«data tdtaFFD8…»`.
    public static func picture(fromScript text: String) -> Data? {
        guard let start = text.range(of: "«data "), let end = text.range(of: "»", options: .backwards), start.upperBound < end.lowerBound else { return nil }
        // Four letters say the kind; the rest are the bytes.
        let digits = Array(text[start.upperBound..<end.lowerBound].dropFirst(4).utf8)
        guard !digits.isEmpty, digits.count.isMultiple(of: 2) else { return nil }
        func value(_ c: UInt8) -> UInt8? {
            switch c {
            case 48...57: c - 48
            case 65...70: c - 55
            case 97...102: c - 87
            default: nil
            }
        }
        var data = Data(capacity: digits.count / 2)
        for i in stride(from: 0, to: digits.count, by: 2) {
            guard let high = value(digits[i]), let low = value(digits[i + 1]) else { return nil }
            data.append(high << 4 | low)
        }
        return data
    }
}

/// A Claude Code session that is working, from the status file it keeps on this Mac.
public struct ClaudeTask: Identifiable, Equatable, Sendable {
    /// The process, to check that it is still there.
    public var id: Int32
    public var name: String
    public var since: Date
    /// Stopped until its user answers.
    public var isWaiting: Bool

    /// Nil when the session is idle, or when the file isn't what is expected.
    public init?(status data: Data) {
        struct File: Decodable {
            var pid: Int32
            var status: String?
            var name: String?
            var cwd: String?
            var promptedAt: Double?
            var statusUpdatedAt: Double?
        }
        guard let file = try? JSONDecoder().decode(File.self, from: data), file.pid > 0,
              let status = file.status, ["busy", "shell", "waiting"].contains(status),
              let started = file.promptedAt ?? file.statusUpdatedAt else { return nil }
        id = file.pid
        name = file.name.flatMap { $0.isEmpty ? nil : $0 } ?? file.cwd.map { URL(filePath: $0).lastPathComponent } ?? "Claude"
        since = Date(timeIntervalSince1970: started / 1000)
        isWaiting = status == "waiting"
    }
}

public enum Elapsed {
    /// 0:07, 12:45, 1:02:09
    public static func string(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.isFinite ? seconds : 0))
        let tail = String(format: "%02d", s % 60)
        return s < 3600 ? "\(s / 60):\(tail)" : "\(s / 3600):" + String(format: "%02d", s / 60 % 60) + ":\(tail)"
    }
}

public struct AgendaEvent: Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var start: Date
    public var end: Date
    public var isAllDay: Bool
    public var colour: Colour

    public init(id: String, title: String, start: Date, end: Date, isAllDay: Bool, colour: Colour) {
        self.id = id
        self.title = title
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
        self.colour = colour
    }
}

public enum Agenda {
    /// The next event worth announcing: one that starts within `minutes`.
    public static func soon(_ events: [AgendaEvent], now: Date, minutes: Double = 15) -> AgendaEvent? {
        events.filter { !$0.isAllDay && $0.start > now && $0.start.timeIntervalSince(now) <= minutes * 60 }.min { $0.start < $1.start }
    }

    /// Today's event to have in mind: the one going on, or else the next.
    public static func next(_ events: [AgendaEvent], now: Date, calendar: Calendar) -> AgendaEvent? {
        on(now, events, calendar: calendar).first { !$0.isAllDay && $0.end > now }
    }

    /// Those that touch a day, all-day ones first.
    public static func on(_ day: Date, _ events: [AgendaEvent], calendar: Calendar) -> [AgendaEvent] {
        guard let span = calendar.dateInterval(of: .day, for: day) else { return [] }
        return events.filter { $0.start < span.end && ($0.end > span.start || $0.start >= span.start) }
            .sorted { ($0.isAllDay ? 0 : 1, $0.start) < ($1.isAllDay ? 0 : 1, $1.start) }
    }

    /// The month in weeks, from the calendar's first weekday. Nil before the 1st and after the last day.
    public static func month(of date: Date, calendar: Calendar) -> [Date?] {
        guard let span = calendar.dateInterval(of: .month, for: date), let count = calendar.range(of: .day, in: .month, for: date)?.count else { return [] }
        let before = (calendar.component(.weekday, from: span.start) - calendar.firstWeekday + 7) % 7
        var days: [Date?] = Array(repeating: nil, count: before)
        days += (0..<count).map { calendar.date(byAdding: .day, value: $0, to: span.start) }
        return days + Array(repeating: nil, count: (7 - days.count % 7) % 7)
    }
}
