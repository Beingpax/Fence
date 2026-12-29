import Foundation

/// A schedule as it's drawn: a bar per day, and two for a night that runs into the next.
enum WeekPlan {
    static let day = 24 * 60
    static let step = 30

    enum Edge { case start, end }

    struct Bar: Hashable {
        var column: Int
        var start: Int
        var end: Int
        /// A night's evening has the start, its morning the end.
        var hasStart = true
        var hasEnd = true
    }

    static func bars(of window: ScheduleWindow, week: [Weekday] = Weekday.ordered) -> [Bar] {
        week.indices.filter { window.days.contains(week[$0]) }.flatMap { column -> [Bar] in
            guard window.isOvernight else { return window.lengthInMinutes > 0 ? [Bar(column: column, start: window.start.minutes, end: window.end.minutes)] : [] }
            let evening = Bar(column: column, start: window.start.minutes, end: day, hasEnd: window.end.minutes == 0)
            return window.end.minutes == 0 ? [evening] : [evening, Bar(column: (column + 1) % 7, start: 0, end: window.end.minutes, hasStart: false)]
        }
    }

    static func window(in windows: [ScheduleWindow], column: Int, minute: Int) -> ScheduleWindow? {
        windows.last { bars(of: $0).contains { $0.column == column && $0.start <= minute && minute < $0.end } }
    }

    /// Runs that touch become one, and days with the same hours share a window.
    static func tidied(_ windows: [ScheduleWindow]) -> [ScheduleWindow] {
        let week = Weekday.ordered
        var runs = Array(repeating: [Range<Int>](), count: 7)
        for bar in windows.flatMap({ bars(of: $0) }).sorted(by: { $0.start < $1.start }) {
            if let last = runs[bar.column].last, bar.start <= last.upperBound {
                runs[bar.column][runs[bar.column].count - 1] = last.lowerBound..<max(last.upperBound, bar.end)
            } else {
                runs[bar.column].append(bar.start..<bar.end)
            }
        }
        var days: [ClosedHours: Set<Weekday>] = [:]
        var mornings: Set<Int> = []
        for column in 0..<7 {
            guard let evening = runs[column].last, evening.upperBound == day, evening.lowerBound > 0,
                  let morning = runs[(column + 1) % 7].first, morning.lowerBound == 0, morning.upperBound < evening.lowerBound else { continue }
            days[ClosedHours(start: evening.lowerBound, end: morning.upperBound), default: []].insert(week[column])
            runs[column].removeLast()
            mornings.insert((column + 1) % 7)
        }
        for column in 0..<7 {
            for run in mornings.contains(column) ? runs[column].dropFirst() : runs[column][...] {
                let start = min(run.lowerBound, day - ScheduleWindow.minimumMinutes)
                days[ClosedHours(start: start, end: max(run.upperBound, start + ScheduleWindow.minimumMinutes)), default: []].insert(week[column])
            }
        }
        return days.map { hours, days in
            let same = windows.first { $0.start.minutes == hours.start && $0.end.minutes == hours.end && !$0.days.isDisjoint(with: days) }
            return ScheduleWindow(id: same?.id ?? UUID(), days: days, start: TimeOfDay(minutes: hours.start), end: TimeOfDay(minutes: hours.end))
        }
        .sorted { ($0.start, $0.end) < ($1.start, $1.end) }
    }

    private struct ClosedHours: Hashable { var start: Int; var end: Int }

    // MARK: Dragging

    static func painted(from a: (column: Int, minute: Int), to b: (column: Int, minute: Int)) -> ScheduleWindow {
        let start = min(a.minute, b.minute) / step * step, end = (max(a.minute, b.minute) + step - 1) / step * step
        return ScheduleWindow(days: Set(Weekday.ordered[min(a.column, b.column)...max(a.column, b.column)]),
                              start: TimeOfDay(minutes: min(start, day - step)), end: TimeOfDay(minutes: max(end, min(start, day - step) + step)))
    }

    /// Kept inside the week. Down past midnight, it becomes a night.
    static func moved(_ window: ScheduleWindow, columns: Int, minutes: Int) -> ScheduleWindow {
        let week = Weekday.ordered, from = week.indices.filter { window.days.contains(week[$0]) }
        guard let first = from.first, let last = from.last else { return window }
        var next = window
        let shift = max(-first, min(6 - last, columns))
        next.days = Set(from.map { week[$0 + shift] })
        guard window.lengthInMinutes < day else { return next }
        let start = max(0, min(day - step, window.start.minutes + minutes)), end = start + window.lengthInMinutes
        (next.start, next.end) = (TimeOfDay(minutes: start), TimeOfDay(minutes: end > day ? end - day : end))
        return next
    }

    static func resized(_ window: ScheduleWindow, _ edge: Edge, to minute: Int) -> ScheduleWindow {
        var next = window
        let minute = Int((Double(minute) / Double(step)).rounded()) * step, start = window.start.minutes, end = window.end.minutes
        switch (edge, window.isOvernight) {
        case (.start, false): next.start = TimeOfDay(minutes: max(0, min(end - step, minute)))
        case (.start, true): next.start = TimeOfDay(minutes: min(day - step, max(end + step, minute)))
        case (.end, false): next.end = TimeOfDay(minutes: min(day, max(start + step, minute)))
        case (.end, true): next.end = TimeOfDay(minutes: minute <= 0 ? day : max(0, min(start - step, minute)))
        }
        return next
    }
}
