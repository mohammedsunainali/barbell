import XCTest

@MainActor final class OnboardingFlowTests: BarbellUITestCase {
    func testFromFirstLaunchToFirstWorkout() {
        launch()
        shot("01 welcome"); tap("get-started")
        self["name"].tap(); self["name"].typeText("Sam"); shot("02 name"); tap("continue")
        tap("option-Muscle Gain"); tap("option-Fat Loss"); shot("03 goals"); tap("continue")
        tap("option-Beginner"); shot("04 experience"); tap("continue")
        tap("option-Home"); shot("05 place"); tap("continue")
        tap("option-dumbbell"); shot("06 equipment"); tap("continue")
        tap("number-3"); shot("07 days"); tap("continue")
        tap("number-30"); shot("08 minutes"); tap("continue")
        shot("09 body"); tap("skip"); shot("10 preferences"); tap("skip")
        shot("11 schedule"); tap("continue")
        XCTAssertTrue(self["use-plan"].waitForExistence(timeout: 8)); see("Sam, here’s your plan"); shot("12 plan")
        tap("another-plan"); tap("use-plan")
        XCTAssertTrue(self["ready"].waitForExistence(timeout: 8)); shot("13 ready"); tap("ready")
        XCTAssertTrue(self["home-title"].waitForExistence(timeout: 8)); shot("14 home")
        // The plan and the name survive a relaunch, and the questions do not come back.
        app.terminate(); launch(fresh: false)
        see("Sam"); XCTAssertFalse(self["get-started"].exists)
        tab("Plan"); see("Full Body"); shot("15 plan tab")
    }
    func testAnswersAreKeptWhenTheAppIsClosedHalfway() {
        launch(); tap("get-started"); self["name"].tap(); self["name"].typeText("Kim"); tap("continue"); tap("option-Bodybuilding"); tap("continue")
        XCTAssertTrue(self["option-Beginner"].waitForExistence(timeout: 5)); sleep(1)
        app.terminate(); launch(fresh: false)
        XCTAssertTrue(self["option-Beginner"].waitForExistence(timeout: 8), "onboarding did not resume where it stopped")
    }
    func testSettingUpWithoutAPlan() {
        launch(); tap("get-started"); tap("skip"); tap("option-General Fitness"); tap("continue"); tap("option-Beginner"); tap("continue"); tap("option-Gym"); tap("continue"); tap("continue"); tap("number-2"); tap("continue"); tap("number-45"); tap("continue"); tap("skip"); tap("skip"); tap("continue")
        tap("manual"); XCTAssertTrue(self["create-routine"].waitForExistence(timeout: 8)); shot("16 plan tab without a plan")
        tab("Home"); XCTAssertTrue(self["home-title"].waitForExistence(timeout: 8)); shot("17 home without a plan")
        tab("Plan"); tap("create-routine"); XCTAssertTrue(self["routine-name"].waitForExistence(timeout: 8)); shot("18 new routine")
    }
}

@MainActor final class WorkoutFlowTests: BarbellUITestCase {
    func testLoggingSurvivesBeingKilledAndIsSaved() {
        launch(seed: "history"); tap("start-workout")
        XCTAssertTrue(self["check-0-0"].waitForExistence(timeout: 8))
        let weight = app.textFields.matching(NSPredicate(format: "identifier BEGINSWITH 'value-Weight'")).firstMatch
        while weight.frame.maxY > self["complete-set"].frame.minY { app.swipeUp(velocity: .slow) }
        weight.tap(); weight.typeText("52.5"); shot("20 typing a weight"); app.buttons["Done"].firstMatch.tap()
        XCTAssertEqual(weight.value as? String, "52.5")
        tap("complete-set"); XCTAssertTrue(self["rest-clock"].waitForExistence(timeout: 5)); shot("21 resting")
        see("52.5")
        // Killed without warning: the set, the rest and the place are all still there.
        sleep(1); app.terminate(); launch(fresh: false)
        XCTAssertTrue(self["workout-bar"].waitForExistence(timeout: 8)); shot("22 after a kill"); self["workout-bar"].tap()
        XCTAssertTrue(self["rest-clock"].waitForExistence(timeout: 8)); see("52.5"); tap("skip-rest")
        for _ in 0..<2 { tap("complete-set"); if self["skip-rest"].waitForExistence(timeout: 2) { self["skip-rest"].tap() } }
        shot("23 next exercise")
        tap("workout-options"); tapText("Finish workout"); shot("24 finish")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Finish' OR label BEGINSWITH 'Save'")).allElementsBoundByIndex.last { $0.isHittable }?.tap()
        XCTAssertTrue(self["summary-title"].waitForExistence(timeout: 8)); shot("25 summary"); tap("summary-done")
        see("done"); shot("26 home after training")
        app.terminate(); launch(fresh: false); XCTAssertTrue(self["home-title"].waitForExistence(timeout: 8)); see("done"); XCTAssertFalse(self["workout-bar"].exists)
    }
    func testChangingAWorkoutWhileItRuns() {
        launch(seed: "plan"); tap("start-workout"); tap("exercise-options-0"); shot("30 exercise menu")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Swap' OR label BEGINSWITH 'Replace'")).firstMatch.tap()
        let pick = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'pick-'")).firstMatch
        XCTAssertTrue(pick.waitForExistence(timeout: 8)); shot("31 swap"); let before = app.staticTexts["exercise-name"].firstMatch.label; pick.tap()
        XCTAssertTrue(self["exercise-name"].waitForExistence(timeout: 5)); XCTAssertNotEqual(self["exercise-name"].label, before)
        tap("minimise"); XCTAssertTrue(self["workout-bar"].waitForExistence(timeout: 5)); tab("Progress"); shot("32 minimised"); XCTAssertTrue(self["workout-bar"].isHittable)
        self["workout-bar"].tap(); tap("workout-options"); tapText("Discard workout"); shot("33 discard")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Discard'")).allElementsBoundByIndex.last { $0.isHittable }?.tap()
        XCTAssertTrue(self["workout-bar"].waitForNonExistence(timeout: 5))
    }
}

@MainActor final class CoachFlowTests: BarbellUITestCase {
    private func ask(_ q: String) { tap("coach-field"); self["coach-field"].typeText(q); tap("coach-send") }
    func testAProposalIsAppliedAndUndone() {
        launch(seed: "history"); tap("coach"); shot("40 coach")
        ask("i only have 20 minutes"); XCTAssertTrue(self["coach-start"].waitForExistence(timeout: 10)); shot("41 short session")
        ask("skip today"); XCTAssertTrue(self["coach-apply"].waitForExistence(timeout: 10)); tap("coach-apply")
        XCTAssertTrue(self["coach-undo"].waitForExistence(timeout: 5)); shot("42 applied"); tap("coach-undo"); see("Undone")
        ask("i get chest pain when i bench"); see("emergency number", wait: 10); shot("43 safety")
        app.terminate(); launch(fresh: false); XCTAssertTrue(self["start-workout"].waitForExistence(timeout: 8), "undo did not restore today")
        tap("coach"); see("chest pain")
    }
    func testANewPlanFromTheCoach() {
        launch(seed: "plan"); tap("coach"); ask("new plan 3 days a week 30 minutes"); tap("coach-plan", wait: 10); shot("44 plan from the coach"); tap("coach-use-plan")
        see("This is your plan now"); shot("45 plan applied")
    }
    func testAskingDuringAWorkout() {
        launch(seed: "history"); tap("start-workout"); tap("workout-options"); tapText("Ask the coach"); ask("swap this exercise"); tap("coach-apply", wait: 10); see("Done"); shot("46 swapped in the workout")
    }
}
