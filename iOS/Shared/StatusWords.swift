import Foundation

struct BlockSummary: Equatable {
    enum Kind { case stuck, locked, on, off }
    var text: String
    var kind: Kind

    var besideLock: String { text.hasPrefix("Locked until ") ? "Until \(text.dropFirst("Locked until ".count))" : text }
}

extension FenceBlock {
    func hindrance(hasAccess: Bool, seesPlaces: Bool) -> String? {
        guard isOn, !isEmpty else { return nil }
        if !hasAccess { return "Waiting for Screen Time access" }
        return schedule.place != nil && !seesPlaces ? "Can’t see where you are" : nil
    }

    func summary(at date: Date, hasAccess: Bool = true, seesPlaces: Bool = true) -> BlockSummary {
        if let hindrance = hindrance(hasAccess: hasAccess, seesPlaces: seesPlaces) {
            if hasAccess, lock.method == .place { return BlockSummary(text: "Locked until Fence can see where you are", kind: .locked) }
            return BlockSummary(text: hindrance, kind: .stuck)
        }
        if let lock = lockStatus(at: date) { return BlockSummary(text: lock, kind: .locked) }
        return BlockSummary(text: status(at: date), kind: isActive(at: date) ? .on : .off)
    }

    var blocksOnlySites: Bool { mode == .block && !sites.isEmpty && selection.applicationTokens.isEmpty && selection.categoryTokens.isEmpty }
}

extension FenceState {
    func heldUntil(at date: Date, seesPlaces: Bool = true) -> String {
        let locked = blocks.filter { $0.isLocked(at: date) }
        if let end = lockedUntil(at: date) { return "Until \(FenceBlock.clock(end, from: date))." }
        if locked.allSatisfy({ !$0.lock.isTimeLocked(at: date) && $0.lock.method == .typing }) { return "Until you type the code." }
        if locked.allSatisfy({ !$0.lock.isTimeLocked(at: date) && $0.lock.method == .place }) {
            return seesPlaces ? "Until you leave." : "Until Fence can see where you are."
        }
        return "Until nothing is locked."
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
            (title, detail, symbol) = ("All quiet", next.map { "\($0.0), \(FenceBlock.clock($0.1, from: date))" } ?? "Nothing blocked", "lock.open")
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
