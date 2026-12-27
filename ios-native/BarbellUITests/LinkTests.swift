import XCTest

/// Links as iOS delivers them, on the screens a person would have open.
@MainActor final class LinkTests: BarbellUITestCase {
    private let link = URL(string: "barbell-workout://start?from=calbuddy&request=ui-1")!

    func testAColdStartOpensTheWorkout() {
        launch(seed: "plan"); app.terminate()
        app.launchArguments = ["-storage", name.filter(\.isLetter)]
        app.open(link)
        XCTAssertTrue(self["workout-options"].waitForExistence(timeout: 30), "the workout did not open"); shot("link 1 cold start")
    }
    func testARunningWorkoutIsOpenedNotReplaced() {
        launch(seed: "plan"); tap("start-workout")
        XCTAssertTrue(self["workout-options"].waitForExistence(timeout: 8))
        app.buttons["Minimise"].firstMatch.tap()
        XCTAssertTrue(self["workout-bar"].waitForExistence(timeout: 8)); let running = self["workout-bar"].label
        app.open(link)
        XCTAssertTrue(self["workout-options"].waitForExistence(timeout: 8))
        app.buttons["Minimise"].firstMatch.tap()
        XCTAssertTrue(self["workout-bar"].waitForExistence(timeout: 8)); XCTAssertEqual(name(self["workout-bar"].label), name(running))
    }
    /// The bar's label without its clock.
    private func name(_ label: String) -> String { label.filter { !$0.isNumber } }
    func testAnOpenSheetDoesNotHideTheWorkout() {
        launch(seed: "plan"); tap("extra-workout"); see("Freestyle workout"); shot("link 2 sheet")
        app.open(link)
        XCTAssertTrue(self["workout-options"].waitForExistence(timeout: 8), "the sheet kept the workout away"); shot("link 3 after the sheet")
    }
    /// CalBuddy is not on the simulator: BARBELL says so, and the workout and its button stay.
    func testSendingWithoutTheOtherAppKeepsTheWorkout() {
        launch(seed: "plan"); app.open(link)
        XCTAssertTrue(self["workout-options"].waitForExistence(timeout: 8)); tap("complete-set")
        tap("workout-options"); tapText("Finish workout"); tapText("Finish and save")
        XCTAssertTrue(self["summary-title"].waitForExistence(timeout: 30)); shot("link 4 summary")
        tap("send-back"); see("CalBuddy did not open"); shot("link 5 not installed"); app.alerts.buttons["OK"].tap()
        XCTAssertTrue(self["send-back"].exists)
    }
    func testAMalformedLinkOnlyOpensTheApp() {
        launch(seed: "plan")
        app.open(URL(string: "barbell-workout://start?from=nobody")!)
        XCTAssertTrue(self["home-title"].waitForExistence(timeout: 8)); XCTAssertFalse(self["workout-options"].waitForExistence(timeout: 2))
    }
}
