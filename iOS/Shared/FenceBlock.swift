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
    var retiredLock: RetiredLock?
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
        guard isOn || retiredLock?.isTimeLocked(at: date) == true, !isEmpty else { return false }
        switch schedule {
        case .always: return true
        case .windows: return schedule.isOpen(at: date)
        case .timer: return runEndsAt.map { date < $0 } ?? false
        case .place: return isThere
        case .timeAndPlace(_, _, .both): return isThere && schedule.isOpen(at: date)
        case .timeAndPlace(_, _, .either): return isThere || schedule.isOpen(at: date)
        }
    }

    /// Nil if nothing ends it.
    func end(at date: Date) -> Hold.End? {
        guard isActive(at: date) else { return nil }
        if let end = currentStretch(at: date)?.end { return .at(end) }
        switch schedule {
        case .always, .windows, .timer: return nil
        case .place(let place), .timeAndPlace(_, let place, .both): return .leaving(place)
        case .timeAndPlace(let windows, let place, .either):
            guard windows.isOpen(at: date) else { return .leaving(place) }
            return windows.stretch(at: date) == nil ? nil : .later
        }
    }

    func retiredHold(at date: Date) -> Hold? {
        guard let old = retiredLock else { return nil }
        if let end = old.engagedUntil, date < end { return Hold(end: .at(end), takesCode: false) }
        guard isOn else { return nil }
        switch old.method {
        case .typing: return !schedule.isTimer || isActive(at: date) ? Hold(takesCode: true) : nil
        case .place: return isThere ? schedule.place.map { Hold(end: .leaving($0), takesCode: false) } : nil
        case .none, .duration, .untilTime: return nil
        }
    }

    func currentStretch(at date: Date) -> DateInterval? {
        guard isActive(at: date) else { return nil }
        switch schedule {
        case .always, .place: return nil
        case .windows, .timeAndPlace(_, _, .both): return schedule.stretch(at: date)
        // While they're there, nobody knows when it ends.
        case .timeAndPlace(_, _, .either): return isThere ? nil : schedule.stretch(at: date)
        case .timer(let minutes):
            guard let runEndsAt else { return nil }
            return DateInterval(start: min(date, runEndsAt.addingTimeInterval(-Double(minutes) * 60)), end: runEndsAt)
        }
    }

    func nextStart(after date: Date) -> Date? {
        guard isOn else { return nil }
        // Its hours start nothing while they're somewhere else.
        if case .timeAndPlace(_, _, .both) = schedule, !isThere { return nil }
        return schedule.nextOpening(after: date)
    }

    /// Follows "Starts": "9:00", "at Work", "9:00 at Work" or "9:00 or at Work".
    func startsWhen(from date: Date) -> String? {
        guard isOn, !isActive(at: date) else { return nil }
        let time = schedule.nextOpening(after: date).map { Self.clock($0, from: date) }, place = schedule.place.map { "at \($0.title)" }
        guard case .timeAndPlace(_, _, let match) = schedule else { return time ?? place }
        if match == .both, schedule.isOpen(at: date) { return place }
        return [time, place].compactMap { $0 }.joined(separator: match == .both ? " " : " or ")
    }

    // MARK: Changes

    mutating func switchOn(at date: Date) {
        isOn = true
        onSince = date
        if case .timer(let minutes) = schedule { runEndsAt = date.addingTimeInterval(Double(minutes) * 60) }
    }

    mutating func switchOff() {
        isOn = false
        onSince = nil
        runEndsAt = nil
        retiredLock = nil
    }

    mutating func settle(at date: Date) {
        if retiredHold(at: date) == nil { retiredLock = nil }
        if schedule.isTimer, isOn, retiredLock?.isTimeLocked(at: date) != true, runEndsAt.map({ date >= $0 }) ?? true { switchOff() }
    }

    func isAtLeastAsStrict(as old: FenceBlock) -> Bool {
        guard mode == old.mode, schedule == old.schedule, Set(sites).isSuperset(of: old.sites) else { return false }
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
            if let place = schedule.place, !schedule.isOpen(at: date) { return "On while you’re at \(place.title)" }
            return "On"
        }
        if isOn, isEmpty { return "Nothing chosen yet" }
        return startsWhen(from: date).map { "Starts \($0)" } ?? "Off"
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
        retiredLock = read(.retiredLock, RetiredLock?.none) ?? (try? decoder.container(keyedBy: RetiredLock.Key.self).decode(RetiredLock.self, forKey: .lock))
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
    var lock = FenceLock()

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

    /// If Fence can't see where someone is, they count as there. Otherwise, turning Location off would be a way out.
    mutating func settle(at date: Date, seesPlaces: Bool) {
        lock.settle(at: date)
        for index in blocks.indices {
            blocks[index].settle(at: date)
            if !seesPlaces, blocks[index].isOn, blocks[index].schedule.place != nil { blocks[index].isThere = true }
        }
    }

    func active(at date: Date) -> [FenceBlock] { blocks.filter { $0.isActive(at: date) } }

    // MARK: What's locked

    func hold(on block: FenceBlock, at date: Date) -> Hold? { hold(on: block, at: date, with: true) }

    private func hold(on block: FenceBlock, at date: Date, with retired: Bool) -> Hold? {
        var own = block.isOn ? lock.hold(at: date) : nil
        if lock.when == .withBlocks, block.isActive(at: date) { own = Hold(end: block.end(at: date), wayOut: lock.wayOut) }
        return strictest([own, retired ? block.retiredHold(at: date) : nil], at: date)
    }

    private func strictest(_ holds: [Hold?], at date: Date) -> Hold? {
        .strictest(holds.compactMap { $0 }.filter { !($0.takesCode && lock.isOpen(at: date)) })
    }

    /// On everything Protection holds, the switches included.
    func hold(at date: Date) -> Hold? { strictest([lock.hold(at: date)] + blocks.map { hold(on: $0, at: date) }, at: date) }
    func isLocked(at date: Date) -> Bool { hold(at: date) != nil }

    /// Without what's left of the old locks. While there is one, the lock stays as it is.
    func ownHold(at date: Date) -> Hold? { strictest([lock.hold(at: date)] + blocks.map { hold(on: $0, at: date, with: false) }, at: date) }

    /// One lock can run on into the next.
    func lockedUntil(at date: Date) -> Date? {
        guard var end = hold(at: date)?.until else { return nil }
        while let next = hold(at: end) {
            guard let later = next.until, later > end, later.timeIntervalSince(date) < 7 * 86_400 else { return nil }
            end = later
        }
        return end
    }

    /// As if the code had never opened it.
    var shut: FenceState {
        var state = self
        state.lock.openedAt = nil
        return state
    }

    /// Checked for every change, since iOS's limits mean adding can push others out.
    func loosens(to next: FenceState, at date: Date) -> Bool {
        if ownHold(at: date) != nil, next.lock != lock { return true }
        for old in blocks {
            guard let held = hold(on: old, at: date) else { continue }
            guard let new = next.blocks.first(where: { $0.id == old.id }), new.isAtLeastAsStrict(as: old),
                  let after = next.hold(on: new, at: date), held.takesCode || !after.takesCode else { return true }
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
        // Saves from before there was one lock don't have it.
        lock = box.contains(.lock) ? (try? box.decode(FenceLock.self, forKey: .lock)) ?? FenceLock(when: .always) : FenceLock(replacing: blocks.compactMap(\.retiredLock))
    }
}
