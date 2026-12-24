import XCTest

@MainActor
final class VaultUITests: XCTestCase {
    private let app = XCUIApplication()
    private let pattern = [0, 1, 2, 3, 4, 9, 14, 13]
    private var recoveryWords = ""

    func testImportLockUnlockAndRelaunch() {
        beginSetup()
        reviewFirstImport()
        tap("import.commit")
        tap("import.viewFiles")
        expectText("your files.")

        capture("Files")
        tap("Poppy field")
        tap("export.viewer")
        expectText("review export.")
        expectText("Sample-10.png")
        capture("Review export")
        tap("export.cancel")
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
        XCTAssertTrue(app.buttons["Poppy field"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.buttons["Through the arch"].exists)

        app.terminate()
        app.launch()
        expectText("unlock.")
        XCTAssertFalse(app.staticTexts["your files."].exists)
        tap("Recover")
        enterWords()
        let replacement = Array(pattern.reversed())
        enter(replacement, submit: "Continue")
        enter(replacement, submit: "Confirm pattern")
        expectText("your files.")
        tap("Favorites")
        XCTAssertTrue(app.buttons["Through the arch"].exists)
        XCTAssertFalse(app.buttons["Poppy field"].exists)
    }

    func testRecoveryCopyAndRegeneration() {
        beginSetup()
        enter(pattern, submit: "Confirm pattern")
        let copy = app.buttons["setup.copy"]
        tap("setup.copy")
        XCTAssertEqual(copy.label, "Copied")
        tap("Generate new words")
        XCTAssertEqual(copy.label, "Copy words")
        tap("setup.saved")
        XCTAssertTrue(app.secureTextFields["words.entry"].waitForExistence(timeout: 12))
        XCTAssertFalse(copy.exists)
    }

    func testCancelInFilesKeepsOriginal() {
        beginSetup()
        reviewFirstImport()
        tap("import.commit")
        tap("import.viewFiles")
        tap("Poppy field")
        tap("export.viewer")
        tap("export.commit")
        // On iPhone, Files can start inside a folder with Cancel one level up.
        let buttons = app.navigationBars.buttons
        let cancel = buttons["Cancel"].firstMatch
        let ready = buttons.matching(NSPredicate(format: "label IN %@", ["Cancel", "Save"])).firstMatch
        XCTAssertTrue(ready.waitForExistence(timeout: 90))
        if !cancel.exists {
            let back = buttons["BackButton"].firstMatch
            XCTAssertTrue(back.waitForExistence(timeout: 5))
            back.tap()
        }
        XCTAssertTrue(cancel.waitForExistence(timeout: 12))
        cancel.tap()
        expectText("export canceled.")
        tap("export.done")
        expectText("Poppy field")
    }

    func testMismatchRetryAndUnknownPatternAfterBackgrounding() {
        beginSetup()
        let wrong = Array(pattern.reversed())
        enter(wrong, submit: "Confirm pattern")
        expectText("Patterns differ. Try the second one again.")
        reviewFirstImport()
        XCTAssertTrue(app.buttons["import.commit"].waitForExistence(timeout: 12))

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
        app.launchEnvironment["VAULT_UI_TEST_ID"] = UUID().uuidString
        app.launch()
        XCTAssertTrue(app.buttons["Begin"].waitForExistence(timeout: 12))
        capture("Welcome")
        tap("Begin")
        capture("Pattern")
        enter(pattern, submit: "Continue")
    }

    private func reviewFirstImport() {
        enter(pattern, submit: "Confirm pattern")
        let label = app.staticTexts["setup.words"]
        XCTAssertTrue(label.waitForExistence(timeout: 12))
        recoveryWords = label.label
        tap("setup.saved")
        enterWords()
        tap("setup.continue")
        tap("Add your first items")
        tap("import.photos")
        tap("import.review")
    }

    private func enterWords() {
        let field = app.secureTextFields["words.entry"]
        XCTAssertTrue(field.waitForExistence(timeout: 12))
        field.tap()
        field.typeText(recoveryWords)
        tap("words.submit")
    }

    private func enter(_ dots: [Int], submit: String) {
        let button = app.buttons[submit]
        XCTAssertTrue(button.exists || button.waitForExistence(timeout: 12), "Missing \(submit)")
        XCTAssertFalse(button.isEnabled)
        for dot in dots {
            let target = app.buttons["pattern.dot.\(dot)"]
            target.tap()
            // Check each event before sending the next one on a busy simulator.
            if !target.isSelected { target.tap() }
            XCTAssertTrue(target.isSelected)
        }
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
        XCTAssertTrue(button.exists || button.waitForExistence(timeout: 12), "Missing \(name)")
        button.tap()
    }

    private func expectText(_ text: String) {
        XCTAssertTrue(app.staticTexts[text].exists || app.staticTexts[text].waitForExistence(timeout: 12), "Missing \(text)")
    }
}
