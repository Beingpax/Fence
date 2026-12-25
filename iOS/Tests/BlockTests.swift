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

struct LockTests {
    private func block(_ method: LockMethod, _ schedule: BlockSchedule = .always) -> FenceBlock {
        var block = FenceBlock(name: "Test", sites: ["example.com"], schedule: schedule)
        block.lock.method = method
        return block
    }

    @Test func untilATimeAlreadyPastMeansTomorrow() {
        var lock = BlockLock(method: .untilTime)
        lock.untilTime = TimeOfDay(hour: 18)
        #expect(lock.deadline(from: date(21, 10), calendar: calendar) == date(21, 18))
        #expect(lock.deadline(from: date(21, 19), calendar: calendar) == date(22, 18))
    }

    @Test func timedLockHoldsThenLetsGo() {
        var block = block(.duration)
        block.switchOn(at: local(21, 10))
        #expect(block.isLocked(at: local(21, 13, 59)))
        #expect(!block.isLocked(at: local(21, 14)))
        block.settle(at: local(21, 14))
        #expect(block.isOn && block.lock.engagedUntil == nil, "it stays on, unlocked")
    }

    @Test func timedLockOutlivesTheSwitch() {
        var block = block(.duration)
        block.switchOn(at: local(21, 10))
        block.isOn = false
        #expect(block.isActive(at: local(21, 11)) && block.isLocked(at: local(21, 11)))
    }

    @Test func codeHoldsWhileOn() {
        var block = block(.typing)
        #expect(!block.isLocked(at: local(21, 10)))
        block.switchOn(at: local(21, 10))
        #expect(block.isLocked(at: local(28, 10)))
        block.switchOff()
        #expect(!block.isLocked(at: local(28, 10)))
    }

    @Test func timerRunsOut() {
        var block = block(.typing, .timer(minutes: 25))
        block.switchOn(at: local(21, 10))
        #expect(block.isActive(at: local(21, 10, 24)) && block.isLocked(at: local(21, 10, 24)))
        #expect(!block.isActive(at: local(21, 10, 25)) && !block.isLocked(at: local(21, 10, 25)))
        block.settle(at: local(21, 10, 25))
        #expect(!block.isOn)
    }

    @Test func lockedBlocksOnlyGrow() {
        let old = block(.duration)
        var more = old
        more.sites.append("example.org")
        #expect(more.isAtLeastAsStrict(as: old))

        var less = old
        less.sites = ["example.org"]
        #expect(!less.isAtLeastAsStrict(as: old))
        var looser = old
        looser.lock.method = .none
        #expect(!looser.isAtLeastAsStrict(as: old))
        var elsewhen = old
        elsewhen.schedule = .windows([ScheduleWindow()])
        #expect(!elsewhen.isAtLeastAsStrict(as: old))
        var flipped = old
        flipped.mode = .allowOnly
        #expect(!flipped.isAtLeastAsStrict(as: old))
    }

    @Test func timerIsNeverLockedPastItsEnd() {
        var block = block(.duration, .timer(minutes: 25))
        block.switchOn(at: local(21, 10))
        #expect(block.lock.engagedUntil == local(21, 10, 25))
        block.settle(at: local(21, 10, 25))
        #expect(!block.isOn && !block.isLocked(at: local(21, 10, 25)))
    }

    @Test func codesAreFairToType() {
        let code = UnlockCode.make(length: 100)
        #expect(code.count == 100)
        #expect(code.allSatisfy { !"0O1lIi".contains($0) })
    }
}

