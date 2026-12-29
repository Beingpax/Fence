import Foundation

/// A lock put on a single block, before Protection had one for all of them. It holds until it ends.
struct RetiredLock: Codable, Equatable, Sendable {
    enum Method: String, Codable, Sendable { case none, duration, untilTime, typing, place }
    enum Key: String, CodingKey { case lock }

    var method = Method.typing
    var duration: TimeInterval = 4 * 3600
    var untilTime = TimeOfDay(hour: 18)
    var engagedUntil: Date?

    func isTimeLocked(at date: Date) -> Bool { engagedUntil.map { date < $0 } ?? false }
}

extension RetiredLock {
    /// A method this version doesn't know becomes the code, never nothing.
    init(from decoder: Decoder) throws {
        self.init()
        let box = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T { (try? box.decode(T.self, forKey: key)) ?? fallback }
        method = read(.method, method)
        duration = read(.duration, duration)
        untilTime = read(.untilTime, untilTime)
        engagedUntil = read(.engagedUntil, Date?.none)
    }
}

extension FenceLock {
    /// The nearest thing to the locks the blocks had.
    init(replacing old: [RetiredLock]) {
        self.init()
        guard !old.isEmpty, !old.contains(where: { $0.method == .typing }) else { return }
        if old.contains(where: { $0.method == .place }) { wayOut = .waiting; return }
        when = .byHand
        guard let timed = old.first(where: { $0.method == .duration || $0.method == .untilTime }) else { return }
        (wayOut, length) = (.waiting, timed.method == .untilTime ? .untilTime : .duration)
        (duration, untilTime) = (timed.duration, timed.untilTime)
    }
}
