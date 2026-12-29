import Darwin
import Foundation

/// The clock as it stood when a lock engaged, so changing the Mac's clock can't end the lock.
///
/// It pairs the time with a counter that starts at boot, runs through sleep and can't be set.
/// If the two drift apart, someone moved the clock. A restart resets the counter, so then the
/// clock is taken at its word and a new anchor is set.
struct ClockAnchor: Codable, Equatable {
    var time: Date
    var secondsSinceBoot: TimeInterval
    var bootSessionID: String

    /// `nil` when this Mac won't identify its boot session.
    static func now() -> ClockAnchor? {
        guard let bootSessionID = currentBootSessionID, let seconds = currentSecondsSinceBoot() else { return nil }
        return ClockAnchor(time: Date(), secondsSinceBoot: seconds, bootSessionID: bootSessionID)
    }

    var isFromThisBoot: Bool { bootSessionID == Self.currentBootSessionID }

    /// Seconds to add to the Mac's clock to undo a change made since.
    var correction: TimeInterval {
        guard isFromThisBoot, let seconds = Self.currentSecondsSinceBoot() else { return 0 }
        return Self.correction(elapsed: seconds - secondsSinceBoot, clockMoved: Date().timeIntervalSince(time))
    }

    /// The counter and a clock kept right over the network differ a little: up to a minute,
    /// or about 17 seconds a day, isn't a change.
    static func correction(elapsed: TimeInterval, clockMoved: TimeInterval) -> TimeInterval {
        let difference = elapsed - clockMoved
        return abs(difference) > max(60, elapsed / 5000) ? difference : 0
    }

    private static func currentSecondsSinceBoot() -> TimeInterval? {
        var time = timespec()
        guard clock_gettime(CLOCK_MONOTONIC_RAW, &time) == 0 else { return nil }
        return TimeInterval(time.tv_sec) + TimeInterval(time.tv_nsec) / 1_000_000_000
    }

    /// Survives relaunches, sleep and clock changes; only a restart gives a new one.
    static let currentBootSessionID: String? = {
        var length = 0
        guard sysctlbyname("kern.bootsessionuuid", nil, &length, nil, 0) == 0, length > 1 else { return nil }
        var bytes = [CChar](repeating: 0, count: length)
        return bytes.withUnsafeMutableBufferPointer { buffer in
            guard let base = buffer.baseAddress,
                  sysctlbyname("kern.bootsessionuuid", base, &length, nil, 0) == 0
            else { return nil }
            return String(cString: base)
        }
    }()
}
