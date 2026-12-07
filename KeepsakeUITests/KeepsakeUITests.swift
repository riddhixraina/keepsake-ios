import XCTest

/// Runs the whole app the way a person would. Needs a photo of a dog in the simulator.
final class KeepsakeUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testSearchLabelAndFindAgain() {
        let app = XCUIApplication()
        app.launch()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow Full Access"]
        if allow.waitForExistence(timeout: 8) { allow.tap() }

        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertTrue(app.scrollViews.buttons.firstMatch.waitForExistence(timeout: 60))
        let reading = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Reading'")).firstMatch
        XCTAssertTrue(reading.waitForNonExistence(timeout: 120))
        capture("1-home")

        search("show me dogs", in: field)
        let dog = app.buttons["Looks like dog"].firstMatch
        XCTAssertTrue(dog.waitForExistence(timeout: 10))
        capture("2-dogs")

        // A name Vision could not know, added by the user, is searchable right away.
        dog.tap()
        let labelField = app.textFields["Add a name or place, like Sam"]
        if !labelField.waitForExistence(timeout: 3) { app.swipeUp() }
        XCTAssertTrue(labelField.waitForExistence(timeout: 5))
        labelField.tap()
        labelField.typeText("Biscuit\n")
        XCTAssertTrue(app.staticTexts["Biscuit"].firstMatch.waitForExistence(timeout: 5))
        capture("3-detail")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        search("When did I last see Biscuit?", in: field)
        XCTAssertTrue(app.staticTexts["The newest photo that matches"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["You labeled it Biscuit"].exists)
        capture("4-when")

        search("spaceship", in: field)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'No Results'")).firstMatch.waitForExistence(timeout: 10))
    }

    private func search(_ text: String, in field: XCUIElement) {
        field.tap()
        let clear = field.buttons["Clear text"]
        if clear.exists { clear.tap() }
        field.typeText(text + "\n")
    }

    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
