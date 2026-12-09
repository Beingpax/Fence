import Foundation

/// Every line Fence says at the pause, on the heads-up card and when someone turns back.
///
/// Lots of them, on purpose. The same sentence every time stops being read by the third
/// time, and a pause that's skimmed has no effect. Lines are dealt from a shuffled deck
/// (`CopyDeck`), so none repeats until all the others in its set have been shown.
///
/// Rewritten in full on 26 Nov 2026 at the user's request: every line has to make sense in
/// the exact moment it appears. The rules, for anyone adding lines:
/// - **A friend, not a warden.** Warm, a little wry, always on the person's side. The urge
///   is "the pull" or "the habit", never the person. No shame.
/// - **True to the moment.** Pause lines come during one breath, before the question. Praise
///   comes after picking an answer and closing; only "I need it" involves writing. Lines
///   for an answer speak to that answer alone. Heads-up praise may follow a switch to
///   another app, so it says "moved on", never "closed". An app match quits the app, so
///   general lines never say "tab". Nothing assumes work.
/// - **Nothing made up.** No numbers ("ten minutes saved"), no promises ("it gets easier
///   from here"), no scores or streaks: a tally makes it a machine keeping score.
/// - **Say what they did** rather than grading them; a little warmth is fine.
/// - **Follow on logically.** Pause lines stay up through the question and the answer, so
///   they never guess the answer ("that's the habit") or promise the feed back ("nothing is
///   going anywhere"). General praise may follow any answer, a tab or an app, so it never
///   assumes work, a break, or what comes next ("back to it"). After "I need it", Close
///   works before a word is written, so those lines never assume they wrote. An answer's
///   lines never repeat its screen's title straight after it.
/// - **Fits the card.** Praise titles about 30 characters at most, the line under them two
///   lines of the nudge card (about 70 characters). Pause titles under about six words.
/// - No exclamation marks.
enum PauseCopy {
    typealias Line = (title: String, subtitle: String)
    /// A turning-back line and the mascot's mood for it, chosen with the words.
    typealias Reward = (title: String, subtitle: String, mood: MascotMood)

    // MARK: The pause

    /// The first reach within an hour.
    static let firstReach: [Line] = [
        ("Take a breath.", "In slowly, out slower."),
        ("Hey. Just a moment.", "Let your shoulders drop for one breath."),
        ("Pause here.", "One breath, then tell me what brought you here."),
        ("Before anything else.", "Take one slow breath with me."),
        ("Let’s slow down.", "The next click can wait a few seconds."),
        ("A moment first.", "Unclench your jaw and breathe out."),
        ("Breathe with me.", "In through your nose, out through your mouth."),
        ("One breath.", "Then one quick question."),
        ("Hands off for a second.", "Let them rest while you breathe."),
        ("Look up for a moment.", "Rest your eyes on something far away."),
        ("A small pause.", "Notice what you were reaching for."),
        ("Easy does it.", "Drop your shoulders and let the breath out."),
        ("Here’s a breath.", "Take it slowly. There’s no rush."),
        ("Just a beat.", "Feel your feet on the floor."),
        ("Hey, it’s okay.", "This is a pause, not a wall."),
        ("Catch your breath.", "Then we’ll see what brought you here."),
        ("Notice the pull.", "No need to fight it. Just breathe."),
        ("A moment to land.", "Let your breathing slow down on its own."),
        ("Five seconds.", "One breath in, one long breath out."),
        ("Slow down a little.", "Sit back and let your breath settle."),
        ("Let the moment pass.", "Pulls rise and fall. Breathe while this one does."),
        ("Quick pause.", "Soften your face and breathe out."),
        ("Stay with me a second.", "One calm breath before anything else."),
        ("Here, for a breath.", "Let your eyes rest away from the screen."),
        ("That was quick.", "Habits move faster than thought. Breathe and catch up."),
    ]

