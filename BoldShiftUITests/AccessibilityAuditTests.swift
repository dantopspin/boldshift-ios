import XCTest
import StoreKitTest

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

    private func launch(_ seed: String, extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-seed", seed, "-freeTier", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + extraArguments
        app.launch()
        return app
    }

    /// Waits for a stable element, so the audit never runs mid-transition.
    private func wait(for element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 8), "Screen didn't appear", file: file, line: line)
    }

    private var auditCount = 0

    /// Audits the screen and keeps a picture of it, so one run also shows every screen it covered.
    /// `overList`: the page is a short sheet with a dimmed list showing above it. iOS hides that list
    /// from VoiceOver, as it should, but the audit still sees its words and reports them without an element.
    /// Pass it only when another test audits the same page covering the whole screen.
    private func audit(_ app: XCUIApplication, types: XCUIAccessibilityAuditType = .all, overList: Bool = false) throws {
        auditCount += 1
        let test = name.split(separator: " ").last.map { $0.dropLast() } ?? ""
        capture(app, name: "\(test)-\(auditCount)")
        // Looking for unread text comes first: the text size check resizes the page and can leave it
        // stretched or scrolled, and words that moved are then reported as missing.
        for part in [types.intersection(.elementDetection), types.subtracting(.elementDetection)] where !part.isEmpty {
            try app.performAccessibilityAudit(for: part) { issue in
                // The trail scene is decorative and hidden from VoiceOver; its drawn stops and
                // posts are not controls, so contrast checks on its pixels are false positives.
                if issue.auditType == .contrast, issue.element?.identifier == "trailScene" { return true }
                if overList, issue.auditType == .elementDetection, issue.element == nil { return true }
                // One line per issue in the log, naming the element, so failures are quick to find.
                let element = issue.element
                print("AUDIT \(issue.auditType) | \(issue.compactDescription) | \(issue.detailedDescription) | id=\(element?.identifier ?? "") | label=\(element?.label ?? "") | type=\(element.map { String(describing: $0.elementType) } ?? "") | frame=\(element?.frame ?? .zero)")
                return false
            }
        }
    }

    func testOnboardingWelcome() throws {
        let app = launch("fresh")
        wait(for: app.buttons["Get started"])
        try audit(app)
    }

    func testOnboardingWelcomeLargeText() throws {
        continueAfterFailure = false
        let app = launch("fresh", extraArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ])
        let start = app.buttons["Get started"]
        wait(for: start)
        for _ in 0..<4 where !start.isHittable { app.swipeUp() }
        XCTAssertTrue(start.isHittable)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Welcome-large-text"
        attachment.lifetime = .keepAlways
        add(attachment)
        // Scrolled: nothing unnamed may appear for VoiceOver.
        try audit(app, types: .sufficientElementDescription)
        start.tap()
        wait(for: app.buttons["I'm not sure yet"])
    }

    /// The questions before a dated climb: what should get easier, then whether there's a day for it.
    private func startWithADate(_ app: XCUIApplication, _ goal: String) {
        wait(for: app.buttons["Get started"])
        app.buttons["Get started"].tap()
        wait(for: app.buttons[goal])
        reveal(app.buttons[goal], in: app)
        app.buttons[goal].tap()
        app.buttons["Continue"].tap()
        let dated = button("Yes, on a certain day", in: app)
        wait(for: dated)
        reveal(dated, in: app)
        dated.tap()
        app.buttons["Continue"].tap()
    }

    private func button(_ start: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    /// Boards 219–227: from the day to the first win, then tomorrow's reminder.
    func testPresentationSetup() throws {
        continueAfterFailure = false
        let app = launch("fresh")
        startWithADate(app, "Giving a talk")
        let day = app.buttons["event.day.7"]
        wait(for: day)
        try audit(app)
        day.tap()
        app.buttons["Continue"].tap()
        wait(for: app.buttons["People judging me"])
        try audit(app)
        app.buttons["People judging me"].tap()
        app.buttons["Continue"].tap()
        wait(for: app.staticTexts["Your climb is ready"])
        wait(for: app.staticTexts["7 days, so 7 small steps"])
        XCTAssertTrue(app.staticTexts["All of them are free"].exists)
        RunLoop.current.run(until: .now + 2.5)
        capture(app, name: "Dated-ready")
        try audit(app)
        app.buttons["Take the first step"].tap()
        wait(for: app.staticTexts["How nervous are you?"])
        try audit(app)
        app.buttons["Quite nervous"].tap()
        app.buttons["Continue"].tap()
        wait(for: app.buttons["I said it"])
        try audit(app)
        app.buttons["I said it"].tap()
        wait(for: app.staticTexts["How did that feel?"])
        try audit(app)
        app.buttons["A little nervous"].tap()
        wait(for: app.staticTexts["Easier than you guessed"])
        XCTAssertFalse(app.buttons["Back"].exists)
        XCTAssertTrue(element("result.skill", in: app).exists)
        XCTAssertTrue(element("result.tomorrow", in: app).exists)
        RunLoop.current.run(until: .now + 2)
        capture(app, name: "Dated-proof")
        try audit(app)
        app.buttons["See my climb"].tap()
        // One step a day up to the event, so what's offered today is a rehearsal (board 264).
        wait(for: app.buttons["Start rehearsal"])
        RunLoop.current.run(until: .now + 2.5)
        XCTAssertFalse(app.staticTexts["When should I remind you?"].exists, "One question at a time")
        capture(app, name: "Dated-more")
        try audit(app)
        app.buttons["Start rehearsal"].tap()
        wait(for: app.buttons["Leave rehearsal"])
        app.buttons["Leave rehearsal"].tap()
        if app.buttons["Leave"].waitForExistence(timeout: 2) { app.buttons["Leave"].tap() }
        wait(for: app.staticTexts["When should I remind you?"])
        XCTAssertFalse(app.buttons["Start rehearsal"].exists, "Offered once")
        capture(app, name: "Presentation-reminder")
        app.buttons["Not now"].tap()
        XCTAssertTrue(app.staticTexts["When should I remind you?"].waitForNonExistence(timeout: 5))
        RunLoop.current.run(until: .now + 1)
        capture(app, name: "Presentation-climb")
        // The win was already shown: no second celebration.
        XCTAssertFalse(app.buttons["Back to my climb"].exists)
    }

    /// The Climb's one-time tips come first on a clean install and cover the line these tests tap.
    private static let tipsSeen = ["-climb.seenTips", "gentle"]

    /// The Climb counts down, and moving the date says what changes before it's saved.
    func testEventCountdown() throws {
        continueAfterFailure = false
        let app = launch("event", extraArguments: Self.tipsSeen)
        let line = app.buttons["5 days to go"]
        wait(for: line)
        XCTAssertTrue(app.staticTexts["Your presentation"].exists)
        try audit(app)
        line.tap()
        wait(for: app.buttons["Change the date"])
        try audit(app)
        app.buttons["Change the date"].tap()
        wait(for: app.staticTexts["When is it now?"])
        XCTAssertTrue(app.buttons["Keep this date"].exists)
        app.buttons["event.day.10"].tap()
        wait(for: app.staticTexts["10 days to go. 5 more small steps., The first 7 steps are free."])
        // The same calendar fills the page, and is audited whole, in testPresentationSetup.
        try audit(app, overList: true)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Move it to'")).firstMatch.tap()
        wait(for: app.buttons["10 days to go"])
        app.buttons["10 days to go"].tap()
        wait(for: app.buttons["It's not happening"])
        capture(app, name: "Event-ten-days")
        app.buttons["It's not happening"].tap()
        wait(for: app.staticTexts["Take it off your climb?"])
        try audit(app)
        app.buttons["Keep it"].tap()
        wait(for: app.buttons["It's not happening"])
        app.buttons["It's not happening"].tap()
        wait(for: app.buttons["Take it off"])
        app.buttons["Take it off"].tap()
        wait(for: app.staticTexts["Public speaking"])
        XCTAssertFalse(app.staticTexts["Your presentation"].exists)
    }

    /// On the day there's one thing to do, and it isn't a step.
    func testEventDay() throws {
        continueAfterFailure = false
        let app = launch("eventDay", extraArguments: Self.tipsSeen)
        wait(for: app.staticTexts["Say your opening line"])
        XCTAssertTrue(app.staticTexts["Today's the day"].exists)
        try audit(app)
        app.buttons["Start"].tap()
        wait(for: app.buttons["I said it"])
        try audit(app)
        app.buttons["I said it"].tap()
        wait(for: app.staticTexts["You're ready."])
        try audit(app)
        app.buttons["I'm going in"].tap()
        XCTAssertTrue(app.staticTexts["Say your opening line"].waitForNonExistence(timeout: 5))
        wait(for: app.staticTexts["Today's the day"])
        capture(app, name: "Event-day-said")
    }

    /// The day after asks by itself once; the line under the title keeps the question.
    func testEventAfter() throws {
        continueAfterFailure = false
        let app = launch("eventAfter", extraArguments: Self.tipsSeen)
        wait(for: app.buttons["Better than I thought"])
        try audit(app)
        app.buttons["It was moved"].tap()
        wait(for: app.staticTexts["When is it now?"])
        XCTAssertFalse(app.buttons["Pick a day"].isEnabled)
        capture(app, name: "Event-moved-after")
        app.swipeDown(velocity: .fast)
        wait(for: app.buttons["How did it go?"])
        app.buttons["How did it go?"].tap()
        wait(for: app.buttons["Harder than I thought"])
        app.buttons["Harder than I thought"].tap()
        wait(for: app.staticTexts["You did it."])
        // `testEventLargeText` audits this page covering the whole screen.
        try audit(app, overList: true)
        app.buttons["Back to my climb"].tap()
        wait(for: app.staticTexts["Public speaking"])
        XCTAssertFalse(app.buttons["Better than I thought"].exists)
    }

    func testEventLargeText() throws {
        continueAfterFailure = false
        let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        var app = launch("event", extraArguments: large + Self.tipsSeen)
        wait(for: app.buttons["5 days to go"])
        capture(app, name: "Large-event-climb")
        app.buttons["5 days to go"].tap()
        wait(for: app.buttons["Change the date"])
        reveal(app.buttons["Change the date"], in: app)
        capture(app, name: "Large-event-days")
        app.buttons["Change the date"].tap()
        wait(for: app.staticTexts["When is it now?"])
        capture(app, name: "Large-event-move")
        app.terminate()
        app = launch("eventDay", extraArguments: large + Self.tipsSeen)
        wait(for: app.staticTexts["Say your opening line"])
        reveal(app.buttons["Start"], in: app)
        capture(app, name: "Large-event-day")
        app.terminate()
        app = launch("eventAfter", extraArguments: large + Self.tipsSeen)
        wait(for: app.staticTexts["How did it go?"])
        reveal(app.buttons["It was moved"], in: app)
        capture(app, name: "Large-event-after")
        reveal(app.buttons["Harder than I thought"], in: app)
        app.buttons["Harder than I thought"].tap()
        wait(for: app.staticTexts["You did it."])
        RunLoop.current.run(until: .now + 1)
        try audit(app, types: [.elementDetection, .hitRegion, .textClipped, .sufficientElementDescription])
    }

    /// Added on You after setup: two questions, the plan, then the trail of its path.
    func testAddingAPresentationLater() throws {
        continueAfterFailure = false
        let app = launch("ready", extraArguments: ["-tab", "you"])
        let row = app.buttons["you.event"]
        wait(for: row)
        try audit(app)
        row.tap()
        reveal(app.buttons["A presentation"], in: app)
        app.buttons["A presentation"].tap()
        app.buttons["Continue"].tap()
        wait(for: app.buttons["event.day.9"])
        // Two full weeks on any weekday; the days after that are only drawn.
        XCTAssertTrue(app.buttons["event.day.14"].exists)
        XCTAssertFalse(app.buttons["event.day.15"].exists)
        try audit(app)
        app.buttons["event.day.9"].tap()
        app.buttons["Continue"].tap()
        wait(for: element("ready.climb", in: app))
        XCTAssertTrue(element("ready.once", in: app).exists)
        // Nine days fit seven of practice, not fourteen.
        XCTAssertTrue(element("ready.daily", in: app).exists)
        try audit(app)
        capture(app, name: "Add-how")
        climbUpToIt(app)
        wait(for: app.buttons["People judging me"])
        app.buttons["People judging me"].tap()
        app.buttons["Continue"].tap()
        wait(for: app.staticTexts["9 small steps to your presentation"])
        XCTAssertTrue(app.staticTexts["The first 7 are free. This is your free second path."].exists)
        try audit(app)
        // Nothing is saved before the last button.
        app.buttons["Not now"].tap()
        wait(for: row)
        XCTAssertTrue(row.label.contains("Something coming up?"))
        row.tap()
        reveal(app.buttons["A presentation"], in: app)
        app.buttons["A presentation"].tap()
        app.buttons["Continue"].tap()
        wait(for: app.buttons["Later, or not sure"])
        app.buttons["Later, or not sure"].tap()
        climbUpToIt(app)
        wait(for: app.buttons["Skip"])
        app.buttons["Skip"].tap()
        wait(for: app.buttons["Start climbing"])
        capture(app, name: "Add-no-date")
        app.buttons["Start climbing"].tap()
        wait(for: app.staticTexts["Your presentation"])
        wait(for: app.buttons["Add a date"])
        RunLoop.current.run(until: .now + 2)
        capture(app, name: "Add-climb")
        app.tabBars.buttons["You"].tap()
        wait(for: row)
        XCTAssertTrue(row.label.contains("Your presentation"))
        capture(app, name: "Add-you-counting")
        row.tap()
        wait(for: app.buttons["It's not happening"])
    }

    /// After the date, the same question from You and from Practice: how to get ready.
    private func climbUpToIt(_ app: XCUIApplication) {
        let climb = element("ready.climb", in: app)
        reveal(climb, in: app)
        climb.tap()
    }

    /// From Practice it's the same flow, and it ends on the trail.
    func testAddingAnEventFromPractice() throws {
        continueAfterFailure = false
        let app = launch("ready", extraArguments: ["-tab", "practice"])
        let coming = element("practice.comingUp", in: app)
        reveal(coming, in: app)
        coming.tap()
        reveal(app.buttons["A presentation"], in: app)
        app.buttons["A presentation"].tap()
        app.buttons["Continue"].tap()
        wait(for: app.buttons["event.day.4"])
        app.buttons["event.day.4"].tap()
        app.buttons["Continue"].tap()
        wait(for: element("ready.climb", in: app))
        XCTAssertFalse(element("ready.daily", in: app).exists, "Seven days don't fit in four")
        climbUpToIt(app)
        app.buttons["Skip"].tap()
        reveal(app.buttons["Start climbing"], in: app)
        app.buttons["Start climbing"].tap()
        wait(for: app.staticTexts["Your presentation"])
        XCTAssertTrue(app.tabBars.buttons["Climb"].isSelected)
        // Practice doesn't ask again; it offers the other ways.
        app.tabBars.buttons["Practice"].tap()
        reveal(coming, in: app)
        XCTAssertTrue(coming.label.contains("Your presentation"), coming.label)
        coming.tap()
        // Four days leave one way, so there's nothing to choose.
        wait(for: app.staticTexts["Which one is closest?"])
        capture(app, name: "Practice-more-ways")
        try audit(app)
    }

    /// Without free steps left it says so on the plan, and the countdown stays free.
    func testAddingAPresentationWithoutFreeSteps() throws {
        continueAfterFailure = false
        let app = launch("speakingLimit", extraArguments: ["-tab", "you"])
        let row = app.buttons["you.event"]
        wait(for: row)
        row.tap()
        reveal(app.buttons["A presentation"], in: app)
        app.buttons["A presentation"].tap()
        app.buttons["Continue"].tap()
        wait(for: app.buttons["event.day.9"])
        app.buttons["event.day.9"].tap()
        app.buttons["Continue"].tap()
        climbUpToIt(app)
        wait(for: app.buttons["Skip"])
        app.buttons["Skip"].tap()
        wait(for: app.buttons["Just count down the days"])
        try audit(app)
        // You has a button with the same name, underneath.
        app.buttons.matching(identifier: "See plans").allElementsBoundByIndex.last { $0.isHittable }?.tap()
        wait(for: app.buttons["Restore"])
        capture(app, name: "Add-plans")
        app.swipeDown(velocity: .fast)
        wait(for: app.buttons["Just count down the days"])
        app.buttons["Just count down the days"].tap()
        wait(for: row)
        XCTAssertTrue(row.label.contains("9 days to go"))
        // Still on the path that has free steps.
        app.tabBars.buttons["Climb"].tap()
        wait(for: app.staticTexts["Social confidence"])
        capture(app, name: "Add-count-only-climb")
    }

    func testAddingAPresentationLargeText() throws {
        continueAfterFailure = false
        let app = launch("ready", extraArguments: ["-tab", "you", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let row = app.buttons["you.event"]
        reveal(row, in: app)
        capture(app, name: "Large-add-you")
        row.tap()
        reveal(app.buttons["A presentation"], in: app)
        app.buttons["A presentation"].tap()
        app.buttons["Continue"].tap()
        tapLater(app)
        climbUpToIt(app)
        wait(for: app.staticTexts["What worries you most?"])
        reveal(app.buttons["Skip"], in: app)
        app.buttons["Skip"].tap()
        wait(for: app.buttons["Not now"])
        capture(app, name: "Large-add-plan")
        reveal(app.buttons["Not now"], in: app)
        capture(app, name: "Large-add-plan-end")
    }

    /// Back keeps the answers, their own line replaces ours, and a harder step gets its credit.
    func testPresentationBackOwnLineAndHarder() throws {
        continueAfterFailure = false
        let app = launch("fresh")
        startWithADate(app, "Giving a talk")
        wait(for: app.buttons["Later, or not sure"])
        app.buttons["Later, or not sure"].tap()
        wait(for: app.buttons["My voice shaking"])
        app.buttons["My voice shaking"].tap()
        app.buttons["Continue"].tap()
        wait(for: app.staticTexts["9 small steps, one a day"])
        wait(for: app.staticTexts["The first 7 are free"])
        app.buttons["Back"].tap()
        wait(for: app.buttons["My voice shaking"])
        XCTAssertTrue(app.buttons["My voice shaking"].isSelected)
        app.buttons["Skip"].tap()
        wait(for: app.buttons["Take the first step"])
        app.buttons["Take the first step"].tap()
        wait(for: app.buttons["Calm"])
        app.buttons["Calm"].tap()
        app.buttons["Continue"].tap()
        wait(for: app.buttons["Use another line"])
        app.buttons["Use another line"].tap()
        let field = app.textViews["Your first sentence"].exists ? app.textViews["Your first sentence"] : app.textFields["Your first sentence"]
        wait(for: field)
        XCTAssertFalse(app.buttons["Use this line"].isEnabled)
        field.tap()
        field.typeText("Thank you all for coming.")
        capture(app, name: "Own-line")
        app.buttons["Use this line"].tap()
        wait(for: app.staticTexts["\u{201C}Thank you all for coming.\u{201D}"])
        app.buttons["I said it"].tap()
        wait(for: app.buttons["Very nervous"])
        app.buttons["Very nervous"].tap()
        wait(for: app.staticTexts["You did it anyway"])
        try audit(app)
    }

    /// Completing the first step never requires disclosing feelings.
    func testPresentationFirstWinWithoutNervesRatings() throws {
        continueAfterFailure = false
        let app = launch("fresh")
        startWithADate(app, "Giving a talk")
        wait(for: app.buttons["Later, or not sure"])
        app.buttons["Later, or not sure"].tap()
        wait(for: app.buttons["Skip"])
        app.buttons["Skip"].tap()
        wait(for: app.buttons["Take the first step"])
        app.buttons["Take the first step"].tap()
        wait(for: app.staticTexts["How nervous are you?"])
        wait(for: app.buttons["Skip"])
        app.buttons["Skip"].tap()
        wait(for: app.buttons["I said it"])
        app.buttons["I said it"].tap()
        wait(for: app.staticTexts["How did that feel?"])
        wait(for: app.buttons["Skip"])
        app.buttons["Skip"].tap()
        wait(for: app.staticTexts["Your first spark is lit"])
        XCTAssertFalse(app.staticTexts["Your guess"].exists)
        XCTAssertFalse(app.buttons["Back"].exists)
        try audit(app)
        app.buttons["See my climb"].tap()
        wait(for: app.buttons["That's enough for today"])
        app.buttons["That's enough for today"].tap()
        wait(for: app.staticTexts["When should I remind you?"])
    }

    /// Later saves the climb without a step; the first one waits on the trail with its words.
    func testPresentationStartLater() throws {
        continueAfterFailure = false
        let app = launch("fresh")
        startWithADate(app, "Giving a talk")
        wait(for: app.buttons["event.day.1"])
        app.buttons["event.day.1"].tap()
        app.buttons["Continue"].tap()
        wait(for: app.buttons["Skip"])
        app.buttons["Skip"].tap()
        wait(for: app.staticTexts["One day, so one small step"])
        capture(app, name: "Plan-tomorrow")
        app.buttons["Start later"].tap()
        let start = app.buttons["Start"]
        wait(for: start)
        RunLoop.current.run(until: .now + 2)
        if app.buttons["Got it"].exists { app.buttons["Got it"].tap() }
        start.tap()
        wait(for: app.buttons["Slide to start"])
        RunLoop.current.run(until: .now + 1)
        try audit(app)
        XCTAssertTrue(app.staticTexts["Say your opening line"].exists)
        capture(app, name: "Step-start")
    }

    func testPresentationSetupLargeText() throws {
        continueAfterFailure = false
        let app = launch("fresh", extraArguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        func tap(_ element: XCUIElement, _ name: String) {
            wait(for: element)
            reveal(element, in: app)
            capture(app, name: "Large-\(name)")
            element.tap()
        }
        tap(app.buttons["Get started"], "welcome")
        tap(app.buttons["Giving a talk"], "goal")
        app.buttons["Continue"].tap()
        tap(button("Yes, on a certain day", in: app), "dated")
        app.buttons["Continue"].tap()
        wait(for: app.buttons["Later, or not sure"])
        capture(app, name: "Large-when")
        tapLater(app)
        tap(app.buttons["Questions I can't answer"], "worry")
        app.buttons["Continue"].tap()
        // Nothing is timed at this size.
        wait(for: app.staticTexts["Your climb is ready"])
        try audit(app, types: .sufficientElementDescription)
        tap(app.buttons["Take the first step"], "plan")
        tap(app.buttons["Quite nervous"], "guess")
        app.buttons["Continue"].tap()
        tap(app.buttons["I said it"], "say")
        tap(button("Quite nervous", in: app), "felt")
        wait(for: app.staticTexts["Just as you guessed"])
        tap(app.buttons["See my climb"], "proof")
    }

    /// Each event uses the shared planner, its own opening, and its own countdown.
    func testInterviewUsesPersonalisedClimb() throws {
        continueAfterFailure = false
        let app = launch("fresh")
        startWithADate(app, "Job interviews")
        wait(for: app.staticTexts["When is it?"])
        app.buttons["Back"].tap()
        let dated = button("Yes, on a certain day", in: app)
        reveal(dated, in: app)
        dated.tap()
        app.buttons["Continue"].tap()
        wait(for: app.buttons["Later, or not sure"])
        tapLater(app)
        wait(for: app.buttons["Questions I can't answer"])
        reveal(app.buttons["Questions I can't answer"], in: app)
        app.buttons["Questions I can't answer"].tap()
        app.buttons["Continue"].tap()
        wait(for: app.staticTexts["9 small steps, one a day"])
        reveal(app.buttons["Start later"], in: app)
        app.buttons["Start later"].tap()
        wait(for: app.staticTexts["Your interview"])
        wait(for: app.buttons["Add a date"])
        app.terminate()
        app.launchArguments += ["-preserveSeed"]
        app.launch()
        wait(for: app.staticTexts["Your interview"])
    }

    /// An interview's step has its own place, not a microphone.
    func testInterviewStepPage() throws {
        let app = launch("interview")
        wait(for: app.staticTexts["Your interview"])
        capture(app, name: "Interview-climb")
        try audit(app)
        app.buttons["Start"].firstMatch.tap()
        wait(for: app.staticTexts["start.title"])
        RunLoop.current.run(until: .now + 1)
        capture(app, name: "Interview-step")
        try audit(app)
    }

    /// Without Pro: the steps under way say so and can be stopped, then another event can be planned.
    func testStepsAgainWithoutPro() throws {
        continueAfterFailure = false
        let app = launch("again", extraArguments: ["-tab", "you"])
        let row = app.buttons["event.steps"]
        wait(for: row)
        row.tap()
        wait(for: app.staticTexts["These steps come with Pro"])
        try audit(app)
        capture(app, name: "Again-locked")
        app.buttons["Stop these steps"].tap()
        wait(for: app.buttons["Stop them"])
        app.buttons["Stop them"].tap()
        // The steps' row goes; the way to add an event was there all along.
        let add = app.buttons["you.event"]
        wait(for: add)
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
        XCTAssertTrue(add.label.contains("Something coming up?"), add.label)
        reveal(add, in: app)
        add.tap()
        reveal(app.buttons["A job interview"], in: app)
        XCTAssertTrue(app.buttons["Meeting new people"].exists)
        app.buttons["A job interview"].tap()
        app.buttons["Continue"].tap()
        wait(for: app.buttons["event.day.9"])
        app.buttons["event.day.9"].tap()
        app.buttons["Continue"].tap()
        climbUpToIt(app)
        wait(for: app.buttons["Skip"])
        app.buttons["Skip"].tap()
        wait(for: app.staticTexts["You've done these once. Doing them again comes with Pro."])
        try audit(app)
        capture(app, name: "Again-plan")
    }

    /// The lesson, the steps done again and the skills at the largest text size: every button can be reached.
    func testLearningAtLargestText() throws {
        continueAfterFailure = false
        let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        var app = launch("ready", extraArguments: largest)
        reveal(app.buttons["Start"], in: app)
        app.buttons["Start"].tap()
        reveal(element("start.lesson", in: app), in: app)
        element("start.lesson", in: app).tap()
        wait(for: element("lesson.idea", in: app))
        capture(app, name: "Largest-lesson-idea")
        app.buttons["Try it with Pip"].tap()
        reveal(element("lesson.choice.2", in: app), in: app)
        capture(app, name: "Largest-lesson-try")
        element("lesson.choice.2", in: app).tap()
        wait(for: app.buttons["Try another"])
        RunLoop.current.run(until: .now + 1.5)
        capture(app, name: "Largest-lesson-why")
        try audit(app)
        app.terminate()
        app = launch("growthRecap", extraArguments: ["-tab", "growth"] + largest)
        reveal(element("growth.skills", in: app).buttons["All skills"], in: app)
        capture(app, name: "Largest-skills")
        app.terminate()
        app = launch("again", extraArguments: ["-tab", "practice"] + largest)
        reveal(app.buttons["event.steps"], in: app)
        app.buttons["event.steps"].tap()
        reveal(app.buttons["Stop these steps"], in: app)
        capture(app, name: "Largest-again")
    }

    /// The microphone is really there once the iPhone can listen by itself.
    func testJournalOffersDictation() throws {
        continueAfterFailure = false
        let app = launch("ready", extraArguments: ["-tab", "growth", "-speechCard"])
        let entry = app.buttons["growth.latestJournal"]
        reveal(entry, in: app)
        entry.tap()
        wait(for: app.buttons["Dictate"])
        capture(app, name: "Journal-dictate")
        try audit(app)
    }

    /// The month by skill, and every skill since the start.
    func testSkillsOnGrowth() throws {
        continueAfterFailure = false
        let app = launch("growthRecap", extraArguments: ["-tab", "growth"])
        let card = element("growth.skills", in: app)
        wait(for: card)
        capture(app, name: "Growth-skills")
        let all = card.buttons["All skills"]
        reveal(all, in: app)
        try audit(app)
        all.tap()
        wait(for: app.navigationBars["Skills you've practised"])
        try audit(app)
        capture(app, name: "Growth-skills-all")
    }

    func testExistingUserCanPlanNetworkingWithoutResetting() throws {
        continueAfterFailure = false
        let app = launch("ready", extraArguments: ["-tab", "you"])
        let row = app.buttons["you.event"]
        reveal(row, in: app)
        row.tap()
        let people = app.buttons["Meeting new people"]
        reveal(people, in: app)
        capture(app, name: "Event-kinds")
        try audit(app)
        people.tap()
        app.buttons["Continue"].tap()
        let later = app.buttons["Later, or not sure"]
        reveal(later, in: app)
        later.tap()
        climbUpToIt(app)
        let worry = app.buttons["Awkward questions"]
        reveal(worry, in: app)
        worry.tap()
        app.buttons["Continue"].tap()
        wait(for: app.staticTexts["9 small steps to meeting people"])
        capture(app, name: "Networking-plan")
        try audit(app)
        let add = app.buttons["Start climbing"]
        reveal(add, in: app)
        add.tap()
        wait(for: app.staticTexts["Meeting new people"])
        app.terminate()
        app.launchArguments = ["-seed", "ready", "-freeTier", "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-preserveSeed"]
        app.launch()
        wait(for: app.staticTexts["Meeting new people"])
        wait(for: app.staticTexts["Open a conversation"])
        let step = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "Step 4")).firstMatch
        wait(for: step)
    }

    func testSupportTrayDefault() {
        checkSupportTray(extraArguments: [], name: "default")
    }

    func testSupportTrayLargeText() {
        checkSupportTray(extraArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ], name: "AX5")
    }

    private func checkSupportTray(extraArguments: [String], name: String) {
        continueAfterFailure = false
        let app = launch("fresh", extraArguments: extraArguments)
        let support = app.buttons["Need more support?"]
        reveal(support, in: app)
        support.tap()
        let dismiss = app.buttons["Got it"]
        reveal(dismiss, in: app)
        capture(app, name: "Support-tray-\(name)-actions")
        dismiss.tap()
        let start = app.buttons["Get started"]
        reveal(start, in: app)
        XCTAssertFalse(dismiss.exists)
        XCTAssertTrue(start.isEnabled)
        start.tap()
        wait(for: app.buttons["I'm not sure yet"])
    }

    /// From the welcome page to the first idea, for someone without a date.
    private func reachFirstIdea(_ app: XCUIApplication, goal: String) {
        let getStarted = app.buttons["Get started"]
        wait(for: getStarted)
        reveal(getStarted, in: app)
        getStarted.tap()
        wait(for: app.buttons[goal])
        reveal(app.buttons[goal], in: app)
        app.buttons[goal].tap()
        app.buttons["Continue"].tap()
        // A call is rarely planned days ahead, so nobody asks.
        if goal != "Phone calls" {
            let now = button("No, I just want to practise", in: app)
            wait(for: now)
            reveal(now, in: app)
            now.tap()
            app.buttons["Continue"].tap()
        }
        wait(for: element("lesson.idea", in: app))
    }

    /// Going to another app and back returns to the same page, in setup, in a lesson and with a half-written note.
    func testReturningFromAnotherAppKeepsThePlace() throws {
        continueAfterFailure = false
        func leaveAndReturn(_ app: XCUIApplication) {
            XCUIDevice.shared.press(.home)
            XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5) || app.state == .runningBackgroundSuspended)
            RunLoop.current.run(until: .now + 2)
            app.activate()
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
        }
        var app = launch("fresh")
        reachFirstIdea(app, goal: "Saying no")
        app.buttons["Try it with Pip"].tap()
        wait(for: element("lesson.choice.0", in: app))
        leaveAndReturn(app)
        XCTAssertTrue(element("lesson.choice.0", in: app).waitForExistence(timeout: 3))
        app.terminate()
        app = launch("ready")
        app.buttons["Start"].tap()
        wait(for: element("start.lesson", in: app))
        element("start.lesson", in: app).tap()
        app.buttons["Try it with Pip"].tap()
        element("lesson.choice.1", in: app).tap()
        wait(for: app.buttons["Try another"])
        leaveAndReturn(app)
        XCTAssertTrue(app.buttons["Try another"].waitForExistence(timeout: 3))
        app.terminate()
        app = try completeStepFlow(auditScreens: false)
        app.buttons["Back to my climb"].tap()
        pickTomorrow(app)
        wait(for: app.buttons["Did something brave?"])
        app.buttons["Did something brave?"].tap()
        let words = element("moment.text", in: app)
        wait(for: words)
        words.tap()
        words.typeText("Asked for help")
        leaveAndReturn(app)
        XCTAssertEqual(words.value as? String, "Asked for help")
    }

    /// Home first, as iOS only closes apps in the background; then a new start with the same files.
    private func closeAndReopen(_ app: XCUIApplication) {
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5) || app.state == .runningBackgroundSuspended)
        RunLoop.current.run(until: .now + 1)
        app.terminate()
        if !app.launchArguments.contains("-preserveSeed") { app.launchArguments += ["-preserveSeed"] }
        app.launch()
    }

    /// iOS closed the app during setup: the goal, the date and the line are still there, until setup is done.
    func testSetupGoesOnWhereItStopped() throws {
        continueAfterFailure = false
        var app = launch("fresh")
        reachFirstIdea(app, goal: "Saying no")
        closeAndReopen(app)
        wait(for: element("lesson.idea", in: app))
        app.buttons["Try it with Pip"].tap()
        element("lesson.choice.1", in: app).tap()
        wait(for: app.buttons["Try another"])
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Take this")).firstMatch.tap()
        wait(for: element("here.line", in: app))
        let line = element("here.line", in: app).label
        closeAndReopen(app)
        wait(for: element("here.line", in: app))
        XCTAssertEqual(element("here.line", in: app).label, line)
        app.buttons["Later"].tap()
        wait(for: app.buttons["Start"])
        closeAndReopen(app)
        wait(for: app.buttons["Start"])
        app.terminate()

        app = launch("fresh")
        startWithADate(app, "Job interviews")
        wait(for: app.buttons["Later, or not sure"])
        tapLater(app)
        wait(for: app.buttons["Questions I can't answer"])
        closeAndReopen(app)
        wait(for: app.buttons["Questions I can't answer"])
    }

    /// iOS closed the app: the tab, today's step and half-written words come back; discarded words don't.
    func testTabStepAndWordsComeBack() throws {
        continueAfterFailure = false
        let app = launch("ready")
        app.buttons["Start"].tap()
        wait(for: element("start.lesson", in: app))
        closeAndReopen(app)
        wait(for: element("start.lesson", in: app))
        app.buttons["Close"].firstMatch.tap()
        app.tabBars.buttons["Growth"].tap()
        XCTAssertTrue(app.tabBars.buttons["Growth"].isSelected)
        closeAndReopen(app)
        wait(for: app.tabBars.buttons["Growth"])
        XCTAssertTrue(app.tabBars.buttons["Growth"].isSelected)

        let add = app.buttons["Add a moment"]
        reveal(add, in: app)
        add.tap()
        let words = element("moment.text", in: app)
        wait(for: words)
        words.tap()
        words.typeText("Asked for help")
        closeAndReopen(app)
        reveal(add, in: app)
        add.tap()
        wait(for: words)
        XCTAssertEqual(words.value as? String, "Asked for help")
        app.buttons["Not now"].tap()
        XCTAssertTrue(words.waitForNonExistence(timeout: 5))
        closeAndReopen(app)
        reveal(add, in: app)
        add.tap()
        wait(for: words)
        XCTAssertNotEqual(words.value as? String, "Asked for help")
    }

    /// Skipping the lesson and leaving the step both work, and what was chosen waits on the climb.
    func testFirstSessionCanWait() throws {
        continueAfterFailure = false
        let app = launch("fresh")
        reachFirstIdea(app, goal: "Phone calls")
        app.buttons["Back"].tap()
        wait(for: app.buttons["Phone calls"])
        XCTAssertTrue(app.buttons["Phone calls"].isSelected)
        app.buttons["Phone calls"].tap()
        app.buttons["Continue"].tap()
        wait(for: element("lesson.idea", in: app))
        app.buttons["Skip to the step"].tap()
        wait(for: app.staticTexts["here.title"])
        app.buttons["Make it easier"].tap()
        let whisper = button("In a whisper", in: app)
        wait(for: whisper)
        RunLoop.current.run(until: .now + 1)
        capture(app, name: "First-ways")
        try audit(app)
        whisper.tap()
        wait(for: app.staticTexts["Whisper it, once. Just you and Pip."])
        app.buttons["Later"].tap()
        wait(for: app.buttons["Start"])
        XCTAssertFalse(app.buttons["I did it"].exists)
        XCTAssertFalse(app.staticTexts["When should I remind you?"].exists)
        app.terminate()
        app.launchArguments += ["-preserveSeed"]
        app.launch()
        wait(for: app.staticTexts["Say how you'd start the call".replacingOccurrences(of: "'", with: "\u{2019}")])
        capture(app, name: "First-waiting")
        app.buttons["Start"].tap()
        wait(for: app.staticTexts["start.version"])
        XCTAssertEqual(app.staticTexts["start.version"].label, "Gentle version")
        XCTAssertTrue(element("start.lesson", in: app).exists)
    }

    /// Boards 205–218: one idea, one line, the first spark, and only then the climb.
    func testFirstSession() throws {
        continueAfterFailure = false
        try firstSession(launch("fresh"), audited: true)
    }

    func testFirstSessionLargeText() throws {
        continueAfterFailure = false
        try firstSession(launch("fresh", extraArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]), audited: false)
    }

    private func firstSession(_ app: XCUIApplication, audited: Bool) throws {
        let size = audited ? "" : "-AX5"
        func page(_ name: String) throws {
            RunLoop.current.run(until: .now + 1.5)
            capture(app, name: "First-\(name)" + size)
            if audited { try audit(app) }
        }
        func tap(_ target: XCUIElement) {
            wait(for: target)
            reveal(target, in: app)
            target.tap()
        }
        tap(app.buttons["Get started"])
        wait(for: app.buttons["Starting a conversation"])
        XCTAssertFalse(app.buttons["Continue"].isEnabled, "Nothing is picked yet")
        try page("goal")
        if audited {
            XCTAssertLessThanOrEqual(app.buttons["I'm not sure yet"].frame.maxY, app.buttons["Continue"].frame.minY, "The quiet way out isn't behind Continue")
        }
        // Picking an answer doesn't go on by itself, and it can be changed.
        tap(app.buttons["Saying no"])
        tap(app.buttons["Starting a conversation"])
        XCTAssertTrue(app.buttons["Starting a conversation"].isSelected)
        XCTAssertFalse(app.buttons["Saying no"].isSelected)
        XCTAssertTrue(app.buttons["Continue"].isEnabled)
        try page("picked")
        tap(app.buttons["I'm not sure yet"])
        wait(for: app.staticTexts["Is there an event coming up?"])
        try page("dated")
        tap(button("No, I just want to practise", in: app))
        app.buttons["Continue"].tap()
        wait(for: element("lesson.idea", in: app))
        try page("idea")
        tap(app.buttons["Try it with Pip"])
        wait(for: element("lesson.choice.0", in: app))
        try page("try")
        tap(element("lesson.choice.0", in: app))
        wait(for: app.buttons["Try another"])
        try page("why")
        tap(app.buttons["Take this line with me"])
        wait(for: app.staticTexts["here.title"])
        try page("say")
        tap(app.buttons["I said it"])
        wait(for: app.staticTexts["How did that feel?"])
        try page("felt")
        tap(app.buttons["A little nervous"])
        let hold = app.buttons["Hold to light it"]
        wait(for: hold)
        try page("hold")
        hold.press(forDuration: 1.4)
        wait(for: app.buttons["See my climb"])
        XCTAssertTrue(app.staticTexts["Your first spark is lit"].exists)
        XCTAssertTrue(element("result.skill", in: app).exists)
        XCTAssertTrue(element("result.line", in: app).label.contains("Busy in here today."))
        XCTAssertTrue(element("result.tomorrow", in: app).label.contains("Greet someone with a nod"))
        try page("spark")
        tap(app.buttons["See my climb"])
        wait(for: app.staticTexts["Your climb is ready"])
        XCTAssertFalse(app.buttons["Back"].exists)
        try page("ready")
        tap(app.buttons["Go to my climb"])
        // The second step is open on the first day; saying it's enough brings tomorrow and its one question.
        wait(for: app.staticTexts["more.title"])
        XCTAssertEqual(app.staticTexts["more.title"].label, "Greet someone with a nod")
        RunLoop.current.run(until: .now + 1.5)
        XCTAssertFalse(app.staticTexts["When should I remind you?"].exists, "One question at a time")
        try page("more")
        tap(app.buttons["That's enough for today"])
        wait(for: app.staticTexts["When should I remind you?"])
        XCTAssertFalse(app.staticTexts["Which one tomorrow?"].exists)
        tap(app.buttons["Not now"])
        XCTAssertTrue(app.staticTexts["When should I remind you?"].waitForNonExistence(timeout: 5))
        wait(for: element("tomorrow.next", in: app))
        XCTAssertTrue(app.buttons["Do it today after all"].exists)
        try page("climb")
        XCTAssertFalse(app.buttons["Back to my climb"].exists)
    }

    /// Board 263: the second step on the day they arrive, and then no third.
    func testSecondStepOnTheFirstDay() throws {
        continueAfterFailure = false
        let app = launch("firstDay", extraArguments: Self.tipsSeen)
        wait(for: app.buttons["Start step 2"])
        app.buttons["That's enough for today"].tap()
        wait(for: app.buttons["Do it today after all"])
        app.buttons["Do it today after all"].tap()
        wait(for: app.staticTexts["start.title"])
        app.buttons["Close"].firstMatch.tap()
        wait(for: app.buttons["Do it today after all"])
        app.buttons["Do it today after all"].tap()
        slideToStart(app, guess: "Quite nervous")
        wait(for: app.buttons["I did it"])
        RunLoop.current.run(until: .now + 1.5)
        XCTAssertFalse(app.staticTexts["When should I remind you?"].exists)
        capture(app, name: "First-day-under-way")
        app.buttons["I did it"].firstMatch.tap()
        wait(for: app.buttons["A little nervous"])
        app.buttons["A little nervous"].tap()
        let hold = app.buttons["Hold to light it"]
        if hold.waitForExistence(timeout: 3) { hold.press(forDuration: 1.4) }
        wait(for: app.buttons["Back to my climb"])
        app.buttons["Back to my climb"].tap()
        RunLoop.current.run(until: .now + 2)
        capture(app, name: "First-day-done")
        XCTAssertFalse(app.buttons["Start step 3"].exists)
        XCTAssertFalse(app.buttons["Start"].exists)
        XCTAssertFalse(app.buttons["Do it today after all"].exists)
        // It was saved as two steps on one day, and the file opens again.
        app.terminate()
        app.launchArguments += ["-preserveSeed"]
        app.launch()
        wait(for: app.tabBars.buttons["Climb"])
        XCTAssertTrue((element("trailScene", in: app).value as? String ?? "").contains("Step 3 of 60"))
    }

    func testRecoveryDoesNotReset() throws {
        let app = launch("recovery")
        wait(for: app.buttons["Try again"])
        app.buttons["Try again"].tap()
        wait(for: app.buttons["Try again"])
        XCTAssertFalse(app.buttons["Get started"].exists)
    }

    func testClimbReady() throws {
        let app = launch("ready")
        wait(for: app.buttons["Start"])
        try audit(app)
    }

    func testClimbLargeTextCanCompleteStep() throws {
        continueAfterFailure = false
        let app = launch("ready", extraArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ])
        wait(for: app.descendants(matching: .any).matching(identifier: "climb.accessible").firstMatch)
        let start = app.buttons["Start"]
        reveal(start, in: app)
        capture(app, name: "Climb-AX5-ready")
        start.tap()
        // Large text must provide the same start action without requiring a drag.
        let startStep = app.buttons["Start step"]
        wait(for: startStep)
        XCTAssertFalse(app.buttons["Slide to start"].exists)
        XCTAssertTrue(startStep.isHittable)
        capture(app, name: "Climb-AX5-start")
        let how = app.buttons["How to do it"]
        reveal(how, in: app)
        how.tap()
        wait(for: app.staticTexts["start.exerciseInstruction"])
        capture(app, name: "Climb-AX5-how")
        let gotIt = app.buttons["Got it"]
        reveal(gotIt, in: app)
        gotIt.tap()
        XCTAssertTrue(gotIt.waitForNonExistence(timeout: 5))
        startStep.tap()
        let skip = app.buttons["Skip"]
        reveal(skip, in: app)
        capture(app, name: "Climb-AX5-guess")
        skip.tap()
        let going = app.buttons["Okay, I'm going"]
        reveal(going, in: app)
        capture(app, name: "Climb-AX5-started")
        going.tap()
        let didIt = app.buttons["I did it"]
        reveal(didIt, in: app)
        capture(app, name: "Climb-AX5-active")
        didIt.tap()
        wait(for: app.staticTexts["How nervous were you?"])
        reveal(skip, in: app)
        skip.tap()
        capture(app, name: "Climb-AX5-hold")
        lightSpark(app)
        wait(for: app.staticTexts["Step 4, done."])
        capture(app, name: "Climb-AX5-result")
        app.buttons["Back to my climb"].tap()
        reveal(app.buttons["tomorrow.choice"].firstMatch, in: app)
        XCTAssertFalse(app.buttons["I did it"].exists)
        capture(app, name: "Climb-AX5-choice")
        app.buttons["tomorrow.choice"].firstMatch.tap()
        reveal(app.buttons["Add your own"], in: app)
        capture(app, name: "Climb-AX5-completed")
        let allSteps = app.buttons["All steps"]
        reveal(allSteps, in: app)
        allSteps.tap()
        wait(for: app.navigationBars["All steps"])
    }

    func testCampLimit() throws {
        let app = launch("campLimit")
        wait(for: app.buttons["Keep climbing"])
        try audit(app)
    }

    /// Board 129: while a step is under way its page has one big button and two quiet ones.
    func testStepPageWhileDoingIt() throws {
        continueAfterFailure = false
        let app = launch("ready")
        wait(for: app.buttons["Start"])
        app.buttons["Start"].tap()
        slideToStart(app)
        app.buttons["What to do"].tap()
        wait(for: app.buttons["Change step"])
        capture(app, name: "Step-page")
        try audit(app)
        app.buttons["Change step"].tap()
        wait(for: app.buttons["Slide to start"])
    }

    /// Slides, answers the one question that follows (or skips it), and lands back on the climb.
    private func slideToStart(_ app: XCUIApplication, guess: String = "Skip") {
        let slider = app.buttons["Slide to start"]
        wait(for: slider)
        // A touch while the page is still sliding up is lost.
        RunLoop.current.run(until: .now + 1)
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)))
        wait(for: app.staticTexts["How nervous are you?"])
        wait(for: app.buttons[guess])
        app.buttons[guess].tap()
        leaveStartedPage(app)
        wait(for: app.buttons["I did it"])
        capture(app, name: "Step-active")
    }

    /// "Now it's your turn" stays until they tap: starting never looks like finishing.
    private func leaveStartedPage(_ app: XCUIApplication) {
        wait(for: app.staticTexts["started.title"])
        RunLoop.current.run(until: .now + 1)
        XCTAssertTrue(app.staticTexts["started.title"].exists)
        app.buttons["Okay, I'm going"].tap()
    }

    /// The climb behind the page has the same three buttons, for someone who left before the result.
    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// Learn, try, why, and the line is on the step's page (boards 188–192). Leaving takes nothing.
    func testLesson() throws {
        let app = launch("ready")
        wait(for: app.buttons["Start"])
        app.buttons["Start"].tap()
        let card = element("start.lesson", in: app)
        wait(for: card)
        capture(app, name: "Lesson-door")
        card.tap()
        wait(for: element("lesson.idea", in: app))
        try audit(app)
        capture(app, name: "Lesson-idea")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()
        RunLoop.current.run(until: .now + 1)
        capture(app, name: "Lesson-pip")
        app.buttons["Try it with Pip"].tap()
        let first = element("lesson.choice.0", in: app)
        wait(for: first)
        try audit(app)
        capture(app, name: "Lesson-try")
        first.tap()
        wait(for: app.buttons["Try another"])
        RunLoop.current.run(until: .now + 1.5)
        try audit(app)
        capture(app, name: "Lesson-why")
        app.buttons["Try another"].tap()
        wait(for: element("lesson.choice.1", in: app))
        element("lesson.choice.1", in: app).tap()
        let take = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Take this'")).firstMatch
        wait(for: take)
        take.tap()
        wait(for: app.staticTexts["start.title"])
        XCTAssertTrue(element("start.lesson", in: app).label.hasPrefix("Your "))
        capture(app, name: "Lesson-ready")
    }

    private func lightSpark(_ app: XCUIApplication, then next: XCUIElement? = nil) {
        let hold = app.buttons["Hold to light it"]
        wait(for: hold)
        hold.press(forDuration: 1.4)
        wait(for: next ?? app.buttons["Back to my climb"])
    }

    /// Boards 49 and 53: the plans page names the next camp, and the camp guide leads to it.
    func testPlansPageFromCampGuide() throws {
        let app = launch("campLimit", extraArguments: ["-noPrices"])
        wait(for: app.buttons["Keep climbing"])
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Step 8 of 60'")).firstMatch.tap()
        let plans = app.buttons["guide.plans"]
        wait(for: plans)
        capture(app, name: "Guide-plans")
        plans.tap()
        wait(for: app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'You did 7 brave steps.'")).firstMatch)
        XCTAssertTrue(app.buttons["Restore"].waitForExistence(timeout: 8))
        // Without prices the page says so and offers another try.
        XCTAssertTrue(app.buttons["Try again"].waitForExistence(timeout: 20))
        try audit(app)
    }

    func testPlansPageLargeText() throws {
        let app = launch("campLimit", extraArguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        let keep = app.buttons["Keep climbing"]
        wait(for: keep)
        reveal(keep, in: app)
        keep.tap()
        wait(for: app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'You did 7 brave steps.'")).firstMatch)
        capture(app, name: "Plans-large")
        app.swipeUp()
        capture(app, name: "Plans-large-reasons")
        let restore = app.buttons["Restore"]
        for _ in 0..<8 where !restore.isHittable { app.swipeUp() }
        XCTAssertTrue(restore.isHittable)
        capture(app, name: "Plans-large-end")
    }

    /// Board 53: after the first day the limit card is one quiet line.
    func testLimitCardIsOneLineLater() throws {
        let app = launch("campLimit", extraArguments: ["-climb.limitCardSeen", "introvert-7-1"])
        wait(for: app.buttons["See plans"])
        XCTAssertFalse(app.buttons["Keep climbing"].exists)
        try audit(app)
        app.buttons["Practise for free"].tap()
        wait(for: app.staticTexts["Practice"])
    }

    /// Board 51: the reminder is offered once, after the first spark, and can be declined.
    func testFirstStepOffersReminder() throws {
        let identity = "AAAA0000-AAAA-4000-AAAA-AAAAAAAAAAAA"
        let app = launch("firstStep", extraArguments: ["-activityTestID", identity])
        let start = app.buttons["Start"]
        wait(for: start)
        start.tap()
        slideToStart(app)
        // The Live Activity's "I did it" opens the finishing page and saves nothing by itself.
        XCUIDevice.shared.system.open(URL(string: "boldshift://finish?attempt=\(identity)")!)
        let skip = app.buttons["Skip"]
        wait(for: skip)
        skip.tap()
        // Boards 122 and 123: one page, and holding the button is the celebration.
        let hold = app.buttons["Hold to light it"]
        wait(for: hold)
        try audit(app)
        hold.press(forDuration: 1.4)
        wait(for: app.staticTexts["Your first spark is lit"])
        wait(for: app.buttons["Back to my climb"])
        RunLoop.current.run(until: .now + 1.5)
        try audit(app)
        app.buttons["Back to my climb"].tap()
        // Step 2 is open on the first day; tomorrow's choice comes once they've had enough.
        wait(for: app.buttons["Start step 2"])
        app.buttons["That's enough for today"].tap()
        wait(for: app.buttons["tomorrow.choice"].firstMatch)
        RunLoop.current.run(until: .now + 1)
        app.buttons["tomorrow.choice"].firstMatch.tap()
        wait(for: app.staticTexts["When should I remind you?"])
        try audit(app)
        // The real words, with the step they just picked.
        let preview = app.descendants(matching: .any).matching(identifier: "reminder.preview").firstMatch
        reveal(preview, in: app)
        XCTAssertTrue(preview.label.contains("The one you picked") && preview.label.contains("Today: "), preview.label)
        capture(app, name: "Reminder-offer")
        // iOS writes the time with a narrow space, so match around it.
        reveal(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Morning'")).firstMatch, in: app)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Morning'")).firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Remind me at 9:00'")).firstMatch.waitForExistence(timeout: 3))
        app.buttons["Not now"].tap()
        XCTAssertTrue(app.staticTexts["When should I remind you?"].waitForNonExistence(timeout: 5))
    }

    /// Board 125: with a widget on the Home Screen, the app asks once about showing sparks.
    func testWidgetSparksAskedOnce() throws {
        let app = launch("ready", extraArguments: ["-widgetOffer"])
        wait(for: app.staticTexts["Show your sparks on the widget?"])
        XCTAssertTrue(app.buttons["Show my sparks"].isHittable)
        try audit(app)
        app.buttons["Keep it private"].tap()
        XCTAssertTrue(app.staticTexts["Show your sparks on the widget?"].waitForNonExistence(timeout: 5))
        XCUIDevice.shared.press(.home)
        app.activate()
        wait(for: app.buttons["Start"])
        XCTAssertFalse(app.staticTexts["Show your sparks on the widget?"].waitForExistence(timeout: 3))
    }

    /// Two short touches light it too, so nobody is stuck on the button.
    func testFirstSparkLightsWithTaps() {
        continueAfterFailure = false
        let identity = "AAAA0000-AAAA-4000-AAAA-AAAAAAAAAAAA"
        let app = launch("firstStep", extraArguments: ["-activityTestID", identity])
        wait(for: app.buttons["Start"])
        app.buttons["Start"].tap()
        slideToStart(app, guess: "Quite nervous")
        XCUIDevice.shared.system.open(URL(string: "boldshift://finish?attempt=\(identity)")!)
        // It carries "Your guess" underneath now.
        let felt = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Quite'")).firstMatch
        wait(for: felt)
        XCTAssertTrue(felt.label.contains("Your guess"), felt.label)
        RunLoop.current.run(until: .now + 1)
        felt.tap()
        let hold = app.buttons["Hold to light it"]
        wait(for: hold)
        hold.tap()
        wait(for: app.staticTexts["Keep your finger on the button a little longer."])
        hold.tap()
        wait(for: app.staticTexts["Just as you guessed"])
        wait(for: app.staticTexts["Pip will keep this one. You'll see it again at Camp 1."])
        capture(app, name: "First-spark-compared")
    }

    /// Reminders and the widget open the step page; "finish" does too when nothing is under way.
    func testLinksOpenTheStep() throws {
        let app = launch("ready", extraArguments: ["-tab", "you"])
        wait(for: app.buttons["See plans"])
        XCUIDevice.shared.system.open(URL(string: "boldshift://finish")!)
        wait(for: app.buttons["Slide to start"])
        XCTAssertFalse(app.staticTexts["How nervous were you?"].exists)
    }

    func testLinkWaitsForUnsavedJournalNote() {
        continueAfterFailure = false
        let app = launch("ready", extraArguments: ["-tab", "growth"])
        let latest = app.buttons["growth.latestJournal"]
        reveal(latest, in: app)
        latest.tap()
        let note = app.textViews["reflection.note"]
        reveal(note, in: app)
        note.tap()
        note.typeText("A private test draft")
        XCUIDevice.shared.system.open(URL(string: "boldshift://step")!)
        wait(for: note)
        XCTAssertTrue((note.value as? String)?.contains("A private test draft") == true)
        app.navigationBars.buttons["Save"].tap()
        wait(for: app.buttons["Slide to start"])
    }

    func testLinksWaitForRootPlansToClose() {
        continueAfterFailure = false
        let app = launch("ready", extraArguments: ["-tab", "you"])
        let plans = app.buttons["See plans"]
        reveal(plans, in: app)
        plans.tap()
        let close = app.buttons["Not now"]
        wait(for: close)
        XCUIDevice.shared.system.open(URL(string: "boldshift://step")!)
        wait(for: close)
        XCTAssertTrue(close.isHittable)
        close.tap()
        XCTAssertFalse(app.buttons["No thanks"].waitForExistence(timeout: 2))
        wait(for: app.buttons["Slide to start"])
    }

    func testStaleActivityDoesNotOpenFinishingPage() {
        continueAfterFailure = false
        let app = launch("ready")
        wait(for: app.buttons["Start"])
        XCUIDevice.shared.system.open(URL(string: "boldshift://finish?attempt=not-current")!)
        wait(for: app.buttons["Start"])
        XCTAssertFalse(app.staticTexts["How nervous were you?"].exists)
        XCTAssertFalse(app.buttons["Slide to start"].exists)
    }

    func testWelcomeBack() throws {
        let app = launch("welcomeBack")
        wait(for: app.buttons["Start gently"])
        try audit(app)
        // It shows what to do first, and starts nothing by itself.
        app.buttons["Start gently"].tap()
        wait(for: app.buttons["Slide to start"])
        XCTAssertFalse(app.buttons["I did it"].exists)
    }

    /// A note or photo is added after the step is saved. Closing with one on the page asks first;
    /// staying keeps the words, and leaving never touches the step.
    func testMemoryIsAddedAfterTheResult() throws {
        continueAfterFailure = false
        let app = launch("ready")
        wait(for: app.buttons["Start"])
        app.buttons["Start"].tap()
        slideToStart(app)
        app.buttons["I did it"].tap()
        wait(for: app.buttons["Skip"])
        RunLoop.current.run(until: .now + 1)
        app.buttons["Skip"].tap()
        lightSpark(app)
        app.buttons["Add a photo or note"].tap()
        let note = app.descendants(matching: .any).matching(identifier: "finish.note").firstMatch
        wait(for: note)
        XCTAssertFalse(app.buttons["Save"].isEnabled, "Nothing to save yet")
        try audit(app)
        note.tap()
        note.typeText("I asked my question\n")
        app.buttons["Close"].firstMatch.tap()
        wait(for: app.buttons["Stay"])
        app.buttons["Stay"].tap()
        wait(for: app.buttons["Save"])
        XCTAssertEqual(note.value as? String, "I asked my question")
        app.buttons["Save"].tap()
        XCTAssertTrue(note.waitForNonExistence(timeout: 5))
        capture(app, name: "Result-saved")
        XCTAssertFalse(app.buttons["Add a photo or note"].exists)
        app.buttons["Back to my climb"].tap()
        app.tabBars.buttons["Growth"].tap()
        let latest = app.buttons["growth.latestJournal"]
        reveal(latest, in: app)
        XCTAssertTrue(latest.label.contains("I asked my question"), latest.label)
    }

    func testSummitCelebration() throws {
        let app = launch("summit")
        let celebrate = app.buttons["Celebrate"]
        wait(for: celebrate)
        celebrate.tap()
        wait(for: app.staticTexts["Summit reached."])
        try audit(app)
        app.buttons["Keep practising this path"].tap()
        wait(for: app.buttons["practice.summit.start"])
        // The next climb is named on the card itself.
        app.tabBars.buttons["Climb"].tap()
        let next = app.buttons["summit.next"]
        wait(for: next)
        try audit(app)
        capture(app, name: "Summit-next")
        next.tap()
        XCTAssertTrue(next.waitForNonExistence(timeout: 5))
        wait(for: app.buttons["Start"])
    }

    func testSummitPrivatePracticeAndLibraryRemainFree() throws {
        continueAfterFailure = false
        let app = launch("summit", extraArguments: ["-tab", "growth"])
        let before = growthElement("growth.stat.steps", in: app).label
        XCTAssertTrue(before.contains("60"), before)
        app.tabBars.buttons["Climb"].tap()
        let keep = app.buttons["Keep practising"]
        reveal(keep, in: app)
        keep.tap()
        let practice = app.buttons["practice.summit.start"]
        reveal(practice, in: app)
        try audit(app)
        practice.tap()
        let tried = app.buttons["I tried it"]
        reveal(tried, in: app)
        tried.tap()
        wait(for: app.staticTexts["Rehearsal done."])
        XCTAssertFalse(app.buttons["Go to today's step"].exists)
        app.buttons["Back to Practice"].tap()
        openMorePractice(app)
        let library = element("practice.explore", in: app)
        reveal(library, in: app)
        library.tap()
        wait(for: app.navigationBars["More to explore"])
        let search = app.searchFields.firstMatch
        wait(for: search)
        search.tap()
        search.typeText("Send one short hello")
        let exercise = app.buttons["practice.extra.1001"]
        reveal(exercise, in: app)
        exercise.tap()
        reveal(tried, in: app)
        tried.tap()
        wait(for: app.staticTexts["Rehearsal done."])
        XCTAssertFalse(app.buttons["Go to today's step"].exists)
        app.buttons["Back to exercises"].tap()
        wait(for: app.navigationBars["More to explore"])
        // The earned summit is invariant even after relaunching the saved profile.
        app.terminate()
        app.launchArguments += ["-preserveSeed"]
        app.launch()
        XCTAssertEqual(growthElement("growth.stat.steps", in: app).label, before)
    }

    func testSummitContinuationLargeText() throws {
        continueAfterFailure = false
        let app = launch("summit", extraArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ])
        let celebrate = app.buttons["Celebrate"]
        reveal(celebrate, in: app)
        celebrate.tap()
        let keep = app.buttons["Keep practising this path"]
        reveal(keep, in: app)
        capture(app, name: "Summit-continuation-AX5")
        try audit(app, types: [.sufficientElementDescription, .hitRegion])
        keep.tap()
        let start = app.buttons["practice.summit.start"]
        reveal(start, in: app)
        capture(app, name: "Summit-practice-AX5")
        try audit(app, types: [.sufficientElementDescription, .hitRegion])
        start.tap()
        reveal(app.buttons["I tried it"], in: app)
    }

    /// The start flow (slide to start, off you go) and the finish flow (rating, memory,
    /// success), audited page by page.
    func testOneStepToCampIsSingular() {
        let app = launch("campEve", extraArguments: ["-tab", "growth"])
        let line = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "1 step to Camp 1")).firstMatch
        wait(for: line)
    }

    func testStepFlows() throws {
        let app = try completeStepFlow(auditScreens: true)
        wait(for: app.staticTexts["Easier than you guessed"])
        // The skill has a name, and nothing asks to be rated.
        XCTAssertTrue(element("result.skill", in: app).exists)
        XCTAssertFalse(app.buttons["This one was too hard"].exists)
    }

    private func completeStepFlow(auditScreens: Bool, guess: String = "Quite nervous", felt: String = "A little nervous",
                                  extraArguments: [String] = [], until next: String = "Back to my climb") throws -> XCUIApplication {
        let app = launch("ready", extraArguments: extraArguments)
        let start = app.buttons["Start"]
        let gotIt = app.buttons["Got it"]
        if gotIt.waitForExistence(timeout: 2) { gotIt.tap() }
        wait(for: start)
        start.tap()
        let slider = app.buttons["Slide to start"]
        wait(for: slider)
        RunLoop.current.run(until: .now + 1)
        if auditScreens {
            try audit(app)
            app.buttons["How to do it"].tap()
            wait(for: app.staticTexts["start.exerciseInstruction"])
            capture(app, name: "Task-how")
            app.buttons["Got it"].tap()
            XCTAssertTrue(app.staticTexts["start.exerciseInstruction"].waitForNonExistence(timeout: 5))
        }
        // A short drag must settle back without starting. The subsequent
        // deliberate drag must still be accepted, proving a cancelled attempt
        // does not leave the slider or durable state stuck.
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.30, dy: 0.5)))
        wait(for: slider)
        XCTAssertTrue(slider.isHittable)
        XCTAssertFalse(app.buttons["Skip"].exists, "A partial slide must not commit")
        capture(app, name: "Slide-short-drag-cancelled")
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)))
        wait(for: app.buttons[guess])
        RunLoop.current.run(until: .now + 1)
        if auditScreens { try audit(app) }
        capture(app, name: "Task-guess")
        app.buttons[guess].tap()
        wait(for: app.staticTexts["started.title"])
        RunLoop.current.run(until: .now + 1)
        if auditScreens { try audit(app) }
        capture(app, name: "Task-started")
        app.buttons["Okay, I'm going"].tap()
        let didIt = app.buttons["I did it"]
        wait(for: didIt)
        RunLoop.current.run(until: .now + 2)
        capture(app, name: "Task-under-way")
        didIt.tap()
        let marked = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", guess)).firstMatch
        wait(for: marked)
        XCTAssertTrue(marked.label.contains("Your guess"), "The guess from before the step is marked")
        RunLoop.current.run(until: .now + 1)
        if auditScreens { try audit(app) }
        capture(app, name: "Task-felt")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", felt)).firstMatch.tap()
        wait(for: app.buttons["Hold to light it"])
        RunLoop.current.run(until: .now + 1)
        if auditScreens { try audit(app) }
        capture(app, name: "Task-hold")
        lightSpark(app, then: app.buttons[next])
        RunLoop.current.run(until: .now + 2)
        XCTAssertEqual(app.staticTexts["success.days"].label, "4 days in a row")
        if auditScreens { try audit(app) }
        capture(app, name: "Task-result")
        return app
    }

    private func pickTomorrow(_ app: XCUIApplication) {
        let choice = app.buttons["tomorrow.choice"].firstMatch
        wait(for: choice)
        RunLoop.current.run(until: .now + 1)
        choice.tap()
        wait(for: app.buttons["Did something brave?"])
    }

    /// Boards 175–176: tomorrow's step is theirs to choose, and says why it suits them.
    func testTomorrowIsChosenAndKept() throws {
        continueAfterFailure = false
        let app = try completeStepFlow(auditScreens: false)
        app.buttons["Back to my climb"].tap()
        wait(for: app.staticTexts["Which one tomorrow?"])
        let choices = app.buttons.matching(identifier: "tomorrow.choice")
        XCTAssertEqual(choices.count, 2)
        RunLoop.current.run(until: .now + 1)
        try audit(app)
        // The title, without the skill named under it.
        let picked = String(choices.element(boundBy: 1).label.prefix { $0 != "," })
        choices.element(boundBy: 1).tap()
        wait(for: app.buttons["Did something brave?"])
        RunLoop.current.run(until: .now + 1)
        XCTAssertTrue(growthElement("tomorrow.next", in: app).label.contains(picked), picked)
        XCTAssertTrue(app.staticTexts["tomorrow.reason"].label.hasSuffix("felt easier than you guessed."))
        try audit(app)
        app.terminate()
        app.launchArguments += ["-preserveSeed"]
        app.launch()
        wait(for: app.buttons["Did something brave?"])
        XCTAssertTrue(growthElement("tomorrow.next", in: app).label.contains(picked), picked)
    }

    /// Boards 242–243: a camp is worth showing, and a step is named only if they choose it.
    func testShowAFriend() throws { try showAFriend(audited: true) }
    func testShowAFriendLargeText() throws { try showAFriend(audited: false) }

    private func showAFriend(audited: Bool) throws {
        continueAfterFailure = false
        let app = launch("campLimit", extraArguments: audited ? [] : largeText)
        let size = audited ? "" : "-AX5"
        let show = app.buttons["Show a friend"]
        wait(for: show)
        reveal(show, in: app)
        capture(app, name: "Friend-camp" + size)
        show.tap()
        let picture = element("share.picture", in: app)
        wait(for: picture)
        XCTAssertEqual(picture.label, "7 brave steps. Camp 1 of 8")
        if audited { try audit(app) }
        capture(app, name: "Friend-number" + size)
        reveal(app.buttons["With a step I did"], in: app)
        app.buttons["With a step I did"].tap()
        RunLoop.current.run(until: .now + 1)
        XCTAssertTrue(picture.label.hasPrefix("7 brave steps. Camp 1 of 8. "), picture.label)
        capture(app, name: "Friend-step" + size)
        reveal(app.buttons["Not now"], in: app)
        app.buttons["Not now"].tap()
        wait(for: show)
    }

    private var largeText: [String] { ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }

    /// Boards 245–246: asking a friend to do tomorrow's step too.
    func testAskAFriend() throws {
        continueAfterFailure = false
        let app = try completeStepFlow(auditScreens: false)
        app.buttons["Back to my climb"].tap()
        pickTomorrow(app)
        let ask = app.buttons["tomorrow.friend"]
        reveal(ask, in: app)
        XCTAssertEqual(ask.label, "Do it with a friend")
        capture(app, name: "Friend-tomorrow")
        ask.tap()
        wait(for: app.buttons["Choose a friend"])
        RunLoop.current.run(until: .now + 1)
        try audit(app)
        app.buttons["Choose a friend"].tap()
        // Copying counts as sending: they can paste it anywhere.
        let copy = app.cells["Copy"].firstMatch.waitForExistence(timeout: 8) ? app.cells["Copy"].firstMatch : app.buttons["Copy"].firstMatch
        wait(for: copy)
        copy.tap()
        wait(for: app.buttons["Did something brave?"])
        XCTAssertEqual(ask.label, "Ask someone else")
    }

    /// Board 249: having asked, the result page leads to telling them.
    func testTellAFriendAfterwards() throws {
        continueAfterFailure = false
        let app = try completeStepFlow(auditScreens: false, extraArguments: ["-askedStep", "4"], until: "Tell my friend")
        try audit(app)
        app.buttons["Tell my friend"].tap()
        let copy = app.cells["Copy"].firstMatch.waitForExistence(timeout: 8) ? app.cells["Copy"].firstMatch : app.buttons["Copy"].firstMatch
        wait(for: copy)
        copy.tap()
        XCTAssertTrue(app.buttons["Tell my friend"].waitForNonExistence(timeout: 5))
        wait(for: app.buttons["Back to my climb"])
    }

    /// Board 248: a friend's link opens on the step, before any question, and the step waits after setup.
    func testFriendStartsOnTheSharedStep() throws { try friendStarts(audited: true) }
    func testFriendStartsOnTheSharedStepLargeText() throws { try friendStarts(audited: false) }

    private func friendStarts(audited: Bool) throws {
        continueAfterFailure = false
        let app = launch("fresh", extraArguments: audited ? [] : largeText)
        wait(for: app.buttons["Get started"])
        openInvite(12)
        let title = app.staticTexts["friend.title"]
        wait(for: title)
        let step = title.label
        RunLoop.current.run(until: .now + 1)
        if audited { try audit(app) }
        capture(app, name: "Friend-first" + (audited ? "" : "-AX5"))
        guard audited else { return }
        app.buttons["I'm in"].tap()
        wait(for: element("lesson.idea", in: app))
        app.buttons["Try it with Pip"].tap()
        wait(for: element("lesson.choice.0", in: app))
        element("lesson.choice.0", in: app).tap()
        wait(for: app.buttons["Take this line with me"])
        app.buttons["Take this line with me"].tap()
        wait(for: app.buttons["I said it"])
        app.buttons["I said it"].tap()
        wait(for: app.buttons["A little nervous"])
        app.buttons["A little nervous"].tap()
        wait(for: app.buttons["Hold to light it"])
        app.buttons["Hold to light it"].press(forDuration: 1.4)
        wait(for: app.buttons["See my climb"])
        app.buttons["See my climb"].tap()
        wait(for: app.staticTexts["Your climb is ready"])
        let fact = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "With your friend: \(step)")).firstMatch
        wait(for: fact)
        capture(app, name: "Friend-ready")
    }

    /// Someone who already climbs does a friend's step beside their own climb.
    func testFriendStepBesideTheClimb() throws {
        continueAfterFailure = false
        let app = launch("ready", extraArguments: Self.tipsSeen)
        wait(for: app.buttons["Start"])
        openInvite(1012)
        let title = app.staticTexts["friend.title"]
        wait(for: title)
        let step = title.label
        RunLoop.current.run(until: .now + 1)
        try audit(app)
        capture(app, name: "Friend-beside")
        app.buttons["I'm in"].tap()
        wait(for: app.staticTexts["own.title"])
        XCTAssertEqual(app.staticTexts["own.title"].label, step)
        XCTAssertTrue(app.staticTexts["own.instruction"].exists)
        XCTAssertFalse(app.staticTexts["Your own challenge"].exists)
        RunLoop.current.run(until: .now + 1)
        try audit(app)
        capture(app, name: "Friend-together")
        let slider = app.buttons["Slide to start"]
        wait(for: slider)
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)))
        wait(for: app.buttons["Skip"])
        app.buttons["Skip"].tap()
        wait(for: app.buttons["Okay, I'm going"])
        app.buttons["Okay, I'm going"].tap()
        let sign = app.buttons["own.sign"]
        wait(for: sign)
        sign.tap()
        wait(for: app.buttons["I did it"])
        app.buttons["I did it"].tap()
        wait(for: app.buttons["Skip"])
        RunLoop.current.run(until: .now + 1)
        app.buttons["Skip"].tap()
        // They were asked to say how it went, so that comes first.
        lightSpark(app, then: app.buttons["Tell my friend"])
        capture(app, name: "Friend-tell")
        app.buttons["Back to my climb"].tap()
        // Their own free challenge was never used up.
        app.tabBars.buttons["Practice"].tap()
        let tile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Your own challenge'")).firstMatch
        reveal(tile, in: app)
        tile.tap()
        wait(for: app.buttons["Add a challenge"])
        app.buttons["Add a challenge"].tap()
        wait(for: app.staticTexts["What do you keep putting off?"])
    }

    /// Most invites are tapped while BoldShift is closed. iOS starts it without a seed, so this only looks.
    func testFriendLinkOpensAClosedApp() throws {
        continueAfterFailure = false
        let app = launch("fresh")
        wait(for: app.buttons["Get started"])
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))
        openInvite(12)
        XCTAssertTrue(app.staticTexts["friend.title"].waitForExistence(timeout: 25), "The invite was lost on the way in")
        capture(app, name: "Friend-closed-app")
        app.terminate()
    }

    private func openInvite(_ step: Int) {
        // Opened by iOS, as a tapped link is. `app.open` restarts the app, and Xcode 16 loses the link.
        XCUIDevice.shared.system.open(URL(string: "boldshift://with?step=\(step)")!)
        let open = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Open"]
        if open.waitForExistence(timeout: 2) { open.tap() }
    }

    /// Boards 170–174, from Practice to the spark.
    func testOwnChallenge() throws {
        continueAfterFailure = false
        let app = launch("ready", extraArguments: ["-tab", "practice"] + Self.tipsSeen)
        let tile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Your own challenge'")).firstMatch
        reveal(tile, in: app)
        tile.tap()
        wait(for: app.staticTexts["What do you keep putting off?"])
        RunLoop.current.run(until: .now + 1)
        try audit(app)
        app.buttons["A phone call"].tap()
        let words = app.textFields["own.words"]
        wait(for: words)
        XCTAssertFalse(app.buttons["That's the one"].isEnabled)
        words.tap()
        words.typeText("the landlord")
        capture(app, name: "Own-words")
        app.buttons["That's the one"].tap()
        wait(for: app.staticTexts["own.title"])
        XCTAssertEqual(app.staticTexts["own.title"].label, "Call the landlord")
        RunLoop.current.run(until: .now + 1)
        try audit(app)
        app.buttons["Not now"].tap()
        // One at a time is free: a second one leads to the plans.
        wait(for: tile)
        tile.tap()
        wait(for: app.buttons["Add a challenge"])
        RunLoop.current.run(until: .now + 1)
        try audit(app)
        app.buttons["Add a challenge"].tap()
        wait(for: app.buttons["Restore"])
        app.buttons["Not now"].firstMatch.tap()
        XCTAssertFalse(app.buttons["No thanks"].waitForExistence(timeout: 2))
        // The sign by the trail.
        app.tabBars.buttons["Climb"].tap()
        let sign = app.buttons["own.sign"]
        wait(for: sign)
        RunLoop.current.run(until: .now + 1)
        try audit(app)
        sign.tap()
        let slider = app.buttons["Slide to start"]
        wait(for: slider)
        RunLoop.current.run(until: .now + 1)
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)))
        wait(for: app.staticTexts["How nervous are you?"])
        app.buttons["Very nervous"].tap()
        // Started isn't finished: the page says what comes next and waits for them.
        wait(for: app.staticTexts["started.title"])
        RunLoop.current.run(until: .now + 1)
        capture(app, name: "Started")
        try audit(app)
        app.buttons["Okay, I'm going"].tap()
        wait(for: sign)
        // The day's own step hasn't started.
        wait(for: app.buttons["Start"])
        RunLoop.current.run(until: .now + 1)
        capture(app, name: "Own-under-way")
        sign.tap()
        wait(for: app.buttons["I did it"])
        RunLoop.current.run(until: .now + 1)
        // `testOwnChallengeLargeText` audits the same tray covering the whole screen.
        try audit(app, overList: true)
        app.buttons["I did it"].tap()
        wait(for: app.staticTexts["How nervous were you, really?"])
        app.buttons["A little nervous"].tap()
        lightSpark(app)
        wait(for: app.staticTexts["You called the landlord"])
        XCTAssertTrue(app.staticTexts["Easier than you guessed."].exists)
        XCTAssertTrue(app.staticTexts["4 sparks"].exists)
        RunLoop.current.run(until: .now + 2)
        try audit(app)
        app.buttons["Add another one"].tap()
        wait(for: app.staticTexts["What do you keep putting off?"])
        app.buttons["Close"].tap()
        wait(for: app.buttons["Start"])
        XCTAssertFalse(sign.exists)
    }

    func testOwnChallengeLargeText() throws {
        continueAfterFailure = false
        let app = launch("own", extraArguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let open = app.buttons["Open it"]
        reveal(open, in: app)
        capture(app, name: "Own-AX5-climb")
        open.tap()
        wait(for: app.staticTexts["own.title"])
        RunLoop.current.run(until: .now + 1)
        capture(app, name: "Own-AX5-task")
        // The climb behind has a Start of its own.
        try XCTUnwrap(app.buttons.matching(identifier: "Start").allElementsBoundByIndex.last { $0.isHittable }).tap()
        let skip = app.buttons["Skip"]
        reveal(skip, in: app)
        skip.tap()
        let going = app.buttons["Okay, I'm going"]
        reveal(going, in: app)
        capture(app, name: "Own-AX5-started")
        try audit(app, types: [.elementDetection, .sufficientElementDescription])
        going.tap()
        let did = app.buttons["I did it"]
        reveal(did, in: app)
        did.tap()
        wait(for: app.buttons["Save it for later"])
        capture(app, name: "Own-AX5-tray")
        RunLoop.current.run(until: .now + 1)
        try audit(app, types: [.elementDetection, .sufficientElementDescription])
        app.buttons["Save it for later"].tap()
        reveal(open, in: app)
    }

    /// The other scenes, and the one gold card: words to say, or something true from their own answers.
    func testTaskScenes() throws {
        continueAfterFailure = false
        for seed in ["boundary", "welcomeBack", "event"] {
            let app = XCUIApplication()
            app.launchArguments = ["-seed", seed, "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-climb.seenTips", "gentle"]
            app.launch()
            let start = app.buttons.matching(NSPredicate(format: "label IN {'Start', 'Start gently'}")).firstMatch
            wait(for: start)
            RunLoop.current.run(until: .now + 1)
            start.tap()
            wait(for: app.buttons["Slide to start"])
            RunLoop.current.run(until: .now + 1)
            capture(app, name: "Scene-\(seed)")
            if seed == "boundary" {
                XCTAssertTrue(element("start.lesson", in: app).exists)
                try audit(app)
            }
            if seed == "event" { XCTAssertFalse(app.staticTexts["start.encouragement"].exists) }
            app.terminate()
        }
    }

    /// Done before they put the phone down: straight on to how it felt, without the climb in between.
    func testAlreadyDidItGoesToTheResult() throws {
        continueAfterFailure = false
        let app = launch("ready", extraArguments: Self.tipsSeen)
        wait(for: app.buttons["Start"])
        app.buttons["Start"].tap()
        let slider = app.buttons["Slide to start"]
        wait(for: slider)
        RunLoop.current.run(until: .now + 1)
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)))
        wait(for: app.buttons["Quite nervous"])
        app.buttons["Quite nervous"].tap()
        wait(for: app.buttons["I already did it"])
        RunLoop.current.run(until: .now + 1)
        app.buttons["I already did it"].tap()
        wait(for: app.staticTexts["How nervous were you, really?"])
    }

    func testStepHarderThanGuessed() throws {
        let app = try completeStepFlow(auditScreens: false, guess: "A little nervous", felt: "Quite nervous")
        wait(for: app.staticTexts["You did it anyway"])
        wait(for: app.staticTexts["Harder than you guessed. That one counts too."])
        let hard = app.buttons["This one was too hard"]
        for _ in 0..<3 where !hard.isHittable { app.swipeUp() }
        hard.tap()
        wait(for: app.staticTexts["Thanks. Pip will suggest a smaller one next time."])
    }

    /// The version is chosen on its own page, and the instruction follows it.
    func testMakingAStepEasier() throws {
        continueAfterFailure = false
        let app = launch("ready", extraArguments: Self.tipsSeen)
        wait(for: app.buttons["Start"])
        app.buttons["Start"].tap()
        wait(for: app.buttons["Make it easier"])
        RunLoop.current.run(until: .now + 1)
        app.buttons["Make it easier"].tap()
        let gentle = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Gentle'")).firstMatch
        wait(for: gentle)
        RunLoop.current.run(until: .now + 1)
        capture(app, name: "Task-easier")
        gentle.tap()
        try audit(app)
        app.buttons["Done"].tap()
        wait(for: app.staticTexts["start.instruction"])
        XCTAssertTrue(app.buttons["Other versions"].exists)
        slideToStart(app)
        app.buttons["What to do"].tap()
        wait(for: app.staticTexts.matching(NSPredicate(format: "label ENDSWITH[c] 'Gentle version'")).firstMatch)
    }

    /// The day's step is done: a brave moment adds a spark, shows in Growth, and can be removed.
    func testBraveMoment() throws {
        continueAfterFailure = false
        let app = try completeStepFlow(auditScreens: false)
        app.buttons["Back to my climb"].tap()
        pickTomorrow(app)
        let add = app.buttons["Did something brave?"]
        wait(for: add)
        add.tap()
        wait(for: app.buttons["Keep it"])
        XCTAssertFalse(app.buttons["Keep it"].isEnabled, "Nothing chosen yet")
        app.buttons["Spoke up"].tap()
        try audit(app)
        app.buttons["Keep it"].tap()
        wait(for: add)
        app.tabBars.buttons["Growth"].tap()
        let all = app.buttons["See all"]
        reveal(all, in: app)
        all.tap()
        let remove = app.buttons["Remove Spoke up"]
        wait(for: remove)
        try audit(app)
        remove.tap()
        wait(for: app.buttons["Remove"].firstMatch)
        app.buttons["Remove"].firstMatch.tap()
        XCTAssertTrue(remove.waitForNonExistence(timeout: 5))
    }

    func testGuessAgainstRealityInGrowth() throws {
        let app = launch("growthRecap", extraArguments: ["-tab", "growth"])
        wait(for: app.staticTexts["growth.nerves.headline"])
        XCTAssertEqual(app.staticTexts["growth.nerves.headline"].label, "2 of your last 4 steps went better than you expected.")
        XCTAssertEqual(app.staticTexts["growth.days"].label, "5 days in a row")
        try audit(app)
    }

    private func openCampGuide(_ app: XCUIApplication) {
        let line = app.buttons.matching(NSPredicate(format: "label CONTAINS 'of 60'")).firstMatch
        wait(for: line)
        line.tap()
    }

    /// A finished step in the list opens what was kept; a reached camp's flag can be made from its guide.
    func testPastStepAndCampFlag() throws {
        continueAfterFailure = false
        let app = launch("campLimit")
        openCampGuide(app)
        let flag = app.buttons["guide.flag"]
        app.buttons["Camp 1"].tap()
        wait(for: flag)
        flag.tap()
        let words = app.textFields["flag.words"]
        wait(for: words)
        XCTAssertFalse(app.buttons["Plant it"].isEnabled, "No words yet")
        words.tap()
        words.typeText("I said hello first\n")
        wait(for: app.buttons["Plant it"])
        try audit(app)
        app.buttons["Plant it"].tap()
        openCampGuide(app)
        app.buttons["Camp 1"].tap()
        wait(for: flag)
        XCTAssertTrue(flag.label.contains("I said hello first"), flag.label)
        reveal(app.buttons["All 60 steps"], in: app)
        app.buttons["All 60 steps"].tap()
        wait(for: app.navigationBars["All steps"])
        let camp = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Camp 1' AND value == 'Collapsed'")).firstMatch
        wait(for: camp)
        camp.tap()
        let past = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '2. '")).firstMatch
        reveal(past, in: app)
        past.tap()
        wait(for: app.buttons["Add a note"])
        XCTAssertTrue(app.staticTexts["Greet someone with a nod"].exists)
        XCTAssertTrue(app.staticTexts["You did this one. Add a line about it whenever you like."].exists)
        // testPastStepLargeText audits this page with nothing behind it.
        try audit(app, overList: true)
    }

    /// At accessibility sizes the page fills the screen, so every word the audit sees is its own.
    func testPastStepLargeText() throws {
        continueAfterFailure = false
        let app = launch("campLimit", extraArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"
        ])
        openCampGuide(app)
        reveal(app.buttons["All 60 steps"], in: app)
        app.buttons["All 60 steps"].tap()
        wait(for: app.navigationBars["All steps"])
        let camp = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Camp 1' AND value == 'Collapsed'")).firstMatch
        wait(for: camp)
        camp.tap()
        let past = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '2. '")).firstMatch
        reveal(past, in: app)
        past.tap()
        wait(for: app.buttons["Add a note"])
        try audit(app, types: [.elementDetection, .hitRegion, .textClipped, .sufficientElementDescription])
    }

    /// Reaching a camp with a note written on the way offers the flag, already filled in.
    func testCampFlagOfferedFromOwnWords() throws {
        continueAfterFailure = false
        let app = launch("campEve")
        let gotIt = app.buttons["Got it"]
        if gotIt.waitForExistence(timeout: 2) { gotIt.tap() }
        app.buttons["Start"].tap()
        slideToStart(app)
        wait(for: app.buttons["I did it"])
        app.buttons["I did it"].tap()
        wait(for: app.buttons["Skip"])
        RunLoop.current.run(until: .now + 1)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'A little'")).firstMatch.tap()
        let flag = app.buttons["Make your flag"]
        lightSpark(app, then: flag)
        RunLoop.current.run(until: .now + 1)
        capture(app, name: "Camp-result")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()
        RunLoop.current.run(until: .now + 1)
        capture(app, name: "Camp-pip")
        flag.tap()
        // The flag, then day 1 beside today, and only then the plans.
        wait(for: app.buttons["Plant it"])
        XCTAssertTrue(app.buttons["Plant it"].isEnabled)
        RunLoop.current.run(until: .now + 1)
        capture(app, name: "Camp-flag")
        try audit(app)
        app.buttons["Show a friend"].tap()
        wait(for: element("share.picture", in: app))
        app.buttons["Close"].tap()
        XCTAssertTrue(element("share.picture", in: app).waitForNonExistence(timeout: 5))
        wait(for: app.buttons["Choose other words"])
        app.buttons["Choose other words"].tap()
        wait(for: app.textFields["flag.words"])
        app.buttons["Plant it"].tap()
        wait(for: app.staticTexts["Camp 1. This is how nervous you were."])
        RunLoop.current.run(until: .now + 1)
        capture(app, name: "Camp-look-back")
        try audit(app)
        app.buttons["See what's next"].tap()
        wait(for: app.buttons["Not now"])
        capture(app, name: "Camp-plans")
        app.buttons["Not now"].tap()
        let noThanks = app.buttons["No thanks"]
        if noThanks.waitForExistence(timeout: 4) { noThanks.tap() }
        // Nothing else waits behind the plans.
        wait(for: app.staticTexts["What's free today"])
        XCTAssertFalse(app.buttons["Plant it"].exists)
    }

    func testNervesQuestionLargeText() throws {
        let app = launch("ready", extraArguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let start = app.buttons["Start"]
        reveal(start, in: app)
        start.tap()
        let startStep = app.buttons["Start step"]
        reveal(startStep, in: app)
        startStep.tap()
        let very = app.buttons["Very nervous"]
        wait(for: very)
        reveal(very, in: app)
        capture(app, name: "NervesLargeText")
        very.tap()
        let going = app.buttons["Okay, I'm going"]
        reveal(going, in: app)
        going.tap()
        reveal(app.buttons["I did it"], in: app)
    }

    func testStepCompletionPersistsAndGrowthUpdates() throws {
        continueAfterFailure = false
        let app = try completeStepFlow(auditScreens: false)
        app.buttons["Back to my climb"].tap()
        wait(for: app.staticTexts["Which one tomorrow?"])
        app.terminate()
        app.launchArguments += ["-preserveSeed"]
        app.launch()
        wait(for: app.tabBars.buttons["Growth"])
        app.tabBars.buttons["Growth"].tap()
        let steps = growthElement("growth.stat.steps", in: app)
        let week = growthElement("growth.stat.week", in: app)
        XCTAssertTrue(week.label.contains("steps · last 7 days"), week.label)
        XCTAssertTrue(steps.label.range(of: #"(?s)4.*steps done"#, options: .regularExpression) != nil, steps.label)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Growth-after-completion"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        app.tabBars.buttons["Climb"].tap()
        wait(for: app.staticTexts["Which one tomorrow?"])
        XCTAssertFalse(app.buttons["Start"].exists)
        XCTAssertFalse(app.buttons["I did it"].exists)
    }

    func testRecovery() throws {
        let app = launch("recovery")
        wait(for: app.buttons["Try again"])
        try audit(app)
    }

    func testPractice() throws {
        let app = launch("ready")
        app.tabBars.buttons["Practice"].tap()
        wait(for: app.buttons["Practise with Pip"])
        try audit(app)
    }

    /// The optional review is reachable, even at the largest accessibility size,
    /// and its previous choice is hidden until the person asks for it.
    func testEarnedLessonReview() throws {
        try checkEarnedLessonReview(largeText: false)
    }

    func testEarnedLessonReviewLargeText() throws {
        try checkEarnedLessonReview(largeText: true)
    }

    private func checkEarnedLessonReview(largeText: Bool) throws {
        continueAfterFailure = false
        let arguments = ["-tab", "practice"] + (largeText
            ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] : [])
        let app = launch("lessonReview", extraArguments: arguments)
        wait(for: app.buttons["Practise with Pip"])
        if largeText { capture(app, name: "Practice-AX5") }
        openMorePractice(app)
        if largeText { capture(app, name: "Practice-more-AX5") }
        let card = element("practice.lessonIdeas", in: app)
        reveal(card, in: app)
        card.tap()
        let row = element("practice.lessonIdea.1", in: app)
        reveal(row, in: app)
        XCTAssertFalse(element("practice.lessonIdea.2", in: app).exists)
        row.tap()
        let disclosure = element("practice.lessonIdea.reveal", in: app)
        reveal(disclosure, in: app)
        XCTAssertFalse(app.staticTexts["A sound"].exists)
        capture(app, name: largeText ? "Lesson-review-large-prompt" : "Lesson-review-prompt")
        disclosure.tap()
        let choice = app.staticTexts["A sound"]
        reveal(choice, in: app)
        capture(app, name: largeText ? "Lesson-review-large-choice" : "Lesson-review-choice")
        try audit(app, types: largeText ? .sufficientElementDescription : .all)
    }

    /// Situations, hard steps, lesson ideas and past plans are one page away from Practice.
    private func openMorePractice(_ app: XCUIApplication) {
        let more = element("practice.more", in: app)
        reveal(more, in: app)
        more.tap()
        wait(for: app.navigationBars["More to practise"])
    }

    func testProgramHistoryAndStoppingStayFreeAfterProEnds() throws {
        continueAfterFailure = false
        let app = launch("preparation", extraArguments: ["-tab", "practice"])
        let run = app.buttons["event.steps"]
        wait(for: run)
        run.tap()
        wait(for: app.staticTexts["These steps come with Pro"])
        let stop = app.buttons["Stop these steps"]
        reveal(stop, in: app)
        stop.tap()
        wait(for: app.buttons["Stop them"])
        app.buttons["Stop them"].tap()
        openMorePractice(app)
        let history = element("practice.prepared", in: app)
        reveal(history, in: app)
        capture(app, name: "Practice-more")
        try audit(app)
        history.tap()
        let row = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "preparation.history.plan.")).firstMatch
        reveal(row, in: app)
        XCTAssertTrue(row.label.contains("1 of 14 practices"))
        XCTAssertTrue(row.label.contains("Stopped"))
        try audit(app, types: .sufficientElementDescription)
        row.tap()
        let first = element("preparation.history.practice.2101", in: app)
        reveal(first, in: app)
        XCTAssertTrue(first.label.contains("Introduce yourself"))
        XCTAssertFalse(element("preparation.history.practice.2102", in: app).exists)
        try audit(app, types: .sufficientElementDescription)
    }

    /// Even a still-running plan is readable from Growth without current Pro.
    func testPreparationHistoryFromGrowthWithoutPro() throws {
        continueAfterFailure = false
        let app = launch("preparation", extraArguments: ["-tab", "growth",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let link = element("growth.prepared", in: app)
        reveal(link, in: app)
        link.tap()
        let plan = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "preparation.history.plan.")).firstMatch
        reveal(plan, in: app)
        XCTAssertTrue(plan.label.contains("In progress"))
        plan.tap()
        let first = element("preparation.history.practice.2101", in: app)
        reveal(first, in: app)
        XCTAssertTrue(first.label.contains("Introduce yourself"))
        XCTAssertFalse(element("preparation.history.practice.2102", in: app).exists)
        capture(app, name: "Preparation-history-AX5")
        try audit(app, types: .sufficientElementDescription)
    }

    /// A program has no end date, so "Something coming up?" stays, on its own row.
    func testAnEventCanBeAddedDuringAProgram() throws {
        continueAfterFailure = false
        let app = launch("preparation", extraArguments: ["-tab", "you"])
        wait(for: app.buttons["event.steps"])
        XCTAssertTrue(app.buttons["event.steps"].label.contains("Day 2 of 14"))
        let add = app.buttons["you.event"]
        reveal(add, in: app)
        capture(app, name: "Program-and-event")
        try audit(app)
        add.tap()
        app.buttons["A job interview"].tap()
        app.buttons["Continue"].tap()
        wait(for: app.buttons["Later, or not sure"])
        app.buttons["Later, or not sure"].tap()
        climbUpToIt(app)
        wait(for: app.buttons["Skip"])
        app.buttons["Skip"].tap()
        wait(for: app.buttons["Start climbing"])
        capture(app, name: "Program-and-event-plan")
    }

    /// The free way: one rehearsal, picked in three taps, then straight back to Practice.
    func testGettingReadyWithOneRehearsal() throws {
        continueAfterFailure = false
        let app = launch("ready", extraArguments: ["-tab", "practice"])
        let coming = element("practice.comingUp", in: app)
        wait(for: coming)
        coming.tap()
        // A call has rehearsals but no steps of its own, so it skips the question.
        let call = app.buttons["A phone call"]
        reveal(call, in: app)
        call.tap()
        app.buttons["Continue"].tap()
        wait(for: app.staticTexts["Which one is closest?"])
        capture(app, name: "Get-ready-which")
        try audit(app)
        app.buttons["Back"].firstMatch.tap()
        reveal(app.buttons["A job interview"], in: app)
        app.buttons["A job interview"].tap()
        app.buttons["Continue"].tap()
        tapLater(app)
        wait(for: element("ready.once", in: app))
        element("ready.once", in: app).tap()
        wait(for: app.staticTexts["Which one is closest?"])
        app.scrollViews.buttons.element(boundBy: 0).tap()
        wait(for: app.buttons["Leave rehearsal"])
        app.buttons["Leave rehearsal"].tap()
        if app.buttons["Leave"].waitForExistence(timeout: 2) { app.buttons["Leave"].tap() }
        wait(for: coming)
    }

    func testPreparationProgramPreview() throws {
        try checkPreparationProgramPreview(largeText: false)
    }

    func testPreparationProgramPreviewLargeText() throws {
        try checkPreparationProgramPreview(largeText: true)
    }

    private func checkPreparationProgramPreview(largeText: Bool) throws {
        continueAfterFailure = false
        let args = ["-tab", "practice"] + (largeText
            ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] : [])
        let app = launch("ready", extraArguments: args)
        wait(for: app.buttons["Practise with Pip"])
        let programs = element("practice.comingUp", in: app)
        reveal(programs, in: app)
        programs.tap()
        let presentation = app.buttons["A presentation"]
        reveal(presentation, in: app)
        presentation.tap()
        app.buttons["Continue"].tap()
        tapLater(app)
        let daily = element("ready.daily", in: app)
        reveal(daily, in: app)
        capture(app, name: largeText ? "Get-ready-AX5" : "Get-ready")
        if !largeText { try audit(app) }
        daily.tap()
        let length = app.buttons["14 practice days"]
        reveal(length, in: app)
        length.tap()
        app.buttons["Continue"].tap()
        let focus = app.buttons["Skip"]
        reveal(focus, in: app)
        focus.tap()
        wait(for: app.staticTexts["14 practice days"])
        reveal(element("program.preview.1", in: app), in: app)
        let all = app.buttons["See all 14 practices"]
        reveal(all, in: app)
        all.tap()
        reveal(element("program.preview.14", in: app), in: app)
        capture(app, name: largeText ? "Preparation-preview-AX5" : "Preparation-preview")
        let plans = app.buttons["See plans"]
        reveal(plans, in: app)
        XCTAssertTrue(plans.isHittable)
        if !largeText {
            plans.tap()
            wait(for: app.staticTexts["Prepare at your own pace"])
            XCTAssertFalse(app.staticTexts["Counting down the days stays free"].exists)
            // The page underneath has a button with the same name.
            app.buttons.matching(identifier: "Not now").allElementsBoundByIndex.last { $0.isHittable }?.tap()
            XCTAssertFalse(app.buttons["No thanks"].waitForExistence(timeout: 2))
            wait(for: app.staticTexts["14 practice days"])
        }
        let cancel = app.buttons["Not now"]
        reveal(cancel, in: app)
        cancel.tap()
        reveal(programs, in: app)
        openMorePractice(app)
        XCTAssertFalse(element("practice.prepared", in: app).exists)
    }

    func testPreparedConversationFeedbackAndRetry() throws {
        try checkPreparedConversationFeedback(largeText: false)
    }

    func testPreparedConversationFeedbackLargeText() throws {
        try checkPreparedConversationFeedback(largeText: true)
    }

    private func checkPreparedConversationFeedback(largeText: Bool) throws {
        continueAfterFailure = false
        let arguments = ["-tab", "practice"] + (largeText
            ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] : [])
        let app = launch("ready", extraArguments: arguments)
        wait(for: app.buttons["Practise with Pip"])
        openMorePractice(app)
        let situation = element("practice.situation.conversation", in: app)
        reveal(situation, in: app)
        situation.tap()
        let scenario = element("prepare.scenario.prepare.conversation.leave-chat.v1", in: app)
        reveal(scenario, in: app)
        scenario.tap()
        let full = app.buttons["Full rehearsal · 3 parts"]
        reveal(full, in: app)
        full.tap()
        let opening = app.buttons["It was nice chatting. I'm going to take a little break."]
        reveal(opening, in: app)
        opening.tap()
        let submit = app.buttons["See how it might land"]
        reveal(submit, in: app)
        submit.tap()
        let next = app.buttons["Continue"]
        reveal(next, in: app)
        next.tap()
        let exit = app.buttons["I think I'll head off after my break. Enjoy the event."]
        reveal(exit, in: app)
        exit.tap()
        reveal(submit, in: app)
        submit.tap()
        let explanation = app.staticTexts["A plain goodbye is appropriate when you're not planning to return."]
        reveal(explanation, in: app)
        capture(app, name: largeText ? "Prepare-feedback-AX5" : "Prepare-feedback")
        try audit(app, types: largeText ? .sufficientElementDescription : .all)
        let another = app.buttons["Try another"]
        reveal(another, in: app)
        another.tap()
        let later = app.buttons["Maybe, I'll see how the evening goes."]
        reveal(later, in: app)
        later.tap()
        reveal(submit, in: app)
        submit.tap()
        let alternative = app.staticTexts["Leaving the timing open avoids making a promise you may not keep."]
        reveal(alternative, in: app)
        reveal(next, in: app)
        next.tap()
        let skip = app.buttons["Skip this part"]
        reveal(skip, in: app)
        skip.tap()
        wait(for: app.staticTexts["Rehearsal done."])
        reveal(app.staticTexts["Responded to a follow-up"].firstMatch, in: app)
        XCTAssertFalse(app.staticTexts["Practised it your way"].exists)
    }

    func testRehearsal() throws {
        let app = launch("ready")
        app.tabBars.buttons["Practice"].tap()
        let start = app.buttons["Practise with Pip"]
        wait(for: start)
        start.tap()
        wait(for: app.buttons["See how it might land"])
        try audit(app)
    }

    private func finishRehearsal(_ app: XCUIApplication, opening: String, reply: String) {
        for choice in [opening, reply] {
            let button = app.buttons[choice]
            reveal(button, in: app)
            button.tap()
            let submit = app.buttons["See how it might land"]
            reveal(submit, in: app)
            submit.tap()
            let next = app.buttons["Continue"]
            reveal(next, in: app)
            next.tap()
        }
        let skip = app.buttons["Skip this part"]
        reveal(skip, in: app)
        skip.tap()
        wait(for: app.staticTexts["Rehearsal done."])
    }

    func testRehearsalFromPracticeOpensMatchingStepWithoutStartingIt() throws {
        continueAfterFailure = false
        let app = launch("ready", extraArguments: ["-tab", "practice"] + Self.tipsSeen)
        let start = app.buttons["Practise with Pip"]
        reveal(start, in: app)
        start.tap()
        finishRehearsal(app, opening: "Hi! How has your day been?", reply: "Not bad, thanks.")
        let destination = app.staticTexts["rehearsal.target.title"]
        reveal(destination, in: app)
        let expectedTitle = destination.label
        let next = app.buttons["Go to today's step"]
        reveal(next, in: app)
        next.tap()
        let title = app.staticTexts["start.title"]
        wait(for: title)
        XCTAssertEqual(title.label, expectedTitle)
        let line = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Hi! How has your day been?")).firstMatch
        reveal(line, in: app)
        XCTAssertTrue(app.buttons["Slide to start"].exists)
        app.buttons["Not now"].tap()
        wait(for: app.buttons["Start"])
        XCTAssertFalse(app.buttons["I did it"].exists)
    }

    /// Started from Practice, left, and finished from the list: "I did it" is on the challenge itself.
    func testStartedChallengeIsFinishedFromTheList() throws {
        continueAfterFailure = false
        let app = launch("own", extraArguments: ["-tab", "practice"] + Self.tipsSeen)
        let tile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Your own challenge'")).firstMatch
        reveal(tile, in: app)
        tile.tap()
        let waiting = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Waiting for you'")).firstMatch
        wait(for: waiting)
        app.buttons["Add a challenge"].tap()
        wait(for: app.buttons["Restore"])
        RunLoop.current.run(until: .now + 2)
        capture(app, name: "Own-plans")
        app.buttons["Not now"].firstMatch.tap()
        wait(for: waiting)
        RunLoop.current.run(until: .now + 1)
        waiting.tap()
        let slider = app.buttons["Slide to start"]
        wait(for: slider)
        RunLoop.current.run(until: .now + 1)
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)))
        wait(for: app.buttons["Skip"])
        app.buttons["Skip"].tap()
        wait(for: app.buttons["Okay, I'm going"])
        app.buttons["Okay, I'm going"].tap()
        let did = app.buttons["I did it"]
        wait(for: did)
        RunLoop.current.run(until: .now + 1)
        capture(app, name: "Own-list-under-way")
        try audit(app)
        did.tap()
        wait(for: app.buttons["Skip"])
        RunLoop.current.run(until: .now + 1)
        app.buttons["Skip"].tap()
        lightSpark(app)
        XCTAssertFalse(app.staticTexts["started.title"].exists)
    }

    func testOwnChallengeRehearsalReturnsChosenLineWithoutStarting() throws {
        continueAfterFailure = false
        let app = launch("own", extraArguments: Self.tipsSeen)
        let sign = app.buttons["own.sign"]
        reveal(sign, in: app)
        sign.tap()
        let practice = app.buttons["Practise it first"]
        reveal(practice, in: app)
        practice.tap()
        finishRehearsal(app, opening: "Hello, I'm calling to ask when you're open.", reply: "Saturday, please.")
        app.buttons["Back to my challenge"].tap()
        wait(for: app.staticTexts["own.title"])
        let line = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Hello, I'm calling to ask when you're open.")).firstMatch
        reveal(line, in: app)
        XCTAssertTrue(app.buttons["Slide to start"].exists)
        XCTAssertFalse(app.staticTexts["How nervous are you?"].exists)
    }

    /// Mockup 40: with no step left today, the way back is a real button and the list is honest.
    func testRehearsalDone() throws {
        let app = launch("growthRecap", extraArguments: ["-speechCard"])
        app.tabBars.buttons["Practice"].tap()
        let done = app.staticTexts["Rehearsal done."]
        wait(for: app.buttons["Practise with Pip"])
        let reason = app.staticTexts["practice.recommendation.reason"]
        wait(for: reason)
        XCTAssertTrue(reason.label.contains("A skill you haven't practised much lately"))
        app.buttons["Practise with Pip"].tap()
        for _ in 0..<12 where !done.exists {
            let submit = app.buttons["See how it might land"], tried = app.buttons["I tried it"], next = app.buttons["Continue"]
            if next.exists, next.isHittable {
                next.tap()
            } else if tried.exists, tried.isHittable {
                // Speaking is optional: the part can always be finished without it.
                wait(for: app.buttons["Start speaking"])
                capture(app, name: "Rehearsal-speak")
                try audit(app)
                XCTAssertTrue(tried.isEnabled)
                tried.tap()
            } else if submit.waitForExistence(timeout: 3) {
                if !submit.isEnabled { app.scrollViews.buttons.firstMatch.tap() }
                submit.tap()
            }
            _ = done.waitForExistence(timeout: 1)
        }
        wait(for: done)
        XCTAssertTrue(app.staticTexts["Chose a reply"].exists)
        capture(app, name: "rehearsal-done")
        try audit(app)
        app.buttons["Back to Practice"].tap()
        wait(for: app.buttons["Practise with Pip"])
    }

    /// Mockup 42: the guide's tips belong to the path their answer led to.
    func testSpeakingPathGuide() throws {
        let app = launch("fresh")
        reachFirstIdea(app, goal: "Speaking up in a group")
        app.buttons["Skip to the step"].tap()
        wait(for: app.buttons["Later"])
        app.buttons["Later"].tap()
        let guide = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Clear beginnings'")).firstMatch
        wait(for: guide)
        guide.tap()
        wait(for: app.buttons["Camp 1"])
        capture(app, name: "guide-top")
        reveal(app.buttons["Got it"], in: app)
        XCTAssertTrue(app.staticTexts["One sentence is enough"].exists)
        XCTAssertFalse(app.staticTexts["Small counts"].exists)
        capture(app, name: "guide-bottom")
        try audit(app)
    }

    /// Mockup 45: both exercises are reachable, and starting begins the one on screen.
    func testStepPageShowsTheOtherExercise() throws {
        let app = launch("ready")
        let details = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Gentle version' OR label == 'See details'")).firstMatch
        wait(for: details)
        details.tap()
        wait(for: app.buttons["Slide to start"])
        RunLoop.current.run(until: .now + 1)
        XCTAssertTrue(app.buttons["Slide to start"].isHittable, "Starting is in view without scrolling")
        capture(app, name: "step")
        let titles = ["Spend two minutes near people", "Thank one person"]
        let first = titles.first { app.staticTexts[$0].exists }
        let other = titles.first { $0 != first }!
        XCTAssertNotNil(first)
        app.buttons["How to do it"].tap()
        let swap = app.buttons["Show me the other exercise"]
        wait(for: swap)
        try audit(app)
        swap.tap()
        wait(for: app.staticTexts[other])
        capture(app, name: "step-other")
        slideToStart(app)
        XCTAssertTrue(app.staticTexts[other].waitForExistence(timeout: 5))
    }

    /// Mockup 46: a step rated too hard can be tried again from Practice, full screen.
    func testPracticeTryAgain() throws {
        let app = launch("growthRecap", extraArguments: ["-tab", "practice"])
        wait(for: app.buttons["Practise with Pip"])
        capture(app, name: "practice")
        openMorePractice(app)
        element("practice.again", in: app).tap()
        let again = app.buttons.matching(NSPredicate(format: "label CONTAINS 'felt too hard'")).firstMatch
        reveal(again, in: app)
        capture(app, name: "practice-lower")
        try audit(app)
        again.tap()
        wait(for: app.buttons["Leave rehearsal"])
        XCTAssertFalse(app.tabBars.firstMatch.isHittable)
        try audit(app)
    }

    func testRevisitSuggestionsCanBeHiddenAndReset() throws {
        continueAfterFailure = false
        let app = launch("growthRecap", extraArguments: ["-tab", "practice"])
        let homeOptions = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "practice.revisit.home.options.")).firstMatch
        reveal(homeOptions, in: app)
        let identifier = homeOptions.identifier
        let id = try XCTUnwrap(identifier.split(separator: ".").last)
        homeOptions.tap()
        let hide = app.buttons["Hide this suggestion"]
        wait(for: hide)
        hide.tap()
        XCTAssertTrue(app.buttons[identifier].waitForNonExistence(timeout: 5))
        openMorePractice(app)
        let again = element("practice.again", in: app)
        reveal(again, in: app)
        again.tap()
        let other = app.buttons["Other difficult steps"]
        reveal(other, in: app)
        other.tap()
        let savedStep = app.buttons["practice.revisit.\(id)"]
        reveal(savedStep, in: app)
        XCTAssertTrue(savedStep.exists, "Hiding a recommendation must not remove access")
        let reset = app.buttons["Reset revisit suggestions"]
        reveal(reset, in: app)
        reset.tap()
        let options = app.buttons["practice.revisit.options.\(id)"]
        reveal(options, in: app)
        XCTAssertTrue(options.exists)
    }

    func testSuggestedRevisitCompletesBeforeCooldownRemovesCard() throws {
        continueAfterFailure = false
        let app = launch("growthRecap", extraArguments: ["-tab", "practice"])
        let options = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "practice.revisit.home.options.")).firstMatch
        reveal(options, in: app)
        let id = try XCTUnwrap(options.identifier.split(separator: ".").last)
        let row = app.buttons["practice.revisit.home.\(id)"]
        reveal(row, in: app)
        row.tap()
        let tried = app.buttons["I tried it"]
        reveal(tried, in: app)
        tried.tap()
        wait(for: app.staticTexts["Rehearsal done."])
        XCTAssertTrue(app.buttons["Back to Practice"].exists)
        app.buttons["Back to Practice"].tap()
        wait(for: app.buttons["Practise with Pip"])
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
    }

    func testPracticeExplainsSkillSpecificRecommendation() throws {
        continueAfterFailure = false
        let app = launch("boundary", extraArguments: ["-tab", "practice"])
        let reason = app.staticTexts["practice.recommendation.reason"]
        reveal(reason, in: app)
        XCTAssertTrue(reason.label.contains("For step 6"))
        XCTAssertTrue(reason.label.contains("Skill:"))
        let expectedTitles = ["Look for a middle way", "Change an earlier agreement"]
        XCTAssertTrue(expectedTitles.contains { app.staticTexts[$0].exists })
        capture(app, name: "Practice-personalized")
        try audit(app, types: .sufficientElementDescription)
    }

    /// Mockups 38 and 41.
    func testJournalAndPicture() throws {
        let app = launch("ready", extraArguments: ["-tab", "growth"])
        reveal(app.buttons["Show a friend"], in: app)
        app.buttons["Show a friend"].tap()
        wait(for: element("share.picture", in: app))
        try audit(app)
        app.buttons["Not now"].tap()
        reveal(app.buttons["All entries"], in: app)
        app.buttons["All entries"].tap()
        wait(for: app.staticTexts["Journal"])
        capture(app, name: "journal")
        try audit(app)
    }

    private func growthElement(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        let element = app.descendants(matching: .any).matching(identifier: identifier).firstMatch
        wait(for: element)
        return element
    }

    private func assertRecap(_ app: XCUIApplication) {
        let steps = growthElement("growth.stat.steps", in: app).label
        let week = growthElement("growth.stat.week", in: app).label
        let copy = growthElement("growth.recap.versions", in: app).label + " "
            + growthElement("growth.recap.ratings", in: app).label
        XCTAssertNotNil(steps.range(of: #"(?s)(?:^|\D)6\D*?60\D*steps done"#, options: .regularExpression), steps)
        XCTAssertNotNil(week.range(of: #"(?s)(?:^|\D)5\D*steps · last 7 days"#, options: .regularExpression), week)
        for expected in ["2 standard", "2 gentle",
                         "1 private", "1 too easy", "2 just right", "1 too hard"] {
            XCTAssertTrue(copy.contains(expected), "Missing \(expected) in recap: \(copy)")
        }
        XCTAssertFalse(copy.contains("2 too hard"), "Older rating must not appear: \(copy)")
        let nerves = growthElement("growth.recap.nerves", in: app).label
        for expected in ["2 less nervous", "1 as nervous", "1 more nervous"] {
            XCTAssertTrue(nerves.contains(expected), "Missing paired observation \(expected): \(nerves)")
        }
    }

    private func capture(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// It ends the page, just above the pinned Continue. Half under it, a tap lands on Continue instead.
    private func tapLater(_ app: XCUIApplication) {
        let later = app.buttons["Later, or not sure"]
        reveal(later, in: app)
        app.swipeUp()
        XCTAssertLessThanOrEqual(later.frame.maxY, app.buttons["Continue"].frame.minY + 1, "Continue covers it")
        later.tap()
    }

    /// `above`: the control is known to be higher on the page, so go straight there.
    private func reveal(_ element: XCUIElement, in app: XCUIApplication, above: Bool = false) {
        if !above {
            for _ in 0..<8 where !element.exists || !element.isHittable { app.swipeUp() }
        }
        for _ in 0..<(above ? 16 : 8) where !element.exists || !element.isHittable { app.swipeDown() }
        XCTAssertTrue(element.exists && element.isHittable, "Control not reachable: \(element)")
    }

    private func checkMonthNavigation(_ app: XCUIApplication, largeText: Bool) {
        let calendar = app.descendants(matching: .any).matching(identifier: largeText
            ? "growth.calendar.list" : "growth.calendar.grid").firstMatch
        let previous = app.buttons["Previous month"]
        let next = app.buttons["Next month"]
        if !largeText {
            let month = app.buttons["Show the month"]
            reveal(month, in: app)
            month.tap()
        }
        reveal(previous, in: app)
        wait(for: calendar)
        XCTAssertTrue(previous.isEnabled)
        XCTAssertFalse(next.isEnabled)
        previous.tap()
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: next)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 5), .completed)
        next.tap()
        let disabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == false"), object: next)
        XCTAssertEqual(XCTWaiter.wait(for: [disabled], timeout: 5), .completed)
        reveal(growthElement("growth.stat.steps", in: app), in: app, above: true)
        assertRecap(app)
        reveal(previous, in: app)
    }

    func testGrowth() throws {
        let app = launch("growthRecap", extraArguments: ["-tab", "growth"])
        assertRecap(app)
        capture(app, name: "Growth-default")
        try audit(app)
        checkMonthNavigation(app, largeText: false)
        capture(app, name: "Growth-default-calendar")
        try audit(app, types: [.hitRegion, .textClipped, .sufficientElementDescription])
    }

    func testGrowthAX3Calendar() throws {
        try checkGrowthLargeText(category: "UICTContentSizeCategoryAccessibilityXL", name: "AX3")
    }

    func testGrowthAX5Calendar() throws {
        try checkGrowthLargeText(category: "UICTContentSizeCategoryAccessibilityXXXL", name: "AX5")
    }

    private func checkGrowthLargeText(category: String, name: String) throws {
        continueAfterFailure = false
        let app = launch("growthRecap", extraArguments: ["-tab", "growth",
            "-UIPreferredContentSizeCategoryName", category])
        assertRecap(app)
        capture(app, name: "Growth-\(name)-recap")
        checkMonthNavigation(app, largeText: true)
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "growth.calendar.grid").firstMatch.exists,
                       "Accessibility sizes must not render the capped grid")
        capture(app, name: "Growth-\(name)-calendar")
        try audit(app, types: [.hitRegion, .textClipped, .sufficientElementDescription])
    }

    /// The main pages after dark. The other tests run in whichever mode the phone is in.
    func testMainPagesAtNight() throws {
        let before = XCUIDevice.shared.appearance
        XCUIDevice.shared.appearance = .dark
        defer { XCUIDevice.shared.appearance = before }
        let app = launch("ready")
        for page in ["Climb", "Practice", "Growth", "You"] {
            app.tabBars.buttons[page].tap()
            capture(app, name: "Night-\(page)")
            try audit(app)
        }
    }

    func testPlansPageAtNight() throws {
        let before = XCUIDevice.shared.appearance
        XCUIDevice.shared.appearance = .dark
        defer { XCUIDevice.shared.appearance = before }
        let app = launch("campLimit", extraArguments: ["-noPrices"])
        wait(for: app.buttons["Keep climbing"])
        app.buttons["Keep climbing"].tap()
        wait(for: app.buttons["Try again"])
        capture(app, name: "Night-plans")
        try audit(app)
    }

    func testWidgetQuestionAtNight() throws {
        let before = XCUIDevice.shared.appearance
        XCUIDevice.shared.appearance = .dark
        defer { XCUIDevice.shared.appearance = before }
        let app = launch("ready", extraArguments: ["-widgetOffer"])
        wait(for: app.staticTexts["Show your sparks on the widget?"])
        capture(app, name: "Night-widget-question")
        try audit(app)
    }

    func testHigherTrailAtNight() throws {
        let before = XCUIDevice.shared.appearance
        XCUIDevice.shared.appearance = .dark
        defer { XCUIDevice.shared.appearance = before }
        for part in ["forest", "snow"] {
            let app = launch(part)
            capture(app, name: "Night-\(part)")
            try audit(app)
            app.terminate()
        }
    }

    func testReminders() throws {
        let app = launch("ready")
        app.tabBars.buttons["You"].tap()
        // Below the profile card and the paths, so it may need a scroll.
        let row = app.buttons["Daily reminder"]
        reveal(row, in: app)
        row.tap()
        wait(for: app.textFields.firstMatch)
        // Reachable without scrolling, clear of the tab bar.
        let save = app.buttons.matching(NSPredicate(format: "label IN %@", ["Turn on reminder", "Update reminder"])).firstMatch
        wait(for: save)
        XCTAssertTrue(save.isHittable)
        XCTAssertLessThanOrEqual(save.frame.maxY, app.tabBars.firstMatch.frame.minY)
        try audit(app)
        capture(app, name: "Reminders-top")
        let names = app.switches["reminder.namesStep"].firstMatch
        reveal(names, in: app)
        XCTAssertEqual(names.value as? String, "1")
        for _ in 0..<3 { app.swipeUp() }
        capture(app, name: "Reminders-bottom")
    }

    func testRemindersLargeText() throws {
        let app = launch("ready", extraArguments: ["-tab", "you",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let row = app.buttons["Daily reminder"]
        reveal(row, in: app)
        row.tap()
        let save = app.buttons.matching(NSPredicate(format: "label IN %@", ["Turn on reminder", "Update reminder"])).firstMatch
        reveal(save, in: app)
        capture(app, name: "Reminders-large-text")
    }

    /// A point on the trail's 390 × 844 drawing, as the scene places it: full width, from the bottom up.
    private func trailPoint(_ x: CGFloat, _ y: CGFloat, in app: XCUIApplication) -> XCUICoordinate {
        let frame = app.windows.firstMatch.frame
        let s = frame.width / 390
        return app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: x * s, dy: frame.height - (844 - y) * s))
    }

    private func closeTips(_ app: XCUIApplication) {
        while app.buttons["Got it"].waitForExistence(timeout: 1.5) { app.buttons["Got it"].tap() }
    }

    /// Pip answers, and the "Next" chip shows that step (boards 277 and 278). Neither one counts as progress.
    func testTouchingPipAndTheNextStep() throws {
        continueAfterFailure = false
        let app = launch("ready")
        let trail = element("trailScene", in: app)
        wait(for: app.buttons["Start"])
        closeTips(app)
        let before = trail.value as? String
        for number in 1...3 {
            trailPoint(222, 560, in: app).tap()
            capture(app, name: "Touch-pip-\(number)")
        }
        XCTAssertEqual(trail.value as? String, before, "Touching Pip must not change the climb")
        XCTAssertTrue(app.buttons["Start"].isHittable)
        trailPoint(60, 500, in: app).tap()
        wait(for: app.staticTexts["next.title"])
        XCTAssertTrue(app.staticTexts["It opens after step 4."].exists)
        XCTAssertFalse(app.buttons["Start"].isHittable, "The next step can be read, not started")
        RunLoop.current.run(until: .now + 0.6)
        capture(app, name: "Touch-next")
        try audit(app)
        app.buttons["Got it"].tap()
        XCTAssertTrue(app.staticTexts["next.title"].waitForNonExistence(timeout: 3))
        RunLoop.current.run(until: .now + 0.6)
        trailPoint(60, 500, in: app).tap()
        wait(for: app.buttons["All 60 steps"])
        app.buttons["All 60 steps"].tap()
        wait(for: app.navigationBars["All steps"])
        XCTAssertEqual(trail.exists ? trail.value as? String : before, before)
    }

    /// A camp's chip opens that camp, one stop away and two.
    func testCampChipOpensItsCamp() throws {
        continueAfterFailure = false
        for seed in ["boundary", "welcomeBack"] {
            let app = launch(seed)
            let chip = app.buttons["Camp 1 · Step 7"]
            wait(for: chip)
            closeTips(app)
            capture(app, name: "Touch-camp-\(seed)")
            XCTAssertTrue(chip.isHittable, "Something covers the camp chip")
            chip.tap()
            wait(for: app.buttons["Camp 1"])
            XCTAssertTrue(app.buttons["Camp 1"].isSelected)
            app.terminate()
        }
    }

    /// A stone ahead says its number, the flag how far it is, the hills only ripple, and the tent opens
    /// its camp (board 280). None of it counts as progress.
    func testTouchingTheMountain() throws {
        continueAfterFailure = false
        let app = launch("ready")
        let trail = element("trailScene", in: app)
        wait(for: app.buttons["Start"])
        closeTips(app)
        let before = trail.value as? String
        trailPoint(150, 430, in: app).tap()
        wait(for: app.staticTexts["Step 6"])
        capture(app, name: "Touch-stone")
        trailPoint(200, 156, in: app).tap()
        wait(for: app.staticTexts["57 steps to the top"])
        capture(app, name: "Touch-flag")
        XCTAssertTrue(app.staticTexts["57 steps to the top"].waitForNonExistence(timeout: 6))
        trailPoint(322, 318, in: app).tap()
        capture(app, name: "Touch-cloud")
        XCTAssertEqual(trail.value as? String, before, "Touching the mountain must not change the climb")
        XCTAssertTrue(app.buttons["Start"].isHittable)
        trailPoint(175, 368, in: app).tap()
        wait(for: app.buttons["Camp 1"])
        XCTAssertTrue(app.buttons["Camp 1"].isSelected)
    }

    /// At the end of the free steps and at the summit, the platform opens what was kept from that step (board 279).
    func testTouchingADonePlatform() throws {
        continueAfterFailure = false
        for (seed, step) in [("campLimit", 7), ("summit", 60)] {
            let app = launch(seed)
            wait(for: app.tabBars.buttons["Climb"])
            closeTips(app)
            RunLoop.current.run(until: .now + 2)
            capture(app, name: "Touch-done-\(seed)")
            let platform = element("trail.done", in: app)
            wait(for: platform)
            XCTAssertTrue(platform.isHittable, "Something covers the platform")
            // Its front edge: Pip stands on the rest.
            platform.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65)).tap()
            wait(for: app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] %@", "Step \(step) ·")).firstMatch)
            RunLoop.current.run(until: .now + 0.6)
            capture(app, name: "Touch-kept-\(seed)")
            app.terminate()
        }
    }

    /// A step's page is as tall as what was kept from it: a short one leaves no gap, a full one hides no button.
    func testAKeptStepFitsItsPage() throws {
        let app = launch("campEve")
        wait(for: app.buttons["Start"])
        closeTips(app)
        app.buttons["6 sparks, 6 days in a row"].tap()
        wait(for: app.navigationBars["All steps"])
        for step in [1, 2, 5] {
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(step). ")).firstMatch.tap()
            let last = app.buttons.matching(NSPredicate(format: "label IN {'Add a note', 'Edit note'}")).firstMatch
            wait(for: last)
            RunLoop.current.run(until: .now + 1.5)
            capture(app, name: "Kept-\(step)")
            let gap = app.windows.firstMatch.frame.maxY - last.frame.maxY
            XCTAssertTrue(last.isHittable)
            XCTAssertLessThan(gap, 80, "Step \(step) leaves a gap")
            // The list behind has a Done of its own.
            let done = app.buttons.matching(identifier: "Done").allElementsBoundByIndex.first { $0.isHittable }
            try XCTUnwrap(done, "No Done to tap").tap()
            XCTAssertTrue(last.waitForNonExistence(timeout: 3))
        }
    }

    /// Asleep once the day is done, Pip still answers, and quietly.
    func testTouchingPipAsleep() throws {
        let app = launch("growthRecap")
        wait(for: app.tabBars.buttons["Climb"])
        closeTips(app)
        if app.buttons["Done"].exists { app.buttons["Done"].tap() }
        RunLoop.current.run(until: .now + 2)
        capture(app, name: "Touch-asleep-before")
        // The tall card lifts the scene, so this is where Pip is on the screen.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.47)).tap()
        RunLoop.current.run(until: .now + 1)
        capture(app, name: "Touch-asleep")
    }

    /// Choosing a path in You goes to its trail, where Pip says where you left off.
    func testSwitchingPathGoesToItsTrail() throws {
        continueAfterFailure = false
        let app = launch("ready", extraArguments: ["-tab", "you"])
        let trail = app.descendants(matching: .any).matching(identifier: "trailScene").firstMatch
        /// Pip speaks once he has landed.
        func waitForPip(_ line: String) {
            let says = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", line), object: trail)
            XCTAssertEqual(XCTWaiter.wait(for: [says], timeout: 3), .completed, "\(trail.value ?? "")")
        }
        func choose(_ title: String) {
            let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
            reveal(row, in: app)
            row.tap()
            agreeToSwitch(app)
        }
        choose("Public speaking")
        wait(for: app.staticTexts["Public speaking"])
        wait(for: trail)
        XCTAssertTrue(app.tabBars.buttons["Climb"].isSelected)
        waitForPip("A new climb.")
        RunLoop.current.run(until: .now + 2)
        try audit(app)
        // Back to a trail already begun.
        app.tabBars.buttons["You"].tap()
        choose("Social confidence")
        wait(for: app.staticTexts["Social confidence"])
        waitForPip("Last time: Say hello to someone")
    }

    /// The move slowed down eight times, to act while Pip is in the air.
    func testPathSwitchCanBeSkippedOrLeft() throws {
        continueAfterFailure = false
        let app = launch("ready", extraArguments: ["-tab", "you", "-slowTravel", "8"])
        let trail = app.descendants(matching: .any).matching(identifier: "trailScene").firstMatch
        func arrived() -> Bool { (trail.value as? String ?? "").contains("A new climb.") }
        func choose(_ title: String) {
            let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
            reveal(row, in: app)
            row.tap()
            agreeToSwitch(app)
            wait(for: trail)
        }
        choose("Public speaking")
        XCTAssertFalse(arrived(), "The move was over before the tap")
        capture(app, name: "Travel-midway")
        // A tap anywhere ends it, and doesn't press what's underneath.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).tap()
        XCTAssertTrue(arrived(), "A tap should end the move")
        XCTAssertTrue(app.buttons["Start"].isHittable)
        // Leaving mid-move must not strand Pip or the page in the air.
        app.tabBars.buttons["You"].tap()
        choose("Assertiveness")
        XCTAssertFalse(arrived(), "The move was over before leaving")
        app.tabBars.buttons["Practice"].tap()
        app.tabBars.buttons["Climb"].tap()
        wait(for: app.staticTexts["Assertiveness"])
        XCTAssertTrue(app.buttons["Start"].isHittable)
        capture(app, name: "Travel-left")
    }

    /// At the largest sizes the Climb is a list without a trail: the page fades and nothing flies.
    func testPathSwitchLargeText() throws {
        let app = launch("ready", extraArguments: ["-tab", "you", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Public speaking'")).firstMatch
        reveal(row, in: app)
        row.tap()
        wait(for: app.buttons["Stay here"])
        capture(app, name: "Switch-largeText")
        agreeToSwitch(app)
        wait(for: app.staticTexts["Public speaking"])
        wait(for: app.buttons["Start"])
        capture(app, name: "Travel-largeText")
    }

    private func agreeToSwitch(_ app: XCUIApplication) {
        let yes = app.buttons["Switch path"]
        wait(for: yes)
        reveal(yes, in: app)
        yes.tap()
    }

    /// A stray tap on a path changes nothing until they say so.
    func testSwitchingPathAsksFirst() throws {
        let app = launch("ready", extraArguments: ["-tab", "you"])
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Public speaking'")).firstMatch
        reveal(row, in: app)
        capture(app, name: "You-scrolled")
        row.tap()
        wait(for: app.buttons["Switch path"])
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'You start at step 1'")).firstMatch.exists)
        capture(app, name: "Switch-ask")
        // `testSecondPathLargeText` audits this page covering the whole screen.
        try audit(app, overList: true)
        // Beside the words, where a thumb lands: the whole row is the button.
        app.buttons["Stay here"].coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["Switch path"].waitForNonExistence(timeout: 3))
        XCTAssertTrue(app.tabBars.buttons["You"].isSelected)
        // The audit's text size check can leave the list scrolled past the paths.
        reveal(row, in: app, above: true)
        XCTAssertNotEqual(row.value as? String, "Current path")
    }

    private func tapPath(_ title: String, in app: XCUIApplication) {
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        reveal(row, in: app)
        row.tap()
    }

    /// Said before it happens: the second path is free, the third isn't.
    func testSecondPathIsFreeAndSaysSo() throws {
        let app = launch("ready", extraArguments: ["-tab", "you"])
        tapPath("Public speaking", in: app)
        wait(for: app.buttons["Switch path"])
        XCTAssertTrue(app.staticTexts["This is your free second path. The third comes with Pro."].exists)
        RunLoop.current.run(until: .now + 1)
        capture(app, name: "Path-second")
        // `testSecondPathLargeText` audits this page covering the whole screen.
        try audit(app, overList: true)
    }

    func testSecondPathLargeText() throws {
        let app = launch("ready", extraArguments: ["-tab", "you"] + largeText)
        tapPath("Public speaking", in: app)
        wait(for: element("switch.note", in: app))
        RunLoop.current.run(until: .now + 1)
        try audit(app, types: [.elementDetection, .hitRegion, .textClipped, .sufficientElementDescription])
        reveal(app.buttons["Stay here"], in: app)
    }

    func testThirdPathComesWithPro() throws {
        let app = launch("twoPaths", extraArguments: ["-tab", "you"])
        tapPath("Assertiveness", in: app)
        wait(for: app.staticTexts["Assertiveness comes with Pro"])
        XCTAssertFalse(app.buttons["Switch path"].exists)
        RunLoop.current.run(until: .now + 1)
        capture(app, name: "Path-third")
        try audit(app, overList: true)
        app.buttons["Stay here"].tap()
        XCTAssertTrue(app.buttons["Stay here"].waitForNonExistence(timeout: 3))
        capture(app, name: "Path-rows")
        // The two free ones stay open, with nothing more to say.
        tapPath("Public speaking", in: app)
        wait(for: app.buttons["Switch path"])
        XCTAssertFalse(app.descendants(matching: .any)["switch.note"].exists)
        app.buttons["Stay here"].tap()
        XCTAssertTrue(app.buttons["Stay here"].waitForNonExistence(timeout: 3))
        tapPath("Assertiveness", in: app)
        wait(for: app.staticTexts["Assertiveness comes with Pro"])
        app.buttons["See plans"].firstMatch.tap()
        wait(for: app.staticTexts["Open all three paths"])
        RunLoop.current.run(until: .now + 1)
        capture(app, name: "Path-plans")
    }

    func testPathsAfterProEnds() throws {
        let app = launch("threePaths", extraArguments: ["-tab", "you"])
        tapPath("Public speaking", in: app)
        wait(for: app.buttons["Switch path"])
        XCTAssertTrue(app.staticTexts["Without Pro, two paths stay open: this one and Social confidence."].exists)
        RunLoop.current.run(until: .now + 1)
        capture(app, name: "Path-keep")
        agreeToSwitch(app)
        // You names the path too: the trip is over once Climb is the page on screen.
        let climb = expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: app.tabBars.buttons["Climb"])
        self.wait(for: [climb], timeout: 15)
        RunLoop.current.run(until: .now + 1)
        app.tabBars.buttons["You"].tap()
        tapPath("Assertiveness", in: app)
        wait(for: app.staticTexts["Assertiveness comes with Pro"])
    }

    func testThirdPathLargeText() throws {
        let app = launch("twoPaths", extraArguments: ["-tab", "you", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        tapPath("Assertiveness", in: app)
        wait(for: app.staticTexts["Assertiveness comes with Pro"])
        RunLoop.current.run(until: .now + 1)
        capture(app, name: "Path-third-AX5")
        let stay = app.buttons["Stay here"]
        reveal(stay, in: app)
        XCTAssertTrue(stay.isHittable)
        capture(app, name: "Path-third-AX5-end")
    }

    /// Name and goal are added on You, never asked for, and "Not now" keeps nothing.
    func testProfileIsAddedOnYou() throws {
        continueAfterFailure = false
        let app = launch("ready", extraArguments: ["-tab", "you"])
        let add = app.buttons["Add your name and photo"]
        wait(for: add)
        XCTAssertTrue(app.staticTexts["Hello there"].exists)
        capture(app, name: "Profile-empty")
        add.tap()
        let name = app.textFields["Name"]
        wait(for: name)
        RunLoop.current.run(until: .now + 1)
        capture(app, name: "Profile-edit")
        XCTAssertTrue(app.buttons["Not now"].isHittable, "The whole page should fit")
        try audit(app)
        name.tap()
        name.typeText("Nobody")
        app.buttons["Not now"].tap()
        wait(for: add)
        add.tap()
        wait(for: name)
        name.tap()
        name.typeText("Alex\n")
        app.typeText("Speaking up in meetings\n")
        app.buttons["Save"].tap()
        wait(for: app.staticTexts["Alex"])
        XCTAssertTrue(app.buttons["Edit profile"].exists)
        XCTAssertFalse(add.exists)
        capture(app, name: "Profile-filled")
        try audit(app)
    }

    /// A picture from the library shows on the page, is saved, and can be taken away again.
    func testProfilePhotoIsAddedAndRemoved() throws {
        continueAfterFailure = false
        let app = launch("ready", extraArguments: ["-tab", "you"])
        wait(for: app.buttons["Add your name and photo"])
        app.buttons["Add your name and photo"].tap()
        wait(for: app.buttons["Add photo"])
        RunLoop.current.run(until: .now + 1)
        app.buttons["Add photo"].tap()
        wait(for: app.buttons["Choose photo"].firstMatch)
        capture(app, name: "Photo-ask")
        app.buttons["Choose photo"].firstMatch.tap()
        let first = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 15))
        RunLoop.current.run(until: .now + 1)
        first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        wait(for: app.buttons["Change photo"])
        XCTAssertTrue(app.buttons["Not now"].isHittable)
        capture(app, name: "Photo-chosen")
        app.buttons["Save"].tap()
        wait(for: app.buttons["Edit profile"])
        RunLoop.current.run(until: .now + 1)
        capture(app, name: "Photo-saved")
        app.buttons["Edit profile"].tap()
        wait(for: app.buttons["Change photo"])
        app.buttons["Change photo"].tap()
        wait(for: app.buttons["Remove photo"].firstMatch)
        app.buttons["Remove photo"].firstMatch.tap()
        wait(for: app.buttons["Add photo"])
        app.buttons["Save"].tap()
        wait(for: app.buttons["Add your name and photo"])
    }

    func testProfileLargeText() throws {
        let app = launch("ready", extraArguments: ["-tab", "you", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let add = app.buttons["Add your name and photo"]
        wait(for: add)
        capture(app, name: "Profile-large")
        reveal(add, in: app)
        add.tap()
        wait(for: app.textFields["Name"])
        capture(app, name: "Profile-large-edit")
        let save = app.buttons["Save"]
        for _ in 0..<6 where !save.isHittable { app.swipeUp() }
        XCTAssertTrue(save.isHittable)
    }

    func testYou() throws {
        let app = launch("ready")
        app.tabBars.buttons["You"].tap()
        wait(for: app.buttons["See plans"])
        try audit(app)
        // Board 133: scrolled content fades out under the clock.
        let list = app.collectionViews.firstMatch
        list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
            .press(forDuration: 0.1, thenDragTo: list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)))
        capture(app, name: "You-scrolled")
        let policy = app.buttons["Privacy policy"]
        reveal(policy, in: app)
        capture(app, name: "You-about")
        policy.tap()
        wait(for: app.staticTexts["The short version"])
        try audit(app)
    }
}


