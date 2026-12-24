import Foundation
import Testing
@testable import TaboretKit

@Suite struct IslandTests {
    private var lisbon: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Lisbon")!
        c.firstWeekday = 2
        return c
    }
    private func at(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }
    private func event(_ start: String, _ end: String, allDay: Bool = false) -> AgendaEvent {
        AgendaEvent(id: start, title: start, start: at(start), end: at(end), isAllDay: allDay, colour: Colour(hex: "FF0000")!)
    }

    @Test func readsMusicNotices() {
        #expect(Track(notice: ["Player State": "Playing", "Name": "Song", "Artist": "Band"]) == Track(title: "Song", artist: "Band", isPlaying: true))
        #expect(Track(notice: ["Player State": "Paused", "Name": "Song"])?.isPlaying == false)
        #expect(Track(notice: ["Player State": "Stopped", "Name": "Song"]) == nil)
        #expect(Track(notice: [:]) == nil)
    }

    @Test func readsPicturesFromScripts() {
        #expect(Track.picture(fromScript: "«data tdtaFFD8e0»\n") == Data([0xFF, 0xD8, 0xE0]))
        for bad in ["", "«data tdta»", "«data tdtaFFD»", "«data tdtaZZ»", "missing value"] { #expect(Track.picture(fromScript: bad) == nil) }
    }

    @Test func readsClaudeSessions() throws {
        func read(_ json: String) -> ClaudeTask? { ClaudeTask(status: Data(json.utf8)) }
        let task = try #require(read(#"{"pid":42,"status":"busy","name":"Taboret","promptedAt":1000000,"statusUpdatedAt":2000000,"other":[1]}"#))
        #expect(task.id == 42 && task.name == "Taboret" && task.since == Date(timeIntervalSince1970: 1000) && !task.isWaiting)
        #expect(read(#"{"pid":42,"status":"waiting","cwd":"/a/site","statusUpdatedAt":2000000}"#)?.name == "site")
        #expect(read(#"{"pid":42,"status":"idle","promptedAt":1}"#) == nil)
        #expect(read(#"{"pid":0,"status":"busy","promptedAt":1}"#) == nil && read("nonsense") == nil)
    }

    @Test func writesElapsedTime() {
        #expect([7, 765, 3729, -5].map { Elapsed.string($0) } == ["0:07", "12:45", "1:02:09", "0:00"])
    }

    @Test func announcesOnlyWhatStartsSoon() {
        let events = [event("2026-12-23T10:00:00Z", "2026-12-23T11:00:00Z"), event("2026-12-23T10:10:00Z", "2026-12-23T11:00:00Z"),
                      event("2026-12-23T00:00:00Z", "2026-12-24T00:00:00Z", allDay: true)]
        #expect(Agenda.soon(events, now: at("2026-12-23T09:50:00Z"))?.start == events[0].start)
        #expect(Agenda.soon(events, now: at("2026-12-23T10:00:00Z"))?.start == events[1].start)
        #expect(Agenda.soon(events, now: at("2026-12-23T09:00:00Z")) == nil)
    }

    @Test func keepsTodaysNextEventInMind() {
        let events = [event("2026-12-23T00:00:00Z", "2026-12-24T00:00:00Z", allDay: true), event("2026-12-23T15:00:00Z", "2026-12-23T16:00:00Z"),
                      event("2026-12-23T09:00:00Z", "2026-12-23T10:00:00Z"), event("2026-12-24T09:00:00Z", "2026-12-24T10:00:00Z")]
        func next(_ now: String) -> Date? { Agenda.next(events, now: at(now), calendar: lisbon)?.start }
        #expect(next("2026-12-23T08:00:00Z") == events[2].start && next("2026-12-23T09:30:00Z") == events[2].start)
        #expect(next("2026-12-23T10:00:00Z") == events[1].start && next("2026-12-23T17:00:00Z") == nil)
    }

    @Test func listsADayIncludingEventsThatCrossMidnight() {
        let events = [event("2026-12-23T22:00:00Z", "2026-12-24T02:00:00Z"), event("2026-12-24T00:00:00Z", "2026-12-25T00:00:00Z", allDay: true),
                      event("2026-12-22T22:00:00Z", "2026-12-23T00:00:00Z")]
        #expect(Agenda.on(at("2026-12-24T12:00:00Z"), events, calendar: lisbon).map(\.id) == ["2026-12-24T00:00:00Z", "2026-12-23T22:00:00Z"])
        #expect(Agenda.on(at("2026-12-23T12:00:00Z"), events, calendar: lisbon).map(\.id) == ["2026-12-23T22:00:00Z"])
    }

    @Test func monthsStartOnTheRightWeekday() {
        // 1 December 2026 is a Tuesday; March has the change to summer time.
        let december = Agenda.month(of: at("2026-12-23T12:00:00Z"), calendar: lisbon)
        #expect(december.count == 35 && december[0] == nil && lisbon.component(.day, from: december[1]!) == 1)
        let march = Agenda.month(of: at("2026-03-10T12:00:00Z"), calendar: lisbon).compactMap { $0 }
        #expect(march.map { lisbon.component(.day, from: $0) } == Array(1...31))
    }
}
