import Foundation

var failures = 0
@MainActor
func check(_ label: String, _ condition: Bool) {
    if condition { print("  ok   \(label)") } else { print("  FAIL \(label)"); failures += 1 }
}

func date(_ weekday: Int, _ hour: Int, _ minute: Int) -> Date {
    // Build a date in the current week with the given weekday/time.
    var components = DateComponents()
    components.year = 2026
    components.month = 11
    // 2026-11-22 is a Sunday (weekday 1), so day = 21 + weekday.
    components.day = 21 + weekday
    components.hour = hour
    components.minute = minute
    return Calendar.current.date(from: components)!
}

if CommandLine.arguments.count == 4, CommandLine.arguments[1] == "--record-triggers" {
    let store = BlockStore(fileURL: URL(fileURLWithPath: CommandLine.arguments[2]))
    guard let id = UUID(uuidString: CommandLine.arguments[3]) else { exit(2) }
    for _ in 0..<12 { store.recordTrigger(id: id) }
    exit(0)
}

if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--fixture-agent" {
    let directory = URL(fileURLWithPath: CommandLine.arguments[2])
    let lease = try ProcessLease(url: directory.appending(path: "monitor.lock"))
    let store = BlockStore(fileURL: directory.appending(path: "blocks.json"))
    let rules = BlockEvaluator(blocks: store.activeBlocks, driftKeywords: [])
    let game = ScreenContext(bundleID: "org.example.game", appName: "Game", processID: 1)
    let page = ScreenContext(bundleID: "com.apple.Safari", appName: "Safari", processID: 2, url: URL(string: "https://example.com/feed"))
    guard rules.ruleVerdict(for: game)?.kind == .block, rules.ruleVerdict(for: page)?.kind == .block else { exit(2) }
    FileHandle.standardOutput.write(Data([1]))
    withExtendedLifetime(lease) { while true { pause() } }
}

// A disposable dashboard process commits its block and then waits for termination.
if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--fixture-dashboard" {
    let directory = URL(fileURLWithPath: CommandLine.arguments[2])
    let dashboard = BlockStore(fileURL: directory.appending(path: "blocks.json"))
    var fixture = Block(name: "No lock")
    fixture.isEnabled = true
    fixture.list.apps = ["org.example.game"]
    fixture.list.paths = ["example.com/feed"]
    dashboard.add(fixture)
    let lease = try ProcessLease(url: directory.appending(path: "dashboard.lock"))
    FileHandle.standardOutput.write(Data([1]))
    withExtendedLifetime(lease) { while true { pause() } }
}

print("ScheduleWindow: weekday 9 to 17")
var work = ScheduleWindow()
work.days = Weekday.weekdays
work.start = TimeOfDay(hour: 9, minute: 0)
work.end = TimeOfDay(hour: 17, minute: 0)
check("Monday 10:00 is inside", work.contains(date(2, 10, 0)))
check("Monday 08:59 is outside", !work.contains(date(2, 8, 59)))
check("Monday 17:00 is outside (end exclusive)", !work.contains(date(2, 17, 0)))
check("Sunday 10:00 is outside (not a weekday)", !work.contains(date(1, 10, 0)))

print("ScheduleWindow: overnight 22:00 to 06:00")
var night = ScheduleWindow()
night.days = [.monday]
night.start = TimeOfDay(hour: 22, minute: 0)
night.end = TimeOfDay(hour: 6, minute: 0)
check("Monday 23:00 is inside", night.contains(date(2, 23, 0)))
check("Tuesday 02:00 is inside (spills past midnight)", night.contains(date(3, 2, 0)))
check("Tuesday 07:00 is outside", !night.contains(date(3, 7, 0)))
check("Monday 21:00 is outside", !night.contains(date(2, 21, 0)))

print("BlockLock: untilTime rolls to tomorrow when already past")
var lock = BlockLock()
lock.method = .untilTime
lock.untilTime = TimeOfDay(hour: 17, minute: 0)
let morning = date(2, 9, 0)
let evening = date(2, 19, 0)
let fromMorning = lock.engagementDeadline(from: morning)!
let fromEvening = lock.engagementDeadline(from: evening)!
check("from 09:00 lands today at 17:00", Calendar.current.isDate(fromMorning, equalTo: date(2, 17, 0), toGranularity: .minute))
check("from 19:00 lands tomorrow at 17:00", Calendar.current.isDate(fromEvening, equalTo: date(3, 17, 0), toGranularity: .minute))

