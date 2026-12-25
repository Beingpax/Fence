import Foundation
@preconcurrency import FamilyControls
@preconcurrency import ManagedSettings

struct FenceBlock: Codable, Identifiable, Equatable {
    enum Mode: String, Codable, CaseIterable { case block, allowOnly }

    var id = UUID()
    var name = ""
    var symbol = "hand.raised.fill"
    var tint = BlockTint.indigo
    var isOn = false

    var mode = Mode.block
    /// Opaque: Fence never learns their names.
    var selection = FamilyActivitySelection()
    var sites: [String] = []

    var schedule = BlockSchedule.always
    var lock = BlockLock()
    var runEndsAt: Date?
    var onSince: Date?
    var isThere = false
    var createdAt = Date()

    var isEmpty: Bool {
        selection.applicationTokens.isEmpty && selection.categoryTokens.isEmpty && selection.webDomainTokens.isEmpty
            && sites.isEmpty
    }

    // MARK: Now

    func isActive(at date: Date) -> Bool {
        guard isOn || lock.isTimeLocked(at: date), !isEmpty else { return false }
        switch schedule {
        case .always: return true
        case .windows(let windows): return windows.contains { $0.current(at: date) != nil }
        case .timer: return runEndsAt.map { date < $0 } ?? false
        case .place: return isThere
        }
    }

    func isLocked(at date: Date) -> Bool {
        if lock.isTimeLocked(at: date) { return true }
        guard isOn else { return false }
        switch lock.method {
        case .typing: return !schedule.isTimer || (runEndsAt.map { date < $0 } ?? false)
        case .place: return schedule.place != nil && isThere
        case .none, .duration, .untilTime: return false
        }
    }

    func currentStretch(at date: Date) -> DateInterval? {
        guard isActive(at: date) else { return nil }
        switch schedule {
        case .always, .place: return nil
        case .windows(let windows):
            return windows.compactMap { $0.current(at: date) }.max { $0.end < $1.end }
        case .timer(let minutes):
            guard let runEndsAt else { return nil }
            return DateInterval(start: min(date, runEndsAt.addingTimeInterval(-Double(minutes) * 60)), end: runEndsAt)
        }
    }

    func nextStart(after date: Date) -> Date? {
        guard isOn, case .windows(let windows) = schedule else { return nil }
        return windows.compactMap { $0.nextStart(after: date) }.min()
    }

    // MARK: Changes

    mutating func switchOn(at date: Date) {
        isOn = true
        onSince = date
        if case .timer(let minutes) = schedule { runEndsAt = date.addingTimeInterval(Double(minutes) * 60) }
        lock.engagedUntil = lockDeadline(from: date)
    }

    /// Never past the end of a timed run.
    func lockDeadline(from date: Date) -> Date? {
        guard let deadline = lock.deadline(from: date) else { return nil }
        if case .timer(let minutes) = schedule { return min(deadline, date.addingTimeInterval(Double(minutes) * 60)) }
        return deadline
    }

    mutating func switchOff() {
        isOn = false
        onSince = nil
        runEndsAt = nil
        lock.engagedUntil = nil
    }

    mutating func settle(at date: Date) {
        if let end = lock.engagedUntil, date >= end { lock.engagedUntil = nil }
        if schedule.isTimer, isOn, !lock.isTimeLocked(at: date), runEndsAt.map({ date >= $0 }) ?? true { switchOff() }
    }

    func isAtLeastAsStrict(as old: FenceBlock) -> Bool {
        guard mode == old.mode, schedule == old.schedule, lock.hasSameSettings(as: old.lock),
              Set(sites).isSuperset(of: old.sites) else { return false }
        switch mode {
        case .block:
            return selection.applicationTokens.isSuperset(of: old.selection.applicationTokens)
                && selection.categoryTokens.isSuperset(of: old.selection.categoryTokens)
                && selection.webDomainTokens.isSuperset(of: old.selection.webDomainTokens)
        case .allowOnly:
            return selection.applicationTokens.isSubset(of: old.selection.applicationTokens)
        }
    }

    // MARK: Words

    func status(at date: Date) -> String {
        if isActive(at: date) {
            if let end = currentStretch(at: date)?.end { return "On until \(Self.clock(end, from: date))" }
            if let place = schedule.place { return "On while you’re at \(place.title)" }
            return "On"
        }
        if isOn, isEmpty { return "Nothing chosen yet" }
        if let next = nextStart(after: date) { return "Starts \(Self.clock(next, from: date))" }
        if isOn, let place = schedule.place { return "Starts at \(place.title)" }
        return "Off"
    }

    func lockStatus(at date: Date) -> String? {
        if let end = lock.engagedUntil, date < end { return "Locked until \(Self.clock(end, from: date))" }
        guard isLocked(at: date) else { return nil }
        if lock.method == .place, let place = schedule.place { return "Locked until you leave \(place.title)" }
        return "Locked with a code"
    }

