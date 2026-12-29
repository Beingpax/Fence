import CoreLocation
import Foundation
import Testing
@testable import Fence

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
    return calendar
}()

/// 2026-12-21 is a Monday.
private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
}

private func local(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
    Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
}

struct ScheduleTests {
    private let office = ScheduleWindow(days: Weekday.weekdays, start: TimeOfDay(hour: 9), end: TimeOfDay(hour: 17))
    private let night = ScheduleWindow(days: [.friday], start: TimeOfDay(hour: 22), end: TimeOfDay(hour: 6))

    @Test func openDuringItsHoursOnly() {
        #expect(office.current(at: date(21, 9), calendar: calendar) != nil)
        #expect(office.current(at: date(21, 16, 59), calendar: calendar) != nil)
        #expect(office.current(at: date(21, 17), calendar: calendar) == nil)
        #expect(office.current(at: date(26, 12), calendar: calendar) == nil, "Saturday")
    }

    @Test func overnightBelongsToTheDayItStarted() {
        #expect(night.current(at: date(25, 23), calendar: calendar) != nil)
        #expect(night.current(at: date(26, 5), calendar: calendar)?.end == date(26, 6), "Saturday morning")
        #expect(night.current(at: date(25, 5), calendar: calendar) == nil, "Friday morning")
    }

    @Test func nextStartSkipsDaysOff() {
        #expect(office.nextStart(after: date(25, 18), calendar: calendar) == date(28, 9))
        #expect(office.nextStart(after: date(21, 8), calendar: calendar) == date(21, 9))
    }

    @Test func endsAtMidnight() {
        let evening = ScheduleWindow(days: [.monday], start: TimeOfDay(hour: 20), end: TimeOfDay(minutes: 1440))
        #expect(evening.current(at: date(21, 23, 59), calendar: calendar)?.end == date(22, 0))
        #expect(evening.end.components.hour == 23)
    }

    @Test func shorterThanFifteenMinutesIsRefused() {
        #expect(!ScheduleWindow(start: TimeOfDay(hour: 9), end: TimeOfDay(hour: 9, minute: 10)).isValid)
        #expect(!ScheduleWindow(days: []).isValid)
        #expect(ScheduleWindow(start: TimeOfDay(hour: 23, minute: 55), end: TimeOfDay(hour: 0, minute: 10)).isValid)
    }
}

private let everyDay = Set(Weekday.allCases)
private func hours(_ start: Int, _ end: Int, _ days: Set<Weekday> = everyDay) -> ScheduleWindow { ScheduleWindow(days: days, start: TimeOfDay(hour: start), end: TimeOfDay(hour: end)) }

extension FenceLock {
    /// Nothing locked until someone locks it.
    static let open = FenceLock(when: .byHand)
}

struct LockTests {
    private func on(_ schedule: BlockSchedule = .always, name: String = "Test", at now: Date) -> FenceBlock {
        var block = FenceBlock(name: name, sites: ["example.com"], schedule: schedule)
        block.switchOn(at: now)
        return block
    }

    @Test func untilATimeAlreadyPastMeansTomorrow() {
        let lock = FenceLock(length: .untilTime, untilTime: TimeOfDay(hour: 18))
        #expect(lock.deadline(from: date(21, 10), calendar: calendar) == date(21, 18))
        #expect(lock.deadline(from: date(21, 19), calendar: calendar) == date(22, 18))
        #expect(FenceLock().deadline(from: date(21, 10)) == date(21, 14))
    }

    @Test func followsTheBlocks() {
        let state = FenceState(blocks: [on(.windows([hours(9, 17)]), at: local(21, 8)), FenceBlock(name: "Off", sites: ["a.com"])])
        #expect(state.hold(on: state.blocks[0], at: local(21, 8, 55)) == nil, "it can still be switched off")
        #expect(state.hold(on: state.blocks[0], at: local(21, 9)) == Hold(end: .at(local(21, 17)), takesCode: true))
        #expect(state.isLocked(at: local(21, 16, 59)) && !state.isLocked(at: local(21, 17)))
        #expect(state.hold(on: state.blocks[1], at: local(21, 12)) == nil, "an off block isn't held")
    }

    @Test func alwaysHoldsBeforeABlockStarts() {
        let state = FenceState(blocks: [on(.windows([hours(9, 17)]), at: local(21, 8))], lock: FenceLock(when: .always))
        #expect(state.hold(on: state.blocks[0], at: local(21, 8, 55)) == Hold(takesCode: true))
        #expect(FenceState(lock: FenceLock(when: .always)).isLocked(at: local(21, 3)), "with no block at all")
    }

    @Test func onItsOwnSchedule() {
        let state = FenceState(blocks: [on(at: local(21, 8))], lock: FenceLock(when: .schedule, wayOut: .waiting, windows: [hours(20, 23)]))
        #expect(state.hold(on: state.blocks[0], at: local(21, 19)) == nil)
        #expect(state.hold(on: state.blocks[0], at: local(21, 20)) == Hold(end: .at(local(21, 23)), takesCode: false))
    }

    @Test func byHandHoldsThenLetsGo() {
        var state = FenceState(blocks: [on(at: local(21, 8))], lock: FenceLock(when: .byHand, wayOut: .waiting))
        #expect(!state.isLocked(at: local(21, 10)))
        state.lock.engagedUntil = state.lock.deadline(from: local(21, 10))
        #expect(state.isLocked(at: local(21, 13, 59)) && !state.isLocked(at: local(21, 14)))
        state.settle(at: local(21, 14), seesPlaces: true)
        #expect(state.lock.engagedUntil == nil && state.blocks[0].isOn, "the block stays on")
    }

    /// "No way out" with nothing to wait for would be locked for good.
    @Test func thereIsAlwaysAWayOut() {
        let now = local(21, 12), work = Place(name: "Work", latitude: 0, longitude: 0)
        func takesCode(_ schedule: BlockSchedule, isThere: Bool = false) -> Bool? {
            var block = on(schedule, at: now)
            block.isThere = isThere
            return FenceState(lock: FenceLock(wayOut: .waiting)).hold(on: block, at: now)?.takesCode
        }
        #expect(takesCode(.always) == true)
        #expect(takesCode(.windows([hours(0, 24)])) == true, "all day, every day")
        #expect(takesCode(.windows([hours(6, 18), hours(18, 6)])) == true, "round the clock in two parts")
        #expect(takesCode(.windows([hours(9, 17)])) == false)
        #expect(takesCode(.timer(minutes: 25)) == false)
        #expect(takesCode(.place(work), isThere: true) == false, "leaving ends it")
        #expect(takesCode(.timeAndPlace([hours(0, 24)], work, .both), isThere: true) == false, "leaving ends it")
        #expect(takesCode(.timeAndPlace([hours(0, 24)], work, .either), isThere: true) == true)
        #expect(FenceLock(when: .always, wayOut: .waiting).hold(at: now)?.takesCode == true)
        #expect(FenceLock(when: .schedule, wayOut: .waiting, windows: [hours(0, 24)]).hold(at: now)?.takesCode == true)
        #expect(FenceLock(when: .schedule, wayOut: .waiting, windows: [hours(0, 24, [.monday])]).hold(at: now)?.takesCode == false)
    }

