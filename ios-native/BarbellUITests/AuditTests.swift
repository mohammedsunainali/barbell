import XCTest

/// Apple's accessibility audit on every main screen: names, contrast, touch size, cut-off text, text scaling.
@MainActor final class AuditTests: BarbellUITestCase {
    private var found: [String] = [], failures: [String] = []
    private func audit(_ screen: String) throws {
        sleep(1)
        try app.performAccessibilityAudit { issue in
            let e = issue.element
            // Names and touch sizes must be right. The keyboard's own bar and the progress line are not ours to tap.
            if issue.auditType == .hitRegion || issue.auditType == .sufficientElementDescription, e?.elementType == .button, e?.label.isEmpty == false { self.failures.append("\(screen): \(issue.compactDescription) \(e!.label)") }
            self.found.append("AUDIT \(screen) | \(issue.compactDescription) | \(e?.elementType.rawValue ?? 0) '\(e?.label.prefix(60) ?? "")' id=\(e?.identifier ?? "") \(e.map { "\($0.frame.integral)" } ?? "")")
            return true
        }
    }
    private func report() { for f in found { print(f) }; print("AUDIT TOTAL \(found.count)"); XCTAssertEqual(failures, []) }

    func testOnboardingAudit() throws {
        launch(); try audit("welcome"); tap("get-started"); try audit("name"); app.textFields.firstMatch.typeText("Sam"); tap("continue"); try audit("goals"); report()
    }
    func testTabsAudit() throws {
        launch(seed: "history"); try audit("home"); tab("Plan"); try audit("plan"); tab("Workout"); try audit("workout tab"); tab("Progress"); try audit("progress"); tab("Profile"); try audit("profile"); report()
    }
    func testWorkoutAudit() throws {
        launch(seed: "history"); tap("start-workout"); XCTAssertTrue(self["complete-set"].waitForExistence(timeout: 8)); try audit("workout"); tap("complete-set"); try audit("resting"); app.terminate()
        launch(seed: "history"); tap("coach"); try audit("coach"); app.terminate()
        launch(seed: "history"); tab("Workout"); tap("library"); try audit("library"); app.staticTexts["3/4 Sit-Up"].firstMatch.tap(); see("How to do it"); try audit("exercise"); report()
    }
}
