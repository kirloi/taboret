import AppKit
import EventKit
import Observation
import TaboretKit

/// The events in the Mac's own Calendar, with every account it has. Only read, never changed.
@MainActor @Observable
final class AgendaStore {
    static let shared = AgendaStore()

    private(set) var events: [AgendaEvent] = []
    private(set) var isRefused = false
    /// The month in view.
    var month = Date() { didSet { load() } }
    var day = Date()

    @ObservationIgnored private lazy var store = EKEventStore()
    private var observer: NSObjectProtocol?
    private var midnight: NSObjectProtocol?

    func start() {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { _ in
            MainActor.assumeIsolated { AgendaStore.shared.load() }
        }
        midnight = NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { AgendaStore.shared.showToday() }
        }
        ask()
    }

    func ask() {
        Task {
            let granted = (try? await store.requestFullAccessToEvents()) ?? false
            isRefused = !granted
            load()
        }
    }

    func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        if let midnight { NotificationCenter.default.removeObserver(midnight) }
        midnight = nil
        events = []
    }

    func showToday() {
        month = Date()
        day = Date()
    }

    func move(months: Int) {
        guard let start = Calendar.current.dateInterval(of: .month, for: month)?.start,
              let next = Calendar.current.date(byAdding: .month, value: months, to: start) else { return }
        month = next
        day = Calendar.current.isDate(next, equalTo: Date(), toGranularity: .month) ? Date() : next
    }

    func load() {
        guard observer != nil, EKEventStore.authorizationStatus(for: .event) == .fullAccess,
              let span = Calendar.current.dateInterval(of: .month, for: month),
              let tomorrow = Calendar.current.date(byAdding: .day, value: 2, to: Date()) else { return events = [] }
        var found = fetch(span.start, span.end)
        // Today's are always needed, for the notice, whatever month is in view.
        let known = Set(found.map(\.id))
        found += fetch(Calendar.current.startOfDay(for: Date()), tomorrow).filter { !known.contains($0.id) }
        events = found
    }

    private func fetch(_ start: Date, _ end: Date) -> [AgendaEvent] {
        store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil)).map { event in
            let c = event.calendar.color.usingColorSpace(.sRGB)
            // Every time an event repeats has the same identifier; the date tells them apart.
            return AgendaEvent(id: "\(event.calendarItemIdentifier)-\(event.startDate.timeIntervalSince1970)", title: event.title ?? "",
                               start: event.startDate, end: event.endDate, isAllDay: event.isAllDay,
                               colour: c.map { Colour(red: $0.redComponent, green: $0.greenComponent, blue: $0.blueComponent) } ?? Colour(red: 0.5, green: 0.5, blue: 0.5))
        }
    }
}