print("BlockLock: duration")
var dur = BlockLock()
dur.method = .duration
dur.duration = 3600
check("deadline is one hour out", Int(dur.engagementDeadline(from: morning)!.timeIntervalSince(morning)) == 3600)

print("BlockLock: isLocked")
var engaged = BlockLock()
engaged.engagedUntil = morning.addingTimeInterval(600)
check("locked before deadline", engaged.isLocked(at: morning))
check("unlocked after deadline", !engaged.isLocked(at: morning.addingTimeInterval(700)))
var restart = BlockLock()
restart.engagedUntilRestart = true
check("restart lock always locked", restart.isLocked(at: Date.distantFuture))

print("Block.isActive")
var block = Block(name: "Test")
block.schedule = .always
block.isEnabled = false
check("disabled and unlocked is inactive", !block.isActive(at: morning))
block.isEnabled = true
check("enabled always-on is active", block.isActive(at: morning))
block.schedule = .scheduled([work])
check("scheduled inside window is active", block.isActive(at: date(2, 10, 0)))
check("scheduled outside window is inactive", !block.isActive(at: date(2, 20, 0)))
block.schedule = .manual(minutes: 25)
block.manualRunEndsAt = morning.addingTimeInterval(600)
check("manual run active before it ends", block.isActive(at: morning))
check("manual run inactive after it ends", !block.isActive(at: morning.addingTimeInterval(700)))

print("App rules outrank website rules")
var arcAndX = Block(name: "Distractions")
arcAndX.list.apps = ["company.thebrowser.Browser"]
arcAndX.list.hosts = ["x.com"]
var onlyX = Block(name: "Sites")
onlyX.list.hosts = ["x.com"]
var onlyArc = Block(name: "Browsers")
onlyArc.list.apps = ["company.thebrowser.Browser"]
let arcOnX = ScreenContext(bundleID: "company.thebrowser.Browser", appName: "Arc", processID: 3, url: URL(string: "https://x.com/home"))
let safariOnX = ScreenContext(bundleID: "com.apple.Safari", appName: "Safari", processID: 4, url: URL(string: "https://x.com/home"))
check("same block: Arc on x.com quits Arc",
      BlockEvaluator(blocks: [arcAndX], driftKeywords: []).ruleVerdict(for: arcOnX)?.ruleTarget == .app("company.thebrowser.browser"))
check("separate blocks: the app rule wins even when listed second",
      BlockEvaluator(blocks: [onlyX, onlyArc], driftKeywords: []).ruleVerdict(for: arcOnX)?.ruleTarget == .app("company.thebrowser.browser"))
check("an unblocked browser on x.com closes the tab",
      BlockEvaluator(blocks: [arcAndX], driftKeywords: []).ruleVerdict(for: safariOnX)?.ruleTarget == .website("x.com"))

print("Quit protection")
var policy = Block(name: "Focus")
policy.isEnabled = true
check("Always blocks protect Quit without a lock", policy.protectsQuit(at: morning))
policy.schedule = .scheduled([work])
check("scheduled block protects inside its window", policy.protectsQuit(at: morning))
check("waiting schedule permits Quit", !policy.protectsQuit(at: evening))
policy.lock.engagedUntil = evening.addingTimeInterval(60)
check("an existing lock still protects outside its window", policy.protectsQuit(at: evening))
policy.lock.engagedUntil = nil
policy.schedule = .manual(minutes: 20)
policy.manualRunEndsAt = morning.addingTimeInterval(60)
check("manual run protects until its exact deadline", policy.protectsQuit(at: morning) && !policy.protectsQuit(at: morning.addingTimeInterval(60)))
policy.isEnabled = false
check("disabled blocks permit Quit", !policy.protectsQuit(at: morning))

