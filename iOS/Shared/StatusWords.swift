import Foundation

struct BlockSummary: Equatable {
    enum Kind { case stuck, locked, on, off }
    var text: String
    var kind: Kind

    var besideLock: String { text.hasPrefix("Locked until ") ? "Until \(text.dropFirst("Locked until ".count))" : text }
}

extension FenceState {
    func summary(_ block: FenceBlock, at date: Date, hasAccess: Bool = true, seesPlaces: Bool = true) -> BlockSummary {
        if block.isOn, !block.isEmpty, !hasAccess { return BlockSummary(text: "Waiting for Screen Time access", kind: .stuck) }
        let isBlind = block.isOn && !block.isEmpty && block.schedule.place != nil && !seesPlaces
        if let hold = hold(on: block, at: date) {
            let text = switch hold.end {
            case .leaving where isBlind: "Locked until Fence can see where you are"
            case .leaving(let place): "Locked until you leave \(place.title)"
            case .at(let end): "Locked until \(FenceBlock.clock(end, from: date))"
            case .later: "Locked"
            case nil: "Locked with a code"
            }
            return BlockSummary(text: text, kind: .locked)
        }
        let isOn = block.isActive(at: date)
        if isBlind, isOn, block.currentStretch(at: date) == nil { return BlockSummary(text: "On until Fence can see where you are", kind: .on) }
        return BlockSummary(text: block.status(at: date), kind: isOn ? .on : .off)
    }

    func protectionWords(at date: Date, seesPlaces: Bool = true) -> (title: String, line: String) {
        if hold(at: date) != nil { return ("Locked", heldUntil(at: date, seesPlaces: seesPlaces)) }
        if let end = lock.opensUntil, lock.isOpen(at: date), shut.hold(at: end) != nil { return ("Unlocked", "It locks again at \(FenceBlock.clock(end, from: date)).") }
        let line = switch lock.when {
        case .withBlocks: "Locks when a block starts."
        case .schedule: lock.windows.nextOpening(after: date).map { "Locks \(FenceBlock.clockAt($0, from: date))." } ?? "Locks on a schedule."
        case .byHand: "Lock it when you’re ready."
        case .always: "Lock it to start."
        }
        return ("Not locked", line)
    }

    func heldUntil(at date: Date, seesPlaces: Bool = true) -> String {
        if let end = lockedUntil(at: date) { return "Until \(FenceBlock.clock(end, from: date))." }
        switch hold(at: date)?.end {
        case .leaving: return seesPlaces ? "Until you leave." : "Until Fence can see where you are."
        case nil: return "Until you type the code."
        case .at, .later: return "Until nothing is locked."
        }
    }
}

extension FenceState {
    /// When what the widget says could change.
    func moments(from now: Date, to horizon: Date) -> [Date] {
        var moments: Set<Date> = [now]
        func add(_ dates: Date?...) { moments.formUnion(dates.compactMap { $0 }.filter { $0 >= now && $0 < horizon }) }
        add(lock.engagedUntil, lock.opensUntil)
        if lock.when == .schedule {
            let next = lock.windows.nextOpening(after: now)
            add(lock.windows.stretch(at: now)?.end, next, next.flatMap { lock.windows.stretch(at: $0)?.end })
        }
        for block in blocks {
            let next = block.nextStart(after: now)
            add(block.runEndsAt, block.retiredLock?.engagedUntil, block.currentStretch(at: now)?.end, next, next.flatMap { block.currentStretch(at: $0)?.end })
        }
        return moments.sorted()
    }
}

extension FenceBlock {
    var blocksOnlySites: Bool { mode == .block && !sites.isEmpty && selection.applicationTokens.isEmpty && selection.categoryTokens.isEmpty }

    /// "at 9:00", but "tomorrow 9:00".
    static func clockAt(_ date: Date, from now: Date) -> String {
        let words = clock(date, from: now)
        return Calendar.current.isDate(date, inSameDayAs: now) ? "at \(words)" : words
    }

    /// Follows "It locks": "at 9:00", "when you get to Work", "at Work from 9:00" or "at 9:00 or at Work".
    func locksWhen(from date: Date) -> String? {
        guard isOn, !isActive(at: date) else { return nil }
        guard let place = schedule.place else { return schedule.nextOpening(after: date).map { Self.clockAt($0, from: date) } }
        guard let time = schedule.nextOpening(after: date), !(schedule.match == .both && schedule.isOpen(at: date)) else { return "when you get to \(place.title)" }
        return schedule.match == .both ? "at \(place.title) from \(Self.clock(time, from: date))" : "\(Self.clockAt(time, from: date)) or at \(place.title)"
    }
}

struct StatusWords: Equatable {
    var title: String
    var detail: String
    var symbol: String
    var isUp = false
    var isLocked = false

    init(state: FenceState?, hasAccess: Bool, at date: Date) {
        guard let state else { (title, detail, symbol) = ("Fence", "Open Fence to check", "hand.raised"); return }
        guard hasAccess || state.blocks.isEmpty else { (title, detail, symbol) = ("Fence needs you", "Screen Time access is off", "exclamationmark.triangle"); return }
        let active = state.active(at: date)
        isUp = !active.isEmpty
        isLocked = state.isLocked(at: date)
        guard isUp else {
            let next = state.blocks.compactMap { block in block.nextStart(after: date).map { (block.name, $0) } }.min { $0.1 < $1.1 }
            (title, detail, symbol) = ("All quiet", next.map { "\($0.0), \(FenceBlock.clock($0.1, from: date))" } ?? "Nothing blocked", isLocked ? "lock.fill" : "lock.open")
            return
        }
        title = active.count == 1 ? active[0].name : "\(active.count) blocks"
        symbol = isLocked ? "lock.fill" : "hand.raised.fill"
        let ends = active.compactMap { $0.currentStretch(at: date)?.end }
        if ends.count == active.count, let last = ends.max() { detail = "Until \(FenceBlock.clock(last, from: date))" }
        else if let end = state.lockedUntil(at: date) { detail = "Locked until \(FenceBlock.clock(end, from: date))" }
        else { detail = isLocked ? "Locked" : "On" }
    }
}