struct EnforcementTests {
    private func on(_ block: FenceBlock, _ method: LockMethod = .none, at now: Date) -> FenceBlock {
        var block = block
        block.lock.method = method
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
        let open = FenceState(blocks: [on(FenceBlock(name: "A", sites: ["example.com"]), at: now)])
        #expect(EnforcementPlan(state: open, grants: [], now: now).guardrails.isEmpty)
        let locked = FenceState(blocks: [on(FenceBlock(name: "A", sites: ["example.com"]), .duration, at: now)])
        #expect(EnforcementPlan(state: locked, grants: [], now: now).guardrails == Guardrail.defaults)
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
    private func on(_ name: String, _ count: Int, _ method: LockMethod, _ minutesAgo: Double) -> FenceBlock {
        var block = FenceBlock(name: name, sites: (0..<count).map { "\(name)\($0).com" })
        block.lock.method = method
        block.switchOn(at: now.addingTimeInterval(-minutesAgo * 60))
        return block
    }

    @Test func nothingPushesOutALockedBlock() {
        let locked = on("locked", 30, .duration, 5), later = on("later", 50, .duration, 1), open = on("open", 50, .none, 60)
        let sites = Set(EnforcementPlan(state: FenceState(blocks: [open, later, locked]), grants: [], now: now).typedSites)
        #expect(sites.isSuperset(of: locked.sites) && sites.count == EnforcementPlan.limit)
        #expect(sites.isDisjoint(with: open.sites))
    }

    @Test func savingCantLoosenALock() {
        let state = FenceState(blocks: [on("first", 25, .typing, 10), on("second", 20, .typing, 5)])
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
    private func atWork(_ method: LockMethod, isThere: Bool) -> FenceBlock {
        var block = FenceBlock(name: "Work", sites: ["example.com"], schedule: .place(Place(name: "Work", latitude: 52.52, longitude: 13.405)))
        block.lock.method = method
        block.switchOn(at: now)
        block.isThere = isThere
        return block
    }

    @Test func onOnlyWhileThere() {
        #expect(atWork(.place, isThere: true).isActive(at: now) && atWork(.place, isThere: true).isLocked(at: now))
        #expect(!atWork(.place, isThere: false).isActive(at: now) && !atWork(.place, isThere: false).isLocked(at: now))
        let plan = EnforcementPlan(state: FenceState(blocks: [atWork(.place, isThere: true)]), grants: [], now: now)
        #expect(plan.typedSites == ["example.com"] && plan.guardrails == Guardrail.defaults)
        #expect(EnforcementPlan(state: FenceState(blocks: [atWork(.place, isThere: false)]), grants: [], now: now).guardrails.isEmpty)
    }

    @Test func otherLocksHoldAway() {
        #expect(atWork(.typing, isThere: false).isLocked(at: now))
        #expect(atWork(.duration, isThere: false).isLocked(at: now))
    }

    @Test func thePlaceIsFrozenWhileLocked() {
        let old = atWork(.place, isThere: true)
        var moved = old
        moved.schedule = .place(Place(name: "Work", latitude: 0, longitude: 0))
        #expect(FenceState(blocks: [old]).loosens(to: FenceState(blocks: [moved]), at: now))
    }

    @Test func placeLockNeedsAPlace() {
        var block = FenceBlock(name: "A", sites: ["example.com"])
        block.lock.method = .place
        block.isThere = true
        block.switchOn(at: now)
        #expect(!block.isLocked(at: now))
        #expect(!LockMethod.choices(atPlace: false).contains(.place))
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
        block.lock.method = .duration
        block.switchOn(at: .now)
        let plan = Wakeup.plan(state: FenceState(blocks: [block]), grants: [], now: .now)
        #expect(plan.count == Wakeup.limit)
        #expect(plan.first?.name.hasPrefix("lock.") == true, "the lock's end is never the one dropped")
    }

    @Test func nothingOnNeedsNoTimers() {
        #expect(Wakeup.plan(state: FenceState(blocks: [FenceBlock(name: "Off", sites: ["a.com"])]), grants: [], now: .now).isEmpty)
    }
}

struct SavingTests {
    @Test func stateSurvivesARoundTrip() throws {
        var block = FenceBlock(name: "Night", tint: .teal, sites: ["example.com"], schedule: .windows([ScheduleWindow()]))
        block.switchOn(at: .now)
        let state = FenceState(blocks: [block], guardrails: [.keepApps, .purchases])
        #expect(try JSONDecoder().decode(FenceState.self, from: JSONEncoder().encode(state)) == state)
    }

    private func decode(_ json: String) throws -> FenceState { try JSONDecoder().decode(FenceState.self, from: Data(json.utf8)) }

    @Test func oldSavesStillLock() throws {
        let state = try decode("""
        {"guardrails":["accounts","keepApps","explicit","siri"],"blocks":[{"id":"6F1D7C0E-0E5B-4C61-9C8D-0A8F6C1B2D3E","name":"Old","isOn":true,"sites":["example.com"],
        "lists":["social","gone"],"schedule":{"always":{}},"lock":{"method":"typing","codeLength":100,"duration":14400,"untilTime":{"minutes":1080}}}]}
        """)
        #expect(state.guardrails == [.keepApps])
        #expect(state.isLocked(at: .now))
        #expect(state.blocks[0].sites == ["example.com"] + RetiredList.social.sites)
        #expect(try JSONDecoder().decode(FenceState.self, from: JSONEncoder().encode(state)) == state)
    }

    @Test func unknownChoicesStayStrict() throws {
        let state = try decode("""
        {"blocks":[{"id":"6F1D7C0E-0E5B-4C61-9C8D-0A8F6C1B2D3E","isOn":true,"sites":["example.com"],"schedule":{"moonPhase":{}},"lock":{"method":"riddle"}}]}
        """)
        #expect(state.blocks[0].schedule == .always && state.isLocked(at: .now) && state.guardrails == Guardrail.defaults)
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

    private func block(_ lock: LockMethod = .none, _ schedule: BlockSchedule = .always, name: String = "Test") -> FenceBlock {
        var block = FenceBlock(name: name, sites: ["example.com"], schedule: schedule)
        block.lock.method = lock
        block.switchOn(at: now)
        return block
    }
    private func office(_ end: Int) -> BlockSchedule { .windows([ScheduleWindow(days: Set(Weekday.allCases), start: TimeOfDay(hour: 9), end: TimeOfDay(hour: end))]) }
    private func words(_ blocks: [FenceBlock], hasAccess: Bool = true) -> StatusWords { StatusWords(state: FenceState(blocks: blocks), hasAccess: hasAccess, at: now) }

    @Test func neverSaysOnWhenItIsnt() {
        #expect(block().summary(at: now, hasAccess: false) == BlockSummary(text: "Waiting for Screen Time access", kind: .stuck))
        #expect(block(.typing).summary(at: now, hasAccess: false).kind == .stuck)
        #expect(block(.none, work).summary(at: now, seesPlaces: false) == BlockSummary(text: "Can’t see where you are", kind: .stuck))
        #expect(block().summary(at: now) == BlockSummary(text: "On", kind: .on))
        var off = block(); off.switchOff()
        #expect(off.summary(at: now, hasAccess: false) == BlockSummary(text: "Off", kind: .off))
    }

    @Test func placesSayWhatEndsThem() {
        var there = block(.place, work); there.isThere = true
        #expect(there.summary(at: now).text == "Locked until you leave Work")
        #expect(there.summary(at: now, seesPlaces: false) == BlockSummary(text: "Locked until Fence can see where you are", kind: .locked))
        there.lock.method = .none
        #expect(there.summary(at: now).text == "On while you’re at Work")
        there.isThere = false
        #expect(there.summary(at: now) == BlockSummary(text: "Starts at Work", kind: .off))
    }

    @Test func heldUntilNamesWhatReallyEndsIt() {
        let time = FenceBlock.clock(now.addingTimeInterval(4 * 3600), from: now)
        #expect(FenceState(blocks: [block(.duration)]).heldUntil(at: now) == "Until \(time).")
        #expect(FenceState(blocks: [block(.typing)]).heldUntil(at: now) == "Until you type the code.")
        var there = block(.place, work); there.isThere = true
        #expect(FenceState(blocks: [there]).heldUntil(at: now) == "Until you leave.")
        #expect(FenceState(blocks: [there]).heldUntil(at: now, seesPlaces: false) == "Until Fence can see where you are.")
        #expect(FenceState(blocks: [there, block(.typing)]).heldUntil(at: now) == "Until nothing is locked.")
        #expect(FenceState(blocks: [block(.duration), block(.typing)]).heldUntil(at: now) == "Until nothing is locked.")
    }

    @Test func widgetNeverPromisesAnEndThatIsntOne() {
        let five = FenceBlock.clock(local(21, 17), from: now)
        #expect(words([block(.none, office(17))]).detail == "Until \(five)")
        #expect(words([block(.none, office(17)), block()]).detail == "On", "one of them has no end")
        #expect(words([block(.duration)]).detail.hasPrefix("Locked until"), "it stays on after the lock")
        #expect(words([block(.typing)]).detail == "Locked")
        #expect(words([block()]).symbol != "lock.fill", "on isn't locked")
        #expect(words([block(name: "Feeds")]).title == "Feeds")
        #expect(words([block()], hasAccess: false).title == "Fence needs you")
        #expect(words([], hasAccess: false).title == "All quiet")
        #expect(StatusWords(state: nil, hasAccess: true, at: now).title == "Fence")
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
    private func on(_ apps: Range<Int>, _ method: LockMethod, _ minutesAgo: Double, mode: FenceBlock.Mode = .block) -> FenceBlock {
        var block = FenceBlock(name: "Apps", mode: mode)
        block.selection.applicationTokens = tokens(apps)
        block.lock.method = method
        block.switchOn(at: now.addingTimeInterval(-minutesAgo * 60))
        return block
    }

    @Test func neverAsksForMoreThanIOSTakes() {
        let locked = on(0..<30, .duration, 5), open = on(30..<80, .none, 60)
        let state = FenceState(blocks: [open, locked])
        let plan = EnforcementPlan(state: state, grants: [], now: now)
        #expect(plan.apps.count == EnforcementPlan.limit)
        #expect(plan.apps.isSuperset(of: locked.selection.applicationTokens))
        #expect(state.leftOut(at: now).apps == 30, "and it's said out loud")
        #expect(EnforcementPlan(state: state, grants: [], now: now) == plan, "the app and the monitor agree")
    }

    @Test func anAppInTwoBlocksCountsOnce() {
        let state = FenceState(blocks: [on(0..<40, .none, 5), on(10..<50, .none, 1)])
        #expect(EnforcementPlan(state: state, grants: [], now: now).apps.count == 50)
        #expect(state.leftOut(at: now).apps == 0)
    }

    @Test func growingOneLockCantOpenAnother() {
        let first = on(0..<30, .typing, 9), second = on(30..<48, .typing, 5)
        let state = FenceState(blocks: [first, second])
        var next = state
        next.blocks[0].selection.applicationTokens.formUnion(tokens(100..<102))
        #expect(!state.loosens(to: next, at: now))
        next.blocks[0].selection.applicationTokens.formUnion(tokens(100..<110))
        #expect(state.loosens(to: next, at: now))
    }

    @Test func allowOnlyBlocksAgreeOnWhatsOpen() {
        let both = EnforcementPlan(state: FenceState(blocks: [on(0..<6, .none, 1, mode: .allowOnly), on(4..<9, .none, 2, mode: .allowOnly)]), grants: [], now: now)
        #expect(both.shields.allSatisfy { $0.openApps == tokens(4..<6) })
        let many = EnforcementPlan(state: FenceState(blocks: [on(0..<70, .none, 1, mode: .allowOnly)]), grants: [], now: now)
        #expect(many.shields[0].openApps.count == EnforcementPlan.limit)
    }

    @Test func aBlockSaysWhenItsTooMuch() {
        #expect(on(0..<50, .none, 0).tooMuch == nil)
        #expect(on(0..<51, .none, 0).tooMuch?.contains("51") == true)
    }

    @Test func sitesAloneLeaveAppsOpen() {
        #expect(FenceBlock(sites: ["instagram.com"]).blocksOnlySites)
        #expect(!FenceBlock().blocksOnlySites)
        var block = on(0..<1, .none, 0)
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
        let now = Date.now
        var block = FenceBlock(name: "Work", sites: ["a.com"])
        block.lock.method = .typing
        block.switchOn(at: now)
        #expect(block.lockWords(at: now).line == "Until you type the code")
        block.lock.method = .place
        block.schedule = .place(Place(name: "Home", latitude: 0, longitude: 0))
        #expect(!block.lockWords(at: now).isShut, "not there yet")
        block.isThere = true
        #expect(block.lockWords(at: now) == LockWords(name: "Work", line: "Until you leave Home"))
    }
}
