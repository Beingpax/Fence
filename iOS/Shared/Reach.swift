import Foundation
@preconcurrency import FamilyControls
@preconcurrency import ManagedSettings

enum ReachTarget: Codable, Hashable {
    case app(ApplicationToken)
    case category(ActivityCategoryToken)
    case site(WebDomainToken)
}

/// For a blocked category iOS tells the button only the category, so the shield notes the app here.
struct ShownShield: Codable {
    static let file = "shown.json"

    var target: ReachTarget
    var category: ActivityCategoryToken?
    var date = Date()

    func save() { Shared.write(self, to: Self.file) }

    static func target(in category: ActivityCategoryToken, now: Date = .now) -> ReachTarget {
        guard let shown = Shared.read(ShownShield.self, from: file), shown.category == category,
              now.timeIntervalSince(shown.date) < 15 * 60 else { return .category(category) }
        return shown.target
    }
}

struct PendingReach: Codable, Identifiable {
    static let file = "pending.json"

    var id = UUID()
    var target: ReachTarget
    var date = Date()

    func save() { Shared.write(self, to: Self.file) }

    static func take(now: Date = .now) -> PendingReach? {
        guard let reach = Shared.read(PendingReach.self, from: file) else { return nil }
        Shared.remove(file)
        return now.timeIntervalSince(reach.date) < 60 ? reach : nil
    }
}

struct AccessGrant: Codable, Identifiable, Equatable {
    static let file = "grants.json"

    var id = UUID()
    var target: ReachTarget
    var start: Date
    var end: Date

    var wakeupName: String { "access.\(id.uuidString)" }

    /// The start counts too: with the clock set back, minutes would become hours.
    func isRunning(at now: Date) -> Bool { Self.isRunning(from: start, to: end, at: now) }
    static func isRunning(from start: Date, to end: Date, at now: Date) -> Bool { start <= now.addingTimeInterval(1) && now < end }

    static func load(now: Date = .now) -> [AccessGrant] {
        (Shared.read([AccessGrant].self, from: file) ?? []).filter { $0.isRunning(at: now) }
    }

    @discardableResult
    static func save(_ grants: [AccessGrant]) -> Bool { Shared.write(grants, to: file) }
}

struct JournalEntry: Codable, Identifiable {
    enum Outcome: String, Codable {
        case closed
        case turnedBack
        case access
        case left
    }

    var id = UUID()
    var date = Date()
    var target: ReachTarget?
    var outcome: Outcome
    var reason: String?
    var note: String?
    var minutes: Int?
}

/// One JSON object per line, only ever appended to, so the app and the shield can both write.
enum Journal {
    static let file = "journal.jsonl"

    static func append(_ entry: JournalEntry) {
        guard var line = try? JSONEncoder().encode(entry) else { return }
        line.append(0x0A)
        let path = Shared.url(file).path(percentEncoded: false)
        let descriptor = open(path, O_WRONLY | O_CREAT | O_APPEND, 0o600)
        guard descriptor >= 0 else { return Shared.log.error("Couldn't open the journal: \(errno)") }
        defer { close(descriptor) }
        // One write per line: O_APPEND keeps two processes from interleaving.
        let written = line.withUnsafeBytes { Darwin.write(descriptor, $0.baseAddress, $0.count) }
        if written != line.count { Shared.log.error("Journal line cut short") }
    }

    /// The shield has only a few megabytes, so it reads just the last `bytes`.
    static func load(last bytes: UInt64? = nil) -> [JournalEntry] {
        guard let handle = try? FileHandle(forReadingFrom: Shared.url(file)) else { return [] }
        defer { try? handle.close() }
        if let bytes, let size = try? handle.seekToEnd() { try? handle.seek(toOffset: size > bytes ? size - bytes : 0) }
        guard let data = try? handle.readToEnd() else { return [] }
        let decoder = JSONDecoder()
        return merged(data.split(separator: 0x0A).compactMap { try? decoder.decode(JournalEntry.self, from: $0) })
    }

    /// A later line with the same id is how that reach really ended.
    static func merged(_ entries: [JournalEntry]) -> [JournalEntry] {
        var places: [UUID: Int] = [:], result: [JournalEntry] = []
        for entry in entries {
            if let place = places[entry.id] { result[place] = entry } else { places[entry.id] = result.count; result.append(entry) }
        }
        return result
    }

    static func recentReaches(for target: ReachTarget, now: Date = .now) -> Int {
        load(last: 128 * 1024).filter { $0.target == target && now.timeIntervalSince($0.date) < 3600 }.count
    }

    static func accessJustEnded(for target: ReachTarget, within seconds: TimeInterval, now: Date = .now) -> Bool {
        accessJustEnded(in: load(last: 128 * 1024).filter { $0.target == target }, within: seconds, now: now)
    }

    static func accessJustEnded(in entries: [JournalEntry], within seconds: TimeInterval, now: Date) -> Bool {
        guard let last = entries.last, last.outcome == .access, let minutes = last.minutes else { return false }
        let since = now.timeIntervalSince(last.date) - Double(minutes) * 60
        // The end is timed to the whole second, and iOS can be a moment early.
        return since > -2 && since < seconds
    }
}

extension FenceBlock {
    func covers(_ target: ReachTarget) -> Bool {
        switch target {
        case .app(let token): mode == .allowOnly ? !selection.applicationTokens.contains(token)
            : selection.applicationTokens.contains(token) || !selection.categoryTokens.isEmpty
        case .category(let token): mode == .allowOnly || selection.categoryTokens.contains(token)
        case .site(let token): selection.webDomainTokens.contains(token) || !selection.categoryTokens.isEmpty
        }
    }
}

extension FenceState {
    func canOpen(_ target: ReachTarget, at date: Date) -> Bool {
        guard case .category = target else { return true }
        return !active(at: date).contains { $0.mode == .allowOnly }
    }
}
