import Foundation
@preconcurrency import DeviceActivity

struct Wakeup: Equatable, Sendable {
    /// iOS refuses anything shorter, or longer than a week.
    static let shortest: TimeInterval = 15 * 60
    static let longest: TimeInterval = 6.9 * 86_400
    /// iOS allows an app 20 at once.
    static let limit = 20

    var name: String
    var start: DateComponents
    var end: DateComponents
    var repeats: Bool

    /// The stretch can start in the past, which is how 2 minutes fits iOS's 15-minute minimum.
    static func at(_ date: Date, name: String, now: Date, calendar: Calendar = .current) -> Wakeup? {
        guard date > now, date.timeIntervalSince(now) < longest else { return nil }
        // Whole seconds, rounded up: waking early would find nothing to change.
        let end = Date(timeIntervalSinceReferenceDate: date.timeIntervalSinceReferenceDate.rounded(.up))
        let start = min(now, end.addingTimeInterval(-shortest - 1))
        let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        return Wakeup(name: name, start: calendar.dateComponents(parts, from: start), end: calendar.dateComponents(parts, from: end), repeats: false)
    }

    static func plan(state: FenceState, grants: [AccessGrant], now: Date) -> [Wakeup] {
        var wakeups: [Wakeup] = grants.compactMap { at($0.end, name: $0.wakeupName, now: now) }
        func add(_ end: Date?, _ name: String) {
            guard let end, let wakeup = at(end, name: "\(name).\(Int(end.timeIntervalSince1970))", now: now) else { return }
            wakeups.append(wakeup)
        }
        add(state.lock.engagedUntil, "locked")
        add(state.lock.opensUntil, "opened")
        for block in state.blocks where block.isOn || block.retiredLock?.isTimeLocked(at: now) == true {
            add(block.runEndsAt, "run.\(block.id.uuidString)")
            add(block.retiredLock?.engagedUntil, "lock.\(block.id.uuidString)")
        }
        var seen: Set<String> = []
        let on = state.blocks.filter(\.isOn), locks = state.lock.when == .schedule ? state.lock.windows : []
        for window in locks + on.flatMap(\.schedule.windows) where window.isValid {
            let name = "window.\(window.start.minutes).\(window.end.minutes)"
            if seen.insert(name).inserted {
                wakeups.append(Wakeup(name: name, start: window.start.components, end: window.end.components, repeats: true))
            }
        }
        // A daily look, for locks further out than iOS can time.
        if !on.isEmpty || state.isLocked(at: now) || !locks.isEmpty {
            wakeups.append(Wakeup(name: "daily", start: DateComponents(hour: 0, minute: 0), end: DateComponents(hour: 23, minute: 59), repeats: true))
        }
        return Array(wakeups.prefix(limit))
    }

    /// Running ones are left alone: restarting one wakes the monitor straight away.
    @discardableResult
    static func schedule(_ wakeups: [Wakeup]) -> Set<String> {
        let center = DeviceActivityCenter()
        let running = Set(center.activities.map(\.rawValue))
        let wanted = Set(wakeups.map(\.name))
        var refused: Set<String> = []
        let stale = running.subtracting(wanted)
        if !stale.isEmpty { center.stopMonitoring(stale.map { DeviceActivityName($0) }) }
        for wakeup in wakeups where !running.contains(wakeup.name) {
            do {
                try center.startMonitoring(DeviceActivityName(wakeup.name), during: DeviceActivitySchedule(
                    intervalStart: wakeup.start, intervalEnd: wakeup.end, repeats: wakeup.repeats))
            } catch {
                refused.insert(wakeup.name)
                Shared.log.error("Couldn't time \(wakeup.name, privacy: .public): \(error, privacy: .public)")
            }
        }
        Shared.log.info("Timers: \(wanted.sorted().joined(separator: ", "), privacy: .public)")
        return refused
    }

    // MARK: Who asks

    struct Timed: Codable {
        static let file = "timed.json"
        var names: Set<String> = []
        var askingSince: Date?

        func isAsking(at now: Date) -> Bool { askingSince.map { abs(now.timeIntervalSince($0)) < 60 } ?? false }
    }

    static func scheduleFromApp(_ wakeups: [Wakeup]) -> Set<String> {
        let names = Set(wakeups.map(\.name))
        Shared.write(Timed(names: names, askingSince: .now), to: Timed.file)
        let refused = schedule(wakeups)
        Shared.write(Timed(names: names.subtracting(refused)), to: Timed.file)
        return refused
    }

    static func missing(from wakeups: [Wakeup], timed: Timed?, now: Date) -> [Wakeup] {
        guard let timed else { return wakeups }
        return timed.isAsking(at: now) ? [] : wakeups.filter { !timed.names.contains($0.name) }
    }

    /// iOS may not answer the app until the monitor returns, so this never waits long.
    static func scheduleFromMonitor(_ wakeups: [Wakeup], now: Date) {
        guard !missing(from: wakeups, timed: Shared.read(Timed.self, from: Timed.file), now: now).isEmpty else { return }
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async { schedule(wakeups); done.signal() }
        if done.wait(timeout: .now() + 3) == .timedOut { Shared.log.error("iOS is slow to time things; moving on") }
    }
}
