import Foundation

/// The one lock, set in Protection. It holds every block that's on.
struct FenceLock: Codable, Equatable, Sendable {
    enum When: String, Codable, CaseIterable, Identifiable, Sendable {
        case withBlocks, schedule, byHand, always

        var id: String { rawValue }
        var title: String {
            switch self { case .withBlocks: "While a block is on"; case .schedule: "On a schedule"; case .byHand: "When I lock it"; case .always: "Always" }
        }
        var symbol: String {
            switch self { case .withBlocks: "square.stack.fill"; case .schedule: "calendar"; case .byHand: "hand.tap.fill"; case .always: "infinity" }
        }
    }

    enum WayOut: String, Codable, CaseIterable, Identifiable, Sendable {
        case code, waiting

        var id: String { rawValue }
        var title: String { switch self { case .code: "Type a long code"; case .waiting: "No way out until it ends" } }
        var symbol: String { switch self { case .code: "keyboard"; case .waiting: "hourglass" } }
    }

    enum Length: String, Codable, Sendable { case duration, untilTime }

    static let durations: [TimeInterval] = [1, 4, 8, 24, 72, 168, 720].map { $0 * 3600 }
    /// How long the code opens it for. Then it locks itself again.
    static let openTime: TimeInterval = 10 * 60

    var when = When.withBlocks
    var wayOut = WayOut.code
    var windows: [ScheduleWindow] = []
    var length = Length.duration
    var duration: TimeInterval = 4 * 3600
    var untilTime = TimeOfDay(hour: 18)

    var engagedUntil: Date?
    var openedAt: Date?

    /// A time already past today means tomorrow.
    func deadline(from date: Date, calendar: Calendar = .current) -> Date {
        guard length == .untilTime else { return date.addingTimeInterval(duration) }
        let today = untilTime.date(on: date, calendar: calendar)
        guard today <= date else { return today }
        return untilTime.date(on: calendar.date(byAdding: .day, value: 1, to: date) ?? date, calendar: calendar)
    }

    /// Its own hold. "While a block is on" has none: each block's hours decide.
    func hold(at date: Date) -> Hold? {
        switch when {
        case .withBlocks: return nil
        case .always: return Hold(takesCode: true)
        case .byHand: return engagedUntil.flatMap { date < $0 ? Hold(end: .at($0), takesCode: wayOut == .code) : nil }
        case .schedule:
            guard windows.isOpen(at: date) else { return nil }
            return Hold(end: windows.stretch(at: date).map { .at($0.end) }, wayOut: wayOut)
        }
    }

    /// The start counts too: with the clock set back, ten minutes would become hours.
    func isOpen(at date: Date) -> Bool { openedAt.map { AccessGrant.isRunning(from: $0, to: $0.addingTimeInterval(Self.openTime), at: date) } ?? false }
    var opensUntil: Date? { openedAt?.addingTimeInterval(Self.openTime) }

    mutating func settle(at date: Date) {
        if let end = engagedUntil, date >= end { engagedUntil = nil }
        if openedAt != nil, !isOpen(at: date) { openedAt = nil }
    }
}

extension FenceLock {
    /// Anything unreadable falls back to the stricter side.
    init(from decoder: Decoder) throws {
        self.init()
        let box = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T { (try? box.decode(T.self, forKey: key)) ?? fallback }
        when = read(.when, .always)
        wayOut = read(.wayOut, .waiting)
        windows = read(.windows, windows)
        length = read(.length, length)
        duration = read(.duration, duration)
        untilTime = read(.untilTime, untilTime)
        engagedUntil = read(.engagedUntil, Date?.none)
        openedAt = read(.openedAt, Date?.none)
        if when == .schedule, !windows.contains(where: \.isValid) { when = .always }
    }
}

/// What keeps something locked, and what ends it. Without an end, there's always the code.
struct Hold: Equatable, Sendable {
    enum End: Equatable, Sendable {
        case at(Date), leaving(Place)
        /// It does end, but nobody knows when.
        case later
    }

    var end: End?
    var takesCode: Bool

    init(end: End? = nil, takesCode: Bool) { (self.end, self.takesCode) = (end, takesCode || end == nil) }
    init(end: End?, wayOut: FenceLock.WayOut) { self.init(end: end, takesCode: wayOut == .code) }

    var until: Date? { if case .at(let date) = end { date } else { nil } }
    var place: Place? { if case .leaving(let place) = end { place } else { nil } }

    static func strictest(_ holds: [Hold]) -> Hold? {
        guard let first = holds.first else { return nil }
        let takesCode = holds.allSatisfy(\.takesCode), untils = holds.compactMap(\.until)
        if untils.count == holds.count { return Hold(end: untils.max().map { .at($0) }, takesCode: takesCode) }
        // One that never ends by itself needs the code, whatever the others do.
        if takesCode, holds.contains(where: { $0.end == nil }) { return Hold(takesCode: true) }
        return Hold(end: holds.allSatisfy { $0.end == first.end } ? first.end : .later, takesCode: takesCode)
    }
}

/// No look-alike characters.
enum UnlockCode {
    static let length = 32
    private static let characters = Array("abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789")

    static func make(length: Int = length) -> String { String((0..<length).map { _ in characters.randomElement() ?? "x" }) }
}

enum AccessPlan {
    static let minutes = [2, 5]
    static let waitSeconds = 15
    static let breathSeconds = 5.0
}
