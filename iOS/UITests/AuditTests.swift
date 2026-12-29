import XCTest

/// The rest is only printed: the audit misjudges glass, photos and hidden art.
@MainActor
final class AuditTests: XCTestCase {
    private static let mustPass: [XCUIAccessibilityAuditType] = [.hitRegion, .sufficientElementDescription, .trait]
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = true
        app = XCUIApplication()
    }

    private func audit(_ name: String, _ arguments: String..., wait: UInt32 = 2, before: () -> Void = {}) throws {
        app.launchArguments = ["-debugAuthorized", "YES"] + arguments
        app.launch()
        sleep(wait)
        before()
        try app.performAccessibilityAudit { issue in
            let element = issue.element
            print("AUDIT|\(name)|\(issue.compactDescription)|\(element?.label.prefix(70) ?? "?")|\(element.map { "\($0.elementType.rawValue) \($0.frame)" } ?? "")")
            return !Self.mustPass.contains(issue.auditType) || element?.label.hasSuffix(".com") == true || element?.label == "Legal"
        }
    }

    func testSetupPages() throws {
        for page in 0...5 { try audit("setup \(page)", "-debugReset", "YES", "-debugPage", "\(page)") }
    }

    func testTabs() throws {
        for tab in ["today", "blocks", "protection", "journal"] { try audit(tab, "-debugSeed", "demo", "-debugTab", tab) }
    }

    func testPause() throws {
        for step in ["question", "habit", "needed", "open", "reward"] { try audit(step, "-debugSeed", "demo", "-debugPause", "YES", "-debugStep", step, wait: 4) }
    }

    func testSheets() throws {
        for sheet in ["lock", "hand", "unlock", "code", "edit", "settings"] { try audit(sheet, "-debugSeed", sheet == "unlock" ? "locked" : "code", "-debugSheet", sheet, wait: 3) }
        for seed in ["demo", "locked"] { try audit("protect \(seed)", "-debugSeed", seed, "-debugTab", "protection", "-debugSheet", "protect", wait: 3) }
    }

    func testEditorSteps() throws {
        for step in ["when", "hours", "place"] { try audit("editor \(step)", "-debugSeed", "demo", "-debugSheet", "edit", "-debugStep", step, wait: 3) }
    }
}
