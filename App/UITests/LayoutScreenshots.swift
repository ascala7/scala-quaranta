import XCTest

/// Layout check on other screen shapes (iPad, iPhone Duo): the table mid-game, the joker choice
/// list and Home, in portrait and (on iPad) landscape. Skipped in normal runs; run it with an
/// output folder in `TEST_RUNNER_LAYOUT_DIR`:
///
///   TEST_RUNNER_LAYOUT_DIR=/tmp/layout xcodebuild test … -destination 'platform=iOS Simulator,name=iPad mini (A17 Pro)' \
///     -only-testing:ScalaQuarantaUITests/LayoutScreenshots
@MainActor
final class LayoutScreenshots: XCTestCase {
    private var dir = ""

    override func setUp() async throws {
        guard let d = ProcessInfo.processInfo.environment["LAYOUT_DIR"], !d.isEmpty else {
            throw XCTSkip("Layout screenshots run only with TEST_RUNNER_LAYOUT_DIR set")
        }
        dir = d
        continueAfterFailure = false
    }

    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
    }

    private var orientations: [UIDeviceOrientation] {
        UIDevice.current.userInterfaceIdiom == .pad ? [.portrait, .landscapeLeft] : [.portrait]
    }

    private func shot(_ name: String, _ o: UIDeviceOrientation) throws {
        Thread.sleep(forTimeInterval: 1.5)   // let rotation and animations settle
        let tag = o == .portrait ? "portrait" : "landscape"
        try XCUIScreen.main.screenshot().pngRepresentation
            .write(to: URL(fileURLWithPath: "\(dir)/\(name)-\(tag).png"))
    }

    func testTable() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-autostart", "YES", "-players", "4", "-seed", "7", "-fastAI", "YES",
                               "-prefillTurns", "8"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["stock"].waitForExistence(timeout: 15))
        for o in orientations {
            XCUIDevice.shared.orientation = o
            try shot("table", o)
        }
    }

    /// Seed 24 deals you both jokers: a card plus two jokers gives six choices.
    func testJokerChoices() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-autostart", "YES", "-players", "2", "-seed", "24", "-fastAI", "YES"]
        app.launch()
        let any = app.descendants(matching: .any)
        XCTAssertTrue(any["stock"].waitForExistence(timeout: 10))
        any["stock"].tap()
        for id in [22, 104, 107] {
            any["hand.card.\(id)"].coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.3)).tap()
        }
        app.buttons["button.meld"].tap()
        XCTAssertTrue(app.buttons["choice.0"].firstMatch.waitForExistence(timeout: 3))
        for o in orientations {
            XCUIDevice.shared.orientation = o
            try shot("joker", o)
        }
    }

    /// The yellow guides: sets and runs ready to lay down (dashed), then the set or run your
    /// selected card fits. Seed 150 (found by scripting the engine): after drawing you can open
    /// with 9-10-J♣ and 3-4-5♥ and still hold the 8♣, which fits the clubs run.
    func testGuides() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-autostart", "YES", "-players", "2", "-seed", "150", "-fastAI", "YES"]
        app.launch()
        let any = app.descendants(matching: .any)
        XCTAssertTrue(any["stock"].waitForExistence(timeout: 10))
        any["stock"].tap()
        Thread.sleep(forTimeInterval: 1)
        let tap = { (id: Int) in
            any["hand.card.\(id)"].coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.3)).tap()
        }
        for ids in [[60, 61, 10], [28, 81, 30]] {
            ids.forEach(tap)
            app.buttons["button.meld"].tap()
        }
        try shot("guide-staged", .portrait)
        app.buttons["button.layDown"].tap()
        XCTAssertTrue(any["table.meld.1"].waitForExistence(timeout: 3))
        tap(59)
        try shot("guide-fits", .portrait)
    }

    func testHome() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetState", "YES"]
        app.launch()
        XCTAssertTrue(app.buttons["setup.start"].waitForExistence(timeout: 10))
        for o in orientations {
            XCUIDevice.shared.orientation = o
            try shot("home", o)
        }
    }
}