    /// The second reach within an hour. The pause is the same every time; only the words
    /// change, warmer as the same pull comes back.
    static let secondReach: [Line] = [
        ("Back again.", "Same pull, same breath. Let it pass."),
        ("Hey, again.", "No problem. One more slow breath."),
        ("Hello again.", "Nothing wrong with coming back. Breathe."),
        ("You’re back.", "That’s okay. Breathe with me."),
        ("The pull came back.", "That’s what pulls do. Let this breath out slowly."),
        ("Here we are again.", "A slow breath is a good place to start."),
        ("Again? That’s okay.", "Habits knock more than once."),
        ("Another moment.", "Notice what brought you back here."),
        ("Same spot, new moment.", "Breathe out a little longer this time."),
        ("No judgment.", "Just one more slow breath."),
        ("It’s okay to be back.", "Rest your hands and breathe."),
        ("Let’s pause again.", "Lean back and let your shoulders drop."),
        ("Back for another look?", "Take a breath first. Then decide."),
        ("One more breath.", "Let your eyes rest somewhere away from the screen."),
        ("Easy now.", "Feel your feet, then breathe out."),
        ("Hey, you.", "Same pause as before. You know the way."),
        ("A familiar pull.", "Breathe first. You’ll name it in a moment."),
        ("Again, gently.", "Nothing to prove here. Just breathe."),
        ("Here again, so soon.", "That’s okay. Let one breath go by."),
        ("The habit’s knocking.", "You don’t have to answer. Breathe."),
    ]

    /// The third reach and beyond within an hour: a hard stretch, met gently.
    static let laterReach: [Line] = [
        ("Still pulling.", "Look away for a moment and breathe."),
        ("This one keeps coming back.", "That’s how habits feel. Breathe through it."),
        ("A sticky one today.", "Be easy on yourself. One slow breath."),
        ("Take your time.", "Nothing here is in a hurry."),
        ("Let’s stay here a moment.", "Let your breathing settle into its own rhythm."),
        ("Slow all the way down.", "Rest your hands in your lap and breathe."),
        ("It’s a strong pull.", "Strong pulls pass too. Breathe with this one."),
        ("Still here with you.", "The next step can wait while you breathe."),
        ("Maybe something’s up.", "A pull this persistent usually means something."),
        ("Step back for a breath.", "Find something far away and rest your eyes on it."),
        ("Again, and that’s okay.", "Tough hours happen. Breathe out slowly."),
        ("Let’s reset.", "Drop your shoulders. Unclench your jaw."),
        ("You keep ending up here.", "Worth asking why. Breathe first."),
        ("Breathe this one out.", "Long and slow, like letting air out of a balloon."),
        ("A heavy pull.", "You don’t have to fight it. Just breathe."),
        ("Quiet for a moment.", "Close your eyes for this breath if you like."),
        ("Give it a breath.", "Urges rise, peak and fade. Let this one fade."),
        ("Feeds are built to pull.", "That’s not a flaw in you. Breathe."),
        ("Stay here a moment.", "Naming the pull loosens its grip."),
        ("One more pause.", "Same breath, same choice. You’ve got this."),
    ]

    @MainActor
    static func pause(visit: Int) -> Line {
        let (deck, lines): (String, [Line]) = switch visit {
        case ...1: ("pause.first", firstReach)
        case 2: ("pause.second", secondReach)
        default: ("pause.later", laterReach)
        }
        return CopyDeck.draw(lines, deck: deck)
    }

    // MARK: The heads-up

    /// The heads-up card's headline the first time in an hour. The first `%@` is the site
    /// or app, the second (where there is one) the block's name.
    static let warningFirst = [
        "%@ is on your %@ list.",
        "%@ is blocked right now.",
        "%@? Not right now.",
        "Heads-up: %@ is blocked.",
        "That’s %@. It’s blocked.",
    ]
    /// The second time within the hour.
    static let warningSecond = [
        "Back on %@?",
        "%@ again?",
        "Hey, %@ again.",
        "Here again, on %@?",
        "Back to %@ so soon?",
    ]
    /// The third time and beyond.
    static let warningLater = [
        "%@, again.",
        "Still reaching for %@.",
        "%@ keeps calling.",
        "Back to %@ again.",
        "%@ one more time.",
    ]