print("Force Quit and independent rule evaluation")
@MainActor
func checkEnforcement() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let removalRules = directory.appending(path: "removal-rules.json")
    let removalWindow = BlockStore(fileURL: removalRules)
    let otherWindow = BlockStore(fileURL: removalRules)
    check("idle app permits uninstall preparation", removalWindow.permitsTermination(at: morning))
    var timedBlock = Block(name: "Unlocked timer")
    timedBlock.schedule = .manual(minutes: 25)
    timedBlock.isEnabled = true
    timedBlock.manualRunEndsAt = morning.addingTimeInterval(60)
    otherWindow.add(timedBlock)
    check("uninstall confirmation sees a newly started unlocked block", !removalWindow.permitsTermination(at: morning))
    check("uninstall preparation becomes available at expiry", removalWindow.permitsTermination(at: morning.addingTimeInterval(60)))

    func startFixture(_ mode: String) throws -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
        process.arguments = [mode, directory.path]
        let ready = Pipe()
        process.standardOutput = ready
        try process.run()
        var fd = pollfd(fd: ready.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0)
        guard poll(&fd, 1, 5000) > 0, ready.fileHandleForReading.readData(ofLength: 1) == Data([1]) else {
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            process.waitUntilExit()
            throw POSIXError(.EIO)
        }
        return process
    }

    let dashboard = try startFixture("--fixture-dashboard")
    defer {
        if dashboard.isRunning { kill(dashboard.processIdentifier, SIGKILL); dashboard.waitUntilExit() }
    }
    let file = directory.appending(path: "blocks.json")
    let worker = BlockStore(fileURL: file)
    let settings = BlockStore(fileURL: file)
    guard var draft = settings.blocks.first else { check("fixture saved", false); return }
    let game = ScreenContext(bundleID: "org.example.game", appName: "Game", processID: 1)
    let page = ScreenContext(bundleID: "com.apple.Safari", appName: "Safari", processID: 2, url: URL(string: "https://example.com/feed"))
    func blocks(_ context: ScreenContext) -> Bool {
        BlockEvaluator(blocks: worker.activeBlocks, driftKeywords: []).ruleVerdict(for: context)?.kind == .block
    }
    check("agent sees app and browser-path rules", blocks(game) && blocks(page))
    let presence = directory.appending(path: "dashboard.lock")
    let competingLease = try? ProcessLease(url: presence)
    check("a live owner excludes a second claimant", competingLease == nil)

    kill(dashboard.processIdentifier, SIGKILL)
    dashboard.waitUntilExit()
    check("macOS killed the fixture dashboard", dashboard.terminationReason == .uncaughtSignal && dashboard.terminationStatus == SIGKILL)
    check("agent still evaluates both rules after Force Quit", blocks(game) && blocks(page))
    let replacement = try ProcessLease(url: presence)
    replacement.release()
    check("the terminated process released its lease", true)

    // Simulate the two launches in isolation; launchd itself is outside this test.
    let firstAgent = try startFixture("--fixture-agent")
    kill(firstAgent.processIdentifier, SIGKILL)
    firstAgent.waitUntilExit()
    check("fixture agent received Force Quit", firstAgent.terminationReason == .uncaughtSignal && firstAgent.terminationStatus == SIGKILL)
    let restartedAgent = try startFixture("--fixture-agent")
    check("replacement agent acquired the monitor and loaded both rules with the dashboard closed", restartedAgent.isRunning)
    kill(restartedAgent.processIdentifier, SIGKILL)
    restartedAgent.waitUntilExit()

    worker.recordTrigger(id: draft.id)
    draft.name = "Renamed in dashboard"
    check("dashboard saves an edit based on a stale snapshot", settings.update(draft))
    worker.refreshFromDisk()
    check("both processes' edits survive", worker.blocks.first?.stats.timesTriggered == 1 && worker.blocks.first?.name == draft.name)
    let writer = Process()
    writer.executableURL = dashboard.executableURL
    writer.arguments = ["--record-triggers", file.path, draft.id.uuidString]
    try writer.run()
    for _ in 0..<12 { worker.recordTrigger(id: draft.id) }
    writer.waitUntilExit()
    worker.refreshFromDisk()
    check("simultaneous commits from both processes preserve every trigger",
          writer.terminationStatus == 0 && worker.blocks.first?.stats.timesTriggered == 25)
    _ = settings.setEnabled(false, for: draft.id)
    worker.refreshFromDisk()
    check("explicitly stopping the unlocked block releases both targets", !blocks(game) && !blocks(page))
}
do { try checkEnforcement() } catch { check("isolated process checks: \(error)", false) }