    @Test func theCodeOpensItForTenMinutes() {
        var state = FenceState(blocks: [on(at: local(21, 8))])
        state.lock.openedAt = local(21, 12)
        #expect(!state.isLocked(at: local(21, 12)) && !state.isLocked(at: local(21, 12, 9)))
        #expect(state.isLocked(at: local(21, 12, 10)), "then it locks itself again")
        #expect(state.isLocked(at: local(21, 11)), "setting the clock back doesn't stretch it")
        #expect(state.shut.isLocked(at: local(21, 12)))
        #expect(state.protectionWords(at: local(21, 12)).title == "Unlocked")
        #expect(EnforcementPlan(state: state, grants: [], now: local(21, 12)).guardrails.isEmpty)
        #expect(EnforcementPlan(state: state, grants: [], now: local(21, 12)).typedSites == ["example.com"], "the blocks stay on")
    }

    @Test func theCodeOpensOnlyWhatTakesIt() {
        var state = FenceState(blocks: [on(at: local(21, 8)), on(.windows([hours(9, 17)]), at: local(21, 8))], lock: FenceLock(wayOut: .waiting))
        #expect(state.hold(at: local(21, 12)) == Hold(end: .later, takesCode: false))
        state.lock.openedAt = local(21, 12)
        #expect(state.hold(on: state.blocks[0], at: local(21, 12)) == nil)
        #expect(state.hold(on: state.blocks[1], at: local(21, 12))?.takesCode == false)
    }

    @Test func timerRunsOut() {
        var state = FenceState(blocks: [on(.timer(minutes: 25), at: local(21, 10))])
        #expect(state.isLocked(at: local(21, 10, 24)) && !state.isLocked(at: local(21, 10, 25)))
        state.settle(at: local(21, 10, 25), seesPlaces: true)
        #expect(!state.blocks[0].isOn)
    }

    @Test func oneLockCanRunIntoTheNext() {
        let state = FenceState(blocks: [on(.windows([hours(9, 17)]), at: local(21, 8)), on(.windows([hours(16, 20)]), at: local(21, 8))])
        #expect(state.lockedUntil(at: local(21, 12)) == local(21, 20))
        let round = FenceState(blocks: [on(.windows([hours(9, 21)]), at: local(21, 8)), on(.windows([hours(20, 10)]), at: local(21, 8))])
        #expect(round.lockedUntil(at: local(21, 12)) == nil, "there's never a moment without one")
        #expect(round.heldUntil(at: local(21, 12)) == "Until nothing is locked.")
    }

    @Test func lockedBlocksOnlyGrow() {
        let old = FenceBlock(name: "Test", sites: ["example.com"])
        var more = old
        more.sites.append("example.org")
        #expect(more.isAtLeastAsStrict(as: old))
        var less = old
        less.sites = ["example.org"]
        #expect(!less.isAtLeastAsStrict(as: old))
        var elsewhen = old
        elsewhen.schedule = .windows([ScheduleWindow()])
        #expect(!elsewhen.isAtLeastAsStrict(as: old))
        var flipped = old
        flipped.mode = .allowOnly
        #expect(!flipped.isAtLeastAsStrict(as: old))
    }

    @Test func theLockItselfIsFrozen() {
        let now = local(21, 12), state = FenceState(blocks: [on(at: local(21, 8))])
        var looser = state
        looser.lock.when = .byHand
        #expect(state.loosens(to: looser, at: now))
        #expect(state.ownHold(at: now) != nil && state.ownHold(at: now)?.end == nil)
        var opened = state
        opened.lock.openedAt = now
        looser.lock.openedAt = now
        #expect(!opened.loosens(to: looser, at: now), "the code opens it for changes")
    }

    @Test func codesAreFairToType() {
        let code = UnlockCode.make(length: 100)
        #expect(code.count == 100)
        #expect(code.allSatisfy { !"0O1lIi".contains($0) })
    }
}

/// Locks from before there was one for every block.
struct RetiredLockTests {
    private let now = local(21, 12)
    private func block(_ lock: RetiredLock, _ schedule: BlockSchedule = .always, isThere: Bool = false) -> FenceBlock {
        var block = FenceBlock(name: "Old", sites: ["example.com"], schedule: schedule)
        block.switchOn(at: now)
        block.retiredLock = lock
        block.isThere = isThere
        return block
    }

    @Test func theyHoldUntilTheyEnd() {
        let end = now.addingTimeInterval(30 * 86_400)
        var state = FenceState(blocks: [block(RetiredLock(method: .duration, engagedUntil: end))], lock: .open)
        #expect(state.hold(on: state.blocks[0], at: now) == Hold(end: .at(end), takesCode: false))
        #expect(EnforcementPlan(state: state, grants: [], now: now).guardrails == Guardrail.defaults)
        #expect(state.ownHold(at: now) == nil, "the new lock can still be set up")
        state.lock.openedAt = now
        #expect(state.isLocked(at: now), "the new code doesn't open it")
        state.settle(at: end, seesPlaces: true)
        #expect(state.blocks[0].retiredLock == nil && state.blocks[0].isOn)
        #expect(Wakeup.plan(state: FenceState(blocks: [block(RetiredLock(method: .duration, engagedUntil: now.addingTimeInterval(3600)))], lock: .open), grants: [], now: now).contains { $0.name.hasPrefix("lock.") })
    }

    @Test func aCodeHoldsBeforeItsHours() {
        let waiting = block(RetiredLock(method: .typing), .windows([hours(20, 22)]))
        #expect(FenceState(lock: .open).hold(on: waiting, at: now) == Hold(takesCode: true))
        var off = waiting
        off.switchOff()
        #expect(off.retiredLock == nil)
    }

    @Test func aPlaceHoldsWhileTheyreThere() {
        let work = Place(name: "Work", latitude: 0, longitude: 0)
        var there = block(RetiredLock(method: .place), .place(work), isThere: true)
        #expect(FenceState().hold(on: there, at: now) == Hold(end: .leaving(work), takesCode: false), "stricter than the new lock's code")
        there.isThere = false
        there.settle(at: now)
        #expect(there.retiredLock == nil)
    }

