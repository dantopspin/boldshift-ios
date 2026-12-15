import XCTest

/// Apple's automated accessibility audit (Xcode 15+, iOS 17+) on each main screen and moment.
/// Every test opens the app straight into a state with the Debug `-seed` launch argument, so
/// real progress is never touched, then audits for missing labels, small hit targets, clipped
/// text, Dynamic Type and contrast. Run: xcodebuild test -scheme BoldShift -destination '…'
@MainActor
final class AccessibilityAuditTests: XCTestCase {
    override func setUpWithError() throws {
        // Report every issue on a screen in one pass instead of stopping at the first.
        continueAfterFailure = true
    }

    private func launch(_ seed: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-seed", seed, "-freeTier"]
        app.launch()
        return app
    }

    /// Waits for a stable element, so the audit never runs mid-transition.
    private func wait(for element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 8), "Screen didn't appear", file: file, line: line)
    }

    private func audit(_ app: XCUIApplication) throws {
        try app.performAccessibilityAudit { issue in
            // The trail scene is decorative and hidden from VoiceOver; its drawn stops and
            // posts are not controls, so contrast checks on its pixels are false positives.
            if issue.auditType == .contrast, issue.element?.identifier == "trailScene" { return true }
            // One line per issue in the log, naming the element, so failures are quick to find.
            let element = issue.element
            print("AUDIT \(issue.auditType) | \(issue.compactDescription) | id=\(element?.identifier ?? "") | label=\(element?.label ?? "") | type=\(element.map { String(describing: $0.elementType) } ?? "") | frame=\(element?.frame ?? .zero)")
            return false
        }
    }

    func testOnboardingWelcome() throws {
        let app = launch("fresh")
        wait(for: app.buttons["Get started"])
        try audit(app)
    }

    func testClimbReady() throws {
        let app = launch("ready")
        wait(for: app.buttons["Start"])
        try audit(app)
    }

    func testCampLimit() throws {
        let app = launch("campLimit")
        wait(for: app.buttons["Keep climbing"])
        try audit(app)
    }

    func testWelcomeBack() throws {
        let app = launch("welcomeBack")
        wait(for: app.buttons["Start gently"])
        try audit(app)
    }

    func testSummitCelebration() throws {
        let app = launch("summit")
        let celebrate = app.buttons["Celebrate"]
        wait(for: celebrate)
        celebrate.tap()
        wait(for: app.staticTexts["Summit reached."])
        try audit(app)
    }

    /// The start flow (slide to start, off you go) and the finish flow (rating, memory,
    /// success), audited page by page.
    func testStepFlows() throws {
        let app = launch("ready")
        let start = app.buttons["Start"]
        wait(for: start)
        start.tap()
        let startStep = app.buttons["Start step"]
        wait(for: startStep)
        startStep.tap()
        let slider = app.buttons["Slide to start"]
        wait(for: slider)
        try audit(app)
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)))
        let back = app.buttons["Back to my climb"]
        wait(for: back)
        try audit(app)
        back.tap()
        let didIt = app.buttons["I did it"]
        wait(for: didIt)
        didIt.tap()
        // The option reads its title and detail together ("Just right, A good stretch").
        let justRight = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Just right'")).firstMatch
        wait(for: justRight)
        try audit(app)
        justRight.tap()
        app.buttons["Continue"].tap()
        let finish = app.buttons["Finish step"]
        wait(for: finish)
        try audit(app)
        finish.tap()
        wait(for: app.staticTexts["Step 4, done."])
        try audit(app)
    }

    func testRecovery() throws {
        let app = launch("recovery")
        wait(for: app.buttons["Try again"])
        try audit(app)
    }

    func testPractice() throws {
        let app = launch("ready")
        app.tabBars.buttons["Practice"].tap()
        wait(for: app.buttons["Start rehearsal"])
        try audit(app)
    }

    func testRehearsal() throws {
        let app = launch("ready")
        app.tabBars.buttons["Practice"].tap()
        let start = app.buttons["Start rehearsal"]
        wait(for: start)
        start.tap()
        wait(for: app.buttons["See how it might land"])
        try audit(app)
    }

    func testGrowth() throws {
        let app = launch("summit")
        app.tabBars.buttons["Growth"].tap()
        wait(for: app.staticTexts["steps done"])
        try audit(app)
    }

    func testReminders() throws {
        let app = launch("ready")
        app.tabBars.buttons["You"].tap()
        let row = app.buttons["Daily reminder"]
        wait(for: row)
        row.tap()
        wait(for: app.textFields.firstMatch)
        try audit(app)
    }

    func testYou() throws {
        let app = launch("ready")
        app.tabBars.buttons["You"].tap()
        wait(for: app.buttons["See plans"])
        try audit(app)
    }
    func testStepSheetUsesSameFinishFlow() throws {
        let app = launch("ready")
        let start = app.buttons["Start"]
        wait(for: start)
        start.tap()
        let startStep = app.buttons["Start step"]
        wait(for: startStep)
        startStep.tap()
        let slider = app.buttons["Slide to start"]
        wait(for: slider)
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)))
        let back = app.buttons["Back to my climb"]
        wait(for: back)
        back.tap()
        let change = app.buttons["Change or stop"]
        wait(for: change)
        change.tap()
        wait(for: app.buttons["Stop and choose again"])
        let finish = app.buttons.matching(identifier: "I did it").firstMatch
        wait(for: finish)
        finish.tap()
        wait(for: app.buttons["Skip"])
        XCTAssertFalse(app.buttons["Celebrate"].exists)
    }

}
