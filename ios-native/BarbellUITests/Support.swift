import XCTest

/// Every test gets its own storage folder, so none depends on another and none touches real training.
class BarbellUITestCase: XCTestCase {
    @MainActor lazy var app = XCUIApplication()
    override func setUpWithError() throws { continueAfterFailure = false }
    /// The first start after an install can lose its launch arguments, and the app then opens its normal, empty storage. That start is spent here.
    override class func setUp() { super.setUp(); MainActor.assumeIsolated { let a = XCUIApplication(); a.launch(); a.terminate() } }

    @MainActor func launch(seed: String? = nil, fresh: Bool = true, extra: [String] = []) {
        app.launchArguments = ["-storage", name.filter(\.isLetter)] + (fresh ? ["-fresh"] : []) + (seed.map { ["-seed", $0] } ?? []) + extra
        app.launch()
        // The first start after installing is slow on a busy Mac; what is tested here is what comes after it.
        XCTAssertTrue(app.buttons.firstMatch.waitForExistence(timeout: 30), "the app did not open")
    }
    @MainActor subscript(id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }
    @MainActor func tap(_ id: String, wait: TimeInterval = 8, file: StaticString = #filePath, line: UInt = #line) {
        let e = self[id]
        XCTAssertTrue(find(e, wait), "\(id) is missing", file: file, line: line)
        reach(e); e.tap()
    }
    @MainActor func tapText(_ label: String, wait: TimeInterval = 8, file: StaticString = #filePath, line: UInt = #line) {
        let e = app.buttons[label].firstMatch
        XCTAssertTrue(find(e, wait), "“\(label)” is missing", file: file, line: line)
        reach(e); e.tap()
    }
    /// Rows below the fold of a list do not exist until they are scrolled to. On an opened iPhone Duo,
    /// XCTest's swipes do not move a list (a finger does), so check long lists there by hand.
    @MainActor func find(_ e: XCUIElement, _ wait: TimeInterval) -> Bool {
        if e.waitForExistence(timeout: min(wait, 4)) { return true }
        for _ in 0..<14 { app.swipeUp(velocity: .slow); if e.waitForExistence(timeout: 1) { return true } }
        return false
    }
    @MainActor func reach(_ e: XCUIElement) { var n = 0; while !e.isHittable, n < 8 { app.swipeUp(velocity: .slow); n += 1 } }
    @MainActor func see(_ text: String, wait: TimeInterval = 8, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch.waitForExistence(timeout: wait), "“\(text)” is not on screen", file: file, line: line)
    }
    @MainActor func shot(_ name: String) {
        // An opened iPhone Duo shows the app on its second screen, which `main` is not.
        let a = XCTAttachment(screenshot: XCUIScreen.screens.count > 1 ? app.screenshot() : XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
    /// An opened iPhone Duo stands the tabs at the side, outside the tab bar element.
    @MainActor func tab(_ name: String) { let b = app.tabBars.buttons[name].firstMatch; (b.exists ? b : app.buttons[name].firstMatch).tap() }
}