    @Test func theNewLockIsTheNearestThing() {
        func lock(_ methods: RetiredLock.Method...) -> FenceLock { FenceLock(replacing: methods.map { RetiredLock(method: $0, duration: 3600, untilTime: TimeOfDay(hour: 20)) }) }
        #expect(lock() == FenceLock())
        #expect(lock(.none, .typing, .duration) == FenceLock())
        #expect(lock(.place) == FenceLock(wayOut: .waiting))
        #expect(lock(.none) == FenceLock(when: .byHand), "an update locks nothing that wasn't")
        #expect(lock(.none, .untilTime) == FenceLock(when: .byHand, wayOut: .waiting, length: .untilTime, duration: 3600, untilTime: TimeOfDay(hour: 20)))
    }
}

struct EnforcementTests {
    private func on(_ block: FenceBlock, at now: Date) -> FenceBlock {
        var block = block
        block.switchOn(at: now)
        return block
    }

    @Test func nothingOnHoldsNothing() {
        let state = FenceState(blocks: [FenceBlock(name: "Off", sites: ["example.com"])])
        let plan = EnforcementPlan(state: state, grants: [], now: .now)
        #expect(plan.shields.isEmpty && plan.typedSites.isEmpty && plan.guardrails.isEmpty)
    }

    @Test func guardrailsNeedALock() {
        let now = Date.now
        let open = FenceState(blocks: [on(FenceBlock(name: "A", sites: ["example.com"]), at: now)], lock: .open)
        #expect(EnforcementPlan(state: open, grants: [], now: now).guardrails.isEmpty)
        var locked = FenceState(lock: .open)
        locked.lock.engagedUntil = locked.lock.deadline(from: now)
        #expect(EnforcementPlan(state: locked, grants: [], now: now).guardrails == Guardrail.defaults, "with no block on")
        #expect(EnforcementPlan(state: locked, grants: [], now: now.addingTimeInterval(4 * 3600)).guardrails.isEmpty)
    }

    @Test func sitesStayWithinTheLimitAcrossBlocks() {
        let now = Date.now
        let sites = (0..<60).map { "site\($0).com" }
        let state = FenceState(blocks: [on(FenceBlock(name: "One", sites: Array(sites[..<40])), at: now),
                                        on(FenceBlock(name: "Two", sites: Array(sites[30...])), at: now)])
        let plan = EnforcementPlan(state: state, grants: [], now: now)
        #expect(plan.typedSites == Array(sites[..<EnforcementPlan.limit]), "each counted once")
        #expect(state.leftOut(at: now).sites == 10)
    }

    @Test func allowOnlyBlocksEverythingElse() {
        let now = Date.now
        var focus = FenceBlock(name: "Focus", mode: .allowOnly, sites: ["example.com"])
        focus = on(focus, at: now)
        let plan = EnforcementPlan(state: FenceState(blocks: [focus]), grants: [], now: now)
        #expect(plan.shields.first?.allApps == true)
    }
}

struct SiteLimitTests {
    private let now = Date.now
    private func on(_ name: String, _ count: Int, isLocked: Bool = true, _ minutesAgo: Double) -> FenceBlock {
        var block = FenceBlock(name: name, sites: (0..<count).map { "\(name)\($0).com" })
        block.switchOn(at: now.addingTimeInterval(-minutesAgo * 60))
        if isLocked { block.retiredLock = RetiredLock(method: .typing) }
        return block
    }

    @Test func nothingPushesOutALockedBlock() {
        let locked = on("locked", 30, 5), later = on("later", 50, 1), open = on("open", 50, isLocked: false, 60)
        let sites = Set(EnforcementPlan(state: FenceState(blocks: [open, later, locked], lock: .open), grants: [], now: now).typedSites)
        #expect(sites.isSuperset(of: locked.sites) && sites.count == EnforcementPlan.limit)
        #expect(sites.isDisjoint(with: open.sites))
    }

    @Test func savingCantLoosenALock() {
        let state = FenceState(blocks: [on("first", 25, isLocked: false, 10), on("second", 20, isLocked: false, 5)])
        var grown = state
        grown.blocks[0].sites.append("one-more.com")
        #expect(!state.loosens(to: grown, at: now))
        grown.blocks[0].sites += (0..<20).map { "extra\($0).com" }
        #expect(state.loosens(to: grown, at: now))
        #expect(state.loosens(to: FenceState(), at: now), "deleting it")
        var off = state
        off.blocks[0].switchOff()
        #expect(state.loosens(to: off, at: now))
    }
}

struct PlaceTests {
    private let now = Date.now
    private let work = Place(name: "Work", latitude: 52.52, longitude: 13.405)
    private func atWork(isThere: Bool) -> FenceBlock {
        var block = FenceBlock(name: "Work", sites: ["example.com"], schedule: .place(work))
        block.switchOn(at: now)
        block.isThere = isThere
        return block
    }

    @Test func onAndLockedOnlyWhileThere() {
        let there = atWork(isThere: true), away = atWork(isThere: false), state = FenceState(blocks: [there], lock: FenceLock(wayOut: .waiting))
        #expect(there.isActive(at: now) && !away.isActive(at: now))
        #expect(state.hold(on: there, at: now) == Hold(end: .leaving(work), takesCode: false) && state.hold(on: away, at: now) == nil)
        let plan = EnforcementPlan(state: state, grants: [], now: now)
        #expect(plan.typedSites == ["example.com"] && plan.guardrails == Guardrail.defaults)
        #expect(EnforcementPlan(state: FenceState(blocks: [away]), grants: [], now: now).guardrails.isEmpty)
    }

    @Test func otherLocksHoldAway() {
        #expect(FenceState(lock: FenceLock(when: .always)).hold(on: atWork(isThere: false), at: now) != nil)
    }

    @Test func hidingWhereYouAreCountsAsBeingThere() {
        for lock in [FenceLock.open, FenceLock(), FenceLock(wayOut: .waiting), FenceLock(when: .always)] {
            var state = FenceState(blocks: [atWork(isThere: false)], lock: lock)
            state.settle(at: now, seesPlaces: true)
            #expect(!state.blocks[0].isActive(at: now))
            state.settle(at: now, seesPlaces: false)
            #expect(state.blocks[0].isActive(at: now), "\(lock.when)")
        }
        var off = atWork(isThere: false)
        off.switchOff()
        var state = FenceState(blocks: [off])
        state.settle(at: now, seesPlaces: false)
        #expect(!state.blocks[0].isActive(at: now), "off is off")
    }

    @Test func timeAndPlaceTogether() {
        let hours = ScheduleWindow(days: Set(Weekday.allCases), start: TimeOfDay(hour: 9), end: TimeOfDay(hour: 17))
        func isOn(_ match: BlockSchedule.Match, _ hour: Int, isThere: Bool) -> Bool {
            var block = atWork(isThere: isThere)
            block.schedule = .following([hours], at: block.schedule.place, match: match)
            return block.isActive(at: local(21, hour))
        }
        #expect(isOn(.both, 12, isThere: true) && !isOn(.both, 12, isThere: false) && !isOn(.both, 20, isThere: true))
        #expect(isOn(.either, 12, isThere: false) && isOn(.either, 20, isThere: true) && !isOn(.either, 20, isThere: false))
        var block = atWork(isThere: false)
        block.schedule = .following([hours], at: block.schedule.place)
        #expect(Wakeup.plan(state: FenceState(blocks: [block]), grants: [], now: now).contains { $0.name == "window.540.1020" })
    }

