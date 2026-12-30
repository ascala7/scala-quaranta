import XCTest

@MainActor
final class GameFlowUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    private func waitForOurDraw(_ prompt: XCUIElement, timeout: TimeInterval) {
        let exp = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH 'Draw'"), object: prompt)
        XCTAssertEqual(XCTWaiter.wait(for: [exp], timeout: timeout), .completed, "never got our turn back")
    }

    func testSplashToSetupToTable() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetState", "YES"]
        app.launch()
        // The splash advances by itself after ~2 s (or on tap).
        let start = app.buttons["setup.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        XCTAssertFalse(app.switches["Show AI reasoning"].exists, "AI reasoning is a developer option, off by default")
        tapDeal(app)
        XCTAssertTrue(app.descendants(matching: .any)["stock"].waitForExistence(timeout: 5))
    }

    /// Draw, select a card, discard it, and get the turn back after the computer plays.
    func testHumanTurnRoundTrip() {
        let app = XCUIApplication()
        app.launchArguments = ["-autostart", "YES", "-players", "2", "-difficulty", "easy",
                               "-seed", "2", "-fastAI", "YES", "-showReasoning", "YES", "-showTips", "YES",
                               "-developerMode", "YES"]
        app.launch()
        let stock = app.descendants(matching: .any)["stock"]
        XCTAssertTrue(stock.waitForExistence(timeout: 5))
        let prompt = app.staticTexts["prompt"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 10))
        // Wait for our turn (the computer may start).
        waitForOurDraw(prompt, timeout: 20)

        stock.tap()
        let hand = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'hand.card.'"))
        XCTAssertEqual(hand.count, 14)
        // Tap the right-most card (fully visible) and discard it.
        hand.element(boundBy: hand.count - 1).tap()
        app.buttons["button.discard"].tap()

        // Either an unopened-discard rule toast appears (then pick another card) or play moves on.
        if app.staticTexts["toast"].waitForExistence(timeout: 1) {
            app.buttons["toast.dismiss"].tap()
            hand.element(boundBy: hand.count - 1).tap()
            hand.element(boundBy: 0).tap()
            app.buttons["button.discard"].tap()
        }
        waitForOurDraw(prompt, timeout: 30)
        XCTAssertEqual(hand.count, 13)
        // The computer's reasoning is shown and opens the full log.
        let ticker = app.buttons["reasoning.ticker"]
        XCTAssertTrue(ticker.waitForExistence(timeout: 5))
        ticker.tap()
        XCTAssertTrue(app.navigationBars["AI reasoning"].waitForExistence(timeout: 5))
    }

    /// Seed 94: after drawing, the hand opens with exactly 40 — 3♦3♥3♠ (9) + Q♥K♥A♥ (31).
    func testOpeningNeedsFortyAndCanBeUndone() {
        let app = XCUIApplication()
        app.launchArguments = ["-autostart", "YES", "-players", "2", "-seed", "94", "-fastAI", "YES"]
        app.launch()
        let any = app.descendants(matching: .any)
        XCTAssertTrue(any["stock"].waitForExistence(timeout: 5))
        any["stock"].tap()

        // Cards overlap: tap each one's visible left strip, as a person would.
        func select(_ ids: [Int]) {
            ids.forEach { any["hand.card.\($0)"].coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.3)).tap() }
        }
        let hand = any.matching(NSPredicate(format: "identifier BEGINSWITH 'hand.card.'"))
        XCTAssertEqual(hand.count, 14)

        // The set alone is only 9 points: the engine refuses to open.
        select([15, 80, 93])
        app.buttons["button.meld"].tap()
        app.buttons["button.layDown"].tap()
        XCTAssertTrue(app.staticTexts["toast"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["toast"].label.contains("need 40"))

        // Add the run: 40 points opens.
        select([89, 38, 78])
        app.buttons["button.meld"].tap()
        XCTAssertTrue(app.buttons["button.layDown"].label.contains("40"))
        // Lift one card to show selection, record the screen, then put it back.
        let first = hand.element(boundBy: 0).coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.3))
        first.tap()
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "staged-opening"
        shot.lifetime = .keepAlways
        add(shot)
        first.tap()
        app.buttons["button.layDown"].tap()
        XCTAssertTrue(any["table.meld.0"].waitForExistence(timeout: 2))
        XCTAssertTrue(any["table.meld.1"].exists)
        XCTAssertEqual(hand.count, 8)

        // Undo puts the cards back in hand.
        app.buttons["button.undo"].tap()
        XCTAssertFalse(any["table.meld.0"].waitForExistence(timeout: 1))
        XCTAssertEqual(hand.count, 14)
    }

    /// Taps Deal on Home, retrying once if the splash → home fade swallowed the first tap.
    private func tapDeal(_ app: XCUIApplication) { tapUntilTable(app.buttons["setup.start"], app) }

    /// Taps a Home button until the table shows: a tap during the splash → Home fade is swallowed.
    private func tapUntilTable(_ button: XCUIElement, _ app: XCUIApplication) {
        for _ in 0..<3 where button.exists {
            if button.isHittable { button.tap() }
            if app.descendants(matching: .any)["stock"].waitForExistence(timeout: 2) { return }
        }
    }

    private func launchSeeded(_ seed: Int) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-autostart", "YES", "-players", "2", "-seed", "\(seed)", "-fastAI", "YES",
                               "-showTips", "YES"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["stock"].waitForExistence(timeout: 8))
        return app
    }

    private func handCards(_ app: XCUIApplication) -> [XCUIElement] {
        let q = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'hand.card.'"))
        return (0..<q.count).map { q.element(boundBy: $0) }.sorted { $0.frame.minX < $1.frame.minX }
    }

    /// Seed 0: 5♥ 6♥ + joker — the joker can be the 4♥ or the 7♥, so the player is asked.
    func testAmbiguousJokerAsksThePlayer() {
        let app = launchSeeded(0)
        let any = app.descendants(matching: .any)
        any["stock"].tap()
        for id in [82, 83, 107] {
            any["hand.card.\(id)"].coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.3)).tap()
        }
        app.buttons["button.meld"].tap()

        let high = app.buttons["choice.0"].firstMatch, low = app.buttons["choice.1"].firstMatch
        XCTAssertTrue(high.waitForExistence(timeout: 3))
        XCTAssertTrue(high.label.contains("🃏=7♥"), high.label)
        XCTAssertTrue(low.label.contains("🃏=4♥"), low.label)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "joker-choice"
        shot.lifetime = .keepAlways
        add(shot)
        low.tap()
        let prompt = app.staticTexts["prompt"]
        XCTAssertTrue(prompt.label.contains("15/40"), prompt.label)   // 4+5+6
    }

    /// Seed 24 deals you both jokers: one card plus two jokers can be placed many ways. The cards
    /// stay readable and the list scrolls, with a "more below" chip until you reach the end.
    func testManyJokerChoicesScroll() {
        let app = launchSeeded(24)
        let any = app.descendants(matching: .any)
        any["stock"].tap()
        for id in [22, 104, 107] {
            any["hand.card.\(id)"].coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.3)).tap()
        }
        app.buttons["button.meld"].tap()

        let first = app.buttons["choice.0"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 3))
        let more = any["choice.more"]
        XCTAssertTrue(more.waitForExistence(timeout: 2), "no hint that more options are below")
        XCTAssertGreaterThan(first.frame.height, 150, "the choice cards shrank")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "joker-choices-scroll"
        shot.lifetime = .keepAlways
        add(shot)

        let options = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'choice.' AND identifier != 'choice.cancel'"))
        let last = options.element(boundBy: options.count - 1)
        for _ in 0..<6 where !last.isHittable { first.swipeUp(velocity: .slow) }
        XCTAssertTrue(last.isHittable)
        XCTAssertTrue(more.waitForNonExistence(timeout: 2), "the hint stayed at the end of the list")
        last.tap()
        XCTAssertFalse(first.exists)
    }

    /// Dragging the left-most card to the right end moves it there.
    func testDragReordersHand() {
        let app = launchSeeded(94)
        app.descendants(matching: .any)["stock"].tap()
        let before = handCards(app)
        XCTAssertEqual(before.count, 14)
        let moved = before[0].identifier
        before[0].coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.3))
            .press(forDuration: 0.2, thenDragTo: before[13].coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.3)),
                   withVelocity: .slow, thenHoldForDuration: 0.5)
        let after = handCards(app)
        XCTAssertEqual(after.count, 14)
        XCTAssertEqual(after.last?.identifier, moved, "dragged card should end up right-most")
        XCTAssertNotEqual(after.first?.identifier, moved)
    }

    /// Seed 0 after 10 pre-played turns: you draw a joker and discard it; the computer takes it,
    /// which is announced with the card.
    func testComputerTakingDiscardIsAnnounced() {
        let app = XCUIApplication()
        app.launchArguments = ["-autostart", "YES", "-players", "2", "-seed", "0", "-difficulty", "easy",
                               "-fastAI", "YES", "-prefillTurns", "10",
                               "-noPlayableDiscards", "NO"]   // scenario found under base rules
        app.launch()
        let any = app.descendants(matching: .any)
        XCTAssertTrue(any["stock"].waitForExistence(timeout: 8))
        any["stock"].tap()
        Thread.sleep(forTimeInterval: 1)   // let the drawn card finish flying into the hand
        let drawn = handCards(app).last!
        XCTAssertEqual(drawn.identifier, "hand.card.106")
        drawn.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()
        app.buttons["button.discard"].tap()

        let banner = any["announcement"]
        XCTAssertTrue(banner.waitForExistence(timeout: 5))
        XCTAssertTrue(banner.label.contains("took the 🃏 from the discard pile"), banner.label)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "pickup-announcement"
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// Seed 8, 4 players, 24 pre-played turns ends the deal at launch. The results can be hidden
    /// to study the table (winning turn outlined, hands revealed) and shown again.
    func testResultsCanBeHiddenToSeeTheTable() {
        let app = XCUIApplication()
        app.launchArguments = ["-autostart", "YES", "-players", "4", "-seed", "8", "-fastAI", "YES",
                               "-prefillTurns", "24"]
        app.launch()
        let viewTable = app.buttons["gameover.viewTable"]
        XCTAssertTrue(viewTable.waitForExistence(timeout: 10))
        viewTable.tap()
        XCTAssertTrue(app.buttons["button.results"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["button.dealAgain"].exists)
        XCTAssertFalse(app.staticTexts["gameover.title"].exists)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "table-after-win"
        shot.lifetime = .keepAlways
        add(shot)
        app.buttons["button.results"].tap()
        XCTAssertTrue(app.staticTexts["gameover.title"].waitForExistence(timeout: 3))
    }

    /// A game left mid-way is offered on Home after relaunching; abandoning it for a new deal
    /// counts as a played (lost) game in the stats.
    func testGameResumesAfterRelaunchAndStatsCountIt() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetState", "YES", "-fastAI", "YES"]
        app.launch()
        let any = app.descendants(matching: .any)
        XCTAssertTrue(app.buttons["setup.start"].waitForExistence(timeout: 10))
        tapDeal(app)
        XCTAssertTrue(any["stock"].waitForExistence(timeout: 5))
        app.terminate()

        app.launchArguments = ["-fastAI", "YES"]
        app.launch()
        let resume = app.buttons["home.resume"]
        XCTAssertTrue(resume.waitForExistence(timeout: 10), "Home should offer the saved game")
        tapUntilTable(resume, app)
        XCTAssertTrue(any["stock"].waitForExistence(timeout: 5))

        // New deal from the menu abandons this game (after confirming).
        app.buttons["button.menu"].tap()
        app.buttons["New deal"].tap()
        let confirm = app.buttons["New deal"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 3))
        confirm.tap()

        app.buttons["button.menu"].tap()
        app.buttons["Home"].tap()
        XCTAssertTrue(app.buttons["home.resume"].waitForExistence(timeout: 5), "the new deal is resumable")
        app.buttons["home.stats"].tap()
        let played = any["stats.played"]
        XCTAssertTrue(played.waitForExistence(timeout: 3))
        XCTAssertTrue(played.label.contains("1") || (played.value as? String) == "1",
                      "label: \(played.label), value: \(String(describing: played.value))")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "stats"
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// With tips off, the "what to do" line goes away but status (opening points) still shows.
    func testTipsCanBeTurnedOff() {
        let app = XCUIApplication()
        app.launchArguments = ["-autostart", "YES", "-players", "2", "-seed", "0", "-fastAI", "YES",
                               "-showTips", "NO"]
        app.launch()
        let any = app.descendants(matching: .any)
        XCTAssertTrue(any["stock"].waitForExistence(timeout: 8))
        XCTAssertTrue(any["yourTurn"].waitForExistence(timeout: 3), "the Your turn badge still shows")
        XCTAssertFalse(app.staticTexts["prompt"].exists, "no draw tip")

        // Stage 5♥ 6♥ + joker (seed 0): the opening-points status appears even with tips off.
        any["stock"].tap()
        for id in [82, 83, 107] {
            any["hand.card.\(id)"].coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.3)).tap()
        }
        XCTAssertFalse(app.staticTexts["prompt"].exists, "no 'tap Meld' tip")
        app.buttons["button.meld"].tap()
        app.buttons["choice.0"].firstMatch.tap()
        let status = app.staticTexts["prompt"]
        XCTAssertTrue(status.waitForExistence(timeout: 3))
        XCTAssertTrue(status.label.contains("/40"), status.label)
    }

    /// Taking the discard, leaving the app and coming back keeps Undo: the card can still go back
    /// (1.0 lost Undo on relaunch, leaving a player who couldn't open with the card stuck).
    func testUndoSurvivesRelaunchAfterTakingTheDiscard() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetState", "YES", "-fastAI", "YES", "-showTips", "YES"]
        app.launch()
        let any = app.descendants(matching: .any)
        XCTAssertTrue(app.buttons["setup.start"].waitForExistence(timeout: 10))
        tapDeal(app)
        waitForOurDraw(app.staticTexts["prompt"], timeout: 20)
        let hand = any.matching(NSPredicate(format: "identifier BEGINSWITH 'hand.card.'"))
        XCTAssertEqual(hand.count, 13)
        any["discardPile"].tap()
        XCTAssertTrue(hand.element(boundBy: 13).waitForExistence(timeout: 3), "the discard was taken")
        app.terminate()

        app.launchArguments = ["-fastAI", "YES", "-showTips", "YES"]
        app.launch()
        let resume = app.buttons["home.resume"]
        XCTAssertTrue(resume.waitForExistence(timeout: 10))
        tapUntilTable(resume, app)
        XCTAssertTrue(hand.element(boundBy: 13).waitForExistence(timeout: 5), "still holding the discard")
        let undo = app.buttons["button.undo"]
        XCTAssertTrue(undo.isEnabled, "Undo is still available after relaunching")
        undo.tap()
        waitForOurDraw(app.staticTexts["prompt"], timeout: 5)
        XCTAssertEqual(hand.count, 13, "the card went back on the discard pile")
    }

    /// Before opening you may take a discard you can't open with; you're told to open with it,
    /// can't discard, close the message with ✕, and Undo gives the card back.
    func testTakingDiscardYouCannotOpenWithCanBeUndone() {
        let app = launchSeeded(0)   // seed 0: your opening hand can't open with the turned-up card
        let any = app.descendants(matching: .any)
        XCTAssertTrue(any["stock"].waitForExistence(timeout: 8))
        let hand = any.matching(NSPredicate(format: "identifier BEGINSWITH 'hand.card.'"))
        XCTAssertEqual(hand.count, 13)
        any["discardPile"].tap()
        XCTAssertTrue(hand.element(boundBy: 13).waitForExistence(timeout: 3), "the discard was taken")
        XCTAssertTrue(app.staticTexts["prompt"].label.contains("open with it"), app.staticTexts["prompt"].label)

        // Discarding is refused until opening with it.
        hand.element(boundBy: 0).coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.3)).tap()
        app.buttons["button.discard"].tap()
        let toast = app.staticTexts["toast"]
        XCTAssertTrue(toast.waitForExistence(timeout: 2))
        app.buttons["toast.dismiss"].tap()
        XCTAssertFalse(toast.waitForExistence(timeout: 1), "the ✕ closes it")

        app.buttons["button.undo"].tap()
        XCTAssertFalse(hand.element(boundBy: 13).waitForExistence(timeout: 2), "Undo put the card back")
        XCTAssertTrue(any["stock"].isHittable)
    }

    /// Regression: the new-game confirmation used to show only on every other Deal tap after
    /// being dismissed. It must appear every time.
    func testDealAsksEveryTimeWithAGameInProgress() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetState", "YES", "-fastAI", "YES"]
        app.launch()
        XCTAssertTrue(app.buttons["setup.start"].waitForExistence(timeout: 10))
        tapDeal(app)
        app.terminate()
        app.launchArguments = ["-fastAI", "YES"]
        app.launch()
        XCTAssertTrue(app.buttons["home.resume"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)   // let the splash → Home fade finish
        for i in 0..<3 {
            app.buttons["setup.start"].tap()
            XCTAssertTrue(app.buttons["home.confirmNew"].firstMatch.waitForExistence(timeout: 3), "tap \(i)")
            app.buttons["Cancel"].firstMatch.tap()
            Thread.sleep(forTimeInterval: 0.5)
        }
    }

    /// After a computer's turn a one-line summary appears under the table; the setting hides it.
    func testComputerTurnIsSummarisedUnlessTurnedOff() {
        let app = launchSeeded(1)   // odd seed, 2 players: the computer moves first
        let summaries = app.descendants(matching: .any)["turnSummaries"]
        XCTAssertTrue(summaries.waitForExistence(timeout: 10))
        XCTAssertTrue(summaries.label.contains("discarded the"), summaries.label)

        // The ✕ hides the summaries.
        app.buttons["turnSummaries.dismiss"].tap()
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: summaries)
        wait(for: [gone], timeout: 3)

        app.terminate()
        app.launchArguments += ["-showTurnSummaries", "NO"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["yourTurn"].waitForExistence(timeout: 10))
        XCTAssertFalse(summaries.exists)
    }

    /// Seed 8, 4 players, extra-large table cards: more sets and runs than fit. "More" shows,
    /// scrolls the table to the bottom when tapped, and goes away there.
    func testMoreShowsWhenSetsAndRunsAreHidden() {
        let app = XCUIApplication()
        app.launchArguments = ["-autostart", "YES", "-players", "4", "-seed", "8", "-difficulty", "easy",
                               "-prefillTurns", "16", "-fastAI", "YES", "-tableCardSize", "extraLarge"]
        app.launch()
        let more = app.buttons["table.more"]
        XCTAssertTrue(more.waitForExistence(timeout: 10))
        more.tap()
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: more)
        wait(for: [gone], timeout: 3)
    }

    func testRulesOpenFromHome() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetState", "YES"]
        app.launch()
        let rules = app.buttons["home.rules"]
        XCTAssertTrue(rules.waitForExistence(timeout: 10))
        let page = app.navigationBars["How to play"]
        app.swipeUp()   // the card sits below the fold
        for _ in 0..<3 where !page.exists {   // a tap during the splash → Home fade can be swallowed
            rules.tap()
            _ = page.waitForExistence(timeout: 2)
        }
        XCTAssertTrue(page.exists)
        XCTAssertTrue(app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] 'Be the first to get rid of all your cards'")).firstMatch.exists)
        app.buttons["Done"].tap()
        XCTAssertTrue(rules.waitForExistence(timeout: 3))
        let version = app.staticTexts["home.version"]
        XCTAssertTrue(version.exists)
        XCTAssertTrue(version.label.hasPrefix("Version 1."), version.label)
    }

    /// Home → Settings → Close without discarding: the note under it says what the rule does,
    /// for either setting. (The rule itself is covered by the engine tests.)
    func testCloseWithoutDiscardingSetting() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetState", "YES"]
        app.launch()
        let toggle = app.switches["settings.closeWithoutDiscard"]
        XCTAssertTrue(app.buttons["home.rules"].waitForExistence(timeout: 10))
        for _ in 0..<6 where !toggle.isHittable { app.swipeUp() }
        XCTAssertTrue(toggle.isHittable)
        let onNote = app.staticTexts["You can win by laying down or adding your last card to a set or run: no discard needed."]
        let offNote = app.staticTexts["You always keep a card to discard: discarding your last card is how you close."]
        let wasOn = (toggle.value as? String) == "1"
        XCTAssertTrue((wasOn ? onNote : offNote).exists)
        toggle.switches.firstMatch.tap()
        XCTAssertTrue((wasOn ? offNote : onNote).waitForExistence(timeout: 2))
        toggle.switches.firstMatch.tap()   // leave it as it was
        XCTAssertTrue((wasOn ? onNote : offNote).waitForExistence(timeout: 2))
    }

    /// An iPhone set to Italian gets the app in Italian: Home, How to play and the table.
    func testItalian() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetState", "YES", "-AppleLanguages", "(it)", "-AppleLocale", "it_IT"]
        app.launch()
        let rules = app.buttons["home.rules"]
        XCTAssertTrue(rules.waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons["setup.start"].label, "Distribuisci")
        XCTAssertTrue(app.staticTexts["home.version"].label.hasPrefix("Versione 1."))
        let page = app.navigationBars["Come si gioca"]
        app.swipeUp()
        for _ in 0..<3 where !page.exists {
            rules.tap()
            _ = page.waitForExistence(timeout: 2)
        }
        XCTAssertTrue(page.exists)
        XCTAssertTrue(app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] 'Sii il primo a liberarti'")).firstMatch.exists)
        app.buttons["Fine"].tap()

        app.terminate()
        app.launchArguments = ["-autostart", "YES", "-players", "2", "-seed", "2", "-fastAI", "YES",
                               "-AppleLanguages", "(it)", "-AppleLocale", "it_IT"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Tocca a te"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["prompt"].label.hasPrefix("Pesca dal mazzo"), app.staticTexts["prompt"].label)
    }
}
