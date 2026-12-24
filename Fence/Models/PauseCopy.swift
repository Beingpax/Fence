import Foundation

/// Every line Fence says at the pause, on the heads-up card and when someone turns back.
///
/// Cut to a few plain lines per moment on 24 Dec 2026, the user's call: about 225 lines had
/// turned into slogans ("All you.", "Awake at the wheel."), and praise often had nothing to
/// do with the answer picked. The rules, for anyone adding or changing a line:
/// - **Say it out loud first.** If a friend wouldn't say it across a desk, cut it. No
///   slogans, wordplay, metaphors, pep talk or lines about growth and strength.
/// - **Fewer, better.** A line earns its place or goes, and is never a near-copy of another.
/// - **Follow on.** The order is opening line, question, answer screen, then the card. Each
///   must make sense right after the last and never repeat it. The opening stays up through
///   the question, so it never guesses the answer or asks a question of its own.
/// - **About the answer picked**, and true whether it's the first time or the fifth.
/// - **True to the moment.** Heads-up praise may follow a switch to another app, so it never
///   says "closed". An app match quits the app, so praise never says "tab". It isn't always
///   a feed (games, news, mail), and some blocks never switch off, so don't say otherwise.
///   Right after closing, "it" sounds like the page: say "the task".
/// - **No shame, scores, streaks or exclamation marks.**
/// - **Fits the card.** Titles about 30 characters, the line under them about 60.
enum PauseCopy {
    typealias Line = (title: String, subtitle: String)
    /// A turning-back line and the mascot's mood for it, chosen with the words.
    typealias Reward = (title: String, subtitle: String, mood: MascotMood)

    // MARK: The pause

    /// The first reach within an hour.
    static let firstReach: [Line] = [
        ("Take a breath.", "In slowly, out slower."),
        ("One moment.", "Take a slow breath before you decide."),
        ("Let’s slow down.", "Breathe in, and let it out slowly."),
        ("Pause for a second.", "Drop your shoulders and breathe out."),
        ("Give it a few seconds.", "One slow breath is enough."),
        ("Sit back for a moment.", "Breathe in slowly, then out."),
    ]

    /// Any later reach within the hour. The pause is the same every time; only the words change.
    static let laterReach: [Line] = [
        ("Back again.", "That’s okay. Take another breath."),
        ("Here again?", "No problem. Breathe first."),
        ("One more breath.", "Same as before, nice and slow."),
        ("Let’s pause again.", "One slow breath, then decide."),
        ("Another short pause.", "Breathe in slowly, and don’t rush it."),
    ]

    /// "I need it" time ran out and they stayed: they never left, so nothing says "back".
    static let afterAccess: [Line] = [
        ("Time’s up.", "Take a slow breath before you decide."),
        ("That’s your time.", "One breath, then see if you’re done."),
    ]

    @MainActor
    static func pause(visit: Int, afterAccess: Bool = false) -> Line {
        if afterAccess { return CopyDeck.draw(Self.afterAccess, deck: "pause.afterAccess") }
        return visit > 1 ? CopyDeck.draw(laterReach, deck: "pause.later") : CopyDeck.draw(firstReach, deck: "pause.first")
    }

    // MARK: The heads-up

    /// The heads-up card's headline the first time in an hour. The first `%@` is the site
    /// or app, the second (where there is one) the block's name.
    static let warningFirst = [
        "%@ is on your %@ list.",
        "%@ is blocked right now.",
        "You chose to block %@.",
        "Heads up, %@ is blocked.",
    ]
    /// The second time within the hour.
    static let warningSecond = [
        "Back on %@?",
        "%@ again?",
        "%@ is still on your %@ list.",
    ]
    /// The third time and beyond.
    static let warningLater = [
        "Back on %@ again.",
        "%@ is still blocked.",
        "%@ keeps coming up.",
    ]
    /// "I need it" time just ran out with the page still open.
    static let warningAfterAccess = [
        "Time’s up on %@.",
        "Your time on %@ is up.",
    ]

    /// The heads-up card: its headline, the line under it and the mascot's mood. Annoyed
    /// the first two times in an hour, sad from the third: disappointed rather than angrier.
    /// Plain after access: they asked for that time, so there's nothing to be annoyed about.
    /// `variant` picks a fixed headline (for the gallery); otherwise one is dealt.
    @MainActor
    static func warning(name: String, blockName: String, count: Int, closesTab: Bool, afterAccess: Bool = false,
                        variant: Int? = nil)
        -> (headline: String, detail: String, mood: MascotMood) {
        // Short, and true: at the deadline Fence steps in with the pause.
        let detail = closesTab ? "Close the tab, or I’ll step in." : "Quit the app, or I’ll step in."
        let (deck, lines, mood): (String, [String], MascotMood) = switch count {
        case _ where afterAccess: ("warning.afterAccess", warningAfterAccess, .idle)
        case ...1: ("warning.first", warningFirst, .annoyed)
        case 2: ("warning.second", warningSecond, .annoyed)
        default: ("warning.later", warningLater, .sad)
        }
        let template = variant.map { lines[$0 % lines.count] } ?? CopyDeck.draw(lines, deck: deck)
        let headline = template.components(separatedBy: "%@").enumerated().map { index, part in
            index == 0 ? part : (index == 1 ? name : blockName) + part
        }.joined()
        return (headline, detail, mood)
    }