    @Test func thePlaceIsFrozenWhileLocked() {
        let old = atWork(isThere: true)
        var moved = old
        moved.schedule = .place(Place(name: "Work", latitude: 0, longitude: 0))
        #expect(FenceState(blocks: [old]).loosens(to: FenceState(blocks: [moved]), at: now))
    }

    @Test @MainActor func edgesAreNotGuessed() {
        let place = Place(latitude: 52.52, longitude: 13.405, radius: 200)
        func seen(_ metresNorth: Double, accuracy: Double) -> Bool? {
            place.contains(CLLocation(coordinate: .init(latitude: 52.52 + metresNorth / 111_320, longitude: 13.405), altitude: 0, horizontalAccuracy: accuracy, verticalAccuracy: 1, timestamp: now))
        }
        #expect(seen(50, accuracy: 20) == true)
        #expect(seen(600, accuracy: 20) == false)
        #expect(seen(240, accuracy: 100) == nil, "could be either side")
    }
}

struct AccessTests {
    @Test func settingTheClockBackDoesntStretchIt() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        func runs(_ now: Date) -> Bool { AccessGrant.isRunning(from: start, to: start.addingTimeInterval(120), at: now) }
        #expect(runs(start) && runs(start.addingTimeInterval(119)))
        #expect(!runs(start.addingTimeInterval(120)) && !runs(start.addingTimeInterval(-3600)))
    }
}

struct WakeupTests {
    private func seconds(_ wakeup: Wakeup) -> TimeInterval {
        calendar.date(from: wakeup.end)!.timeIntervalSince(calendar.date(from: wakeup.start)!)
    }

    /// iOS refuses stretches under 15 minutes, so a short one starts in the past.
    @Test func twoMinutesOfAccessStillFits() throws {
        let now = date(21, 10)
        let wakeup = try #require(Wakeup.at(now.addingTimeInterval(120), name: "access", now: now, calendar: calendar))
        #expect(seconds(wakeup) >= Wakeup.shortest)
        #expect(calendar.date(from: wakeup.end) == date(21, 10, 2))
    }

    @Test func wakesAfterTheMomentNotBefore() throws {
        let end = date(21, 10, 30).addingTimeInterval(0.4)
        let wakeup = try #require(Wakeup.at(end, name: "lock", now: date(21, 10), calendar: calendar))
        #expect(calendar.date(from: wakeup.end)! >= end)
    }

    @Test func leavesOutWhatIOSCantTime() {
        let now = date(21, 10)
        #expect(Wakeup.at(now, name: "past", now: now, calendar: calendar) == nil)
        #expect(Wakeup.at(now.addingTimeInterval(30 * 86_400), name: "month", now: now, calendar: calendar) == nil)
    }

    @Test func neverMoreThanIOSAllows() {
        var block = FenceBlock(name: "Busy", sites: ["example.com"])
        block.schedule = .windows((0..<30).map { ScheduleWindow(start: TimeOfDay(minutes: $0 * 20), end: TimeOfDay(minutes: $0 * 20 + 15)) })
        block.switchOn(at: .now)
        let plan = Wakeup.plan(state: FenceState(blocks: [block], lock: FenceLock(when: .byHand, engagedUntil: .now.addingTimeInterval(3600))), grants: [], now: .now)
        #expect(plan.count == Wakeup.limit)
        #expect(plan.first?.name.hasPrefix("locked.") == true, "the lock's end is never the one dropped")
    }

    @Test func theLockHasTimersOfItsOwn() {
        func names(_ lock: FenceLock) -> [String] { Wakeup.plan(state: FenceState(lock: lock), grants: [], now: .now).map(\.name) }
        #expect(names(FenceLock(when: .schedule, windows: [hours(20, 23)])) == ["window.1200.1380", "daily"])
        #expect(names(FenceLock(when: .always)) == ["daily"])
        #expect(names(FenceLock(when: .always, openedAt: .now)).first?.hasPrefix("opened.") == true, "it locks again with Fence closed")
        #expect(names(FenceLock(windows: [hours(20, 23)])).isEmpty, "hours it doesn't use")
    }

    @Test func nothingOnNeedsNoTimers() {
        #expect(Wakeup.plan(state: FenceState(blocks: [FenceBlock(name: "Off", sites: ["a.com"])]), grants: [], now: .now).isEmpty)
    }
}

struct SavingTests {
    @Test func stateSurvivesARoundTrip() throws {
        var block = FenceBlock(name: "Night", tint: .teal, sites: ["example.com"], schedule: .windows([ScheduleWindow()]))
        block.switchOn(at: .now)
        let state = FenceState(blocks: [block], guardrails: [.keepApps, .purchases], lock: FenceLock(when: .schedule, wayOut: .waiting, windows: [hours(20, 23)], openedAt: Date(timeIntervalSinceReferenceDate: 1000)))
        #expect(try JSONDecoder().decode(FenceState.self, from: JSONEncoder().encode(state)) == state)
        block.schedule = .following([ScheduleWindow()], at: Place(name: "Work", latitude: 52, longitude: 13), match: .either)
        let both = FenceState(blocks: [block])
        #expect(try JSONDecoder().decode(FenceState.self, from: JSONEncoder().encode(both)) == both)
    }

    @Test func oldSavesKeepWhatTheyHeld() throws {
        #expect(try decode(#"{"guardrails":["keepApps","noNewApps","clock"],"blocks":[]}"#).guardrails == [.keepApps, .noNewApps, .clock])
    }

    private func decode(_ json: String) throws -> FenceState { try JSONDecoder().decode(FenceState.self, from: Data(json.utf8)) }

    @Test func oldSavesStillLock() throws {
        let state = try decode("""
        {"guardrails":["accounts","keepApps","explicit","siri"],"blocks":[{"id":"6F1D7C0E-0E5B-4C61-9C8D-0A8F6C1B2D3E","name":"Old","isOn":true,"sites":["example.com"],
        "lists":["social","gone"],"schedule":{"always":{}},"lock":{"method":"typing","codeLength":100,"duration":14400,"untilTime":{"minutes":1080}}}]}
        """)
        #expect(state.guardrails == [.keepApps])
        #expect(state.isLocked(at: .now) && state.lock == FenceLock())
        #expect(state.blocks[0].retiredLock?.method == .typing)
        #expect(state.blocks[0].sites == ["example.com"] + RetiredList.social.sites)
        #expect(try JSONDecoder().decode(FenceState.self, from: JSONEncoder().encode(state)) == state)
    }

