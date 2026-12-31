import XCTest

/// App Store screenshots. Skipped in normal test runs: `App/scripts/make-screenshots.sh` runs it
/// on a 6.9" simulator and passes the output folder as `TEST_RUNNER_SCREENSHOT_DIR` (xcodebuild
/// hands TEST_RUNNER_-prefixed variables to the test runner without the prefix).
///
/// Every scene is seeded, so the screenshots come out the same each time; the seeds were found
/// by scripting the engine.
final class AppStoreScreenshots: XCTestCase {
    private var dir: String!
    private var any: XCUIElementQuery { app.descendants(matching: .any) }
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        guard let d = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !d.isEmpty else {
            throw XCTSkip("App Store screenshots run only from scripts/make-screenshots.sh")
        }
        dir = d
        continueAfterFailure = false
    }

    private func launch(_ args: [String]) {
        app = XCUIApplication()
        // Store screenshots show the default settings: tips and turn summaries on, no developer UI.
        app.launchArguments = args + ["-showTips", "YES", "-showTurnSummaries", "YES",
                                      "-developerMode", "NO", "-tableCardSize", "medium",
                                      "-handCardSize", "small"]   // the defaults
        app.launch()
    }

    private func shot(_ name: String) throws {
        Thread.sleep(forTimeInterval: 1.2)   // let animations settle
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try png.write(to: URL(fileURLWithPath: "\(dir!)/\(name).png"))
    }

    private func handCards() -> [XCUIElement] {
        let q = any.matching(NSPredicate(format: "identifier BEGINSWITH 'hand.card.'"))
        return (0..<q.count).map { q.element(boundBy: $0) }.sorted { $0.frame.minX < $1.frame.minX }
    }

    private func tapCard(_ card: XCUIElement) {
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.3)).tap()
    }

    /// 1. The splash screen: logo and name. It moves on to Home by itself after 2.2 s, so the
    /// picture is taken just after launch, once the logo has faded in.
    func test1_Splash() throws {
        launch(["-resetState", "YES"])
        // No element queries here: XCUITest waits for animations to finish before answering
        // one, and by then the splash has gone. launch() returns once the app is up.
        Thread.sleep(forTimeInterval: 0.9)
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try png.write(to: URL(fileURLWithPath: "\(dir!)/1-splash.png"))
    }

    /// 2. The start of a game: a fresh 3-player deal, 13 cards in hand, your move first.
    func test2_Start() throws {
        launch(["-autostart", "YES", "-players", "3", "-difficulty", "medium", "-seed", "3",
                "-fastAI", "YES"])   // seed % 3 == 0: you play first
        XCTAssertTrue(any["stock"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Your turn"].waitForExistence(timeout: 5))
        try shot("2-start")
    }

    /// 3. Mid-game, 3 players: sets and runs on the table, the computers' turns summarised.
    func test3_Table() throws {
        launch(["-autostart", "YES", "-players", "3", "-difficulty", "medium", "-seed", "34",
                "-prefillTurns", "9", "-fastAI", "YES"])
        XCTAssertTrue(any["stock"].waitForExistence(timeout: 10))
        any["stock"].tap()
        Thread.sleep(forTimeInterval: 1)
        // Discard the first card the rules allow, so both computers play a summarised turn.
        for card in handCards().reversed() {
            let before = handCards().count
            tapCard(card)
            guard app.buttons["button.discard"].waitForExistence(timeout: 1) else { continue }
            app.buttons["button.discard"].tap()
            Thread.sleep(forTimeInterval: 0.5)
            if handCards().count < before { break }
            if app.staticTexts["toast"].exists { app.buttons["toast.dismiss"].tap() }
            tapCard(card)   // deselect and try the next one
        }
        XCTAssertTrue(any["turnSummaries"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Your turn"].waitForExistence(timeout: 15))
        try shot("3-table")
    }

    /// 4. Opening with 40 points: a set and a run grouped, the Open button showing the total.
    func test4_Opening() throws {
        launch(["-autostart", "YES", "-players", "2", "-seed", "94", "-fastAI", "YES"])
        XCTAssertTrue(any["stock"].waitForExistence(timeout: 10))
        any["stock"].tap()
        Thread.sleep(forTimeInterval: 1)
        for ids in [[15, 80, 93], [89, 38, 78]] {
            ids.forEach { tapCard(any["hand.card.\($0)"]) }
            app.buttons["button.meld"].tap()
        }
        XCTAssertTrue(app.buttons["button.layDown"].label.contains("40"))
        try shot("4-opening")
    }

    /// 5. A computer takes the discard: the banner shows who took which card.
    func test5_Pickup() throws {
        launch(["-autostart", "YES", "-players", "2", "-difficulty", "easy", "-seed", "0",
                "-prefillTurns", "10", "-noPlayableDiscards", "NO"])
        XCTAssertTrue(any["stock"].waitForExistence(timeout: 10))
        any["stock"].tap()
        Thread.sleep(forTimeInterval: 1)
        let drawn = handCards().last!
        drawn.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()
        app.buttons["button.discard"].tap()
        XCTAssertTrue(any["announcement"].waitForExistence(timeout: 8))
        Thread.sleep(forTimeInterval: 0.4)
        let png = XCUIScreen.main.screenshot().pngRepresentation   // the banner doesn't wait
        try png.write(to: URL(fileURLWithPath: "\(dir!)/5-pickup.png"))
    }

    /// 6. You won: the results.
    func test6_Win() throws {
        launch(["-autostart", "YES", "-players", "3", "-difficulty", "medium", "-seed", "34",
                "-prefillTurns", "200", "-fastAI", "YES"])
        XCTAssertTrue(app.staticTexts["gameover.title"].waitForExistence(timeout: 10))
        try shot("6-win")
    }

    /// 7. Home: new game, stats, how to play.
    func test7_Home() throws {
        launch(["-resetState", "YES"])
        XCTAssertTrue(app.buttons["setup.start"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)   // past the splash fade
        try shot("7-home")
    }

    /// 8. How to play.
    func test8_Rules() throws {
        launch(["-resetState", "YES"])
        let rules = app.buttons["home.rules"]
        XCTAssertTrue(rules.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
        // The card sits below the fold on short screens (iPhone Duo's outer screen); a tap during
        // the splash → Home fade can be swallowed, so retry.
        app.swipeUp()
        for _ in 0..<3 where !app.navigationBars["How to play"].exists {
            rules.tap()
            _ = app.navigationBars["How to play"].waitForExistence(timeout: 2)
        }
        XCTAssertTrue(app.navigationBars["How to play"].exists)
        try shot("8-rules")
    }
}
