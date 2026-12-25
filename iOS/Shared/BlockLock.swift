import Foundation

/// No "Until restart": iOS gives apps no approved way to notice one.
enum LockMethod: String, Codable, CaseIterable, Identifiable, Sendable {
    case none, duration, untilTime, typing, place

    static func choices(atPlace: Bool) -> [LockMethod] { atPlace ? allCases : allCases.filter { $0 != .place } }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: "No lock"
        case .typing: "Typing code"
        case .duration: "For a while"
        case .untilTime: "Until a time"
        case .place: "Until I leave"
        }
    }

    var symbol: String {
        switch self {
        case .none: "lock.open"
        case .typing: "keyboard"
        case .duration: "hourglass"
        case .untilTime: "clock"
        case .place: "location.fill"
        }
    }
}

struct BlockLock: Codable, Equatable, Sendable {
    static let durations: [TimeInterval] = [1, 4, 8, 24, 72, 168, 720].map { $0 * 3600 }

    var method = LockMethod.typing
    var duration: TimeInterval = 4 * 3600
    var untilTime = TimeOfDay(hour: 18)

    var engagedUntil: Date?

    func hasSameSettings(as other: Self) -> Bool {
        method == other.method && duration == other.duration && untilTime == other.untilTime
    }

    func isTimeLocked(at date: Date) -> Bool { engagedUntil.map { date < $0 } ?? false }

    /// A time already past today means tomorrow.
    func deadline(from date: Date, calendar: Calendar = .current) -> Date? {
        switch method {
        case .none, .typing, .place: return nil
        case .duration: return date.addingTimeInterval(duration)
        case .untilTime:
            let today = untilTime.date(on: date, calendar: calendar)
            guard today <= date else { return today }
            return untilTime.date(on: calendar.date(byAdding: .day, value: 1, to: date) ?? date, calendar: calendar)
        }
    }
}

extension BlockLock {
    /// Every field has a fallback, so an update can never make a saved lock unreadable.
    init(from decoder: Decoder) throws {
        self.init()
        let box = try decoder.container(keyedBy: CodingKeys.self)
        // A method this version doesn't know becomes the code, never nothing.
        method = (try? box.decode(LockMethod.self, forKey: .method)) ?? .typing
        duration = (try? box.decode(TimeInterval.self, forKey: .duration)) ?? duration
        untilTime = (try? box.decode(TimeOfDay.self, forKey: .untilTime)) ?? untilTime
        engagedUntil = try? box.decode(Date.self, forKey: .engagedUntil)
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