print("Restart lock")
@MainActor
func checkRestartLock() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appending(path: "blocks.json")

    // Engaged on this boot: a relaunch of Fence must not release it.
    var thisBoot = Block(name: "This boot")
    thisBoot.lock.method = .restart
    let first = BlockStore(fileURL: file)
    first.add(thisBoot)
    _ = first.setEnabled(true, for: thisBoot.id)
    let relaunched = BlockStore(fileURL: file)
    check("a relaunch keeps the restart lock", relaunched.block(id: thisBoot.id)?.isLocked() == true)
    check("a locked block can't be switched off",
          relaunched.setEnabled(false, for: thisBoot.id) != .changed)

    // Engaged on an earlier boot: the lock ends, the block stays on.
    var earlier = Block(name: "Earlier boot")
    earlier.isEnabled = true
    earlier.lock.method = .restart
    earlier.lock.engagedUntilRestart = true
    earlier.lock.engagedBootSessionID = "an-earlier-boot"
    earlier.lock.engagedAtBootTime = Date(timeIntervalSince1970: 0)
    // Sealed as Fence would: a plain edit is refused while a lock is held.
    var sealed = SealedFile<[Block]>(url: file, empty: [])
    _ = try sealed.reload { _ in false }
    try sealed.save(relaunched.blocks + [earlier])
    let afterReboot = BlockStore(fileURL: file)
    let released = afterReboot.block(id: earlier.id)
    check("a restart releases the lock", released?.isLocked() == false)
    check("a restart leaves the block on", released?.isEnabled == true && released?.isActive() == true)
    check("a released block can be switched off", afterReboot.setEnabled(false, for: earlier.id) == .changed)
    check("a lock from this boot survives another block's release",
          afterReboot.block(id: thisBoot.id)?.isLocked() == true)
}
do { try checkRestartLock() } catch { check("restart lock checks: \(error)", false) }

print("Saved file")
@MainActor
func checkSavedFile() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appending(path: "blocks.json")
    let backup = directory.appending(path: "blocks.backup.json")
    func sealedLines() -> [Substring] { ((try? String(contentsOf: file, encoding: .utf8)) ?? "").split(separator: "\n", maxSplits: 1) }

    // A save from before seals is taken as it is, and sealed.
    var older = Block(name: "Older save")
    older.list.hosts = ["x.com"]
    try JSONEncoder().encode([older]).write(to: file, options: .atomic)
    let store = BlockStore(fileURL: file)
    check("an older save still opens", store.block(id: older.id)?.list.hosts == ["x.com"])
    check("and is sealed, with a second copy", sealedLines().first?.hasPrefix("fence-seal ") == true
          && FileManager.default.fileExists(atPath: backup.path))

    // Nothing locked: an edit by hand stands, as it would in the app.
    var edited = older
    edited.list.hosts = ["x.com", "reddit.com"]
    try JSONEncoder().encode([edited]).write(to: file, options: .atomic)
    store.refreshFromDisk()
    check("an edit by hand stands while nothing is locked", store.block(id: older.id)?.list.hosts.count == 2)

    var locked = store.blocks[0]
    locked.lock.method = .duration
    check("the lock method saves", store.update(locked))
    _ = store.setEnabled(true, for: locked.id)

    try FileManager.default.removeItem(at: file)
    store.refreshFromDisk()
    check("deleting the file changes nothing", store.block(id: locked.id)?.isLocked() == true)
    check("and it's put back", FileManager.default.fileExists(atPath: file.path))

    try FileManager.default.removeItem(at: file)
    check("a relaunch finds the second copy", BlockStore(fileURL: file).block(id: locked.id)?.isLocked() == true)

    var loosened = store.blocks
    loosened[0].isEnabled = false
    loosened[0].lock = BlockLock()
    try JSONEncoder().encode(loosened).write(to: file, options: .atomic)
    check("an edit by hand can't end a lock, even across a relaunch",
          BlockStore(fileURL: file).block(id: locked.id)?.isLocked() == true)
    store.refreshFromDisk()
    check("or while Fence is running", store.block(id: locked.id)?.isLocked() == true)

    let text = try String(contentsOf: file, encoding: .utf8)
    try text.replacingOccurrences(of: "reddit.com", with: "example.com").write(to: file, atomically: true, encoding: .utf8)
    store.refreshFromDisk()
    check("changing a sealed save breaks its seal", store.block(id: locked.id)?.list.hosts.contains("reddit.com") == true)

    let before = try Data(contentsOf: file)
    store.recordTrigger(id: locked.id)
    try before.write(to: file, options: .atomic)
    store.refreshFromDisk()
    check("an earlier save can't be put back over a newer one", store.block(id: locked.id)?.stats.timesTriggered == 1)

    let empty = BlockStore(fileURL: directory.appending(path: "new/blocks.json"))
    check("a first launch starts with nothing", empty.blocks.isEmpty)
}
do { try checkSavedFile() } catch { check("saved file checks: \(error)", false) }