    @Test func unknownChoicesStayStrict() throws {
        let state = try decode("""
        {"blocks":[{"id":"6F1D7C0E-0E5B-4C61-9C8D-0A8F6C1B2D3E","isOn":true,"sites":["example.com"],"schedule":{"moonPhase":{}},"lock":{"method":"riddle"}}]}
        """)
        #expect(state.blocks[0].schedule == .always && state.isLocked(at: .now) && state.guardrails == Guardrail.defaults)
        for lock in [#"{"when":"moon"}"#, #"{"when":"schedule","windows":[]}"#, "7"] {
            let locked = try decode(#"{"blocks":[],"lock":\#(lock)}"#).lock
            #expect(locked.when == .always && locked.hold(at: .now)?.takesCode == true, "\(lock)")
        }
    }

    @Test func oldTimedLocksOutliveTheUpdate() throws {
        let end = Date(timeIntervalSinceReferenceDate: Date.now.timeIntervalSinceReferenceDate.rounded() + 7200)
        var state = try decode("""
        {"blocks":[{"id":"6F1D7C0E-0E5B-4C61-9C8D-0A8F6C1B2D3E","name":"Old","isOn":true,"sites":["example.com"],"schedule":{"always":{}},
        "lock":{"method":"duration","duration":14400,"untilTime":{"minutes":1080},"engagedUntil":\(end.timeIntervalSinceReferenceDate)}}]}
        """)
        #expect(state.lock.when == .byHand && state.lock.wayOut == .waiting)
        #expect(state.hold(at: .now) == Hold(end: .at(end), takesCode: false))
        state.settle(at: .now, seesPlaces: true)
        let again = try JSONDecoder().decode(FenceState.self, from: JSONEncoder().encode(state))
        #expect(again == state && again.isLocked(at: .now), "and the next save")
    }

    @Test @MainActor func answersReadAsASet() {
        #expect(Set(UrgeReason.allCases.map(\.suggestion.title)).count == UrgeReason.allCases.count)
        for reason in UrgeReason.allCases {
            let (title, line) = reason.suggestion
            #expect(title.count <= 28, "\(title) is more than a title")
            #expect((line?.count ?? 0) <= 42, "\(line ?? "") is more than one short line")
            #expect((line == nil) == (reason == .needed), "only the question stands alone")
        }
    }

    @Test @MainActor func praiseSuitsAPhone() {
        for reason in UrgeReason.allCases {
            let own = Set((PauseCopy.turnedBack[reason] ?? []).map(\.title))
            for _ in 0..<20 {
                let title = PauseCopy.phoneReward(for: reason).title
                #expect(own.contains(title) && !PauseCopy.forADesk.contains(title))
            }
        }
        #expect(PauseCopy.forADesk.isSubset(of: PauseCopy.turnedBack.values.flatMap { $0.map(\.title) }))
    }

    @Test func countsWords() {
        #expect(ReasonWords("  one two\nthree  ").counted == 3)
        #expect(ReasonWords("").counted == 0)
        #expect(ReasonWords("-- ... !!").counted == 0)
    }

    @Test func aWordCountsFourTimesAtMost() {
        #expect(!ReasonWords("work work work work").hasTooManyRepeats)
        let filler = ReasonWords(Array(repeating: "work", count: 20).joined(separator: " "))
        #expect(filler.counted == 4 && filler.left == 16 && filler.leftLine == "Too many repeats. 16 more words")
        #expect(ReasonWords("Work work, WORK. work! (work)").counted == 4, "case and punctuation don't make a new word")
        let honest = (1...16).map { "word\($0)" }.joined(separator: " ")
        #expect(ReasonWords("the the the the the " + honest).left == 0, "an extra repeat doesn't spoil enough real words")
    }

    @Test @MainActor func everyAnswerHasPraiseOfItsOwn() {
        for reason in UrgeReason.allCases { #expect(!PauseCopy.phoneReward(for: reason).title.isEmpty) }
        for _ in 0..<12 { #expect(!PauseCopy.phoneReward(for: .rest).title.contains("phone")) }
    }
}

struct WordsTests {
    private let now = local(21, 12)
    private let work = BlockSchedule.place(Place(name: "Work", latitude: 52, longitude: 13))
    private let coded = FenceLock(), strict = FenceLock(wayOut: .waiting)

    private func block(_ schedule: BlockSchedule = .always, name: String = "Test") -> FenceBlock {
        var block = FenceBlock(name: name, sites: ["example.com"], schedule: schedule)
        block.switchOn(at: now)
        return block
    }
    private func summary(_ block: FenceBlock, _ lock: FenceLock = .open, hasAccess: Bool = true, seesPlaces: Bool = true) -> BlockSummary {
        FenceState(blocks: [block], lock: lock).summary(block, at: now, hasAccess: hasAccess, seesPlaces: seesPlaces)
    }
    private func office(_ end: Int) -> BlockSchedule { .windows([ScheduleWindow(days: Set(Weekday.allCases), start: TimeOfDay(hour: 9), end: TimeOfDay(hour: end))]) }
    private func words(_ blocks: [FenceBlock], _ lock: FenceLock = .open, hasAccess: Bool = true) -> StatusWords { StatusWords(state: FenceState(blocks: blocks, lock: lock), hasAccess: hasAccess, at: now) }

    @Test func neverSaysOnWhenItIsnt() {
        #expect(summary(block(), hasAccess: false) == BlockSummary(text: "Waiting for Screen Time access", kind: .stuck))
        #expect(summary(block(), coded, hasAccess: false).kind == .stuck)
        #expect(summary(block()) == BlockSummary(text: "On", kind: .on))
        #expect(summary(block(), coded) == BlockSummary(text: "Locked with a code", kind: .locked))
        #expect(summary(block(office(17)), coded).besideLock == "Until \(FenceBlock.clock(local(21, 17), from: now))")
        var off = block(); off.switchOff()
        #expect(summary(off, coded, hasAccess: false) == BlockSummary(text: "Off", kind: .off))
    }

    @Test func placesSayWhatEndsThem() {
        var there = block(work); there.isThere = true
        #expect(summary(there, strict).text == "Locked until you leave Work")
        #expect(summary(there, strict, seesPlaces: false) == BlockSummary(text: "Locked until Fence can see where you are", kind: .locked))
        #expect(summary(there).text == "On while you’re at Work")
        #expect(summary(there, seesPlaces: false) == BlockSummary(text: "On until Fence can see where you are", kind: .on))
        there.isThere = false
        #expect(summary(there, strict) == BlockSummary(text: "Starts at Work", kind: .off))
    }

    @Test func timeAndPlaceSayWhatTheyWaitFor() {
        let three = FenceBlock.clock(local(21, 15), from: now), five = FenceBlock.clock(local(21, 17), from: now)
        func text(_ start: Int, _ match: BlockSchedule.Match, isThere: Bool) -> String {
            let hours = ScheduleWindow(days: Set(Weekday.allCases), start: TimeOfDay(hour: start), end: TimeOfDay(hour: 17))
            var made = block(.following([hours], at: work.place, match: match))
            made.isThere = isThere
            return made.status(at: now)
        }
        #expect(text(9, .both, isThere: true) == "On until \(five)")
        #expect(text(9, .both, isThere: false) == "Starts at Work")
        #expect(text(15, .both, isThere: false) == "Starts \(three) at Work")
        #expect(text(9, .either, isThere: false) == "On until \(five)")
        #expect(text(9, .either, isThere: true) == "On", "leaving doesn't end it, and neither does five o'clock")
        #expect(text(15, .either, isThere: true) == "On while you’re at Work")
        #expect(text(15, .either, isThere: false) == "Starts \(three) or at Work")
    }

    @Test func heldUntilNamesWhatReallyEndsIt() {
        func held(_ lock: FenceLock, _ blocks: FenceBlock..., seesPlaces: Bool = true) -> String { FenceState(blocks: blocks, lock: lock).heldUntil(at: now, seesPlaces: seesPlaces) }
        #expect(held(FenceLock(when: .byHand, engagedUntil: local(21, 16)), block()) == "Until \(FenceBlock.clock(local(21, 16), from: now)).")
        #expect(held(coded, block()) == "Until you type the code.")
        #expect(held(coded, block(office(17))) == "Until \(FenceBlock.clock(local(21, 17), from: now)).")
        var there = block(work); there.isThere = true
        #expect(held(strict, there) == "Until you leave.")
        #expect(held(strict, there, seesPlaces: false) == "Until Fence can see where you are.")
        #expect(held(strict, there, block()) == "Until nothing is locked.")
        #expect(held(coded, block(), block(office(17))) == "Until you type the code.")
    }

    @Test func whatElseItHolds() {
        #expect(Guardrail.defaults.summary == "No deleting, no App Store, no clock changes")
        #expect(Set<Guardrail>([.purchases]).summary == "No purchases" && Set<Guardrail>().summary == "Nothing else")
    }

    @Test func protectionSaysWhenItLocks() {
        func line(_ lock: FenceLock) -> String { FenceState(lock: lock).protectionWords(at: now).line }
        #expect(line(coded) == "Locks when a block starts.")
        #expect(line(.open) == "Lock it when you’re ready.")
        #expect(line(FenceLock(when: .schedule, windows: [hours(20, 23)])) == "Locks at \(FenceBlock.clock(local(21, 20), from: now)).")
        #expect(line(FenceLock(when: .schedule, windows: [hours(9, 10)])) == "Locks \(FenceBlock.clock(local(22, 9), from: now)).")
        #expect(FenceState(lock: FenceLock(when: .always)).protectionWords(at: now) == ("Locked", "Until you type the code."))
    }

    @Test func widgetNeverPromisesAnEndThatIsntOne() {
        let five = FenceBlock.clock(local(21, 17), from: now)
        #expect(words([block(office(17))]).detail == "Until \(five)")
        #expect(words([block(office(17)), block()]).detail == "On", "one of them has no end")
        #expect(words([block()], FenceLock(when: .byHand, engagedUntil: local(21, 16))).detail.hasPrefix("Locked until"), "it stays on after the lock")
        #expect(words([block()], coded).detail == "Locked")
        #expect(words([], FenceLock(when: .always)).symbol == "lock.fill", "locked with nothing on")
        #expect(words([block()]).symbol != "lock.fill", "on isn't locked")
        #expect(words([block(name: "Feeds")]).title == "Feeds")
        #expect(words([block()], hasAccess: false).title == "Fence needs you")
        #expect(words([], hasAccess: false).title == "All quiet")
        #expect(StatusWords(state: nil, hasAccess: true, at: now).title == "Fence")
    }

    @Test func widgetTurnsWithTheLock() {
        let lock = FenceLock(when: .schedule, windows: [hours(20, 23)])
        #expect(FenceState(blocks: [block()], lock: lock).moments(from: now, to: local(22, 12)) == [now, local(21, 20), local(21, 23)])
        #expect(FenceState(blocks: [block(office(17))], lock: lock).moments(from: now, to: local(22, 8)) == [now, local(21, 17), local(21, 20), local(21, 23)])
    }

    @Test func allowOnlySaysWhatsOpenAndWhatIsnt() {
        var block = block()
        block.mode = .allowOnly
        #expect(block.contents == "Every app blocked · 1 site blocked")
    }

    @Test func timeRunningOutIsntComingBack() {
        let start = now.addingTimeInterval(-125)
        let access = JournalEntry(date: start, outcome: .access, minutes: 2)
        #expect(Journal.accessJustEnded(in: [access], within: 60, now: now))
        #expect(!Journal.accessJustEnded(in: [access], within: 60, now: start.addingTimeInterval(60)), "still running")
        #expect(!Journal.accessJustEnded(in: [access], within: 60, now: now.addingTimeInterval(120)), "a while ago")
        #expect(!Journal.accessJustEnded(in: [access, JournalEntry(date: now, outcome: .closed)], within: 60, now: now), "closed since")
        #expect(ShieldCopy.make(name: "Feed", visits: 1, afterAccess: true).title == "Time’s up on Feed.")
        #expect(ShieldCopy.make(name: nil, visits: 0, afterAccess: true).title == "Time’s up.")
        #expect(ShieldCopy.make(name: nil, visits: 0).title == "This is blocked right now.")
    }

    @Test func neverSaysOpenWhenItWouldStayShut() throws {
        // Tokens are opaque, so this one is read from the shape iOS saves them in.
        let category = try JSONDecoder().decode(ReachTarget.self, from: Data(#"{"category":{"_0":{"data":"AAAA"}}}"#.utf8))
        var only = block()
        only.mode = .allowOnly
        #expect(FenceState(blocks: [block()]).canOpen(category, at: now))
        #expect(!FenceState(blocks: [block(), only]).canOpen(category, at: now))
        #expect(only.covers(category), "so it says it's blocked again after")
        only.switchOff()
        #expect(FenceState(blocks: [block(), only]).canOpen(category, at: now))
    }

    @Test func oneReachIsOneEntry() {
        let id = UUID()
        let merged = Journal.merged([JournalEntry(id: id, outcome: .left, reason: "waiting"), JournalEntry(outcome: .closed), JournalEntry(id: id, outcome: .turnedBack, reason: "avoiding")])
        #expect(merged.count == 2)
        #expect(merged.first?.outcome == .turnedBack && merged.first?.reason == "avoiding")
    }
}

// MARK: - iOS's limits, and how long it takes

struct AppLimitTests {
    private let now = Date.now
    private func tokens<T: Decodable & Hashable>(_ range: Range<Int>) -> Set<T> {
        Set(range.map { try! JSONDecoder().decode(T.self, from: Data(#"{"data":"\#(Data("token \($0)".utf8).base64EncodedString())"}"#.utf8)) })
    }
    private func on(_ apps: Range<Int>, isLocked: Bool = false, _ minutesAgo: Double, mode: FenceBlock.Mode = .block) -> FenceBlock {
        var block = FenceBlock(name: "Apps", mode: mode)
        block.selection.applicationTokens = tokens(apps)
        block.switchOn(at: now.addingTimeInterval(-minutesAgo * 60))
        if isLocked { block.retiredLock = RetiredLock(method: .typing) }
        return block
    }

    @Test func neverAsksForMoreThanIOSTakes() {
        let locked = on(0..<30, isLocked: true, 5), open = on(30..<80, 60)
        let state = FenceState(blocks: [open, locked], lock: .open)
        let plan = EnforcementPlan(state: state, grants: [], now: now)
        #expect(plan.apps.count == EnforcementPlan.limit)
        #expect(plan.apps.isSuperset(of: locked.selection.applicationTokens))
        #expect(state.leftOut(at: now).apps == 30, "and it's said out loud")
        #expect(EnforcementPlan(state: state, grants: [], now: now) == plan, "the app and the monitor agree")
    }

    @Test func anAppInTwoBlocksCountsOnce() {
        let state = FenceState(blocks: [on(0..<40, 5), on(10..<50, 1)])
        #expect(EnforcementPlan(state: state, grants: [], now: now).apps.count == 50)
        #expect(state.leftOut(at: now).apps == 0)
    }

    @Test func growingOneLockCantOpenAnother() {
        let first = on(0..<30, 9), second = on(30..<48, 5)
        let state = FenceState(blocks: [first, second])
        var next = state
        next.blocks[0].selection.applicationTokens.formUnion(tokens(100..<102))
        #expect(!state.loosens(to: next, at: now))
        next.blocks[0].selection.applicationTokens.formUnion(tokens(100..<110))
        #expect(state.loosens(to: next, at: now))
    }

    @Test func allowOnlyBlocksAgreeOnWhatsOpen() {
        let both = EnforcementPlan(state: FenceState(blocks: [on(0..<6, 1, mode: .allowOnly), on(4..<9, 2, mode: .allowOnly)]), grants: [], now: now)
        #expect(both.shields.allSatisfy { $0.openApps == tokens(4..<6) })
        let many = EnforcementPlan(state: FenceState(blocks: [on(0..<70, 1, mode: .allowOnly)]), grants: [], now: now)
        #expect(many.shields[0].openApps.count == EnforcementPlan.limit)
    }

    @Test func aBlockSaysWhenItsTooMuch() {
        #expect(on(0..<50, 0).tooMuch == nil)
        #expect(on(0..<51, 0).tooMuch?.contains("51") == true)
    }

    @Test func sitesAloneLeaveAppsOpen() {
        #expect(FenceBlock(sites: ["instagram.com"]).blocksOnlySites)
        #expect(!FenceBlock().blocksOnlySites)
        var block = on(0..<1, 0)
        block.sites = ["instagram.com"]
        #expect(!block.blocksOnlySites)
    }

    @Test func aBlockSaysWhenItHasTooManySites() {
        let sites = (0...EnforcementPlan.limit).map { "site\($0).com" }
        #expect(FenceBlock(sites: Array(sites.dropLast())).tooMuch == nil)
        #expect(FenceBlock(sites: sites).tooMuch?.contains("51") == true)
    }

    @Test func typingSites() {
        var entry = SiteEntry(text: "https://www.Instagram.com, x.com instagram.com"), sites = ["x.com"]
        #expect(entry.add(to: &sites) && sites == ["x.com", "instagram.com"] && entry.text.isEmpty)
        entry.text = "instagram"
        #expect(!entry.add(to: &sites) && entry.problem != nil && entry.text == "instagram")
        entry.text = "youtube.com/shorts"
        #expect(!entry.add(to: &sites) && sites.count == 2, "never more than was asked")
    }
}

struct ScreenTimeQueueTests {
    private final class Log: @unchecked Sendable {
        private let lock = NSLock()
        private var entries: [String] = []
        func add(_ entry: String) { lock.withLock { entries.append(entry) } }
        var all: [String] { lock.withLock { entries } }
    }
    private func plan(_ site: String) -> EnforcementPlan {
        var block = FenceBlock(name: "A", sites: [site])
        block.switchOn(at: .now)
        return EnforcementPlan(state: FenceState(blocks: [block]), grants: [], now: .now)
    }

    @Test @MainActor func slowTimersHoldUpNothing() async {
        let log = Log()
        let queue = ScreenTimeQueue(hold: { log.add("held \($0.typedSites.first ?? "")") }, time: { _ in Thread.sleep(forTimeInterval: 1.5); log.add("timed"); return [] })
        let start = Date.now
        queue.apply(plan("a.com"), [])
        #expect(Date.now.timeIntervalSince(start) < 0.1, "the screen never waits")
        try? await Task.sleep(for: .seconds(0.5))
        #expect(log.all == ["held a.com"], "and the shield doesn't wait for the timer")
    }

    @Test func onlyTheLatestIsAskedFor() async {
        let log = Log()
        let queue = ScreenTimeQueue(hold: { Thread.sleep(forTimeInterval: 0.2); log.add($0.typedSites[0]) }, time: { _ in [] })
        await withCheckedContinuation { done in
            queue.apply(plan("one.com"), [])
            Thread.sleep(forTimeInterval: 0.05)
            queue.apply(plan("two.com"), [])
            queue.apply(plan("three.com"), []) { done.resume() }
        }
        #expect(log.all == ["one.com", "three.com"])
    }

    @Test func givesUpWaitingForAnAnswer() async {
        let slow = ScreenTimeQueue(hold: { _ in }, time: { _ in Thread.sleep(forTimeInterval: 1); return [] })
        let start = Date.now
        #expect(await slow.time([], within: 0.2) == nil)
        #expect(Date.now.timeIntervalSince(start) < 0.8)
        let quick = ScreenTimeQueue(hold: { _ in }, time: { _ in ["access"] })
        #expect(await quick.time([], within: 2) == ["access"])
    }

    @Test func monitorStaysOutWhileTheAppAsks() throws {
        let now = Date.now
        let wakeups = [try #require(Wakeup.at(now.addingTimeInterval(7200), name: "lock.1", now: now))]
        #expect(Wakeup.missing(from: wakeups, timed: .init(askingSince: now.addingTimeInterval(-2)), now: now).isEmpty)
        #expect(Wakeup.missing(from: wakeups, timed: .init(askingSince: now.addingTimeInterval(-600)), now: now) == wakeups, "the app never came back")
        #expect(Wakeup.missing(from: wakeups, timed: .init(names: ["lock.1"]), now: now).isEmpty)
        #expect(Wakeup.missing(from: wakeups, timed: nil, now: now) == wakeups)
    }

    @Test func lockSaysWhatEndsIt() {
        let now = local(21, 12)
        func words(_ schedule: BlockSchedule, isThere: Bool = false) -> LockWords {
            var block = FenceBlock(name: "Work", sites: ["a.com"], schedule: schedule)
            block.switchOn(at: now)
            block.isThere = isThere
            return LockWords(hold: FenceState().hold(on: block, at: now), block: block, at: now)
        }
        let home = Place(name: "Home", latitude: 0, longitude: 0), nine = FenceBlock.clock(local(22, 9), from: now)
        #expect(words(.always) == LockWords("Locked until you type the code"))
        #expect(words(.windows([hours(9, 17)])).text == "Locked until \(FenceBlock.clock(local(21, 17), from: now))")
        #expect(words(.windows([hours(9, 11)])) == LockWords("It locks \(nine)", symbol: "clock.fill"))
        #expect(words(.place(home)) == LockWords("It locks when you get to Home", symbol: "location.fill"))
        #expect(words(.place(home), isThere: true).text == "Locked until you leave Home")
        #expect(words(.timeAndPlace([hours(9, 11)], home, .both)).text == "It locks at Home from \(nine)")
        #expect(words(.timeAndPlace([hours(9, 11)], home, .either)).text == "It locks \(nine) or at Home")
    }
}

// MARK: - The calendar

struct WeekPlanTests {
    private let week = Weekday.ordered
    private func same(_ a: [ScheduleWindow], _ b: [ScheduleWindow]) -> Bool {
        func key(_ windows: [ScheduleWindow]) -> Set<String> { Set(windows.map { "\($0.days.map(\.rawValue).sorted()) \($0.start.minutes) \($0.end.minutes)" }) }
        return a.count == b.count && key(a) == key(b)
    }
    private func column(_ day: Weekday) -> Int { week.firstIndex(of: day)! }

    @Test func whatIsntTouchedStaysAsItWas() {
        let odd = ScheduleWindow(days: Weekday.weekdays, start: TimeOfDay(hour: 9, minute: 10), end: TimeOfDay(hour: 17, minute: 25))
        for windows in [[odd], [hours(22, 6)], [hours(22, 6, [.friday])], [hours(0, 24, Weekday.weekend)], [odd, hours(20, 24)], [hours(23, 24), hours(1, 2)]] {
            #expect(WeekPlan.tidied(windows) == windows.sorted { ($0.start, $0.end) < ($1.start, $1.end) }, "\(windows)")
        }
    }

    @Test func sameHoursShareAWindow() {
        #expect(same(WeekPlan.tidied([hours(9, 17, [.monday]), hours(9, 17, [.wednesday])]), [hours(9, 17, [.monday, .wednesday])]))
        #expect(same(WeekPlan.tidied([hours(9, 12, [.monday]), hours(12, 17, [.monday])]), [hours(9, 17, [.monday])]), "touching is one")
        #expect(same(WeekPlan.tidied([hours(9, 17, [.monday, .tuesday]), hours(8, 10, [.monday])]), [hours(8, 17, [.monday]), hours(9, 17, [.tuesday])]))
    }

    @Test func anEveningAndTheMorningAfterAreOneNight() {
        #expect(same(WeekPlan.tidied([hours(22, 24, [.friday]), hours(0, 6, [.saturday])]), [hours(22, 6, [.friday])]))
        #expect(same(WeekPlan.tidied([hours(22, 24, [.friday]), hours(0, 6, [.sunday])]), [hours(22, 24, [.friday]), hours(0, 6, [.sunday])]))
        let long = [hours(20, 24, [.monday]), hours(0, 21, [.tuesday])]
        #expect(same(WeekPlan.tidied(long), long), "a night can't be longer than a day")
    }

    @Test func aNightIsTwoBars() {
        let bars = WeekPlan.bars(of: hours(22, 6, [week[6]]))
        #expect(bars == [WeekPlan.Bar(column: 6, start: 1320, end: 1440, hasEnd: false), WeekPlan.Bar(column: 0, start: 0, end: 360, hasStart: false)], "the last night runs into the first morning")
        #expect(WeekPlan.window(in: [hours(22, 6, [.friday])], column: column(.saturday), minute: 60) != nil)
        #expect(WeekPlan.window(in: [hours(22, 6, [.friday])], column: column(.friday), minute: 60) == nil)
    }

    @Test func drawingSnapsToHalfHours() {
        let drawn = WeekPlan.painted(from: (4, 545), to: (2, 710))
        #expect(drawn.days == Set(week[2...4]) && drawn.start.minutes == 540 && drawn.end.minutes == 720)
        let last = WeekPlan.painted(from: (0, 1439), to: (0, 1439))
        #expect(last.start.minutes == 1410 && last.end.minutes == 1440 && last.isValid)
    }

    @Test func movingKeepsTheLengthAndTheWeek() {
        let odd = ScheduleWindow(days: [week[1], week[3]], start: TimeOfDay(hour: 9, minute: 10), end: TimeOfDay(hour: 10, minute: 25))
        let moved = WeekPlan.moved(odd, columns: 9, minutes: 60)
        #expect(moved.days == [week[4], week[6]] && moved.start == TimeOfDay(hour: 10, minute: 10) && moved.lengthInMinutes == 75)
        let night = WeekPlan.moved(hours(20, 23, [.monday]), columns: 0, minutes: 120)
        #expect(night.isOvernight && night.end == TimeOfDay(hour: 1) && night.lengthInMinutes == 180)
        #expect(WeekPlan.moved(hours(9, 17), columns: 0, minutes: -9999).start.minutes == 0)
        #expect(WeekPlan.moved(hours(0, 24), columns: 0, minutes: 90).lengthInMinutes == 1440)
    }

    @Test func pullingAnEdgeNeverCrossesTheOther() {
        for window in [hours(9, 17), hours(22, 6), hours(0, 24), hours(22, 24), ScheduleWindow(start: TimeOfDay(hour: 23, minute: 45), end: TimeOfDay(hour: 24))] {
            for minute in stride(from: -300, through: 1800, by: 25) {
                #expect(WeekPlan.resized(window, .start, to: minute).isValid && WeekPlan.resized(window, .end, to: minute).isValid, "\(window.timesSummary) \(minute)")
            }
        }
        #expect(WeekPlan.resized(hours(9, 17), .end, to: 1112).end.minutes == 1110)
    }

    @Test func allDaySaysSo() {
        #expect(hours(0, 24, Weekday.weekend).timesSummary == "all day")
        #expect([hours(0, 24, Weekday.weekend), hours(9, 10)].summary == "Weekends, all day and 1 more")
    }
}
