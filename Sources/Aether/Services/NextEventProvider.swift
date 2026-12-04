import EventKit
import Foundation

/// The next calendar event, shared with the clock renderer through a small locked value.
/// Only the start time and title are read, only after the person allows calendar access, and
/// nothing leaves the Mac.
final class CalendarLineBus: @unchecked Sendable {
    static let shared = CalendarLineBus()
    private let lock = NSLock()
    private var value: NextEvent?

    var next: NextEvent? {
        get { lock.lock(); defer { lock.unlock() }; return value }
        set { lock.lock(); value = newValue; lock.unlock() }
    }
}

struct NextEvent: Equatable, Sendable {
    var title: String
    var start: Date
    var isAllDay: Bool

    static let maximumTitleLength = 40

    /// "14:00  Team meeting", "Tomorrow 09:30  Dentist" or "All day  Holiday".
    func line(now: Date, locale: Locale = .autoupdatingCurrent, timeZone: TimeZone = .autoupdatingCurrent) -> String {
        let cleanTitle = String(title.components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maximumTitleLength))
        let name = cleanTitle.isEmpty ? String(localized: "Event") : cleanTitle
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        if isAllDay {
            return calendar.isDate(start, inSameDayAs: now)
                ? String(localized: "All day · \(name)")
                : String(localized: "Tomorrow · \(name)")
        }
        let time = DateFormatter()
        time.locale = locale
        time.timeZone = timeZone
        time.setLocalizedDateFormatFromTemplate("jmm")
        let clock = time.string(from: start)
        return calendar.isDate(start, inSameDayAs: now)
            ? String(localized: "\(clock) · \(name)")
            : String(localized: "Tomorrow \(clock) · \(name)")
    }

    /// The event to show: the next one that hasn't started, today or tomorrow; all-day events
    /// only when nothing timed is left today.
    static func pick(from events: [NextEvent], now: Date, timeZone: TimeZone = .autoupdatingCurrent) -> NextEvent? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard let endOfTomorrow = calendar.date(byAdding: .day, value: 2, to: calendar.startOfDay(for: now)) else { return nil }
        let upcoming = events.filter { $0.start < endOfTomorrow }
        let timed = upcoming.filter { !$0.isAllDay && $0.start >= now }.sorted { $0.start < $1.start }
        if let first = timed.first, calendar.isDate(first.start, inSameDayAs: now) { return first }
        let allDayToday = upcoming.filter { $0.isAllDay && calendar.isDate($0.start, inSameDayAs: now) }
        if let today = allDayToday.first { return today }
        return timed.first ?? upcoming.filter(\.isAllDay).sorted { $0.start < $1.start }.first
    }
}

@MainActor
final class NextEventProvider: ObservableObject {
    static let shared = NextEventProvider()

    enum Access: Equatable { case notAsked, allowed, denied }

    // Set here, not in init: publishing a change while a view creates this object is not allowed.
    @Published private(set) var access: Access = NextEventProvider.currentAccess()
    private let store = EKEventStore()
    private var refreshTimer: Timer?
    private var changeObserver: NSObjectProtocol?

    static func currentAccess() -> Access {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .allowed
        case .notDetermined: .notAsked
        default: .denied
        }
    }

    /// Asks for calendar access (the first time) and starts following the calendar.
    func start() async {
        if access == .notAsked {
            let granted = (try? await store.requestFullAccessToEvents()) ?? false
            access = granted ? .allowed : .denied
        }
        guard access == .allowed else { CalendarLineBus.shared.next = nil; return }
        refresh()
        if refreshTimer == nil {
            refreshTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { _ in
                Task { @MainActor in NextEventProvider.shared.refresh() }
            }
        }
        if changeObserver == nil {
            changeObserver = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { _ in
                Task { @MainActor in NextEventProvider.shared.refresh() }
            }
        }
    }

    /// Stops following the calendar and clears the line.
    func stop() {
        refreshTimer?.invalidate()
        refreshTimer = nil
        if let changeObserver { NotificationCenter.default.removeObserver(changeObserver) }
        changeObserver = nil
        CalendarLineBus.shared.next = nil
    }

    func refresh() {
        guard Self.currentAccess() == .allowed else { CalendarLineBus.shared.next = nil; return }
        let now = Date()
        let calendar = Calendar.current
        guard let end = calendar.date(byAdding: .day, value: 2, to: calendar.startOfDay(for: now)) else { return }
        let predicate = store.predicateForEvents(withStart: calendar.startOfDay(for: now), end: end, calendars: nil)
        let events = store.events(matching: predicate).map {
            NextEvent(title: $0.title ?? "", start: $0.startDate, isAllDay: $0.isAllDay)
        }
        CalendarLineBus.shared.next = NextEvent.pick(from: events, now: now)
    }
}