    /// The heads-up card: its headline, the line under it and the mascot's mood. Annoyed
    /// the first two times in an hour, sad from the third: disappointed rather than angrier.
    /// `variant` picks a fixed headline (for the gallery); otherwise one is dealt.
    @MainActor
    static func warning(name: String, blockName: String, count: Int, closesTab: Bool, variant: Int? = nil)
        -> (headline: String, detail: String, mood: MascotMood) {
        // Short, and true: at the deadline Fence steps in with the pause.
        let detail = closesTab ? "Close the tab, or I’ll step in." : "Quit the app, or I’ll step in."
        let (deck, lines, mood): (String, [String], MascotMood) = switch count {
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

    /// After the pause: answered and closed. Shown on a first reach, alternating with the
    /// lines for the answer they picked.
    static let turnedBack: [Reward] = [
        ("Nicely done.", "You noticed, you named it, you closed it.", .happy),
        ("That’s that.", "The feed stays closed. Your time stays yours.", .happy),
        ("Good call.", "That feed won’t miss you.", .happy),
        ("There you go.", "Breathe, name it, close it. That’s the whole method.", .happy),
        ("Way to go.", "Your attention is yours again.", .cheer),
        ("That counts.", "Every close teaches your brain a new default.", .proud),
        ("Not today, feed.", "You’ve got better places to be.", .cheer),
        ("High five.", "Turning back is worth celebrating.", .cheer),
        ("Quiet win.", "Nobody saw it, and it still counts.", .happy),
        ("Back in charge.", "The habit pushed. You pushed back.", .proud),
        ("Well chosen.", "That’s time you get to keep.", .happy),
        ("Nice save.", "Each turn back is practice for the next one.", .cheer),
        ("You turned around.", "That’s the part that matters.", .happy),
        ("Clean exit.", "Out before the feed got its hooks in.", .happy),
        ("You win this round.", "The feed doesn’t.", .cheer),
        ("Look who’s in charge.", "Hint: it isn’t the algorithm.", .proud),
        ("Calm and done.", "No drama. Just a better choice.", .happy),
        ("Small win.", "Small wins are how big changes happen.", .happy),
        ("That felt good, right?", "Remember this feeling next time.", .happy),
        ("Off to something better.", "Whatever you pick beats what the feed would have picked.", .happy),
        ("Thank you.", "Signed, the part of you that set this block.", .happy),
        ("Respect.", "You kept a promise to yourself.", .proud),
        ("That’s character.", "Scrolling was the easy option. You passed.", .proud),
        ("Kind to future you.", "Later-you would have paid for that scroll.", .proud),
        ("Ahh, quieter.", "One less stream of noise in your head.", .happy),
        ("Nailed it.", "You saw the pull and didn’t follow it.", .cheer),
        ("Momentum.", "Ride it into whatever comes next.", .cheer),
        ("Good instincts.", "Trust them next time too.", .happy),
        ("That’s growth.", "The habit asked. You said no.", .proud),
        ("Look at that.", "The urge came and went, and you’re still here.", .happy),
        ("The feed will be fine.", "So will you.", .happy),
        ("Right on.", "The next few minutes are yours to choose.", .cheer),
        ("Your time, kept.", "Scrolled time doesn’t come back. This stays yours.", .happy),
        ("Steady.", "Breathe, close, carry on.", .happy),
        ("You’re building something.", "Each close is a brick in a better habit.", .proud),
        ("Back to you.", "The rest of your day just got a little clearer.", .happy),
    ]

    /// After the pause on a second or later reach within the hour, when it was harder.
    /// Never "twice": it may be the fifth time.
    static let turnedBackAgain: [Reward] = [
        ("That one was harder.", "You turned back anyway. That’s how habits change.", .proud),
        ("Tempted again. Still no.", "That’s real resilience.", .proud),
        ("Came back, still said no.", "That’s the hard one, and you did it.", .proud),
        ("Same pull, same answer.", "The habit keeps asking. You keep saying no.", .proud),
        ("That one mattered most.", "Turning back when it’s hard is what rewires things.", .proud),
        ("Not easy. Done anyway.", "That’s the whole story of change.", .proud),
        ("Stubborn pull. Stubborner you.", "Love to see it.", .cheer),
        ("Wave ridden out.", "Urges rise, peak and pass. You let this one pass.", .proud),
        ("Proud of that one.", "It would have been easy to give in.", .proud),
        ("Hard moments count most.", "This is the close that builds the habit.", .proud),
        ("You held on.", "That’s what strength actually looks like.", .proud),
        ("Rough hour, right call.", "Be kind to yourself for the rest of it.", .proud),
        ("Still standing.", "The pull kept trying. You kept choosing.", .proud),
        ("Again, and again you chose.", "That’s the muscle getting stronger.", .proud),
        ("That took something.", "Especially this time.", .proud),
        ("Back, and back again.", "Every return that ends here is practice.", .proud),
        ("No easy one, that.", "You stayed with it and closed it.", .proud),
        ("The habit lost again.", "It hasn’t noticed you’ve changed yet.", .cheer),
        ("Steady under pressure.", "The pull was loud. You were steadier.", .proud),
        ("That’s the real work.", "Not avoiding the pull. Turning back from it.", .proud),
        ("One more turn back.", "On an hour like this, that’s a big deal.", .proud),
        ("Patience wins.", "Every no is practice, and this was a good one.", .proud),
        ("Holding steady.", "This is what changing a habit feels like.", .proud),
        ("You chose again.", "That’s exactly how habits change.", .proud),
    ]

    /// After closing having picked "I need it": they had a reason ready and let it go.
    static let changedMind: [Reward] = [
        ("Changed your mind.", "That’s allowed, and it was the better call.", .proud),
        ("Didn’t need it after all.", "Good to notice before the minutes started.", .happy),
        ("Thought better of it.", "Being asked why was enough to settle it.", .happy),
        ("Not this time.", "If it really matters, it’ll still be there later.", .happy),
        ("Good call.", "The reason didn’t hold up, and you noticed.", .proud),
        ("Later is fine.", "It can wait until the block is off.", .happy),
        ("Honest with yourself.", "That’s harder than it sounds.", .proud),
        ("Saved for later.", "Make a note and come back when you’re free.", .happy),
        ("Second thoughts, good ones.", "A second look showed you the answer.", .happy),
        ("You let it go.", "Even with a reason ready, it could wait.", .proud),
    ]

    /// Moving on during the heads-up, before any pause. They may have closed the tab or
    /// just switched away, so these say "moved on", never "closed".
    static let turnedBackEarly: [Reward] = [
        ("Caught it yourself.", "No pause needed. That’s the habit changing.", .proud),
        ("All you.", "I only had to mention it.", .proud),
        ("That was quick.", "You moved on before the pause even came.", .cheer),
        ("Your call, and a good one.", "The heads-up was enough.", .happy),
        ("Gone in seconds.", "You were out before the feed got going.", .happy),
        ("Self-made save.", "Nobody stopped you. You stopped.", .proud),
        ("Just a nudge needed.", "That’s exactly how it should feel.", .happy),
        ("No pause needed.", "You handled it before I had to.", .cheer),
        ("That’s the one.", "Turning back on your own is the whole point.", .proud),
        ("Smooth.", "A glance, a turn, and gone.", .happy),
        ("Heard and handled.", "One heads-up, and you were gone.", .cheer),
        ("That’s how it’s done.", "Notice, turn away, carry on.", .cheer),
        ("Look at you go.", "You didn’t need the pause at all.", .cheer),
        ("Quick turn.", "The best moment to stop is right at the start.", .happy),
        ("On your own terms.", "You decided, not the feed.", .proud),
        ("Perfect timing.", "Early is the easiest moment to walk away.", .happy),
    ]

    /// After the pause, for the answer they picked: a line about that reason and something
    /// that serves it better than the feed would have. Every line has to make sense right
    /// after that answer and nothing else: no rest advice after "Seeing what’s new", no
    /// talk of a hard task after "Killing time".
    static let turnedBackBecause: [UrgeReason: [Reward]] = [
        .habit: [
            ("Nice catch.", "Your fingers went there. You chose to come back.", .happy),
            ("Autopilot, off.", "Back to what you meant to be doing.", .cheer),
            ("Habit, named.", "Once you can name it, you can catch it sooner.", .proud),
            ("Back where you were.", "What were you doing a moment ago? Pick it back up.", .happy),
            ("Muscle memory, overruled.", "You decided this one, not your fingers.", .cheer),
            ("Not this time, reflex.", "The click was automatic. Closing it wasn’t.", .cheer),
            ("You noticed.", "Most reaches go by unnoticed. This one didn’t.", .happy),
            ("Habit caught.", "Seeing it happen is how a habit starts to loosen.", .proud),
            ("A new groove, started.", "Each close is a vote for a different default.", .proud),
            ("Awake at the wheel.", "That’s what switching off autopilot looks like.", .proud),
            ("Good catch.", "Reflexes are fast. You caught this one anyway.", .cheer),
            ("Now you know the feeling.", "Next time your fingers wander, you’ll spot it sooner.", .happy),
        ],
        .checking: [
            ("New can wait.", "Whatever’s in there will still be new later.", .happy),
            ("Later, all at once.", "One proper check beats a dozen quick looks.", .happy),
            ("The likes will wait.", "So will the replies. They always do.", .happy),
            ("Quick look, skipped.", "Quick looks rarely stay quick. You know that one.", .happy),
            ("Nothing’s on fire.", "If something were, someone would call.", .happy),
            ("Refresh, resisted.", "The feed refreshes forever. You don’t have to.", .proud),
            ("You’re not missing out.", "You’re missing a scroll. That’s different.", .cheer),
            ("Curiosity, parked.", "Jot down what you wanted to check, and look later.", .happy),
            ("The news will keep.", "Catch up on it later, all in one go.", .happy),
            ("Strong choice.", "The itch for something new is what feeds are built on.", .proud),
            ("Checked in with yourself.", "That beats checking the feed.", .happy),
            ("Pick a time to look.", "Then you can check properly, without the pull.", .cheer),
        ],
        .waiting: [
            ("Good use of a wait.", "Stretch, sip some water, let your eyes rest.", .happy),
            ("Let it finish.", "Not every gap needs filling.", .happy),
            ("Waiting, done well.", "You’ll be right there when it’s done.", .cheer),
            ("Short wait, kept short.", "A feed would have outlasted it by a mile.", .happy),
            ("Stay close to it.", "When it’s done, you’ll be ready, not three reels deep.", .cheer),
            ("Stand up for a minute.", "Roll your shoulders while you wait.", .happy),
            ("Plan the next step.", "Use the wait to decide what comes after it.", .happy),
            ("A quiet gap, kept quiet.", "Your mind does useful work when it idles.", .proud),
            ("Patience, in practice.", "Whatever you’re waiting on can finish without you.", .proud),
            ("No feed needed.", "Watch it finish, or look out a window.", .happy),
            ("Ready when it is.", "No catching up to do when it finishes.", .cheer),
            ("Time, not killed.", "Spare minutes are fine left empty.", .happy),
        ],
        .rest: [
            ("Off you go.", "Stand up, stretch, give your eyes something far away.", .happy),
            ("Rest, not more input.", "A feed is more to take in. A window isn’t.", .happy),
            ("Good call.", "Water, a stretch, a minute away from any screen.", .happy),
            ("You earned a real break.", "Spend it somewhere that gives something back.", .proud),
            ("Step away for a bit.", "A short walk does more than any feed.", .happy),
            ("Look up and out.", "Your eyes have been up close for a while.", .happy),
            ("Refill, don’t scroll.", "A glass of water, then see how you feel.", .happy),
            ("Proper break, coming up.", "Away from the desk is the best kind.", .cheer),
            ("Breaks are allowed.", "A feed only makes them longer and leaves you tired.", .happy),
            ("Rest well.", "Come back when you’re ready. It’ll all still be there.", .happy),
            ("Stretch it out.", "Stand up, reach up, roll your shoulders.", .happy),
            ("Smart move.", "A break works best with less coming in.", .proud),
        ],
        .avoiding: [
            ("Smallest step first.", "One tiny step. That’s all the next two minutes need.", .happy),
            ("Just the next step.", "Not the whole thing. One sentence, one line, one move.", .happy),
            ("Shrink it down.", "What’s a version you could do badly in two minutes?", .happy),
            ("Good call.", "Avoiding it feels better for a minute and worse for an hour.", .happy),
            ("That’s brave.", "Facing the thing you were avoiding is the hard part.", .proud),
            ("Start ugly.", "A rough first try beats a perfect plan.", .happy),
            ("Back at it, smaller.", "Pick the easiest piece and start there.", .cheer),
            ("The wall has a door.", "Find the smallest thing you can do right now.", .happy),
            ("Dull bits end too.", "Do the dullest part first. The rest is downhill.", .happy),
            ("Stuck is normal.", "Write down what’s unclear. That’s often the real next step.", .happy),
            ("Hard part, still here.", "And so are you. One piece at a time.", .proud),
            ("Talk it through.", "Explain the problem out loud, even to no one.", .happy),
        ],
    ]

    /// The line for turning back at the pause.
    /// - Having picked "I need it": the changed-mind set.
    /// - A repeat reach within the hour: the harder set, whatever they named.
    /// - Otherwise half the time a line for the answer they picked, half a general one, so
    ///   both sets get seen.
    @MainActor
    static func reward(for reason: UrgeReason?, visit: Int) -> Reward {
        if reason == .needed { return CopyDeck.draw(changedMind, deck: "reward.changedMind") }
        if visit > 1 { return CopyDeck.draw(turnedBackAgain, deck: "reward.again") }
        if let reason, let lines = turnedBackBecause[reason], Bool.random() {
            return CopyDeck.draw(lines, deck: "reward.\(reason.rawValue)")
        }
        return CopyDeck.draw(turnedBack, deck: "reward.any")
    }

    @MainActor
    static func rewardForTurningBackEarly() -> Reward {
        CopyDeck.draw(turnedBackEarly, deck: "reward.early")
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