    static func clock(_ date: Date, from now: Date) -> String {
        let calendar = Calendar.current
        let time = date.formatted(date: .omitted, time: .shortened)
        if calendar.isDate(date, inSameDayAs: now) { return time }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(date, inSameDayAs: tomorrow) { return "tomorrow \(time)" }
        if date.timeIntervalSince(now) < 6 * 86_400 { return date.formatted(.dateTime.weekday(.abbreviated).hour().minute()) }
        return date.formatted(.dateTime.month(.abbreviated).day().hour().minute())
    }

    var contents: String {
        func count(_ n: Int, _ one: String, _ many: String) -> String? { n == 0 ? nil : "\(n) \(n == 1 ? one : many)" }
        if mode == .allowOnly {
            let open = count(selection.applicationTokens.count, "app", "apps").map { "Only \($0) open" } ?? "Every app blocked"
            return [open, count(sites.count, "site", "sites").map { "\($0) blocked" }]
                .compactMap { $0 }.joined(separator: " · ")
        }
        let parts = [
            count(selection.applicationTokens.count, "app", "apps"),
            count(selection.categoryTokens.count, "category", "categories"),
            count(selection.webDomainTokens.count + sites.count, "site", "sites"),
        ].compactMap { $0 }
        return parts.isEmpty ? "Nothing chosen yet" : parts.joined(separator: " · ")
    }
}

enum BlockTint: String, Codable, CaseIterable, Identifiable, Sendable {
    case indigo, blue, teal, green, orange, pink, purple, graphite
    var id: String { rawValue }
}

extension FenceBlock {
    /// Falls back field by field: a block that couldn't be read would stop blocking.
    init(from decoder: Decoder) throws {
        self.init()
        let box = try decoder.container(keyedBy: CodingKeys.self)
        id = try box.decode(UUID.self, forKey: .id)
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T { (try? box.decode(T.self, forKey: key)) ?? fallback }
        name = read(.name, name)
        symbol = read(.symbol, symbol)
        tint = read(.tint, tint)
        isOn = read(.isOn, isOn)
        mode = read(.mode, mode)
        selection = read(.selection, selection)
        sites = read(.sites, sites)
        if let old = try? decoder.container(keyedBy: RetiredList.Key.self), let names = try? old.decode([String].self, forKey: .lists) {
            sites += RetiredList.allCases.filter { names.contains($0.rawValue) }.flatMap(\.sites).filter { !sites.contains($0) }
        }
        schedule = read(.schedule, schedule)
        lock = read(.lock, lock)
        runEndsAt = read(.runEndsAt, Date?.none)
        onSince = read(.onSince, Date?.none)
        isThere = read(.isThere, isThere)
        createdAt = read(.createdAt, createdAt)
    }
}

struct FenceState: Codable, Equatable {
    static let file = "state.json"
    static let backup = "state.backup.json"

    var blocks: [FenceBlock] = []
    var guardrails = Guardrail.defaults

    /// Unreadable isn't empty: iOS keeps files sealed until the first unlock after a restart.
    enum Saved { case none, state(FenceState), unreadable }

    static func saved() -> Saved {
        for name in [file, backup] { if let state = Shared.read(FenceState.self, from: name) { return .state(state) } }
        return Shared.exists(file) || Shared.exists(backup) ? .unreadable : .none
    }

    static func load() -> FenceState? { if case .state(let state) = saved() { state } else { nil } }

    static func setAside() {
        for name in [file, backup] {
            Shared.remove("broken." + name)
            try? FileManager.default.moveItem(at: Shared.url(name), to: Shared.url("broken." + name))
        }
    }

    @discardableResult
    func save() -> Bool {
        guard Shared.write(self, to: Self.file) else { return false }
        // Written second, so one good copy always exists.
        return Shared.write(self, to: Self.backup)
    }

    func active(at date: Date) -> [FenceBlock] { blocks.filter { $0.isActive(at: date) } }
    func isLocked(at date: Date) -> Bool { blocks.contains { $0.isLocked(at: date) } }
    func lockedUntil(at date: Date) -> Date? {
        let locked = blocks.filter { $0.isLocked(at: date) }
        guard !locked.isEmpty, locked.allSatisfy({ $0.lock.isTimeLocked(at: date) }) else { return nil }
        return locked.compactMap(\.lock.engagedUntil).max()
    }

    /// Checked for every change, since iOS's limits mean adding can push others out.
    func loosens(to next: FenceState, at date: Date) -> Bool {
        for old in blocks where old.isLocked(at: date) {
            guard let new = next.blocks.first(where: { $0.id == old.id }), new.isAtLeastAsStrict(as: old), new.isLocked(at: date) else { return true }
        }
        let before = heldByLocks(at: date), after = next.heldByLocks(at: date)
        return !Set(after.typedSites).isSuperset(of: before.typedSites) || !after.apps.isSuperset(of: before.apps) || !after.pickedSites.isSuperset(of: before.pickedSites)
    }
}

extension FenceState {
    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        self.init(blocks: try box.decode([FenceBlock].self, forKey: .blocks),
                  // By name, so a retired one is skipped rather than fatal.
                  guardrails: (try? box.decode([String].self, forKey: .guardrails)).map { Set($0.compactMap(Guardrail.init)) } ?? Guardrail.defaults)
    }
}
