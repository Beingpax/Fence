import XCTest

/// Debug launch arguments stand in for Screen Time access, so nothing is ever blocked.
@MainActor
final class FlowTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(_ arguments: String...) {
        app.launchArguments = ["-debugAuthorized", "YES"] + arguments
        app.launch()
    }

    private func button(_ start: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch }
    private func text(_ part: String) -> XCUIElement { app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch }

    private func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 8), "\(element)", file: file, line: line)
        element.tap()
    }

    private func see(_ element: XCUIElement, within seconds: TimeInterval = 8, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: seconds), "\(element)", file: file, line: line)
    }

    private func go(to tab: String) {
        let button = app.tabBars.buttons[tab]
        for _ in 0..<3 where !(button.exists && button.isHittable) { app.swipeDown() }
        button.tap()
    }

    private func lock(file: StaticString = #filePath, line: UInt = #line) {
        hold(app.buttons.matching(NSPredicate(format: "label == 'Lock'")).firstMatch, file: file, line: line)
        see(button("Done"), file: file, line: line)
        sleep(1)
        picture("locked-moment")
        button("Done").tap()
        XCTAssertTrue(button("Done").waitForNonExistence(timeout: 4), file: file, line: line)
    }

    private func hold(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 8), "\(element)", file: file, line: line)
        element.press(forDuration: 1.8)
    }

    private func picture(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    // MARK: Setup

    func testSetupFromHelloToLocked() {
        launch("-debugReset", "YES")
        tap(button("Get started"))
        tap(button("Feed"))
        see(button("I want to open it"))
        picture("setup-shield")
        button("I want to open it").tap()
        tap(button("Just habit"))
        picture("setup-answer")
        tap(button("Close"))
        sleep(1)
        picture("setup-reward")
        tap(button("Done"))
        see(text("all there is to it"))
        picture("setup-tried")
        button("Continue").tap()
        see(text("What takes your time?"))
        XCTAssertFalse(button("Continue").isEnabled, "nothing chosen yet")
        picture("setup-choose")
        let site = app.textFields["Add a site, like youtube.com"]
        site.tap()
        site.typeText("instagram.com\n")
        see(text("None yet, so apps stay open"))
        site.tap()
        site.typeText("example.com, tiktok.com")
        sleep(1)
        picture("setup-typing")
        button("Add").tap()
        tap(button("Remove example.com"))
        sleep(1)
        picture("setup-chosen")
        site.tap()
        site.typeText("reddit.com")
        button("Continue").tap()
        tap(button("For a while"))
        picture("setup-lock")
        hold(button("Lock for 4 hours"))
        see(text("Locked"))
        see(text("Until "))
        sleep(1)
        picture("setup-locked")
        tap(button("Continue"))
        see(text("The fence is up"))
        see(text("3 websites"))
        sleep(1)
        picture("setup-finished")
        XCTAssertFalse(app.tabBars.firstMatch.exists, "it waits for them")
        tap(button("Done"))
        see(app.tabBars.firstMatch)
        sleep(1)
        see(text("Until "))
        picture("setup-done")
    }

    func testPermissionPageHasOneButton() {
        app.launchArguments = ["-debugReset", "YES", "-debugAuthorized", "NO", "-debugPage", "2"]
        app.launch()
        see(button("Continue"))
        picture("setup-access")
        XCTAssertFalse(button("Back").exists)
        XCTAssertFalse(button("Set up later").exists, "only after iOS has asked")
    }

    func testClosingLocksNothing() {
        launch("-debugSeed", "demo", "-debugTab", "blocks", "-debugSheet", "lock")
        see(text("Lock “Deep work”"))
        tap(button("Close"))
        see(app.switches["Deep work"])
        XCTAssertEqual(app.switches["Deep work"].value as? String, "0")
    }

    // MARK: The pause

    func testEveryAnswerIsRemembered() {
        let answers = [("Just habit", "That was automatic"), ("Seeing what’s new", "It can wait"), ("Killing time", "It won’t be quick"),
                       ("Earned a break", "Take a real break"), ("Avoiding a task", "Start small"), ("I need it", "What do you need it for?")]
        for (title, screen) in answers {
            launch("-debugSeed", "empty", "-debugPause", "real", "-debugTab", "journal")
            see(button("Just habit"), within: 12)
            if title == "Just habit" { sleep(1); picture("pause-question") }
            for answer in answers { XCTAssertTrue(app.buttons[answer.0].exists, "\(answer.0) is its title and nothing else") }
            app.buttons[title].tap()
            see(text(screen))
            tap(button("Close"))
            tap(button("Done"))
            see(text("Mostly"))
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 4), "\(title) is in the Journal")
            for other in answers where other.0 != title { XCTAssertFalse(app.staticTexts[other.0].exists, "only \(title) is") }
        }
    }

    func testWalkingAwayIsRemembered() {
        launch("-debugSeed", "empty", "-debugPause", "real", "-debugTab", "journal")
        tap(button("Killing time"))
        see(text("It won’t be quick"))
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()
        see(text("It won’t be quick"))
        tap(button("Pick a different answer"))
        tap(button("Avoiding a task"))
        tap(button("Close"))
        tap(button("Done"))
        see(app.staticTexts["Avoiding a task"])
        XCTAssertFalse(app.staticTexts["Killing time"].exists, "how it ended replaces how it looked halfway")
    }

    func testNeedingItCostsTwentyWordsAndAWait() {
        launch("-debugSeed", "demo", "-debugPause", "YES")
        tap(button("I need it"))
        see(button("Open for 2 minutes"))
        XCTAssertFalse(button("Open for 2 minutes").isEnabled)
        let field = app.textFields.firstMatch.exists ? app.textFields.firstMatch : app.textViews.firstMatch
        field.tap()
        field.typeText("I have to answer my sister about dinner tonight because she is already waiting outside")
        XCTAssertFalse(button("Open for 2 minutes").isEnabled, "15 words aren't enough")
        field.typeText(" the station for me right now")
        see(text("Thank you"))
        picture("pause-needed")
        button("Open for 2 minutes").tap()
        // Typed text hides the on-screen keyboard; the first touch brings it back and moves the button.
        if !text("Opening in a moment").waitForExistence(timeout: 2) {
            picture("pause-keyboard")
            button("Open for 2 minutes").tap()
        }
        see(text("Opening in a moment"))
        picture("pause-waiting")
        see(text("how it opens"), within: 20)
        picture("pause-open")
        tap(button("Done"))
        see(text("The fence is up"))
    }

    func testPauseCoversAnOpenSheet() {
        launch("-debugSeed", "demo", "-debugTab", "blocks", "-debugPauseAfter", "5")
        tap(button("Evenings"))
        see(app.navigationBars["Evenings"])
        XCTAssertTrue(button("Killing time").waitForExistence(timeout: 14))
        button("Killing time").tap()
        picture("pause-over-sheet")
        tap(button("Close"))
        tap(button("Done"))
        sleep(1)
        XCTAssertTrue(app.navigationBars["Evenings"].isHittable, "back where they were")
    }

    // MARK: Blocks

    func testMakingLockingAndUnlockingABlock() {
        launch("-debugSeed", "empty", "-debugTab", "blocks")
        see(text("No blocks yet"))
        picture("blocks-empty")
        app.navigationBars.buttons["New block"].tap()
        let name = app.textFields["Name"]
        see(name)
        XCTAssertFalse(app.buttons["Next"].isEnabled, "it needs a name first")
        name.typeText("Shopping")
        let site = app.textFields["Add a site, like youtube.com"]
        site.tap()
        site.typeText("https://www.amazon.com/deals\n")
        see(text("iOS can only block whole sites"))
        XCTAssertTrue(text("iOS can only block whole sites").isHittable, "said where it can be seen")
        app.buttons["Next"].tap()
        XCTAssertFalse(text("When should it be on?").waitForExistence(timeout: 2), "it stays until that's settled")
        sleep(1)
        picture("editor-problem")
        site.tap()
        site.press(forDuration: 1.2)
        if app.menuItems["Select All"].waitForExistence(timeout: 2) { app.menuItems["Select All"].tap() }
        site.typeText(XCUIKeyboardKey.delete.rawValue)
        site.typeText("amazon.com, ebay.com\n")
        see(text("ebay.com"))
        site.tap()
        site.typeText("etsy.com")
        app.buttons["Next"].tap()
        see(text("When should it be on?"))
        XCTAssertTrue(button("Always").isSelected)
        sleep(1)
        picture("editor-when")
        app.buttons["Next"].tap()
        see(text("How strong?"))
        XCTAssertTrue(button("Typing code").isSelected)
        sleep(1)
        picture("editor-lock")
        tap(button("Save"))

        let row = app.switches["Shopping"]
        see(row)
        XCTAssertEqual(row.value as? String, "0", "a new block starts off")
        row.tap()
        see(text("Lock “Shopping” with a code?"))
        picture("lock-code")
        lock()
        see(text("Locked with a code"))
        XCTAssertFalse(row.exists, "a lock stands where its switch was")

        button("Shopping").tap()
        see(text("You can add to it, but not take away"))
        see(text("etsy.com"))
        picture("editor-locked")
        app.swipeUp()
        app.swipeUp()
        see(button("Delete block"))
        XCTAssertFalse(button("Delete block").isEnabled)
        app.navigationBars.buttons.firstMatch.tap()

        tap(button("Shopping is locked"))
        let code = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Code: '")).firstMatch
        let field = app.textFields["Code"]
        see(code)
        field.typeText("-")
        see(text("That letter’s wrong"))
        field.typeText("--")
        picture("unlock-wrong")
        field.typeText(XCUIKeyboardKey.delete.rawValue)
        see(text("Type this to switch off Shopping"))
        for part in 1...8 {
            XCTAssertEqual(code.value as? String, "Part \(part) of 8")
            XCTAssertFalse(button("Switch off").exists, "not until it's all there")
            field.typeText(code.label.dropFirst("Code: ".count).split(separator: " ").joined())
            if part == 3 { sleep(1); picture("unlock-part") }
        }
        see(button("Switch off"))
        sleep(1)
        picture("unlock-typed")
        button("Switch off").tap()
        see(app.switches["Shopping"])
        XCTAssertEqual(app.switches["Shopping"].value as? String, "0")
    }

    func testSitesSayTheirAppsStayOpen() {
        launch("-debugSeed", "empty", "-debugTab", "blocks")
        app.navigationBars.buttons["New block"].tap()
        let name = app.textFields["Name"]
        see(name)
        name.typeText("Feeds\n")
        let site = app.textFields["Add a site, like youtube.com"]
        site.tap()
        site.typeText("instagram.com\n")
        see(text("Blocking a website leaves its app open"))
        sleep(1)
        picture("editor-apps")
        app.buttons["Next"].tap()
        see(text("When should it be on?"))
    }

    func testHoldingABlock() {
        launch("-debugSeed", "demo")
        let row = button("Distractions")
        see(row)
        row.press(forDuration: 1.2)
        see(button("Delete"))
        sleep(1)
        picture("held")
        button("Edit").tap()
        see(app.navigationBars["Distractions"])
    }

    func testTimedLockCannotBeUndone() {
        launch("-debugSeed", "locked", "-debugTab", "blocks")
        tap(button("Distractions is locked"))
        see(text("is locked"))
        XCTAssertFalse(button("Switch off").exists)
        tap(button("OK"))
        see(button("Distractions is locked"))
        go(to: "Protection")
        let keepApps = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'No deleting apps'")).firstMatch
        see(keepApps)
        XCTAssertFalse(keepApps.isEnabled, "held while locked")
        let purchases = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'No in-app purchases'")).firstMatch
        XCTAssertTrue(purchases.isEnabled, "more can be added")
    }

    func testAddingALockToARunningBlock() {
        launch("-debugSeed", "demo", "-debugTab", "blocks")
        tap(button("Distractions"))
        see(app.navigationBars["Distractions"])
        tap(app.navigationBars.buttons["Lock"])
        tap(button("For a while"))
        app.navigationBars.buttons["Save"].tap()
        see(text("Lock “Distractions” until"))
        picture("lock-time")
        lock()
        see(button("Distractions is locked"))
        see(text("Until "))
    }

    func testBlockingAtAPlace() {
        launch("-debugSeed", "demo", "-debugTab", "blocks")
        tap(button("Deep work"))
        see(app.navigationBars["Deep work"])
        tap(app.navigationBars.buttons["When"])
        tap(button("At a place"))
        see(text("This place"))
        tap(button("Work"))
        sleep(1)
        picture("place-picker")
        tap(button("Rename"))
        see(app.sliders.firstMatch)
        picture("place-rename")
        tap(button("OK"))
        tap(button("Use this place"))
        see(text("When should it be on?"))
        XCTAssertTrue(button("At a place").isSelected)
        sleep(1)
        picture("place-when")
        tap(app.buttons["Next"])
        see(button("No lock"))
        XCTAssertTrue(button("No lock").isSelected)
        tap(button("Until I leave"))
        XCTAssertTrue(button("Until I leave").isSelected)
        picture("place-editor")
        app.navigationBars.buttons["Save"].tap()
        let row = app.switches["Deep work"]
        see(row)
        row.tap()
        see(text("Lock “Deep work” at Work?"))
        picture("place-lock")
        lock()
        see(text("Starts at Work"))
        XCTAssertEqual(row.value as? String, "1")
        row.tap()
        see(text("Off"))
        XCTAssertEqual(row.value as? String, "0")
    }

    func testSettingUpAtAPlace() {
        launch("-debugReset", "YES", "-debugPage", "3")
        let site = app.textFields["Add a site, like youtube.com"]
        see(site)
        site.tap()
        site.typeText("instagram.com\n")
        button("Continue").tap()
        tap(button("At a place"))
        tap(button("Home"))
        tap(button("Use this place"))
        see(text("It’s on whenever you’re at Home"))
        sleep(1)
        picture("setup-place")
        hold(button("Lock at Home"))
        see(text("It locks when you get to Home"))
        sleep(1)
        picture("setup-place-locked")
        tap(button("Continue"))
        see(text("It goes up when you get to Home"))
        tap(button("Done"))
        see(app.tabBars.firstMatch)
    }

    // MARK: Today

    private func toggle(_ name: String) -> XCUIElement { app.switches[name].firstMatch }

    private func flip(_ name: String, to value: String, file: StaticString = #filePath, line: UInt = #line) {
        see(toggle(name), file: file, line: line)
        // The switch itself, not the middle of its element.
        toggle(name).coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        let match = expectation(for: NSPredicate(format: "value == %@", value), evaluatedWith: toggle(name))
        XCTAssertEqual(XCTWaiter.wait(for: [match], timeout: 6), .completed, "\(toggle(name).value ?? "")", file: file, line: line)
    }

    func testSwitchesOnToday() {
        launch("-debugSeed", "demo")
        // "Evenings" is only on from 21:00 to 7:00.
        let isNight = !(7..<21).contains(Calendar.current.component(.hour, from: .now))
        let before = isNight ? "2 blocks have your back" : "Distractions has your back"
        see(text(before))
        flip("Deep work", to: "1")
        see(text(isNight ? "3 blocks have your back" : "2 blocks have your back"))
        picture("today-on")
        flip("Deep work", to: "0")
        see(text(before))
    }

    func testLockedBlockStaysOn() {
        launch("-debugSeed", "locked")
        tap(button("Distractions is locked"))
        see(text("is locked"))
        tap(button("OK"))
        see(button("Distractions is locked"))
        see(text("Until "))
    }

    func testManyBlocksScroll() {
        launch("-debugSeed", "many")
        see(button("Distractions"))
        app.swipeUp()
        sleep(1)
        picture("today-many")
        tap(button("New block"))
        see(app.navigationBars["New block"])
    }

    func testTappingABlockEditsIt() {
        launch("-debugSeed", "demo")
        tap(button("Evenings"))
        see(app.navigationBars["Evenings"])
        sleep(1)
        picture("editor")
    }

    func testFirstBlockStartsHere() {
        launch("-debugSeed", "empty")
        see(text("Make your first block"))
        picture("today-empty")
        tap(button("New block"))
        see(app.navigationBars["New block"])
    }

    func testJournalShowsWhatItWasMostly() {
        launch("-debugSeed", "demo", "-debugTab", "journal")
        see(text("Mostly"))
        for reason in ["Just habit", "Seeing what’s new", "Killing time", "Earned a break", "Avoiding a task", "I need it"] { XCTAssertTrue(app.staticTexts[reason].exists, reason) }
        see(text("Mum sent the address"))
        picture("journal")
    }

    // MARK: The rest

    func testEveryPageOpens() {
        launch("-debugSeed", "locked")
        see(text("The fence is up"))
        picture("today-locked")
        go(to: "Protection")
        see(text("Holding"))
        picture("protection")
        go(to: "Journal")
        see(text("Mostly"))
        go(to: "Today")
        tap(button("Settings"))
        see(button("Try the pause"))
        XCTAssertFalse(text("How blocking works").exists)
        XCTAssertEqual(app.switches["Sounds"].value as? String, "1")
        XCTAssertEqual(app.switches["Haptics"].value as? String, "1")
        picture("settings")
    }

    func testAccessTurnedOff() {
        app.launchArguments = ["-debugSeed", "demo", "-debugAuthorized", "NO"]
        app.launch()
        see(text("Fence needs you"))
        XCTAssertFalse(toggle("Deep work").isEnabled)
        see(button("Continue"))
        picture("today-no-access")
    }
}
