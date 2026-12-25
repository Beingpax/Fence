import Foundation

enum BlockSchedule: Codable, Equatable, Sendable {
    case always
    case windows([ScheduleWindow])
    case timer(minutes: Int)
    case place(Place)

    var isTimer: Bool { if case .timer = self { true } else { false } }
    var place: Place? { if case .place(let place) = self { place } else { nil } }
}

struct Place: Codable, Equatable, Sendable {
    /// iOS can't reliably tell you've arrived anywhere smaller than this.
    static let radii: ClosedRange<Double> = 100...1000

    var name = ""
    var latitude: Double
    var longitude: Double
    var radius = 200.0

    var title: String { name.isEmpty ? "that place" : name }
}

/// Minutes since midnight. 1440 is the midnight that ends the day.
struct TimeOfDay: Codable, Hashable, Comparable, Sendable {
    var minutes: Int

    init(minutes: Int) { self.minutes = max(0, min(24 * 60, minutes)) }
    init(hour: Int, minute: Int = 0) { self.init(minutes: hour * 60 + minute) }

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.minutes < rhs.minutes }

    func date(on day: Date, calendar: Calendar = .current) -> Date {
        let start = calendar.startOfDay(for: day)
        if minutes == 24 * 60 { return calendar.date(byAdding: .day, value: 1, to: start) ?? start }
        return calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: start) ?? start
    }

    var formatted: String { date(on: .now).formatted(date: .omitted, time: .shortened) }

    var components: DateComponents {
        // Repeating schedules can't express 24:00.
        minutes == 24 * 60 ? DateComponents(hour: 23, minute: 59, second: 59) : DateComponents(hour: minutes / 60, minute: minutes % 60)
    }
}

enum Weekday: Int, Codable, CaseIterable, Identifiable, Sendable {
    case sunday = 1, monday, tuesday, wednesday, thursday, friday, saturday

    var id: Int { rawValue }
    var symbol: String { Calendar.current.veryShortWeekdaySymbols[rawValue - 1] }
    var shortTitle: String { Calendar.current.shortWeekdaySymbols[rawValue - 1] }
    var title: String { Calendar.current.weekdaySymbols[rawValue - 1] }

    static let weekdays: Set<Weekday> = [.monday, .tuesday, .wednesday, .thursday, .friday]
    static let weekend: Set<Weekday> = [.saturday, .sunday]

    static var ordered: [Weekday] {
        let first = Calendar.current.firstWeekday
        return (0..<7).compactMap { Weekday(rawValue: (first - 1 + $0) % 7 + 1) }
    }
}

struct ScheduleWindow: Codable, Equatable, Identifiable, Sendable {
    /// iOS won't time anything shorter than this.
    static let minimumMinutes = 15

    var id = UUID()
    var days: Set<Weekday> = Weekday.weekdays
    var start = TimeOfDay(hour: 9)
    var end = TimeOfDay(hour: 17)

    var isOvernight: Bool { end < start }
    var lengthInMinutes: Int { isOvernight ? end.minutes + 24 * 60 - start.minutes : end.minutes - start.minutes }
    var isValid: Bool { !days.isEmpty && lengthInMinutes >= Self.minimumMinutes }

    /// One past midnight belongs to the day it started on.
    func interval(startingOn day: Date, calendar: Calendar = .current) -> DateInterval? {
        guard isValid, let weekday = Weekday(rawValue: calendar.component(.weekday, from: day)), days.contains(weekday) else { return nil }
        let from = start.date(on: day, calendar: calendar)
        let endDay = isOvernight ? calendar.date(byAdding: .day, value: 1, to: day) ?? day : day
        let to = end.date(on: endDay, calendar: calendar)
        return to > from ? DateInterval(start: from, end: to) : nil
    }

    func current(at date: Date, calendar: Calendar = .current) -> DateInterval? {
        (-1...0).lazy
            .compactMap { calendar.date(byAdding: .day, value: $0, to: date) }
            .compactMap { interval(startingOn: $0, calendar: calendar) }
            .first { $0.start <= date && date < $0.end }
    }

    func nextStart(after date: Date, calendar: Calendar = .current) -> Date? {
        (0...7).lazy
            .compactMap { calendar.date(byAdding: .day, value: $0, to: date) }
            .compactMap { interval(startingOn: $0, calendar: calendar)?.start }
            .first { $0 > date }
    }

    var daysSummary: String {
        switch days {
        case []: "No days"
        case Weekday.weekdays: "Weekdays"
        case Weekday.weekend: "Weekends"
        case Set(Weekday.allCases): "Every day"
        default: Weekday.ordered.filter(days.contains).map(\.shortTitle).joined(separator: ", ")
        }
    }

    var timesSummary: String { "\(start.formatted) – \(end.formatted)" }
}
