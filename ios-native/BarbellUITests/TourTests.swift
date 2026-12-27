import XCTest

/// Opens every screen. Each step fails if the screen does not appear; the pictures are for people.
@MainActor final class TourTests: BarbellUITestCase {
    /// iPhone Duo puts the back button at the side, outside any navigation bar.
    private func back() { let b = app.buttons["BackButton"].firstMatch; (b.exists ? b : app.navigationBars.buttons.firstMatch).tap() }
    func testTabs() {
        launch(seed: "history"); XCTAssertTrue(self["home-title"].waitForExistence(timeout: 8)); app.swipeUp(); shot("50 home lower")
        tab("Plan"); shot("51 plan"); app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'routine-'")).firstMatch.tap()
        XCTAssertTrue(self["routine-name"].waitForExistence(timeout: 8)); shot("52 routine")
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'config-'")).firstMatch.tap(); sleep(1); shot("53 exercise settings"); app.terminate()
        launch(fresh: false); tab("Workout"); shot("54 workout tab"); tap("library"); sleep(1); shot("55 library")
        let field = app.searchFields.firstMatch; XCTAssertTrue(field.waitForExistence(timeout: 5)); field.tap(); field.typeText("bench press"); see("Bench Press"); shot("56 search")
        app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Bench Press'")).firstMatch.tap(); sleep(1); shot("57 exercise"); app.swipeUp(); shot("58 exercise lower")
    }
    func testProgressAndProfile() {
        launch(seed: "history"); tab("Progress"); sleep(1); shot("60 progress"); app.swipeUp(); shot("61 progress lower"); app.swipeUp(); shot("62 progress lowest")
        tab("Profile"); shot("63 profile"); app.swipeUp(); shot("64 settings"); app.swipeUp(); shot("65 data")
        app.swipeDown(); app.swipeDown(); app.swipeDown(); tapText("Workout history"); sleep(1); shot("66 history"); app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'workout-'")).firstMatch.tap(); XCTAssertTrue(app.buttons["Workout options"].waitForExistence(timeout: 5), "the workout did not open"); shot("67 workout detail"); back(); back()
        tapText("Body weight"); sleep(1); shot("68 body weight"); back(); tapText("Equipment"); sleep(1); shot("69 equipment"); back(); tap("edit-profile"); XCTAssertTrue(self["profile-name"].waitForExistence(timeout: 5)); shot("70 edit profile")
    }
    func testChangingUnitsConvertsTheLog() {
        launch(seed: "history"); tab("Profile"); tap("unit"); tapText("Pounds"); tab("Home"); see("lb"); shot("71 pounds")
    }
    func testErasingEverythingStartsOver() {
        launch(seed: "history"); tab("Profile"); tap("reset"); shot("72 reset"); app.alerts.buttons["Erase"].tap()
        XCTAssertTrue(self["get-started"].waitForExistence(timeout: 8)); app.terminate(); launch(fresh: false); XCTAssertTrue(self["get-started"].waitForExistence(timeout: 8))
    }
    /// Turned on its side, or on a wide screen, everything can still be reached.
    func testLandscape() {
        XCUIDevice.shared.orientation = .landscapeLeft; defer { XCUIDevice.shared.orientation = .portrait }
        launch(); tap("get-started"); XCTAssertTrue(self["name"].waitForExistence(timeout: 8)); shot("80 name on its side"); app.terminate()
        launch(seed: "history"); XCTAssertTrue(self["home-title"].waitForExistence(timeout: 8)); shot("81 home on its side"); tap("start-workout"); XCTAssertTrue(self["complete-set"].waitForExistence(timeout: 8)); shot("82 workout on its side")
        tap("complete-set"); XCTAssertTrue(self["rest-clock"].waitForExistence(timeout: 5)); app.swipeUp(); shot("83 resting on its side")
    }
}
