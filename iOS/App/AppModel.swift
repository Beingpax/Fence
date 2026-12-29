import ActivityKit
@preconcurrency import FamilyControls
import Combine
import Observation
import SwiftUI
import UserNotifications
import WidgetKit

enum AppTab: String { case today, blocks, protection, journal }

struct PauseRequest: Identifiable, Equatable {
    var id = UUID()
    var target: ReachTarget?
    var visits = 0
    var isAfterAccess = false
    var isPractice = false
}

enum Lockable: Identifiable, Equatable {
    case block(FenceBlock), fence

    var id: UUID? { block?.id }
    var block: FenceBlock? { if case .block(let block) = self { block } else { nil } }
}

@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    private(set) var state: FenceState
    private(set) var grants: [AccessGrant] = []
    private(set) var journal: [JournalEntry] = []
    private(set) var now = Date()
    private(set) var authorization = AuthorizationStatus.notDetermined
    private(set) var hasOnboarded: Bool

    var tab = AppTab.today
    var pause: PauseRequest?
    var locking: Lockable?
    var unlocking: Lockable?
    var needsLocation: FenceBlock?
    @ObservationIgnored private var waitsForLocation: UUID?

    @ObservationIgnored private var unsettled: (request: PauseRequest, reason: UrgeReason?)?
    @ObservationIgnored private var leftAt = Date.distantPast
    @ObservationIgnored private var clock: Timer?
    @ObservationIgnored private var watching: AnyCancellable?
    @ObservationIgnored private var hasState = false

    private init() {
        #if DEBUG
        DebugLaunch.prepare()
        #endif
        state = FenceState()
        hasOnboarded = Shared.defaults.bool(forKey: Preference.onboardedKey)
        authorization = AuthorizationCenter.shared.authorizationStatus
        watching = AuthorizationCenter.shared.$authorizationStatus
            .receive(on: DispatchQueue.main)
            .sink { status in MainActor.assumeIsolated { AppModel.shared.authorizationChanged(to: status) } }
        readState()
    }

    private func readState() {
        switch FenceState.saved() {
        case .state(let saved): (state, hasState) = (saved, true)
        case .none: hasState = true
        case .unreadable: Shared.log.error("Saved blocks can't be read yet; holding what's held")
        }
    }

    // MARK: Reading

    var isAuthorized: Bool {
        #if DEBUG
        if let looks = DebugLaunch.looksAuthorized { return looks }
        #endif
        return authorization == .approved || authorization == .approvedWithDataAccess
    }
    var active: [FenceBlock] { state.active(at: now) }
    var isUp: Bool { isAuthorized && !active.isEmpty }
    var isLocked: Bool { state.isLocked(at: now) }
    var held: [Guardrail] { isAuthorized && isLocked ? Guardrail.allCases.filter(state.guardrails.contains) : [] }

    var upNext: (block: FenceBlock, start: Date)? {
        state.blocks.filter { !$0.isActive(at: now) }
            .compactMap { block in block.nextStart(after: now).map { (block, $0) } }
            .min { $0.1 < $1.1 }
    }

    // MARK: Life cycle

    func launched() {
        guard hasState else { return }
        if blind == nil { PlaceWatcher.shared.follow(state.blocks) } else { settle(); enforce() }
    }

    func becameActive() {
        if !hasState {
            hasOnboarded = Shared.defaults.bool(forKey: Preference.onboardedKey)
            readState()
            // The phone is unlocked now, so a file that still can't be read is broken for good.
            if !hasState { FenceState.setAside(); hasState = true }
        }
        refresh()
        PlaceWatcher.shared.look()
        clock?.invalidate()
        clock = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in
            MainActor.assumeIsolated { AppModel.shared.tick() }
        }
        if hasOnboarded, let reach = PendingReach.take() { present(reach) }
        else if unsettled != nil, now.timeIntervalSince(leftAt) > 120 { unsettled = nil; pause = nil }
    }

    func wentAway() {
        clock?.invalidate()
        clock = nil
        leftAt = .now
        waitsForLocation = nil
        if let (request, reason) = unsettled { record(JournalEntry(id: request.id, target: request.target, outcome: .left, reason: reason?.rawValue)); if pause == nil { unsettled = nil } }
        else if let pause, !pause.isPractice { self.pause = nil }
    }

    func refresh() {
        now = .now
        grants = AccessGrant.load()
        journal = Journal.load()
        settle()
        enforce()
        endFinishedActivities()
    }

    private func tick() {
        let before = snapshot
        now = .now
        grants.removeAll { !$0.isRunning(at: now) }
        settle()
        if snapshot != before { enforce() }
    }

    private var snapshot: [String] {
        state.blocks.map { "\($0.id)\($0.isOn)\($0.isActive(at: now))\(state.hold(on: $0, at: now) != nil)" } + ["\(isLocked)"] + grants.map(\.id.uuidString)
    }

    private func settle() {
        guard hasState else { return }
        var next = state
        next.settle(at: now, seesPlaces: canSeePlaces)
        if next != state { state = next; state.save() }
    }

    func summary(_ block: FenceBlock) -> BlockSummary { state.summary(block, at: now, hasAccess: isAuthorized, seesPlaces: canSeePlaces) }
    func hold(on block: FenceBlock) -> Hold? { state.hold(on: block, at: now) }

    private func enforce() {
        Shared.defaults.set(isAuthorized, forKey: Preference.accessKey)
        WidgetCenter.shared.reloadAllTimelines()
        guard hasState, !Shared.isTrial else { return }
        PlaceWatcher.shared.follow(state.blocks)
        guard isAuthorized else { return }
        let task = BackgroundTask()
        ScreenTimeQueue.shared.apply(EnforcementPlan(state: state, grants: grants, now: now), Wakeup.plan(state: state, grants: grants, now: now)) {
            Task { @MainActor in task.end() }
        }
    }

    private func commit() {
        guard hasState else { return }
        now = .now
        state.settle(at: now, seesPlaces: canSeePlaces)
        state.save()
        enforce()
    }

    // MARK: Places

    var canSeePlaces: Bool {
        #if DEBUG
        if DebugLaunch.looksBlind { return false }
        #endif
        return Shared.isTrial || PlaceWatcher.shared.access == .ready
    }
    var blind: FenceBlock? { canSeePlaces ? nil : state.blocks.first { $0.isOn && $0.schedule.place != nil } }

    @discardableResult
    func placed(_ id: UUID, isThere: Bool) -> Bool {
        guard hasState, let index = state.blocks.firstIndex(where: { $0.id == id }), state.blocks[index].isThere != isThere else { return false }
        Shared.log.info("\(isThere ? "Arrived at" : "Left", privacy: .public) a block's place")
        withAnimation(.spring(duration: 0.4)) { state.blocks[index].isThere = isThere; commit() }
        return true
    }

    func placeAccessChanged() {
        now = .now
        settle()
        enforce()
        if canSeePlaces, let block = waitsForLocation.flatMap(block) { waitsForLocation = nil; askToTurnOn(block) }
    }

    // MARK: Permission

    private func authorizationChanged(to status: AuthorizationStatus) {
        guard status != authorization else { return }
        authorization = status
        enforce()
    }

    func requestAuthorization() async throws {
        try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
        authorization = AuthorizationCenter.shared.authorizationStatus
        if isAuthorized { enforce() }
    }

    func putUpFirstFence(_ block: FenceBlock) {
        state.blocks.append(block)
        turnOn(block.id)
        Shared.defaults.set(true, forKey: Preference.onboardedKey)
    }

    func finishOnboarding() {
        Shared.defaults.set(true, forKey: Preference.onboardedKey)
        withAnimation(.easeInOut(duration: 0.5)) { hasOnboarded = true }
    }

    // MARK: Blocks

    func block(_ id: UUID) -> FenceBlock? { state.blocks.first { $0.id == id } }

    func askToTurnOn(_ block: FenceBlock) {
        guard block.schedule.place == nil || canSeePlaces else {
            guard PlaceWatcher.shared.canAsk else { return needsLocation = block }
            // Carries on from `placeAccessChanged` if they say yes.
            waitsForLocation = block.id
            Task {
                await PlaceWatcher.shared.ask()
                if PlaceWatcher.shared.access == .off { waitsForLocation = nil; needsLocation = block }
            }
            return
        }
        if state.lock.when == .withBlocks || turningOn(block).hold != nil { locking = .block(block) } else { turnOn(block.id) }
    }

    /// The block as it would be, and what would hold it.
    func turningOn(_ block: FenceBlock) -> (block: FenceBlock, hold: Hold?) {
        var on = block
        on.switchOn(at: now)
        var next = state.shut
        next.blocks.removeAll { $0.id == block.id }
        next.blocks.append(on)
        next.settle(at: now, seesPlaces: canSeePlaces)
        on = next.blocks.last ?? on
        return (on, next.hold(on: on, at: now))
    }

    func turnOn(_ id: UUID) {
        guard let index = state.blocks.firstIndex(where: { $0.id == id }), state.hold(on: state.blocks[index], at: .now) == nil else { return }
        withAnimation(.spring(duration: 0.4)) {
            state.blocks[index].switchOn(at: .now)
            if state.lock.when != .byHand { state.lock.openedAt = nil }
            commit()
        }
    }

    func askToTurnOff(_ block: FenceBlock) {
        if state.hold(on: block, at: .now) != nil {
            unlocking = .block(block)
            Haptics.shared.refuse()
        } else {
            turnOff(block.id)
        }
    }

    private func turnOff(_ id: UUID) {
        guard let index = state.blocks.firstIndex(where: { $0.id == id }) else { return }
        withAnimation(.spring(duration: 0.4)) { state.blocks[index].switchOff(); commit() }
    }

    func unlockedWithCode(_ what: Lockable) {
        switch what {
        case .block(let block):
            guard let block = self.block(block.id), state.hold(on: block, at: .now)?.takesCode != false else { return }
            turnOff(block.id)
        case .fence:
            guard state.hold(at: .now)?.takesCode == true else { return }
            withAnimation(.spring(duration: 0.4)) { state.lock.engagedUntil = nil; state.lock.openedAt = .now; commit() }
        }
    }

    func canSave(_ block: FenceBlock) -> Bool { !state.loosens(to: saving(block), at: .now) }

    private func saving(_ block: FenceBlock) -> FenceState {
        var next = state, new = block
        guard let index = next.blocks.firstIndex(where: { $0.id == block.id }) else {
            next.blocks.append(new)
            return next
        }
        let old = next.blocks[index]
        // The switch, the lock's clock and where they are aren't the editor's to change.
        (new.isOn, new.onSince, new.runEndsAt) = (old.isOn, old.onSince, old.runEndsAt)
        new.isThere = old.isThere && old.schedule.place == new.schedule.place
        new.retiredLock = old.retiredLock
        if new.isOn, new.schedule != old.schedule {
            if case .timer(let minutes) = new.schedule { new.runEndsAt = Date.now.addingTimeInterval(Double(minutes) * 60) } else { new.runEndsAt = nil }
        }
        next.blocks[index] = new
        return next
    }

    func save(_ block: FenceBlock) {
        guard canSave(block) else { return Haptics.shared.refuse() }
        var next = saving(block)
        let old = self.block(block.id)
        var locksNow = false
        // Changed so that it would lock on the spot, which takes holding the button.
        if let old, old.isOn, let index = next.blocks.firstIndex(where: { $0.id == block.id }) {
            locksNow = state.shut.hold(on: old, at: .now) == nil && next.shut.hold(on: next.blocks[index], at: .now) != nil
            if locksNow { next.blocks[index].switchOff() }
        }
        state = next
        commit()
        guard locksNow, let saved = self.block(block.id) else { return }
        Task {
            // Once the editor has gone: one sheet at a time.
            try? await Task.sleep(for: .seconds(0.7))
            askToTurnOn(saved)
        }
    }

    func delete(_ id: UUID) {
        guard let block = block(id), state.hold(on: block, at: .now) == nil else { return Haptics.shared.refuse() }
        withAnimation { state.blocks.removeAll { $0.id == id }; commit() }
    }

    // MARK: Protection

    func canChange(_ rail: Guardrail) -> Bool { !isLocked || !state.guardrails.contains(rail) }

    var canChangeLock: Bool { state.ownHold(at: now) == nil }

    /// What would be held the moment this lock is saved.
    func holding(with lock: FenceLock) -> Hold? {
        var next = state
        next.lock = lock
        (next.lock.openedAt, next.lock.engagedUntil) = (nil, nil)
        return next.ownHold(at: now)
    }

    func set(_ lock: FenceLock, _ rails: Set<Guardrail>) {
        guard canChangeLock, !isLocked || rails.isSuperset(of: state.guardrails) else { return Haptics.shared.refuse() }
        withAnimation(.spring(duration: 0.4)) {
            (state.lock, state.guardrails) = (lock, rails)
            (state.lock.openedAt, state.lock.engagedUntil) = (nil, nil)
            commit()
        }
    }

    /// All that's possible while it's locked.
    func add(_ rails: Set<Guardrail>) {
        withAnimation(.spring(duration: 0.4)) { state.guardrails.formUnion(rails); commit() }
    }

    func lockByHand(_ lock: FenceLock) {
        guard canChangeLock, lock.when == .byHand else { return Haptics.shared.refuse() }
        withAnimation(.spring(duration: 0.4)) {
            state.lock = lock
            (state.lock.openedAt, state.lock.engagedUntil) = (nil, lock.deadline(from: .now))
            commit()
        }
    }

    // MARK: The pause

    private func present(_ reach: PendingReach) {
        present(PauseRequest(target: reach.target, visits: Journal.recentReaches(for: reach.target),
                             isAfterAccess: Journal.accessJustEnded(for: reach.target, within: 300)))
    }

    func present(_ request: PauseRequest) {
        unsettled = request.isPractice ? nil : (request, nil)
        pause = request
    }

    func canOpen(_ request: PauseRequest) -> Bool { request.target.map { state.canOpen($0, at: now) } ?? true }

    func answered(_ request: PauseRequest, with reason: UrgeReason?) {
        if unsettled?.request.id == request.id { unsettled?.reason = reason }
    }

    func turnedBack(_ request: PauseRequest, reason: UrgeReason?, note: String) {
        guard !request.isPractice else { return }
        unsettled = nil
        record(JournalEntry(id: request.id, target: request.target, outcome: .turnedBack, reason: reason?.rawValue, note: note.isEmpty ? nil : note))
    }

    /// False if iOS won't promise to end it.
    func openAccess(_ request: PauseRequest, minutes: Int, note: String) async -> Bool {
        guard !request.isPractice, let target = request.target else { return true }
        let start = Date.now
        let grant = AccessGrant(target: target, start: start, end: start.addingTimeInterval(Double(minutes) * 60))
        let next = grants.filter { $0.target != target && $0.isRunning(at: start) } + [grant]
        if !Shared.isTrial {
            let wakeups = Wakeup.plan(state: state, grants: next, now: start)
            guard wakeups.contains(where: { $0.name == grant.wakeupName }),
                  let refused = await ScreenTimeQueue.shared.time(wakeups, within: 8), !refused.contains(grant.wakeupName),
                  !Task.isCancelled, AccessGrant.save(next) else { return false }
        }
        grants = next
        unsettled = nil
        record(JournalEntry(id: request.id, target: target, outcome: .access, reason: UrgeReason.needed.rawValue, note: note, minutes: minutes))
        now = .now
        enforce()
        startActivity(for: grant, note: note)
        announceEnd(of: grant)
        return true
    }

    private func record(_ entry: JournalEntry) {
        Journal.append(entry)
        journal = Journal.merged(journal + [entry])
    }

    private func isBlockedAfter(_ grant: AccessGrant) -> Bool { state.active(at: grant.end).contains { $0.covers(grant.target) } }

    private func startActivity(for grant: AccessGrant, note: String) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let content = ActivityContent(state: AccessActivityAttributes.ContentState(start: grant.start, end: grant.end, note: note, isBlockedAfter: isBlockedAfter(grant)), staleDate: grant.end)
        do { _ = try Activity.request(attributes: AccessActivityAttributes(), content: content) } catch {
            Shared.log.error("Live Activity: \(error, privacy: .public)")
        }
    }

    private func endFinishedActivities() {
        let running = Set(grants.map(\.end))
        Task {
            for activity in Activity<AccessActivityAttributes>.activities where !running.contains(activity.content.state.end) {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    func canAskForNotifications() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .notDetermined
    }

    func remindWhenAccessEnds() async {
        guard (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) == true else { return }
        Shared.defaults.set(true, forKey: Preference.notificationsKey)
        grants.forEach(announceEnd)
    }

    private func announceEnd(of grant: AccessGrant) {
        guard Preference.isOn(Preference.notificationsKey) else { return }
        let content = UNMutableNotificationContent()
        content.title = "Time’s up."
        content.body = isBlockedAfter(grant) ? "It’s blocked again now." : "Nothing is blocking it any more."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, grant.end.timeIntervalSinceNow), repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "access.\(grant.id)", content: content, trigger: trigger))
    }
}

@MainActor
private final class BackgroundTask {
    private var id = UIBackgroundTaskIdentifier.invalid

    init() { id = UIApplication.shared.beginBackgroundTask(withName: "Holding") { [weak self] in MainActor.assumeIsolated { self?.end() } } }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}
