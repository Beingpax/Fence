import Foundation
import os

/// iOS can take seconds to answer, so none of this runs on the main thread.
final class ScreenTimeQueue: Sendable {
    static let shared = ScreenTimeQueue(hold: { Enforcer.apply($0) }, time: { Wakeup.scheduleFromApp($0) })

    private struct Waiting { var plan: EnforcementPlan?; var wakeups: [Wakeup]? }

    /// Separate, so a slow timer never holds up a shield.
    private let holding = DispatchQueue(label: "fence.holding", qos: .userInitiated)
    private let timing = DispatchQueue(label: "fence.timing", qos: .userInitiated)
    private let waiting = OSAllocatedUnfairLock(uncheckedState: Waiting())
    private let hold: @Sendable (EnforcementPlan) -> Void
    private let time: @Sendable ([Wakeup]) -> Set<String>

    init(hold: @escaping @Sendable (EnforcementPlan) -> Void, time: @escaping @Sendable ([Wakeup]) -> Set<String>) {
        self.hold = hold
        self.time = time
    }

    func apply(_ plan: EnforcementPlan, _ wakeups: [Wakeup], finished: @escaping @Sendable () -> Void = {}) {
        waiting.withLockUnchecked { $0 = Waiting(plan: plan, wakeups: wakeups) }
        let both = DispatchGroup()
        holding.async(group: both) { [self] in
            if let plan = waiting.withLockUnchecked({ box in defer { box.plan = nil }; return box.plan }) { hold(plan) }
        }
        timing.async(group: both) { [self] in
            if let wakeups = waiting.withLockUnchecked({ box in defer { box.wakeups = nil }; return box.wakeups }) { _ = time(wakeups) }
        }
        both.notify(queue: .global(), execute: finished)
    }

    func time(_ wakeups: [Wakeup], within seconds: Double) async -> Set<String>? {
        await withCheckedContinuation { continuation in
            let asked = OSAllocatedUnfairLock<CheckedContinuation<Set<String>?, Never>?>(initialState: continuation)
            let answer: @Sendable (Set<String>?) -> Void = { refused in
                asked.withLock { box in defer { box = nil }; return box }?.resume(returning: refused)
            }
            timing.async { [self] in
                // A timer nobody is waiting for would be left behind.
                guard asked.withLock({ $0 != nil }) else { return }
                answer(time(wakeups))
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + seconds) { answer(nil) }
        }
    }
}
