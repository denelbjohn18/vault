import XCTest

@MainActor
final class VaultUITests: XCTestCase {
    private let app = XCUIApplication()
    private let pattern = [0, 1, 2, 3, 4, 9, 14, 19]

    func testImportLockUnlockAndRelaunch() {
        beginSetup()
        reviewFirstImport()
        tap("import.commit")
        tap("import.viewFiles")
        expectText("your files.")

        capture("Files")
        tap("Poppy field")
        tap("Next item")
        expectText("Through the arch")
        tap("Favorite")
        tap("Back")
        tap("Favorites")
        XCTAssertTrue(app.buttons["Through the arch"].exists)
        XCTAssertFalse(app.buttons["Poppy field"].exists)
        tap("Settings")
        capture("Settings")
        tap("Lock vault")
        expectText("unlock.")
        XCTAssertFalse(app.staticTexts["your files."].exists)
        enter(pattern, submit: "Unlock")
        expectText("your files.")
        XCTAssertTrue(app.buttons["Poppy field"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Through the arch"].exists)

        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["Begin"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["your files."].exists)
    }

    func testMismatchRetryAndUnknownPatternAfterBackgrounding() {
        beginSetup()
        let wrong = Array(pattern.reversed())
        enter(wrong, submit: "Confirm pattern")
        expectText("Patterns differ. Try the second one again.")
        reviewFirstImport()
        XCTAssertTrue(app.buttons["import.commit"].waitForExistence(timeout: 5))

        XCUIDevice.shared.press(.home)
        app.activate()
        expectText("unlock.")
        XCTAssertFalse(app.buttons["import.commit"].exists)
        enter(wrong, submit: "Unlock")
        expectText("no files yet.")
        XCTAssertFalse(app.staticTexts["your files."].exists)
        tap("Draw a pattern")
        expectText("unlock.")
    }

    private func beginSetup() {
        continueAfterFailure = false
        app.launch()
        XCTAssertTrue(app.buttons["Begin"].waitForExistence(timeout: 5))
        capture("Welcome")
        tap("Begin")
        capture("Pattern")
        enter(pattern, submit: "Continue")
    }

    private func reviewFirstImport() {
        enter(pattern, submit: "Confirm pattern")
        tap("setup.saved")
        tap("setup.continue")
        tap("Add your first items")
        tap("import.photos")
        tap("import.review")
    }

    private func enter(_ dots: [Int], submit: String) {
        let button = app.buttons[submit]
        XCTAssertTrue(button.exists || button.waitForExistence(timeout: 5), "Missing \(submit)")
        XCTAssertFalse(button.isEnabled)
        for dot in dots { app.buttons["pattern.dot.\(dot)"].tap() }
        XCTAssertTrue(button.isEnabled)
        button.tap()
    }

    private func capture(_ title: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = title
        image.lifetime = .keepAlways
        add(image)
    }

    private func tap(_ name: String) {
        let button = app.buttons[name]
        XCTAssertTrue(button.exists || button.waitForExistence(timeout: 5), "Missing \(name)")
        button.tap()
    }

    private func expectText(_ text: String) {
        XCTAssertTrue(app.staticTexts[text].exists || app.staticTexts[text].waitForExistence(timeout: 5), "Missing \(text)")
    }
}
