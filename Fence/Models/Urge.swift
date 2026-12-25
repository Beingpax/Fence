/// The answers offered when Fence pauses a blocked visit: what brought you here.
///
/// Five reasons people actually give for opening a feed in the middle of something, and
/// "I need it", which is last and always shown. Rewritten on 30 Nov 2026 at the user's
/// request: the old answers (bored, drained, this is hard, anxious, alone) read like a mood
/// survey, and nobody opens Instagram between two tasks because they feel alone. These are
/// the words people use about it: "just habit", "killing time". Only habit gets "Just";
/// the others are named on their own (30 Nov 2026, the user's call). Each one has
/// its own screen at the pause and its own turning-back lines in `PauseCopy`, and they must
/// stay about that answer. Keep it to six: no extra options or categories.
///
/// Raw values are stored in the journal: never rename one. Rows written with the old
/// values (bored, tired, stuck, anxious, lonely) read back with no answer.
enum UrgeReason: String, CaseIterable, Identifiable, Sendable {
    case habit, checking, waiting, rest, avoiding, needed

    var id: String { rawValue }

    /// The button, as the person would say it. Each answers "What brought you here?".
    var title: String {
        switch self {
        case .habit: "Just habit"
        case .checking: "Seeing what’s new"
        case .waiting: "Killing time"
        case .rest: "Earned a break"
        case .avoiding: "Avoiding a task"
        case .needed: "I need it"
        }
    }

    /// The line shown while the pointer is on the button: what the answer covers, so it's
    /// recognisable at a glance.
    var feeling: String {
        switch self {
        case .habit: "I opened it without thinking"
        case .checking: "Messages, likes, the news"
        case .waiting: "Waiting on a build, a download, a meeting"
        case .rest: "I finished something, or I’ve been at it a while"
        case .avoiding: "It’s hard, dull, or I don’t know where to start"
        case .needed: "For something specific"
        }
    }

    /// Words needed before access can start. Only "I need it" asks for any: friction belongs
    /// on the way in, never the way back. Every other answer's screen has nothing to write,
    /// only Close (27 Nov 2026, the user's call; answers needed 10 words, then had an
    /// optional field, before that).
    var minimumWords: Int { self == .needed ? 20 : 0 }

    /// Asked above the field after "I need it".
    var prompt: String { "What do you need it for?" }

    var symbol: String {
        switch self {
        case .habit: "arrow.triangle.2.circlepath"
        case .checking: "bell.badge"
        case .waiting: "hourglass"
        case .rest: "cup.and.saucer"
        case .avoiding: "mountain.2"
        case .needed: "arrow.up.forward"
        }
    }

    /// Short label for the Journal ("Why: Habit, Killing time") and its "Mostly …" pill.
    var shortLabel: String {
        switch self {
        case .habit: "Habit"
        case .checking: "Seeing what’s new"
        case .waiting: "Killing time"
        case .rest: "Breaks"
        case .avoiding: "Avoiding a task"
        case .needed: "Needed it"
        }
    }
}

/// The words written for "I need it".
struct ReasonWords: Equatable, Sendable {
    /// How many times one word counts.
    static let maximumRepeats = 4

    private(set) var counted = 0
    private(set) var hasTooManyRepeats = false

    init(_ text: String) {
        var uses: [String: Int] = [:]
        for written in text.split(whereSeparator: { $0.isWhitespace }) {
            // "Work," and "work" are the same word; dashes alone aren't one.
            let word = written.filter { $0.isLetter || $0.isNumber }.lowercased()
            guard !word.isEmpty else { continue }
            let use = uses[word, default: 0] + 1
            uses[word] = use
            if use <= Self.maximumRepeats { counted += 1 } else { hasTooManyRepeats = true }
        }
    }

    var left: Int { max(0, UrgeReason.needed.minimumWords - counted) }

    var leftLine: String {
        "\(hasTooManyRepeats ? "Too many repeats. " : "")\(left) more word\(left == 1 ? "" : "s")"
    }
}
