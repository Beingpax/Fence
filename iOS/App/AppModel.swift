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
    var locking: FenceBlock?
    var unlocking: FenceBlock?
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
        PlaceWatcher.shared.follow(state.blocks)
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
        state.blocks.map { "\($0.id)\($0.isOn)\($0.isActive(at: now))\($0.isLocked(at: now))" } + grants.map(\.id.uuidString)
    }

    private func settle() {
        guard hasState else { return }
        var next = state
        for index in next.blocks.indices {
            next.blocks[index].settle(at: now)
            // Hiding where you are isn't leaving: a place lock holds until Fence can see again.
            if !canSeePlaces, next.blocks[index].isOn, next.blocks[index].lock.method == .place { next.blocks[index].isThere = true }
        }
        if next != state { state = next; state.save() }
    }

    func summary(_ block: FenceBlock) -> BlockSummary { block.summary(at: now, hasAccess: isAuthorized, seesPlaces: canSeePlaces) }
    func hindrance(_ block: FenceBlock) -> String? { block.hindrance(hasAccess: isAuthorized, seesPlaces: canSeePlaces) }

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
        if block.lock.method == .none { turnOn(block.id) } else { locking = block }
    }

    func turnOn(_ id: UUID) {
        if let block = block(id) { turnOn(block, with: block.lock) }
    }

    func turnOn(_ block: FenceBlock, with lock: BlockLock) {
        guard let index = state.blocks.firstIndex(where: { $0.id == block.id }), !state.blocks[index].isLocked(at: .now) else { return }
        withAnimation(.spring(duration: 0.4)) {
            state.blocks[index].lock = lock
            state.blocks[index].switchOn(at: .now)
            commit()
        }
    }

    func askToTurnOff(_ block: FenceBlock) {
        if block.isLocked(at: .now) {
            unlocking = block
            Haptics.shared.refuse()
        } else {
            turnOff(block.id)
        }
    }

    private func turnOff(_ id: UUID) {
        guard let index = state.blocks.firstIndex(where: { $0.id == id }) else { return }
        withAnimation(.spring(duration: 0.4)) { state.blocks[index].switchOff(); commit() }
    }

    /// Never ends a timed lock.
    func unlockedWithCode(_ id: UUID) {
        guard let block = block(id), !block.lock.isTimeLocked(at: .now) else { return }
        turnOff(id)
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
        new.lock.engagedUntil = old.lock.engagedUntil
        if new.isOn, new.schedule != old.schedule {
            if case .timer(let minutes) = new.schedule { new.runEndsAt = Date.now.addingTimeInterval(Double(minutes) * 60) } else { new.runEndsAt = nil }
        }
        // A new lock on a block that's already on has to be confirmed first.
        if needsHolding(new, instead: old) { new.lock = old.lock.method == .place && new.schedule.place == nil ? BlockLock(method: .none) : old.lock }
        next.blocks[index] = new
        return next
    }

    private func needsHolding(_ new: FenceBlock, instead old: FenceBlock) -> Bool {
        old.isOn && !old.isLocked(at: .now) && new.lock.method != .none && !new.lock.hasSameSettings(as: old.lock)
    }

    func save(_ block: FenceBlock) {
        guard canSave(block) else { return Haptics.shared.refuse() }
        let old = self.block(block.id)
        state = saving(block)
        commit()
        guard let old, needsHolding(block, instead: old) else { return }
        Task {
            // Once the editor has gone: one sheet at a time.
            try? await Task.sleep(for: .seconds(0.7))
            locking = block
        }
    }

    func delete(_ id: UUID) {
        guard let block = block(id), !block.isLocked(at: .now) else { return Haptics.shared.refuse() }
        withAnimation { state.blocks.removeAll { $0.id == id }; commit() }
    }

    // MARK: Protection

    func canChange(_ rail: Guardrail) -> Bool { !isLocked || !state.guardrails.contains(rail) }

    func set(_ rail: Guardrail, _ on: Bool) {
        guard canChange(rail) else { return Haptics.shared.refuse() }
        if on { state.guardrails.insert(rail) } else { state.guardrails.remove(rail) }
        commit()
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
