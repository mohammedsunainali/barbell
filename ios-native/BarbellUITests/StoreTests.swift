import XCTest

/// The App Store pictures, taken from the real app with sample training.
@MainActor final class StoreTests: BarbellUITestCase {
    private func ask(_ q: String) { tap("coach-field"); self["coach-field"].typeText(q); tap("coach-send") }
    func testStoreHomeAndWorkout() {
        launch(seed: "history"); XCTAssertTrue(self["home-title"].waitForExistence(timeout: 8)); sleep(1); shot("90 home")
        tap("start-workout"); XCTAssertTrue(self["complete-set"].waitForExistence(timeout: 8)); sleep(1); shot("91 workout")
        tap("complete-set"); XCTAssertTrue(self["rest-clock"].waitForExistence(timeout: 5)); sleep(1); shot("92 resting")
    }
    func testStorePlanProgressAndExercise() {
        launch(seed: "history"); tab("Plan"); sleep(1); shot("93 plan"); tab("Progress"); sleep(1); shot("94 progress"); app.swipeUp(velocity: .slow); sleep(1); shot("95 progress lower")
        tab("Workout"); tap("library"); sleep(1); shot("96 library"); let f = app.searchFields.firstMatch; f.tap(); f.typeText("barbell bench press"); sleep(1)
        app.staticTexts.containing(NSPredicate(format: "label ==[c] 'Barbell Bench Press'")).firstMatch.tap(); see("How to do it"); sleep(1); shot("97 exercise")
    }
    func testStoreCoach() {
        launch(seed: "history"); tap("coach"); ask("I only have 20 minutes"); XCTAssertTrue(self["coach-start"].waitForExistence(timeout: 10)); sleep(2); shot("98 coach")
    }
    func testStoreAboutLinks() {
        launch(seed: "history"); tab("Profile"); XCTAssertTrue(find(self["source"], 4)); XCTAssertTrue(self["help"].exists); shot("99 about"); reach(app.staticTexts["Privacy"].firstMatch); app.staticTexts["Privacy"].firstMatch.tap(); see("What leaves your iPhone"); sleep(1); shot("89 privacy")
    }
}