/// These are actual StoreKit 2 transactions in Xcode's local simulator
/// environment, never live purchases or production App Store credentials.
/// Run serially: SKTestSession controls the shared local test environment.
@MainActor
final class StoreKitFlowTests: XCTestCase {
    private static let lifetime = "com.dantopspin.boldshift.pro.lifetime"
    private static let monthly = "com.dantopspin.boldshift.pro.monthly"
    private static let weekly = "com.dantopspin.boldshift.pro.weekly"

    private func session() throws -> SKTestSession {
        #if targetEnvironment(simulator)
        let config = try XCTUnwrap(Bundle(for: StoreKitFlowTests.self)
            .url(forResource: "BoldShift", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: config)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        continueAfterFailure = false
        return session
        #else
        throw XCTSkip("Local StoreKit tests run on an iPhone simulator only.")
        #endif
    }

    private func launchCampLimit() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-seed", "campLimit", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        return app
    }

    private func wait(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 25), "Expected StoreKit UI: \(element)", file: file, line: line)
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        wait(element)
        for _ in 0..<3 where !element.isHittable { app.swipeUp() }
        for _ in 0..<3 where !element.isHittable { app.swipeDown() }
        XCTAssertTrue(element.isHittable, "Expected reachable control: \(element)")
    }

    /// The interview's steps once more, after the summit: one a day, from Practice.
    func testDoingAnEventsStepsAgain() async throws {
        let session = try session()
        _ = try await session.buyProduct(identifier: Self.lifetime)
        let app = XCUIApplication()
        app.launchArguments = ["-seed", "again", "-tab", "practice", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        defer { app.terminate(); session.clearTransactions(); session.resetToDefaultState() }
        let row = app.buttons["event.steps"]
        wait(row)
        XCTAssertEqual(row.label, "Start day 2")
        let day = app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", "Your interview · Day 2 of 7")).firstMatch
        XCTAssertTrue(day.exists)
        let rehearsal = app.buttons["practice.rehearsal"]
        wait(rehearsal)
        XCTAssertTrue(rehearsal.label.contains("For your preparation"))
        XCTAssertFalse(app.buttons["practice.summit.start"].exists)
        keep(app, "Again-practice")
        row.tap()
        wait(app.staticTexts["repeat.title"])
        keep(app, "Again-step")
        let slide = app.buttons["Slide when it's done"]
        wait(slide)
        slide.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: slide.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)))
        wait(app.staticTexts["Done for today"])
        keep(app, "Again-done")
        app.buttons["Done"].tap()
        wait(row)
        // The main card is Pip's suggestion again; what they're getting ready for is a row.
        XCTAssertTrue(row.label.contains("Done for today"), row.label)
        XCTAssertTrue(app.buttons["Practise with Pip"].exists)
        XCTAssertFalse(app.buttons["practice.summit.start"].exists, "Do not displace the active plan after today's practice")
        keep(app, "Again-practice-done")
    }

    /// A rejected completion must leave the same practice and version on screen,
    /// with a fresh slide for the retry. Only the successful retry earns a day.
    func testPreparationCompletionCanRetryAfterRejectedSave() async throws {
        let session = try session()
        _ = try await session.buyProduct(identifier: Self.lifetime)
        let app = XCUIApplication()
        app.launchArguments = ["-seed", "preparation", "-tab", "practice", "-failRepeatSaveOnce",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        defer { app.terminate(); session.clearTransactions(); session.resetToDefaultState() }
        let row = app.buttons["event.steps"]
        wait(row)
        XCTAssertEqual(row.label, "Start day 2")
        row.tap()
        let title = app.staticTexts["repeat.title"]
        wait(title)
        let originalTitle = title.label
        let instruction = app.staticTexts["repeat.instruction"]
        wait(instruction)
        let originalInstruction = instruction.label
        let version = app.descendants(matching: .any)["preparation.version"].firstMatch
        reveal(version, in: app)
        version.tap()
        wait(app.buttons["Gentle"])
        app.buttons["Gentle"].tap()
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", originalInstruction), object: instruction)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 5), .completed)
        let gentleInstruction = instruction.label
        let slide = app.buttons["Slide when it's done"]
        func finishSlide() {
            wait(slide)
            slide.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5))
                .press(forDuration: 0.1, thenDragTo: slide.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)))
        }
        finishSlide()
        wait(app.staticTexts["repeat.saveFailed"])
        XCTAssertEqual(title.label, originalTitle)
        XCTAssertEqual(instruction.label, gentleInstruction)
        XCTAssertFalse(app.staticTexts["Done for today"].exists)
        finishSlide()
        wait(app.staticTexts["Done for today"])
        app.buttons["Done"].tap()
        wait(row)
        XCTAssertTrue(row.label.contains("Done for today"))
        app.terminate()
        app.launchArguments += ["-preserveSeed"]
        app.launch()
        wait(row)
        XCTAssertTrue(row.label.contains("Done for today"))
        app.tabBars.buttons["Growth"].tap()
        let history = app.descendants(matching: .any)["growth.prepared"].firstMatch
        reveal(history, in: app)
        history.tap()
        wait(app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "2 of 14 practices")).firstMatch)
    }

    /// Bought on the way to a presentation: back to that plan, which is now open, then its first step.
    func testBuyingFromAPresentationPlanReturnsToIt() throws {
        let session = try session()
        let app = XCUIApplication()
        app.launchArguments = ["-seed", "speakingLimit", "-tab", "you", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        defer { app.terminate(); session.clearTransactions(); session.resetToDefaultState() }
        wait(app.buttons["you.event"])
        app.buttons["you.event"].tap()
        reveal(app.buttons["A presentation"], in: app)
        app.buttons["A presentation"].tap()
        app.buttons["Continue"].tap()
        wait(app.buttons["event.day.9"])
        app.buttons["event.day.9"].tap()
        app.buttons["Continue"].tap()
        let climb = app.descendants(matching: .any)["ready.climb"].firstMatch
        wait(climb)
        climb.tap()
        wait(app.buttons["Skip"])
        app.buttons["Skip"].tap()
        wait(app.buttons["Just count down the days"])
        app.buttons.matching(identifier: "See plans").allElementsBoundByIndex.last { $0.isHittable }?.tap()
        let plan = app.buttons["pro.plan." + Self.lifetime]
        wait(plan)
        plan.tap()
        reveal(app.buttons["Get Lifetime for $99.99"], in: app)
        app.buttons["Get Lifetime for $99.99"].tap()
        wait(app.staticTexts["The whole trail is open."])
        XCTAssertFalse(app.buttons["Go to step 8"].exists)
        app.buttons["Back to my plan"].tap()
        wait(app.buttons["Start climbing"])
        XCTAssertFalse(app.staticTexts["These steps come with Pro"].exists)
        app.buttons["Start climbing"].tap()
        wait(app.buttons["9 days to go"])
        wait(app.staticTexts["Say your opening line"])
    }

    private func keep(_ app: XCUIApplication, _ name: String) {
        RunLoop.current.run(until: .now + 1)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func launchOffer(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-seed", "campLimit", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + extra
        app.launch()
        return app
    }

    private func openAndClosePlans(_ app: XCUIApplication, from button: String) {
        wait(app.buttons[button].firstMatch)
        app.buttons[button].firstMatch.tap()
        wait(app.buttons["pro.plan." + Self.lifetime])
        app.buttons["Not now"].firstMatch.tap()
    }

    /// Boards 185 and 186: closing the plans brings the welcome price once that day, then the free things.
    func testWelcomeOfferOnceADayThenAQuietWeek() throws {
        let session = try session()
        let app = launchOffer()
        defer { app.terminate(); session.clearTransactions(); session.resetToDefaultState() }
        openAndClosePlans(app, from: "Keep climbing")
        wait(app.staticTexts["A welcome price for you"])
        XCTAssertTrue(app.descendants(matching: .any)["welcome.price"].firstMatch.label.contains("$59.99"))
        XCTAssertTrue(app.descendants(matching: .any)["welcome.price"].firstMatch.label.contains("$99.99"))
        keep(app, "Welcome-offer")
        try app.performAccessibilityAudit(for: [.contrast, .dynamicType, .sufficientElementDescription, .textClipped, .hitRegion]) { issue in
            // The trail behind the sheet is dimmed on purpose.
            issue.element.map { !$0.isHittable } ?? true
        }
        app.buttons["No thanks"].tap()
        wait(app.staticTexts["What's free today"])
        keep(app, "Quiet-week")
        openAndClosePlans(app, from: "Camp 2 with Pro")
        wait(app.staticTexts["What's free today"])
        XCTAssertFalse(app.staticTexts["A welcome price for you"].waitForExistence(timeout: 3), "Once a day")
    }

    /// Board 254: opened from You, the page is about their goal, and closing it may bring the same offer.
    func testWelcomeOfferAfterPlansFromYou() throws {
        let session = try session()
        let app = launchOffer(["-tab", "you", "-goal", "conversation"])
        defer { app.terminate(); session.clearTransactions(); session.resetToDefaultState() }
        reveal(app.buttons["See plans"], in: app)
        app.buttons["See plans"].tap()
        wait(app.buttons["pro.plan." + Self.lifetime])
        wait(app.staticTexts["Make starting a conversation easier"])
        keep(app, "Plans-goal")
        app.buttons["Not now"].firstMatch.tap()
        wait(app.staticTexts["A welcome price for you"])
        app.buttons["No thanks"].tap()
        wait(app.buttons["See plans"])
        // Still once a day, wherever the plans open next.
        app.tabBars.buttons["Climb"].tap()
        openAndClosePlans(app, from: "Camp 2 with Pro")
        XCTAssertFalse(app.buttons["No thanks"].waitForExistence(timeout: 3))
    }

    func testWelcomeOfferAfterPlansFromOwnChallenges() throws {
        let session = try session()
        let app = launchOffer(["-tab", "practice"])
        defer { app.terminate(); session.clearTransactions(); session.resetToDefaultState() }
        let tile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Your own challenge'")).firstMatch
        reveal(tile, in: app)
        tile.tap()
        wait(app.buttons["A phone call"])
        app.buttons["A phone call"].tap()
        let words = app.textFields["own.words"]
        wait(words)
        words.tap()
        words.typeText("the landlord")
        app.buttons["That's the one"].tap()
        wait(app.staticTexts["own.title"])
        app.buttons["Not now"].tap()
        wait(tile)
        tile.tap()
        openAndClosePlans(app, from: "Add a challenge")
        wait(app.staticTexts["A welcome price for you"])
        app.buttons["No thanks"].tap()
        wait(app.buttons["Add a challenge"])
    }

    /// Board 187, and the purchase itself.
    func testLastWelcomeOfferCanBeBought() throws {
        let session = try session()
        let app = launchOffer(["-pro.welcomeShown", "2", "-pro.welcomeDay", "1"])
        defer { app.terminate(); session.clearTransactions(); session.resetToDefaultState() }
        openAndClosePlans(app, from: "Keep climbing")
        wait(app.staticTexts["One last time, the welcome price"])
        keep(app, "Welcome-last")
        app.buttons["Get Lifetime for $59.99"].tap()
        wait(app.staticTexts["The whole trail is open."])
        keep(app, "Welcome-bought")
        XCTAssertEqual(session.allTransactions().map(\.productIdentifier), [Self.lifetime + ".welcome"])
        app.buttons["Go to step 8"].tap()
        wait(app.buttons["Slide to start"])
    }

    /// Boards 283 and 284: Monthly chosen first, all three prices in view, and buying Weekly.
    func testPlansShowThreePricesAndWeeklyIsBought() throws {
        let session = try session()
        let app = launchOffer()
        defer { app.terminate(); session.clearTransactions(); session.resetToDefaultState() }
        wait(app.buttons["Keep climbing"])
        app.buttons["Keep climbing"].tap()
        let monthly = app.buttons["pro.plan." + Self.monthly], weekly = app.buttons["pro.plan." + Self.weekly]
        let lifetime = app.buttons["pro.plan." + Self.lifetime]
        wait(lifetime)
        XCTAssertTrue(monthly.isSelected)
        XCTAssertTrue(monthly.label.contains("$14.99") && monthly.label.contains("Save 50%"), monthly.label)
        XCTAssertTrue(weekly.label.contains("$6.99") && weekly.label.contains("a week"), weekly.label)
        XCTAssertFalse(weekly.label.contains("Save"))
        XCTAssertTrue(lifetime.label.contains("$99.99"), lifetime.label)
        let subscribe = app.buttons["Subscribe for $14.99 a month"]
        for plan in [monthly, weekly, lifetime] {
            XCTAssertTrue(plan.isHittable, "Every price is in view without scrolling")
            // The bar under the page starts 12 pt above its button.
            XCTAssertLessThanOrEqual(plan.frame.maxY, subscribe.frame.minY - 12)
            XCTAssertGreaterThanOrEqual(plan.frame.height, 44)
        }
        checkTag(on: monthly)
        keep(app, "Plans-new")
        try app.performAccessibilityAudit(for: [.contrast, .dynamicType, .sufficientElementDescription, .textClipped, .hitRegion]) { issue in
            issue.element.map { !$0.isHittable } ?? true
        }
        let place = lifetime.frame
        lifetime.tap()
        wait(app.buttons["Get Lifetime for $99.99"])
        RunLoop.current.run(until: .now + 1)
        XCTAssertEqual(lifetime.frame.minY, place.minY, accuracy: 1, "Choosing a plan never moves the page")
        wait(app.staticTexts["Pay once. Nothing to cancel."])
        keep(app, "Plans-lifetime")
        weekly.tap()
        wait(app.staticTexts["Renews at $6.99 a week until you cancel in Apple settings. Your steps and journal stay yours."])
        keep(app, "Plans-weekly")
        app.buttons["Subscribe for $6.99 a week"].tap()
        wait(app.staticTexts["The whole trail is open."])
        XCTAssertFalse(app.descendants(matching: .any)["pro.renewing"].exists, "Nothing to turn off for a subscriber")
        XCTAssertEqual(session.allTransactions().map(\.productIdentifier), [Self.weekly])
    }

    /// Board 287: a subscriber can pay once instead, and hears that the subscription is still on.
    func testLifetimeWhileSubscribedSaysWhatStillRenews() async throws {
        let session = try session()
        _ = try await session.buyProduct(identifier: Self.monthly)
        let app = launchOffer(["-tab", "you"])
        defer { app.terminate(); session.clearTransactions(); session.resetToDefaultState() }
        let active = app.buttons["you.pro.active"]
        reveal(active, in: app)
        active.tap()
        let once = app.buttons["Pay once instead: $99.99"]
        reveal(once, in: app)
        keep(app, "Pro-subscribed")
        once.tap()
        wait(app.staticTexts["The whole trail is open."])
        let card = app.descendants(matching: .any)["pro.renewing"].firstMatch
        wait(card)
        XCTAssertTrue(card.label.contains("Your Monthly plan still renews"), card.label)
        XCTAssertTrue(app.buttons["Turn off Monthly"].isHittable)
        keep(app, "Pro-turn-off")
        app.buttons["I'll do it later"].tap()
        // Still said on their Pro page, until it's off.
        reveal(active, in: app)
        active.tap()
        wait(app.buttons["Turn off Monthly"])
        XCTAssertFalse(once.exists)
        keep(app, "Pro-still-renews")
        app.terminate()
        let monthly = try XCTUnwrap(session.allTransactions().first { $0.productIdentifier == Self.monthly })
        try session.disableAutoRenewForTransaction(identifier: monthly.identifier)
        app.launch()
        reveal(active, in: app)
        active.tap()
        wait(app.staticTexts["You're on BoldShift Pro."])
        XCTAssertFalse(app.buttons["Turn off Monthly"].waitForExistence(timeout: 4))
    }

    func testPlansAtNight() throws {
        let session = try session()
        let app = launchOffer(["-night"])
        defer { app.terminate(); session.clearTransactions(); session.resetToDefaultState() }
        wait(app.buttons["Keep climbing"])
        app.buttons["Keep climbing"].tap()
        wait(app.buttons["pro.plan." + Self.lifetime])
        keep(app, "Plans-night")
        try app.performAccessibilityAudit(for: [.contrast, .textClipped]) { issue in
            issue.element.map { !$0.isHittable } ?? true
        }
    }

    func testPlansLargeText() throws {
        let session = try session()
        let app = launchOffer(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        defer { app.terminate(); session.clearTransactions(); session.resetToDefaultState() }
        reveal(app.buttons["Keep climbing"], in: app)
        app.buttons["Keep climbing"].tap()
        for id in [Self.monthly, Self.weekly, Self.lifetime] {
            let plan = app.buttons["pro.plan." + id]
            for _ in 0..<8 where !plan.exists || !plan.isHittable { app.swipeUp() }
            XCTAssertTrue(plan.isHittable, id)
            if id == Self.monthly { checkTag(on: plan) }
            keep(app, "Plans-large-" + id.split(separator: ".").last!)
        }
    }

    private func checkTag(on plan: XCUIElement) {
        let tag = plan.staticTexts["Save 50% compared with paying weekly"], name = plan.staticTexts["Monthly"]
        XCTAssertLessThanOrEqual(tag.frame.maxY, name.frame.minY + 1, "The tag must not cover the plan's name")
    }

    func testWelcomeOfferIsGoneAfterThreeTimes() throws {
        let session = try session()
        let app = launchOffer(["-pro.welcomeShown", "3", "-pro.welcomeDay", "1"])
        defer { app.terminate(); session.clearTransactions(); session.resetToDefaultState() }
        openAndClosePlans(app, from: "Keep climbing")
        wait(app.staticTexts["What's free today"])
        XCTAssertFalse(app.buttons["No thanks"].waitForExistence(timeout: 3))
    }

    func testWelcomeOfferLargeText() throws {
        let session = try session()
        let app = launchOffer(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        defer { app.terminate(); session.clearTransactions(); session.resetToDefaultState() }
        let open = app.buttons["Keep climbing"]
        reveal(open, in: app)
        open.tap()
        for _ in 0..<8 where !app.buttons["pro.plan." + Self.lifetime].exists { app.swipeUp() }
        wait(app.buttons["pro.plan." + Self.lifetime])
        for _ in 0..<8 where !app.buttons["Not now"].firstMatch.isHittable { app.swipeDown() }
        app.buttons["Not now"].firstMatch.tap()
        wait(app.staticTexts["A welcome price for you"])
        keep(app, "Welcome-AX5")
        let no = app.buttons["No thanks"]
        for _ in 0..<8 where !no.isHittable { app.swipeUp() }
        keep(app, "Welcome-AX5-end")
        XCTAssertTrue(no.isHittable)
    }

    func testLifetimePurchaseRefundAndFreeJournal() throws {
        let session = try session()
        let app = launchCampLimit()
        defer { app.terminate(); session.clearTransactions(); session.resetToDefaultState() }

        let locked = app.buttons["Keep climbing"]
        wait(locked)
        locked.tap()
        let plan = app.buttons["pro.plan." + Self.lifetime]
        wait(plan)
        // Board 255: the real next step.
        wait(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'Next: Step 8'")).firstMatch)
        wait(app.buttons["Subscribe for $14.99 a month"])
        XCTAssertTrue(app.buttons["Subscribe for $14.99 a month"].isHittable)
        wait(app.staticTexts["Renews at $14.99 a month until you cancel in Apple settings. Your steps and journal stay yours."])

        let restore = app.buttons["Restore"]
        reveal(restore, in: app)
        restore.tap()
        wait(app.staticTexts["No active BoldShift Pro purchase was found."])

        reveal(plan, in: app)
        plan.tap()
        let buy = app.buttons["Get Lifetime for $99.99"]
        reveal(buy, in: app)
        buy.tap()
        wait(app.staticTexts["The whole trail is open."])
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.name = "After-buying"
        picture.lifetime = .keepAlways
        add(picture)
        app.buttons["Go to step 8"].tap()
        let slider = app.buttons["Slide to start"]
        reveal(slider, in: app)
        RunLoop.current.run(until: .now + 1)
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)))
        wait(app.buttons["Skip"])
        app.buttons["Skip"].tap()
        wait(app.buttons["Okay, I'm going"])
        app.buttons["Okay, I'm going"].tap()
        wait(app.buttons["I did it"])

        let transaction = try XCTUnwrap(session.allTransactions().first { $0.productIdentifier == Self.lifetime })
        try session.refundTransaction(identifier: transaction.identifier)
        wait(locked)
        XCTAssertFalse(app.buttons["Start"].exists)
        XCTAssertFalse(app.buttons["I did it"].exists)

        app.tabBars.buttons["Growth"].tap()
        let journal = app.buttons["All entries"]
        reveal(journal, in: app)
        journal.tap()
        wait(app.navigationBars["Journal"])
        XCTAssertFalse(app.staticTexts["No entries here yet. Completed steps appear in the journal; notes are always optional."].exists)
    }

    func testMonthlyEntitlementRestoreAndExpiry() async throws {
        let session = try session()
        defer { session.clearTransactions(); session.resetToDefaultState() }
        // The local transaction is made outside BoldShift, exercising the
        // initial current-entitlements scan rather than a mocked UI flag.
        _ = try await session.buyProduct(identifier: Self.monthly)
        let app = launchCampLimit()
        defer { app.terminate() }

        wait(app.buttons["Start"])
        let gotIt = app.buttons["Got it"]
        if gotIt.waitForExistence(timeout: 2) { gotIt.tap() }
        app.tabBars.buttons["You"].tap()
        let active = app.buttons["you.pro.active"]
        reveal(active, in: app)
        active.tap()
        wait(app.staticTexts["You're on BoldShift Pro."])
        let restore = app.buttons["Restore"]
        reveal(restore, in: app)
        restore.tap()
        wait(app.staticTexts["Your access has been restored."])

        try session.expireSubscription(productIdentifier: Self.monthly)
        app.terminate()
        app.launch()
        wait(app.buttons["Keep climbing"])
        XCTAssertFalse(app.buttons["Start"].exists)
    }
}
/// Opt-in Debug simulator trend measurements. No absolute baseline and no
/// real-device battery claim. Scripts/check_performance.sh runs just this suite.
@MainActor
final class BoldShiftPerformanceTests: XCTestCase {
    private func seededApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-seed", "ready", "-freeTier", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Climb"].waitForExistence(timeout: 15))
        // Seed once outside measurement; never include the Debug fixture rewrite.
        app.terminate()
        app.launchArguments += ["-preserveSeed"]
        return app
    }

    private var options: XCTMeasureOptions {
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        return options
    }

    func testProcessLaunchToResponsive() {
        let app = seededApp()
        measure(metrics: [XCTApplicationLaunchMetric(waitUntilResponsive: true)], options: options) {
            app.launch()
            XCTAssertTrue(app.tabBars.buttons["Climb"].waitForExistence(timeout: 15))
            app.terminate()
        }
    }

    func testMainTabCycle() {
        let app = seededApp()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Climb"].waitForExistence(timeout: 15))
        var metrics: [any XCTMetric] = [XCTClockMetric(), XCTCPUMetric(application: app), XCTMemoryMetric(application: app)]
        // Xcode 16, which GitHub can still pick, has no hitch metric.
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { metrics.append(XCTHitchMetric(application: app)) }
        #endif
        measure(metrics: metrics, options: options) {
            for page in ["Practice", "Growth", "You", "Climb"] {
                let tab = app.tabBars.buttons[page]
                XCTAssertTrue(tab.waitForExistence(timeout: 10))
                tab.tap()
                XCTAssertTrue(tab.isSelected)
            }
        }
        app.terminate()
    }
}