    // MARK: Turning back

    /// Moving on during the heads-up, before any pause.
    static let turnedBackEarly: [Reward] = [
        ("That was quick.", "No pause needed.", .cheer),
        ("Good call.", "Easier to leave now than ten minutes in.", .happy),
        ("Nice one.", "You moved on before it pulled you in.", .happy),
        ("All good.", "Carry on with what you were doing.", .happy),
        ("Got it.", "I’ll stay out of your way.", .happy),
        ("That’s some time back.", "Use it however you like.", .happy),
    ]

    /// Moving on when "I need it" time runs out, before any pause.
    static let turnedBackAfterAccess: [Reward] = [
        ("Right on time.", "You left when your time was up.", .cheer),
        ("Hope you got what you needed.", "It’s blocked again now.", .happy),
        ("Thanks for sticking to it.", "You asked for a few minutes and took just that.", .proud),
    ]

    /// After the pause, for the answer they picked. "I need it" means they changed their mind.
    static let turnedBack: [UrgeReason: [Reward]] = [
        .habit: [
            ("You noticed it.", "That’s how a habit gets weaker.", .proud),
            ("Well done.", "It’s hard to catch when it happens that fast.", .cheer),
            ("It happens.", "You closed it, and that’s what counts.", .happy),
            ("No harm done.", "You barely lost any time.", .happy),
            ("Good that you stopped.", "It’ll be easier to spot next time.", .happy),
        ],
        .checking: [
            ("You’re not missing much.", "Most of it won’t matter by tomorrow.", .happy),
            ("Probably for the best.", "A quick look is rarely quick.", .happy),
            ("No rush.", "If it were urgent, someone would call you.", .happy),
            ("Catch up later.", "When you have the time for it.", .happy),
            ("Let it pile up for now.", "It’s quicker to read it all in one sitting.", .happy),
            ("One less thing to read.", "You’ve got enough to think about.", .happy),
        ],
        .waiting: [
            ("Enjoy the quiet minute.", "You don’t have to fill it.", .happy),
            ("Stand up for a bit.", "You’ve probably been sitting a while.", .happy),
            ("Got a few minutes?", "Do one small thing you’ve been putting off.", .happy),
            ("It’s fine to be bored.", "It usually passes in a minute or two.", .happy),
            ("Check on what you’re waiting for.", "It might be done already.", .happy),
            ("Let your mind wander.", "You might think of something useful.", .happy),
        ],
        .rest: [
            ("Enjoy your break.", "You’ve earned it.", .cheer),
            ("Take your time.", "Come back when you’re ready.", .happy),
            ("Go for a short walk.", "Even a few minutes helps.", .happy),
            ("Rest your eyes.", "Close them for a minute if you can.", .happy),
            ("Leave your phone too.", "It’s just a smaller screen.", .happy),
            ("Step outside if you can.", "Fresh air helps more than you’d think.", .happy),
            ("Put a song on.", "One song is a good length for a break.", .cheer),
        ],
        .avoiding: [
            ("Start anywhere.", "It doesn’t have to be the beginning.", .happy),
            ("A rough start is fine.", "You can fix it later.", .happy),
            ("Just look at the task.", "You don’t have to do anything else yet.", .happy),
            ("Starting is the hard part.", "It usually gets easier after that.", .happy),
            ("Not sure where to start?", "Write down what’s holding you up.", .happy),
            ("Give the task ten minutes.", "You can stop after that if you want.", .happy),
            ("Do the easy part first.", "The hard part can wait a little.", .happy),
        ],
        .needed: [
            ("Okay, not now.", "You can ask again if you need it.", .happy),
            ("It can wait.", "Make a note so you don’t forget.", .happy),
            ("That’s fine too.", "No explanation needed.", .happy),
            ("Leave it for now.", "You’ll know if you really need it.", .happy),
        ],
    ]

    /// The line for turning back at the pause. Without an answer (the preview), a habit line.
    @MainActor
    static func reward(for reason: UrgeReason?) -> Reward {
        let reason = reason ?? .habit
        return CopyDeck.draw(turnedBack[reason] ?? turnedBackEarly, deck: "reward.\(reason.rawValue)")
    }

    @MainActor
    static func rewardForTurningBackEarly(afterAccess: Bool = false) -> Reward {
        if afterAccess { return CopyDeck.draw(turnedBackAfterAccess, deck: "reward.afterAccess") }
        return CopyDeck.draw(turnedBackEarly, deck: "reward.early")
    }
}

/// Deals lines from a shuffled deck per set, so nothing repeats until the rest of its set
/// has been seen, and a reshuffle never opens with the line that was just shown.
@MainActor
enum CopyDeck {
    private static var decks: [String: [Int]] = [:]
    private static var last: [String: Int] = [:]

    static func draw<T>(_ items: [T], deck key: String) -> T {
        guard items.count > 1 else { return items[0] }
        var deck = decks[key] ?? []
        if deck.isEmpty {
            deck = Array(items.indices).shuffled()
            // `removeLast` deals from the end, so keep the previous line away from it.
            if let previous = last[key], deck.last == previous {
                deck.swapAt(deck.count - 1, 0)
            }
        }
        let index = deck.removeLast()
        decks[key] = deck
        last[key] = index
        return items[index]
    }
}