print("Saved list edits")
@MainActor
func checkSavedLists() throws {
    let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + "-lists.json")
    let backup = file.deletingPathExtension().appendingPathExtension("backup.json")
    defer {
        PreMadeLists.isHeld = { false }
        for url in [file, backup, file.appendingPathExtension("lock")] { try? FileManager.default.removeItem(at: url) }
    }
    func open() -> [String] {
        PreMadeLists(fileURL: file, catalog: WebsiteCategoryCatalog(url: nil), lookup: { _ in WebsiteCategoryCatalog(url: nil) })
            .addedWords(in: .news)
    }
    let lists = PreMadeLists(fileURL: file, catalog: WebsiteCategoryCatalog(url: nil), lookup: { _ in WebsiteCategoryCatalog(url: nil) })
    check("a list edit saves", lists.addWord("gossip", to: .news) == nil && open() == ["gossip"])

    PreMadeLists.isHeld = { true }
    try FileManager.default.removeItem(at: file)
    check("deleting a list in use changes nothing", open() == ["gossip"])
    check("and it's put back", FileManager.default.fileExists(atPath: file.path))
    try Data("{}".utf8).write(to: file, options: .atomic)
    check("nor does emptying it by hand", open() == ["gossip"])
    PreMadeLists.isHeld = { false }
    try Data("{}".utf8).write(to: file, options: .atomic)
    check("with nothing locked, that edit stands", open().isEmpty)
}
do { try checkSavedLists() } catch { check("saved list checks: \(error)", false) }

print("Clock changes")
@MainActor
func checkClock() {
    check("time passing normally needs no correction", ClockAnchor.correction(elapsed: 3600, clockMoved: 3600) == 0)
    check("nor does a small difference", ClockAnchor.correction(elapsed: 3600, clockMoved: 3630) == 0)
    check("the allowance grows with time", ClockAnchor.correction(elapsed: 30 * 86400, clockMoved: 30 * 86400 + 300) == 0)
    check("setting the clock ahead is undone", ClockAnchor.correction(elapsed: 60, clockMoved: 7260) == -7200)
    check("and so is setting it back", ClockAnchor.correction(elapsed: 7200, clockMoved: 0) == 7200)

    guard let now = ClockAnchor.now() else { return check("this Mac names its boot session", false) }
    // As if the clock had been set three hours ahead a moment after locking.
    var moved = now
    moved.time = now.time.addingTimeInterval(-3 * 3600)
    var lock = BlockLock()
    lock.method = .duration
    lock.engagedUntil = moved.time.addingTimeInterval(2 * 3600)
    check("without an anchor the clock ends the lock", !lock.isLocked())
    lock.anchor = moved
    check("with one it holds", lock.isLocked() && !lock.hasEnded(at: Date()))
    check("and still ends after two real hours", !lock.isLocked(at: Date().addingTimeInterval(2 * 3600 + 5)))
    var restarted = moved
    restarted.bootSessionID = "an-earlier-boot"
    lock.anchor = restarted
    check("after a restart the clock is trusted again", !lock.isLocked())

    var run = Block(name: "Timed run")
    run.schedule = .manual(minutes: 60)
    run.isEnabled = true
    run.manualRunEndsAt = moved.time.addingTimeInterval(3600)
    run.lock.anchor = moved
    check("a locked timed run keeps going too", run.isActive())
}
checkClock()

@MainActor
func checkListWords() {
    let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + "-lists.json")
    defer { try? FileManager.default.removeItem(at: file) }
    let adult: Set<String> = [PreMadeList.adult.rawValue]
    let lists = PreMadeLists(fileURL: file, catalog: WebsiteCategoryCatalog(url: nil), lookup: { _ in WebsiteCategoryCatalog(url: nil) })
    func address(_ string: String) -> String { WebRuleInput(url: URL(string: string)!)!.address }

    func matches(_ url: String, title: String? = nil) -> Bool {
        !lists.wordMatches(in: address(url), title: title, among: adult).isEmpty
    }

    check("a fragment matches inside a host", lists.wordMatches(in: address("https://newpornsite.example"), among: adult)[adult.first!] == "porn")
    check("a fragment matches a search", matches("https://www.google.com/search?q=free+PORN"))
    check("a whole word matches between separators", matches("https://example.com/hot-milf-videos"))
    check("a whole word may be plural", matches("https://example.com/leaked_nudes"))
    check("a whole word doesn't match inside another", !matches("https://example.com/denuded-forests"))
    check("a phrase matches word by word", matches("https://example.com/watch/sex-videos"))
    check("same-sex doesn't match", !matches("https://news.example/same-sex-marriage-ruling"))
    check("Sussex doesn't match", !matches("https://www.sussex.ac.uk/"))
    check("the title counts", matches("https://unknown.example/v/8812", title: "Free sex videos – Unknown"))
    check("an ordinary title doesn't match", !matches("https://unknown.example/v/8812", title: "Quarterly report"))
    check("looking for help isn't blocked", !matches("https://www.google.com/search?q=how+to+quit+porn"))
    check("looking up a meaning isn't blocked", !matches("https://www.google.com/search?q=what+does+nsfw+mean"))
    check("an ambiguous word beside an explicit one matches", matches("https://new.example/watch/teen-sex-video-8812"))
    check("a phrase from slang matches", matches("https://new.example/blue-film-nepali"))
    check("summa cum laude doesn't match", !matches("https://www.harvard.edu/summa-cum-laude"))
    check("Moby-Dick doesn't match", !matches("https://www.goodreads.com/moby-dick-story"))
    check("bird photos don't match", !matches("https://www.rspb.org.uk/birds/blue-tits-photo"))
    check("xxx on its own matches", matches("https://xxx.example"))
    check("xxx inside a name doesn't", !matches("https://music.example/artist/xxxtentacion"))
    check("a list not in use doesn't match", lists.wordMatches(in: address("https://xxx.example"), among: []).isEmpty)
    check("an address-wide word is refused", lists.addWord("https", to: .adult) != nil)
    check("a short word is refused", lists.addWord("ab", to: .adult) != nil)
    check("a short Korean word is fine", PreMadeLists.word(from: "야동") != nil)
    check("a new word is added", lists.addWord("Sussex", to: .adult) == nil)
    check("an added word matches anywhere", matches("https://www.sussex.ac.uk/"))
    lists.removeWord("porn", from: .adult)
    check("the 18+ list's built-in words can't be removed", matches("https://newpornsite.example"))
    let reread = PreMadeLists(fileURL: file, catalog: WebsiteCategoryCatalog(url: nil), lookup: { _ in WebsiteCategoryCatalog(url: nil) })
    check("word edits survive a reload", reread.addedWords(in: .adult) == ["sussex"])
    let old = try? JSONDecoder().decode(PreMadeListEdits.self, from: Data(#"{"addedSites":["a.com"],"removedSites":[],"addedApps":[],"removedApps":[]}"#.utf8))
    check("saves from before words still decode", old?.addedSites == ["a.com"] && old?.addedWords.isEmpty == true)
}
checkListWords()

@MainActor
func checkReasonWords() {
    check("four of the same word all count", ReasonWords("work work work work").counted == 4)
    let filler = ReasonWords(Array(repeating: "work", count: 20).joined(separator: " "))
    check("one word twenty times counts four", filler.counted == 4 && filler.left == 16 && filler.hasTooManyRepeats)
    check("case and punctuation don't make a new word", ReasonWords("Work work, WORK. work! (work)").counted == 4)
    check("punctuation alone isn't a word", ReasonWords("-- ... !!").counted == 0)
    let honest = (1...16).map { "word\($0)" }.joined(separator: " ")
    check("an extra repeat doesn't spoil enough real words", ReasonWords("the the the the the " + honest).left == 0)
}
checkReasonWords()

print("")
print(failures == 0 ? "ALL PASSED" : "\(failures) FAILURE(S)")
exit(failures == 0 ? 0 : 1)
