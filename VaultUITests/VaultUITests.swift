import XCTest

@MainActor
final class VaultUITests: XCTestCase {
    private let app = XCUIApplication()
    private let pattern = [0, 1, 2, 3, 4, 9, 14, 13]
    private var recoveryWords = ""

    func testImportLockUnlockAndRelaunch() {
        beginSetup()
        reviewFirstImport()
        finishFirstImport()
        expectText("your files.")

        capture("Files")
        tap("Poppy field")
        tap("export.viewer")
        expectText("review export.")
        expectText("Sample-10.png")
        capture("Review export")
        tap("export.cancel")
        app.swipeLeft()
        expectText("Through the arch")
        tap("Favorite")
        tap("Back")
        tap("Favorites")
        XCTAssertTrue(app.buttons["Through the arch"].exists)
        XCTAssertFalse(app.buttons["Poppy field"].exists)
        tap("Settings")
        expectText("vault settings.")
        XCTAssertFalse(app.buttons["Recovery words"].exists)
        XCTAssertFalse(app.buttons["Lock vault"].exists)
        XCTAssertFalse(app.buttons["Back"].exists)
        XCTAssertTrue(app.buttons["Change pattern"].isHittable)
        XCTAssertTrue((app.buttons["Vault storage"].value as? String)?.hasPrefix("2 items") == true)
        tapVisibleLock()
        XCTAssertFalse(app.staticTexts["your files."].exists)
        tap("Back")
        XCTAssertTrue(app.buttons["welcome.open"].waitForExistence(timeout: 12))
        tap("welcome.open")
        expectText("unlock.")
        enter(pattern, submit: "Unlock")
        expectText("your files.")
        XCTAssertTrue(app.buttons["Poppy field"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.buttons["Through the arch"].exists)

        app.terminate()
        app.launch()
        expectText("unlock.")
        XCTAssertFalse(app.staticTexts["your files."].exists)
        tap("Back")
        tap("welcome.open")
        expectText("unlock.")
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

    func testReadOnlyRescueReviewsSelectedFilesAndLocks() {
        beginSetup()
        reviewFirstImport()
        finishFirstImport()
        tapVisibleLock()
        tap("Recover")
        enterWords(submit: "recover.rescue")
        expectText("Rescue files")
        XCTAssertFalse(app.buttons["rescue.export"].isEnabled)
        tap("rescue.item.10")
        XCTAssertTrue(app.buttons["rescue.export"].wait(for: \.isEnabled, toEqual: true, timeout: 5))
        tap("rescue.export")
        expectText("review export.")
        expectText("1 original")
        expectText("Sample-10.png")
        XCTAssertFalse(app.staticTexts["Sample-11.png"].exists)
        tap("export.cancel")
        expectText("Rescue files")
        tapVisibleLock()
        XCTAssertFalse(app.buttons["rescue.item.10"].exists)
        enter(pattern, submit: "Unlock")
        expectText("your files.")
        XCTAssertTrue(app.buttons["Poppy field"].waitForExistence(timeout: 12))
    }

    func testFilesAndFolders() {
        beginSetup()
        openFirstImport()
        tap("import.photos")
        for id in [12, 1, 2, 3, 4, 5, 6, 7, 8, 9] { tap("import.sample.\(id)") }
        tap("import.review")
        finishFirstImport()
        XCTAssertFalse(app.buttons["Audio"].exists || app.buttons["Other"].exists || app.buttons["Favorites"].exists)
        tap("Videos")
        XCTAssertTrue(app.buttons["files.item.3"].exists)
        XCTAssertFalse(app.buttons["files.item.10"].exists)
        tap("All")
        tap("Poppy field")
        tap("Favorite")
        tap("Back")
        XCTAssertTrue(app.buttons["Favorites"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        capture("Files")
        tap("Folders")
        XCTAssertTrue(app.buttons["New folder"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        capture("Empty")
        tap("Files")

        func create(_ name: String) {
            tap("New folder")
            let field = app.textFields["Folder name"]
            XCTAssertTrue(field.wait(for: \.isHittable, toEqual: true, timeout: 6))
            field.tap()
            field.typeText(name)
            tap("Create folder")
            XCTAssertTrue(field.waitForNonExistence(timeout: 6))
        }

        for (name, pair) in [("City walks", [11, 4]), ("Beach days", [5, 3]), ("Gardens", [10, 2]),
                             ("Out at sea", [1, 8]), ("Sunsets", [12, 9]), ("Weekends", [6, 7])] {
            tap("Select")
            XCTAssertTrue(app.buttons["Select all"].wait(for: \.isHittable, toEqual: true, timeout: 6))
            for id in pair {
                let visible = app.buttons.matching(identifier: "files.item.\(id)").allElementsBoundByIndex.filter(\.isHittable)
                XCTAssertEqual(visible.count, 1)
                visible.first?.tap()
            }
            tap("Move to folder")
            create(name)
            tap(name)
            XCTAssertTrue(app.buttons["Select"].wait(for: \.isHittable, toEqual: true, timeout: 6))
        }
        tap("Folders")
        XCTAssertTrue(app.buttons["Weekends"].wait(for: \.isHittable, toEqual: true, timeout: 6))
        capture("Folders")
        tap("Options for Gardens")
        tap("Rename")
        let field = app.textFields["Folder name"]
        XCTAssertTrue(field.wait(for: \.isHittable, toEqual: true, timeout: 6))
        field.tap()
        field.typeText(" abroad")
        tap("Rename folder")
        XCTAssertTrue(field.waitForNonExistence(timeout: 6))
        tap("Gardens abroad")
        XCTAssertTrue(app.buttons["folder.item.10"].waitForExistence(timeout: 5))
        tap("Back")
        tap("Options for Gardens abroad")
        tap("Delete folder")
        app.alerts.buttons["Cancel"].tap()
        tap("Options for Gardens abroad")
        tap("Delete folder")
        app.alerts.buttons["Delete folder"].tap()
        XCTAssertTrue(app.buttons["Gardens abroad"].waitForNonExistence(timeout: 5))
        create("Sketches")
        let search = app.textFields["Search folders"]
        XCTAssertFalse(search.exists)
        create("Notes")
        XCTAssertTrue(search.wait(for: \.isHittable, toEqual: true, timeout: 6))
        search.tap()
        search.typeText("city\n")
        XCTAssertTrue(app.buttons["City walks"].exists)
        XCTAssertFalse(app.buttons["Notes"].exists)
        tap("Clear search")
        XCTAssertTrue(app.buttons["Notes"].waitForExistence(timeout: 5))
        tap("Files")
        expectText("12 items")
        tap("Favorites")
        XCTAssertTrue(app.buttons["files.item.10"].exists)
    }

    func testDirectLockAcrossLibraryAndFolders() {
        beginSetup()
        reviewFirstImport()
        finishFirstImport()
        expectText("your files.")
        for title in ["Search", "Trash", "Lock now"] {
            XCTAssertTrue(app.buttons[title].wait(for: \.isHittable, toEqual: true, timeout: 5),
                          "Expected \(title) directly on the library")
        }
        XCTAssertFalse(app.buttons["Library options"].exists)
        capture("Library with direct actions")

        app.buttons["Lock now"].tap()
        expectText("unlock.")
        XCTAssertFalse(app.staticTexts["your files."].exists)
        enter(pattern, submit: "Unlock")
        expectText("your files.")
        tap("Folders")
        expectText("folders.")
        XCTAssertTrue(app.buttons["Lock now"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        capture("Folders with direct lock")

        app.buttons["Lock now"].tap()
        expectText("unlock.")
        XCTAssertFalse(app.staticTexts["folders."].exists)
        enter(pattern, submit: "Unlock")
        expectText("your files.")
        XCTAssertTrue(app.buttons["Poppy field"].waitForExistence(timeout: 10))
        tap("Poppy field")
        let photo = app.images["viewer.photo"]
        XCTAssertTrue(photo.waitForExistence(timeout: 10))
        let viewerLock = app.buttons["viewer.lock"]
        XCTAssertTrue(viewerLock.wait(for: \.isHittable, toEqual: true, timeout: 5))
        viewerLock.tap()
        expectText("unlock.")
        XCTAssertTrue(photo.waitForNonExistence(timeout: 5))
        enter(pattern, submit: "Unlock")
        expectText("your files.")
        XCTAssertTrue(app.buttons["Poppy field"].waitForExistence(timeout: 10))
    }

    func testLockFromImportExportAndBackup() {
        beginSetup()
        reviewFirstImport()
        finishFirstImport()

        func lockAndReopen() {
            tapVisibleLock()
            enter(pattern, submit: "Unlock")
            expectText("your files.")
            XCTAssertTrue(app.buttons["Poppy field"].waitForExistence(timeout: 10))
            XCTAssertFalse(app.buttons["Night ferry"].exists)
        }

        tap("Add items")
        tap("import.photos")
        tap("import.review")
        tap("import.back")
        expectText("choose samples.")
        tap("import.review")
        expectText("review import.")
        capture("Import review with lock")
        lockAndReopen()

        tap("Poppy field")
        tap("export.viewer")
        expectText("review export.")
        capture("Export review with lock")
        lockAndReopen()

        tap("Settings")
        tap("Backup & restore")
        expectText("backup & restore.")
        lockAndReopen()
    }

    func testDirectLibraryAndViewerActionsAtAccessibilitySize() {
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        defer { app.launchArguments = [] }
        beginSetup()
        reviewFirstImport()
        finishFirstImport()
        for title in ["Search", "Trash", "Lock now"] {
            let action = app.buttons[title].firstMatch
            XCTAssertTrue(action.wait(for: \.isHittable, toEqual: true, timeout: 5), "Unreachable action: \(title)")
            XCTAssertTrue(app.frame.contains(action.frame))
        }
        capture("Library actions at accessibility size")
        tap("Poppy field")
        XCTAssertTrue(app.images["viewer.photo"].waitForExistence(timeout: 10))
        expectText("1 of 2")
        for title in ["viewer.lock", "Next item", "viewer.info", "viewer.edit", "export.viewer"] {
            let action = app.buttons[title].firstMatch
            XCTAssertTrue(action.wait(for: \.isHittable, toEqual: true, timeout: 5), "Unreachable action: \(title)")
            XCTAssertTrue(app.frame.contains(action.frame))
        }
        app.buttons["Next item"].tap()
        expectText("Through the arch")
        expectText("2 of 2")
        XCTAssertTrue(app.buttons["Previous item"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        app.buttons["Previous item"].tap()
        expectText("Poppy field")
        expectText("1 of 2")
        capture("Viewer controls at accessibility size")
    }

    func testFullScreenPhotoBrowsing() {
        beginSetup()
        openFirstImport()
        tap("import.photos")
        tap("import.sample.12")
        tap("import.sample.1")
        tap("import.review")
        finishFirstImport()
        capture("Photos library")
        tap("Poppy field")
        let photo = app.images["viewer.photo"]
        XCTAssertTrue(photo.waitForExistence(timeout: 10))
        let center = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        expectText("1 of 4")
        XCTAssertTrue(app.buttons["viewer.lock"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertTrue(app.buttons["Previous item"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Next item"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        app.buttons["Next item"].tap()
        expectText("Through the arch")
        expectText("2 of 4")
        XCTAssertTrue(app.buttons["Previous item"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        app.buttons["Previous item"].tap()
        expectText("Poppy field")
        expectText("1 of 4")
        capture("Photo controls")
        center.tap()
        XCTAssertTrue(app.buttons["Item details"].waitForNonExistence(timeout: 3))
        capture("Immersive photo")
        center.doubleTap()
        XCTAssertTrue(app.images.matching(NSPredicate(format: "identifier == %@ AND value == %@",
                                                   "viewer.photo", "250%")).firstMatch.waitForExistence(timeout: 4))
        center.tap()
        XCTAssertTrue(app.buttons["Item details"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.images.matching(NSPredicate(format: "identifier == %@ AND value == %@",
                                                   "viewer.photo", "250%")).firstMatch.exists)
        center.tap()
        XCTAssertTrue(app.buttons["Item details"].waitForNonExistence(timeout: 3))
        XCTAssertTrue(app.images.matching(NSPredicate(format: "identifier == %@ AND value == %@",
                                                   "viewer.photo", "250%")).firstMatch.exists)
        center.doubleTap()
        XCTAssertTrue(app.images.matching(NSPredicate(format: "identifier == %@ AND value == %@",
                                                   "viewer.photo", "100%")).firstMatch.waitForExistence(timeout: 4))
        app.swipeLeft()
        center.tap()
        expectText("Through the arch")
        app.swipeLeft()
        expectText("Night ferry")
        app.swipeLeft()
        expectText("Blue hour")
        app.swipeRight()
        expectText("Night ferry")
        tap("viewer.thumbnail.0")
        expectText("Poppy field")
        tap("viewer.info")
        expectText("Photo information")
        capture("Photo information")
        tap("viewer.info.done")
        tap("viewer.edit")
        let saveCopy = app.buttons["editor.save"]
        XCTAssertTrue(saveCopy.waitForExistence(timeout: 5))
        XCTAssertFalse(saveCopy.isEnabled)
        tap("editor.rotate")
        XCTAssertTrue(saveCopy.wait(for: \.isEnabled, toEqual: true, timeout: 10))
        capture("Photo editing")
        tap("editor.save")
        XCTAssertTrue(app.buttons["viewer.info"].waitForExistence(timeout: 15))
        expectText("Poppy field")
        app.swipeDown()
        expectText("your files.")
        XCTAssertTrue(app.buttons["Edited photo.png"].waitForExistence(timeout: 10))
        tap("Edited photo.png")
        XCTAssertTrue(photo.waitForExistence(timeout: 10))
        tap("Back")
        XCTAssertTrue(app.buttons["Poppy field"].exists)
    }

    func testPhotoFilmstripStaysSynchronizedWithPaging() {
        beginSetup()
        openFirstImport()
        tap("import.photos")
        tap("import.sample.12")
        tap("import.sample.1")
        tap("import.review")
        finishFirstImport()
        XCUIDevice.shared.orientation = .portrait
        tap("Poppy field")
        XCTAssertTrue(app.images["viewer.photo"].waitForExistence(timeout: 10))

        let titles = ["Poppy field", "Through the arch", "Night ferry", "Blue hour"]
        func expectSelection(_ index: Int) {
            expectText(titles[index])
            XCTAssertTrue(app.buttons["viewer.thumbnail.\(index)"].wait(for: \.isSelected, toEqual: true, timeout: 5))
            for position in titles.indices where position != index {
                XCTAssertFalse(app.buttons["viewer.thumbnail.\(position)"].isSelected)
            }
        }
        let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let left = app.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.5))
        let right = app.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.5))
        expectSelection(0)

        // Keep endpoint checks short: a long outward drag also invokes native zoom dismissal.
        middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: 24, dy: 0)),
                     withVelocity: .slow, thenHoldForDuration: 0.5)
        expectSelection(0)
        // Release before halfway with no remaining velocity to cancel the page turn.
        middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: -60, dy: 0)),
                     withVelocity: .slow, thenHoldForDuration: 0.5)
        expectSelection(0)
        right.press(forDuration: 0.05, thenDragTo: left, withVelocity: .slow, thenHoldForDuration: 0.2)
        expectSelection(1)
        middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: 60, dy: 0)),
                     withVelocity: .slow, thenHoldForDuration: 0.5)
        expectSelection(1)
        left.press(forDuration: 0.05, thenDragTo: right, withVelocity: .slow, thenHoldForDuration: 0.2)
        expectSelection(0)

        tap("viewer.thumbnail.2")
        expectSelection(2)
        right.press(forDuration: 0.05, thenDragTo: left, withVelocity: .slow, thenHoldForDuration: 0.2)
        expectSelection(3)
        middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: -24, dy: 0)),
                     withVelocity: .slow, thenHoldForDuration: 0.5)
        expectSelection(3)

        middle.tap()
        XCTAssertTrue(app.buttons["viewer.info"].waitForNonExistence(timeout: 3))
        XCTAssertTrue(app.buttons["viewer.thumbnail.3"].waitForNonExistence(timeout: 3))
        middle.tap()
        XCTAssertTrue(app.buttons["viewer.info"].waitForExistence(timeout: 3))
        expectSelection(3)
        tap("viewer.thumbnail.1")
        expectSelection(1)
        middle.tap()
        XCTAssertTrue(app.buttons["viewer.info"].waitForNonExistence(timeout: 3))
        right.press(forDuration: 0.05, thenDragTo: left, withVelocity: .slow, thenHoldForDuration: 0.2)
        middle.tap()
        XCTAssertTrue(app.buttons["viewer.info"].waitForExistence(timeout: 3))
        expectSelection(2)
        tap("viewer.thumbnail.0")
        expectSelection(0)
    }

    func testPhotoPagingAndReturnToScrolledLibrary() {
        beginSetup()
        openFirstImport()
        tap("import.photos")
        // The first two samples are preselected. Selection order is the viewing order.
        for id in [12, 1, 2, 3, 4, 5, 6, 7, 8, 9] { tap("import.sample.\(id)") }
        tap("import.review")
        tap("import.commit")
        tap("import.viewFiles")
        // Landscape requires scrolling even when all twelve samples fit in portrait.
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertGreaterThan(app.frame.width, app.frame.height)

        func reveal(_ item: XCUIElement, bottomInset: CGFloat = 90) {
            let toolbarLock = app.buttons["Lock now"].firstMatch
            XCTAssertTrue(toolbarLock.waitForExistence(timeout: 5))
            let minY = max(app.frame.minY + 10, toolbarLock.frame.maxY + 6)
            let visible = CGRect(x: app.frame.minX, y: minY, width: app.frame.width,
                                 height: max(0, app.frame.maxY - bottomInset - 10 - minY))
            for _ in 0..<8 {
                if item.exists, item.isHittable, visible.contains(item.frame) { return }
                let distance = item.exists ? max(-120, min(120, item.frame.midY - visible.midY)) : 120
                let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance)),
                            withVelocity: .slow, thenHoldForDuration: 0.2)
            }
            XCTAssertTrue(item.isHittable && visible.contains(item.frame), "Expected the whole photo tile to be visible")
        }

        let first = app.buttons["files.item.10"]
        let anchor = app.buttons["files.item.4"]
        let destination = app.buttons["files.item.5"]
        XCTAssertTrue(first.waitForExistence(timeout: 12))
        XCTAssertTrue(first.isHittable)
        reveal(anchor)
        XCTAssertTrue(destination.isHittable)
        let scrolledFrame = anchor.frame
        anchor.tap()

        let photo = app.images["viewer.photo"]
        XCTAssertTrue(photo.waitForExistence(timeout: 10))
        let previous = app.buttons["Previous item"]
        let next = app.buttons["Next item"]
        XCTAssertTrue(previous.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertTrue(next.isHittable)
        XCTAssertGreaterThan(previous.frame.minY, app.buttons["Back"].firstMatch.frame.maxY)
        capture("Landscape viewer")
        let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let left = app.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.5))
        let right = app.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.5))
        for _ in 0..<3 {
            right.press(forDuration: 0.05, thenDragTo: left)
            expectText("Evening walk")
            left.press(forDuration: 0.05, thenDragTo: right)
            expectText("Blue shutters")
        }
        right.press(forDuration: 0.05, thenDragTo: left)
        expectText("Evening walk")

        middle.doubleTap()
        let zoomed = app.images.matching(NSPredicate(format: "identifier == %@ AND value == %@",
                                                     "viewer.photo", "250%")).firstMatch
        XCTAssertTrue(zoomed.waitForExistence(timeout: 5))
        middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: 90)),
                     withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertTrue(zoomed.exists)
        XCTAssertTrue(app.buttons["viewer.info"].exists)
        tap("export.viewer")
        tap("export.cancel")
        XCTAssertTrue(zoomed.waitForExistence(timeout: 5))
        middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: 90)),
                     withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertTrue(zoomed.exists)
        XCTAssertTrue(app.buttons["viewer.info"].exists)
        middle.doubleTap()
        let fitted = app.images.matching(NSPredicate(format: "identifier == %@ AND value == %@",
                                                     "viewer.photo", "100%")).firstMatch
        XCTAssertTrue(fitted.waitForExistence(timeout: 5))

        // A small drag released at rest must return to the viewer instead of dismissing.
        middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: 24)),
                     withVelocity: .slow, thenHoldForDuration: 0.35)
        XCTAssertTrue(app.buttons["viewer.info"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        expectText("Evening walk")
        middle.press(forDuration: 0.05,
                     thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.88)),
                     withVelocity: .slow, thenHoldForDuration: 0)

        XCTAssertTrue(photo.waitForNonExistence(timeout: 5))
        XCTAssertTrue(destination.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertEqual(anchor.frame.minY, scrolledFrame.minY, accuracy: 3)
        XCTAssertEqual(anchor.frame.minX, scrolledFrame.minX, accuracy: 3)
        destination.tap()
        XCTAssertTrue(photo.waitForExistence(timeout: 10))
        expectText("Evening walk")
        tap("Back")
        XCTAssertTrue(destination.wait(for: \.isHittable, toEqual: true, timeout: 5))

        // Search presents the same viewer from a nested navigation route.
        tap("Search")
        expectText("search.")
        let searchAnchor = app.buttons["search.item.4"]
        reveal(searchAnchor, bottomInset: 0)
        searchAnchor.tap()
        XCTAssertTrue(photo.waitForExistence(timeout: 10))
        middle.doubleTap()
        XCTAssertTrue(zoomed.waitForExistence(timeout: 5))
        middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: 90)),
                     withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertTrue(zoomed.exists)
        XCTAssertTrue(app.buttons["viewer.info"].exists)
        middle.doubleTap()
        XCTAssertTrue(fitted.waitForExistence(timeout: 5))
        middle.press(forDuration: 0.05,
                     thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.88)),
                     withVelocity: .slow, thenHoldForDuration: 0)
        XCTAssertTrue(photo.waitForNonExistence(timeout: 5))
        expectText("search.")
        XCTAssertTrue(searchAnchor.wait(for: \.isHittable, toEqual: true, timeout: 5))
        tap("Back")
        expectText("your files.")

        // Moving to an offscreen item must reveal its source before returning.
        for _ in 0..<4 where !first.isHittable { app.swipeDown() }
        XCTAssertTrue(first.wait(for: \.isHittable, toEqual: true, timeout: 5))
        first.tap()
        XCTAssertTrue(photo.waitForExistence(timeout: 10))
        for title in ["Through the arch", "Night ferry", "Blue hour", "Lemon grove", "The breakers",
                      "Blue shutters", "Evening walk", "First coffee", "Bike ride", "The headland", "Quiet sky"] {
            right.press(forDuration: 0.05, thenDragTo: left)
            expectText(title)
        }
        middle.press(forDuration: 0.05,
                     thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.88)),
                     withVelocity: .slow, thenHoldForDuration: 0)
        XCTAssertTrue(photo.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["files.item.9"].wait(for: \.isHittable, toEqual: true, timeout: 5))
    }

    func testPhotoReturnsToNewOffscreenTile() {
        beginSetup()
        openFirstImport()
        tap("import.photos")
        for id in [12, 1, 2, 3, 4, 5, 6, 7, 8, 9] { tap("import.sample.\(id)") }
        tap("import.review")
        tap("import.commit")
        tap("import.viewFiles")
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertGreaterThan(app.frame.width, app.frame.height)

        let first = app.buttons["files.item.10"]
        let destination = app.buttons["files.item.9"]
        XCTAssertTrue(first.waitForExistence(timeout: 12))
        XCTAssertTrue(first.isHittable)
        if destination.exists { XCTAssertGreaterThan(destination.frame.minY, app.frame.height - 90) }
        first.tap()
        let photo = app.images["viewer.photo"]
        XCTAssertTrue(photo.waitForExistence(timeout: 10))
        let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let left = app.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.5))
        let right = app.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.5))
        for title in ["Through the arch", "Night ferry", "Blue hour", "Lemon grove", "The breakers",
                      "Blue shutters", "Evening walk", "First coffee", "Bike ride", "The headland", "Quiet sky"] {
            right.press(forDuration: 0.05, thenDragTo: left)
            expectText(title)
        }
        middle.press(forDuration: 0.05,
                     thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.88)),
                     withVelocity: .slow, thenHoldForDuration: 0)
        XCTAssertTrue(photo.waitForNonExistence(timeout: 5))
        XCTAssertTrue(destination.wait(for: \.isHittable, toEqual: true, timeout: 5))
        let usableViewport = CGRect(x: app.frame.minX, y: app.frame.minY + 10,
                                    width: app.frame.width, height: app.frame.height - 110)
        let visiblePhoto = destination.frame.intersection(usableViewport)
        XCTAssertGreaterThan(visiblePhoto.width, 0)
        XCTAssertGreaterThanOrEqual(visiblePhoto.height, min(destination.frame.height, usableViewport.height) * 0.85)
    }

    #if VAULT_PORTRAIT_REHEARSAL && targetEnvironment(simulator)
    // Seed an isolated simulator with one 9:16 test image before running.
    func testPortraitPhotoFitsScreenAndRotates() {
        beginSetup()
        openFirstImport()
        tap("import.media")
        let asset = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo,'")).firstMatch
        XCTAssertTrue(asset.waitForExistence(timeout: 30))
        let rect = asset.frame
        XCTAssertTrue(app.frame.contains(rect))
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: rect.midX, dy: rect.midY)).tap()
        tap("Add")
        tap("import.commit")
        tap("import.viewFiles")
        let item = app.buttons.matching(NSPredicate(format: "value BEGINSWITH 'Photo'")).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 12))
        item.tap()
        let photo = app.images["viewer.photo"]
        XCTAssertTrue(photo.waitForExistence(timeout: 8))
        XCTAssertLessThanOrEqual(photo.frame.width, app.frame.width)
        XCTAssertEqual(photo.frame.height / photo.frame.width, 16.0 / 9.0, accuracy: 0.02)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["Item details"].waitForNonExistence(timeout: 3))
        XCTAssertEqual(photo.frame.width, app.frame.width, accuracy: 2)
        XCTAssertEqual(photo.frame.height, app.frame.width * 16 / 9, accuracy: 2)
        capture("Portrait test")
        photo.pinch(withScale: 2, velocity: 2)
        XCTAssertGreaterThan(photo.frame.width, app.frame.width)
        let initialZoom = photo.frame.width / app.frame.width
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.frame.width > app.frame.height)
        XCTAssertEqual(photo.frame.height / app.frame.height, initialZoom, accuracy: 0.03)
        XCTAssertEqual(photo.frame.height / photo.frame.width, 16.0 / 9.0, accuracy: 0.02)
    }
    #endif

    func testSelectionActionsStayAvailableWhenScrolled() {
        beginSetup()
        openFirstImport()
        tap("import.photos")
        for id in [12, 1, 2, 3, 4, 5, 6, 7, 8, 9] { tap("import.sample.\(id)") }
        tap("import.review")
        finishFirstImport()
        tap("Select")
        tap("Select all")
        expectText("12 selected.")
        let share = app.buttons["export.selection"]
        let move = app.buttons["Move to folder"]
        XCTAssertTrue(share.wait(for: \.isHittable, toEqual: true, timeout: 5))
        // All twelve samples can fit in portrait. Force an actual scroll before
        // comparing the position of the pinned controls.
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertGreaterThan(app.frame.width, app.frame.height)
        let selected = app.buttons.matching(NSPredicate(format: "selected == YES"))
        let first = selected["files.item.10"]
        let last = selected["files.item.9"]
        XCTAssertTrue(first.wait(for: \.isHittable, toEqual: true, timeout: 5))
        let firstPosition = share.frame.midY
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
        for _ in 0..<5 where !last.isHittable {
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        capture("Landscape selection actions")
        XCTAssertFalse(first.isHittable)
        XCTAssertTrue(last.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertTrue(move.isHittable && share.isHittable)
        XCTAssertEqual(share.frame.midY, firstPosition, accuracy: 2)
        XCUIDevice.shared.orientation = .portrait
        XCTAssertLessThan(app.frame.width, app.frame.height)
        capture("Selection actions")
        share.tap()
        expectText("review export.")
        tap("export.cancel")
        tap("Move to folder")
        expectText("move to.")
        tap("New folder")
        let field = app.textFields["Folder name"]
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        field.tap()
        field.typeText("Trip")
        tap("Create folder")
        let trip = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Trip'")).firstMatch
        XCTAssertTrue(trip.waitForExistence(timeout: 8))
        trip.tap()
        expectText("your files.")
        tap("Folders")
        XCTAssertTrue(trip.waitForExistence(timeout: 8))
        trip.tap()
        XCTAssertTrue(app.buttons["folder.item.10"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["folder.item.9"].exists)
        capture("Folder contents")
        tap("folder.item.10")
        XCTAssertTrue(app.images["viewer.photo"].waitForExistence(timeout: 10))
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertGreaterThan(app.frame.width, app.frame.height)
        for title in ["viewer.lock", "Next item", "Previous item", "export.viewer", "viewer.edit"] {
            let action = app.buttons[title]
            XCTAssertTrue(action.wait(for: \.isHittable, toEqual: true, timeout: 5))
            XCTAssertTrue(app.frame.contains(action.frame))
        }
        capture("Landscape folder photo")
        tap("Back")
        XCTAssertTrue(app.buttons["folder.item.10"].waitForExistence(timeout: 10))
        tapVisibleLock()
    }

    func testTrashRestoreAndConfirmedBatchDeletion() {
        beginSetup()
        reviewFirstImport()
        finishFirstImport()
        tap("Poppy field")
        tap("files.trash")
        tap("Cancel")
        tap("files.trash")
        app.alerts.buttons["Move to Trash"].tap()
        tap("Trash")
        expectText("trash.")
        tap("trash.item.10")
        tap("trash.restore")
        XCTAssertTrue(app.buttons["Poppy field"].waitForExistence(timeout: 12))
        tap("Settings")
        tap("Vault storage")
        tap("storage.check")
        expectText("All originals verified.")
        tap("Back")
        tap("Files")
        tap("Select")
        tap("Select all")
        tap("files.trash")
        app.alerts.buttons["Move to Trash"].tap()
        tap("Trash")
        tap("Select all")
        tap("trash.purge")
        tap("Cancel")
        XCTAssertTrue(app.buttons["trash.item.10"].exists && app.buttons["trash.item.11"].exists)
        tap("trash.purge")
        tap("Delete permanently")
        expectText("your files.")
        XCTAssertFalse(app.buttons["Select"].exists || app.buttons["Search"].exists)
        XCTAssertTrue(app.buttons["Add files"].exists)
        XCTAssertFalse(app.buttons["Add items"].exists)
        tap("Trash")
        expectText("Trash is empty.")
        tap("Back")
        tap("Lock now")
        enter(pattern, submit: "Unlock")
        expectText("your files.")
        XCTAssertFalse(app.buttons["Poppy field"].exists || app.buttons["Through the arch"].exists)
    }

    func testRecoveryCopyAndRegeneration() {
        beginSetup()
        enter(pattern, submit: "Confirm pattern")
        let copy = app.buttons["setup.copy"]
        let words = app.staticTexts["setup.words"]
        XCTAssertTrue(words.waitForExistence(timeout: 8))
        let original = words.label
        tap("setup.copy")
        XCTAssertEqual(copy.label, "Continue")
        XCTAssertFalse(app.buttons["I’ve saved my words"].exists)
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(copy.wait(for: \.isHittable, toEqual: true, timeout: 8))
        XCTAssertEqual(copy.label, "Continue")
        let unchanged = words.label == original && !original.isEmpty
        XCTAssertTrue(unchanged)
        XCTAssertFalse(app.staticTexts["unlock."].exists)
        tap("Generate new words")
        XCTAssertEqual(copy.label, "Copy words")
        tap("setup.copy")
        XCTAssertEqual(app.buttons["setup.copy"].label, "Continue")
        tap("setup.copy")
        XCTAssertTrue(app.secureTextFields["words.entry"].waitForExistence(timeout: 12))
        XCTAssertFalse(copy.exists)
        XCUIDevice.shared.press(.home)
        app.activate()
        expectText("unlock.")
        XCTAssertFalse(words.exists)
    }

    func testCancelInFilesKeepsOriginal() {
        beginSetup()
        reviewFirstImport()
        finishFirstImport()
        tap("Poppy field")
        tap("export.viewer")
        tap("export.commit")
        cancelFilesPicker()
        expectText("export canceled.")
        tap("export.done")
        expectText("Poppy field")
    }

    private func cancelFilesPicker() {
        // Files remembers the last location, which may be several levels below Browse.
        let buttons = app.navigationBars.buttons
        let cancel = buttons["Cancel"].firstMatch
        let ready = buttons.matching(NSPredicate(format: "label IN %@", ["Cancel", "Save"])).firstMatch
        XCTAssertTrue(ready.waitForExistence(timeout: 90))
        let back = buttons["BackButton"].firstMatch
        // On a cold launch Files can briefly show Cancel, then restore a nested folder.
        // Re-evaluate both controls through that transition and tap only a stable target.
        let deadline = Date().addingTimeInterval(60)
        while Date() < deadline {
            if cancel.waitForExistence(timeout: 2), cancel.isHittable,
               cancel.waitForExistence(timeout: 2), cancel.isHittable {
                cancel.tap()
                return
            }
            if back.exists && back.isHittable { back.tap() }
        }
        XCTFail("Files never exposed a usable Cancel button or returned to Browse.")
    }

    private func startFileBackup() {
        beginSetup()
        reviewFirstImport()
        finishFirstImport()
        requestFileBackup()
    }

    private func requestFileBackup() {
        tap("Settings")
        tap("Backup & restore")
        expectText("backup & restore.")
        tap("Save a backup")
        expectText("save a backup.")
        let field = app.secureTextFields["backup.words"]
        XCTAssertTrue(field.waitForExistence(timeout: 12))
        XCTAssertFalse(app.buttons["backup.files"].isEnabled)
        let summary = app.staticTexts["backup.summary"]
        let estimated = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS 'About'"), object: summary)
        XCTAssertEqual(XCTWaiter.wait(for: [estimated], timeout: 5), .completed)
        expectText("0 of 9 words")
        capture("Save")
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        field.typeText(recoveryWords + "\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        tap("backup.files")
    }

    #if targetEnvironment(simulator)
    func testCancelPrivateCameraThenImport() {
        beginSetup()
        openFirstImport()
        tap("import.camera")
        XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.buttons["Record video"].exists)
        XCTAssertTrue(app.buttons["Record without sound"].exists)
        tap("Cancel")
        #if VAULT_CAMERA_DENIED
        // Run on a disposable simulator after denying camera access to Vault.
        tap("import.camera")
        tap("Take photo")
        XCTAssertTrue(app.alerts["Import couldn’t finish"].waitForExistence(timeout: 12))
        tap("OK")
        #endif
        tap("import.photos")
        tap("import.review")
        finishFirstImport()
    }
    #endif

    #if (VAULT_FOLDER_REHEARSAL || VAULT_SCALE_REHEARSAL) && targetEnvironment(simulator)
    private func chooseLocalTripFolder() {
        beginSetup()
        openFirstImport()
        tap("import.folder")
        let trip = app.cells.matching(NSPredicate(format: "label BEGINSWITH 'Trip'")).firstMatch
        if !trip.waitForExistence(timeout: 6) {
            let browse = app.buttons["Browse"].firstMatch
            if browse.exists { browse.tap() }
            let phone = app.staticTexts["On My iPhone"].firstMatch
            if !trip.waitForExistence(timeout: 4), phone.waitForExistence(timeout: 15) { phone.tap() }
        }
        XCTAssertTrue(trip.waitForExistence(timeout: 30))
        trip.tap()
        let open = app.navigationBars.buttons["Open"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        open.tap()
    }
    #endif

    #if VAULT_SCALE_REHEARSAL && targetEnvironment(simulator)
    // Use a fresh simulator with the synthetic Trip folder described in offline-release.md.
    func testLargeLibraryThroughFiles() {
        chooseLocalTripFolder()
        let commit = app.buttons["import.commit"]
        XCTAssertTrue(commit.waitForExistence(timeout: 90))
        expectText("10000 items from a folder")
        commit.tap()
        XCTAssertTrue(app.buttons["import.viewFiles"].waitForExistence(timeout: 90))
        tap("import.viewFiles")
        tap("Files")
        expectText("your files.")
        XCTAssertTrue(app.buttons["Entry-0000.txt"].waitForExistence(timeout: 12))
        app.swipeUp()
        app.swipeDown()
        tap("Search")
        let search = app.textFields["Search this vault"]
        XCTAssertTrue(search.waitForExistence(timeout: 15))
        search.tap()
        search.typeText("9999")
        tap("Entry-9999.txt")
        expectText("Text preview")
        expectText("Synthetic entry 9999")
        tap("Back")
        tap("Back")
        tap("Lock now")
        enter(pattern, submit: "Unlock")
        expectText("your files.")
        tap("Settings")
        tap("Vault storage")
        let capacity = app.descendants(matching: .any)["storage.capacity"].firstMatch
        XCTAssertTrue(capacity.waitForExistence(timeout: 12))
        XCTAssertEqual(capacity.value as? String, "\(10_000.formatted()) of \(10_000.formatted())")
    }
    #endif

    #if VAULT_FOLDER_REHEARSAL && targetEnvironment(simulator)
    // Seed local Files with Trip/Bars.mp4, Trip/Day/Coast.png and Trip/Day/Empty.
    func testImportLocalFolder() {
        chooseLocalTripFolder()
        expectText("2 items from a folder")
        tap("import.commit")
        tap("import.viewFiles")
        let root = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Trip'")).firstMatch
        XCTAssertTrue(root.waitForExistence(timeout: 15))
        root.tap()
        let day = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Day'")).firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 10))
        day.tap()
        XCTAssertTrue(app.buttons["Coast.png"].waitForExistence(timeout: 10))
        let empty = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Empty'")).firstMatch
        XCTAssertTrue(empty.waitForExistence(timeout: 10))
        empty.tap()
        expectText("No files yet. Select items in Files and choose Move to folder.")
    }
    #endif

    #if VAULT_MEDIA_REHEARSAL && targetEnvironment(simulator)
    // A disposable simulator seeded with the two synthetic test assets as the newest items.
    func testImportPhotoAndVideo() {
        beginSetup()
        openFirstImport()
        tap("import.media")
        let video = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Video,'")).firstMatch
        let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo,'")).firstMatch
        XCTAssertTrue(video.waitForExistence(timeout: 40))
        XCTAssertTrue(photo.waitForExistence(timeout: 12))
        for asset in [video, photo] {
            let rect = asset.frame
            XCTAssertTrue(app.frame.contains(rect))
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: rect.midX, dy: rect.midY)).tap()
        }
        tap("Add")
        expectText("2 items from Photos")
        tap("import.commit")
        tap("import.viewFiles")
        expectText("your files.")
        let movie = app.buttons.matching(NSPredicate(format: "value BEGINSWITH 'Video'")).firstMatch
        XCTAssertTrue(movie.waitForExistence(timeout: 12))
        movie.tap()
        tap("Play video")
        XCTAssertTrue(app.descendants(matching: .any)["viewer.playing"].firstMatch.waitForExistence(timeout: 15))
        tap("export.viewer")
        tap("export.commit")
        let save = app.navigationBars.buttons["Save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 60))
        // The folder rehearsal can leave the Files picker one level inside Trip.
        let local = app.staticTexts["On My iPhone"].firstMatch
        if !local.waitForExistence(timeout: 3) {
            let back = app.navigationBars.buttons["BackButton"].firstMatch
            if back.waitForExistence(timeout: 4) { back.tap() }
        }
        guard local.waitForExistence(timeout: 8) else {
            XCTFail("The picker must be in On My iPhone before exporting.")
            return
        }
        save.tap()
        expectText("export complete.")
        tap("export.done")
        tap("Back")
        tap("Add items")
        tap("import.files")
        let file = app.cells.matching(NSPredicate(format: "label BEGINSWITH 'Bars'")).firstMatch
        let browse = app.buttons["Browse"].firstMatch
        if browse.waitForExistence(timeout: 8) { browse.tap() }
        if !file.waitForExistence(timeout: 4) {
            let phone = app.staticTexts["On My iPhone"].firstMatch
            XCTAssertTrue(phone.waitForExistence(timeout: 15))
            phone.tap()
        }
        XCTAssertTrue(file.waitForExistence(timeout: 15))
        file.tap()
        let open = app.navigationBars.buttons["Open"].firstMatch
        if open.waitForExistence(timeout: 3) { open.tap() }
        expectText("1 item from Files")
        tap("import.commit")
        tap("import.viewFiles")
        expectText("your files.")
        tap("Lock now")
        enter(pattern, submit: "Unlock")
        XCTAssertTrue(movie.waitForExistence(timeout: 12))
        requestFileBackup()
        saveAndRestoreLocalArchive()
        expectText("your files.")
        let restoredVideos = app.buttons.matching(NSPredicate(format: "value BEGINSWITH 'Video'"))
        XCTAssertEqual(restoredVideos.count, 2)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "value BEGINSWITH 'Photo'")).firstMatch.exists)
        restoredVideos.firstMatch.tap()
        tap("Play video")
        XCTAssertTrue(app.descendants(matching: .any)["viewer.playing"].firstMatch.waitForExistence(timeout: 15))
    }
    #endif

    #if VAULT_FILES_REHEARSAL && targetEnvironment(simulator)
    // Only run with a fresh simulator. This test writes a synthetic archive to local Files.
    func testSaveAndRestoreThroughLocalFiles() {
        startFileBackup()
        saveAndRestoreLocalArchive()
        XCTAssertTrue(app.buttons["Poppy field"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.buttons["Through the arch"].exists)
        // Open the same file again on the installation that now uses its words.
        tapVisibleLock()
        tap("Recover")
        tap("recover.restore")
        tap("backup.files")
        chooseArchive(prefix: "Vault-", location: "On My iPhone")
        tap("backup.rescue")
        expectText("Rescue files")
        XCTAssertTrue(app.buttons["rescue.item.10"].waitForExistence(timeout: 12))
        XCTAssertFalse(app.buttons["Backup & restore"].exists)
        tap("rescue.item.10")
        XCTAssertTrue(app.buttons["rescue.encrypted"].wait(for: \.isEnabled, toEqual: true, timeout: 5))
        tap("rescue.encrypted")
        XCTAssertTrue(app.staticTexts["rescue.words"].waitForExistence(timeout: 12))
        tap("I saved the new words")
        XCTAssertTrue(app.secureTextFields["rescue.confirm"].exists)
        XCTAssertFalse(app.buttons["Save encrypted file"].isEnabled)
        tapVisibleLock()
        XCTAssertFalse(app.secureTextFields["rescue.confirm"].exists)
        enter(Array(pattern.reversed()), submit: "Unlock")
        expectText("your files.")
        XCTAssertTrue(app.buttons["Poppy field"].waitForExistence(timeout: 12))
        #if VAULT_IDLE_REHEARSAL
        checkHiddenImportOnIdleLock()
        #endif
    }

    #if VAULT_IDLE_REHEARSAL
    private func checkHiddenImportOnIdleLock() {
        tap("Settings")
        tap("Privacy & locking")
        tap("privacy.idle")
        tap("1 minute")
        let toggle = app.switches["Hide filenames"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 12))
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertEqual(toggle.value as? String, "1")
        tap("Back")
        tap("Files")
        tap("Add items")
        tap("import.files")
        // Reuse the synthetic backup as an ordinary file. The system picker may show its name.
        selectLocalFile(prefix: "Vault-", location: "On My iPhone")
        let open = app.buttons["Open"].firstMatch
        if open.waitForExistence(timeout: 3) { open.tap() }
        expectText("review import.")
        let labels = app.descendants(matching: .any)
        let hidden = labels.matching(NSPredicate(format: "label CONTAINS 'Private item 1'")).firstMatch
        let original = labels.matching(NSPredicate(format: "label CONTAINS 'Vault-'")).firstMatch
        XCTAssertTrue(hidden.waitForExistence(timeout: 10))
        XCTAssertFalse(original.exists)
        XCTAssertTrue(app.staticTexts["unlock."].waitForExistence(timeout: 80))
        XCTAssertFalse(hidden.exists)
        XCTAssertFalse(original.exists)
        XCTAssertFalse(app.buttons["import.commit"].exists)
        enter(Array(pattern.reversed()), submit: "Unlock")
        expectText("your files.")
        XCTAssertFalse(app.buttons["import.commit"].exists)
    }
    #endif
    #endif

    #if (VAULT_FILES_REHEARSAL || VAULT_MEDIA_REHEARSAL) && targetEnvironment(simulator)
    private func saveAndRestoreLocalArchive() {
        let save = app.navigationBars.buttons["Save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 60))
        let local = app.staticTexts["On My iPhone"].firstMatch
        guard local.waitForExistence(timeout: 10) else {
            XCTFail("The picker must be in On My iPhone before saving.")
            return
        }
        save.tap()
        tap("OK")
        tap("backup.test")
        chooseArchive(prefix: "Vault-", location: "On My iPhone")
        expectText("test a backup.")
        tap("backup.runTest")
        let passed = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Backup test passed.'")).firstMatch
        XCTAssertTrue(passed.waitForExistence(timeout: 30))
        tap("OK")
        expectText("backup & restore.")
        tap("Back")
        expectText("vault settings.")
        tap("Files")
        expectText("your files.")
        app.terminate()
        restoreLocalArchive(prefix: "Vault-", location: "On My iPhone")
    }
    #endif

    #if VAULT_DEVICE_TRANSFER && targetEnvironment(simulator)
    // The iPhone's returned test archive must be in On My iPad on a disposable simulator.
    func testRestoreTransferredLivePhotoFromFiles() {
        continueAfterFailure = false
        recoveryWords = "one two three four five six seven eight nine"
        restoreLocalArchive(prefix: "VaultTestReturn", location: "On My iPad")
        expectText("your files.")
        let pair = app.buttons.matching(NSPredicate(format: "value BEGINSWITH 'Live Photo' AND value CONTAINS 'Favorite'"))
        XCTAssertEqual(pair.count, 1)
        pair.firstMatch.tap()
        let sound = app.buttons["viewer.live.sound"]
        XCTAssertTrue(sound.waitForExistence(timeout: 12))
        XCTAssertEqual(sound.label, "Mute Live Photo")
        sound.tap()
        XCTAssertEqual(sound.label, "Unmute Live Photo")
        tap("viewer.live")
        let play = app.buttons["viewer.live"]
        XCTAssertTrue(play.waitForNonExistence(timeout: 5))
        XCTAssertTrue(play.waitForExistence(timeout: 15))
        XCTAssertEqual(play.label, "Play Live Photo")
        XCTAssertTrue(play.isEnabled)
        XCTAssertEqual(sound.label, "Unmute Live Photo")
        sound.tap()
        XCTAssertEqual(sound.label, "Mute Live Photo")
        tap("Back")
        tap("Lock now")
        expectText("unlock.")
        XCTAssertFalse(sound.exists)
    }
    #endif

    #if (VAULT_FILES_REHEARSAL || VAULT_MEDIA_REHEARSAL || VAULT_DEVICE_TRANSFER) && targetEnvironment(simulator)
    private func restoreLocalArchive(prefix: String, location: String) {
        app.launchEnvironment["VAULT_UI_TEST_ID"] = UUID().uuidString
        app.launch()
        tap("welcome.restore")
        expectText("restore a backup.")
        XCTAssertTrue(app.buttons["backup.files"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        capture("Choose")
        tap("backup.files")
        chooseArchive(prefix: prefix, location: location)
        tap("backup.verify")
        let replacement = Array(pattern.reversed())
        enter(replacement, submit: "Continue")
        enter(replacement, submit: "Confirm pattern")
        expectText("your files.")
    }

    private func selectLocalFile(prefix: String, location: String) {
        let file = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
        let browse = app.buttons["Browse"].firstMatch
        if browse.waitForExistence(timeout: 8) { browse.tap() }
        if !file.waitForExistence(timeout: 4) {
            let local = app.staticTexts[location].firstMatch
            XCTAssertTrue(local.waitForExistence(timeout: 20))
            local.tap()
        }
        XCTAssertTrue(file.waitForExistence(timeout: 25))
        file.tap()
    }

    private func chooseArchive(prefix: String, location: String) {
        selectLocalFile(prefix: prefix, location: location)
        let entry = app.secureTextFields["backup.words"]
        XCTAssertTrue(entry.waitForExistence(timeout: 12))
        let restoring = app.buttons["backup.verify"].exists
        let action = app.buttons[restoring ? "backup.verify" : "backup.runTest"]
        XCTAssertFalse(action.isEnabled)
        XCTAssertTrue(app.staticTexts["backup.summary"].label.hasPrefix(prefix))
        XCTAssertTrue(app.buttons["backup.files"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        expectText("0 of 9 words")
        capture(restoring ? "Restore" : "Test")
        entry.tap()
        entry.typeText(recoveryWords + "\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        expectText("9 of 9 words")
        XCTAssertTrue(action.isEnabled)
    }
    #endif

    #if VAULT_UPGRADE_REHEARSAL && targetEnvironment(simulator)
    // The previous app ran testImportLockUnlockAndRelaunch with this isolated test ID.
    func testOpenUpgradedVault() {
        continueAfterFailure = false
        app.launchEnvironment["VAULT_UI_TEST_ID"] = "A867B879-550E-46FF-935A-1292ABA66FB1"
        app.launch()
        expectText("unlock.")
        enter(Array(pattern.reversed()), submit: "Unlock")
        expectText("your files.")
        XCTAssertTrue(app.buttons["Poppy field"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.buttons["Through the arch"].exists)
        tap("Favorites")
        XCTAssertFalse(app.buttons["Poppy field"].exists)
        tap("Through the arch")
        tap("export.viewer")
        expectText("review export.")
        expectText("Sample-11.png")
        tap("export.cancel")
        // Exercise the first catalog rewrite after upgrade, then reopen it before restoring.
        tap("files.trash")
        app.alerts.buttons["Move to Trash"].tap()
        XCTAssertFalse(app.buttons["Through the arch"].waitForExistence(timeout: 1))
        tap("Lock now")
        expectText("unlock.")
        app.terminate()
        app.launch()
        expectText("unlock.")
        enter(Array(pattern.reversed()), submit: "Unlock")
        expectText("your files.")
        XCTAssertTrue(app.buttons["Poppy field"].waitForExistence(timeout: 12))
        XCTAssertFalse(app.buttons["Through the arch"].exists)
        tap("Trash")
        tap("trash.item.11")
        tap("trash.restore")
        XCTAssertTrue(app.buttons["Through the arch"].waitForExistence(timeout: 12))
        tap("Settings")
        tap("Vault storage")
        tap("storage.check")
        expectText("All originals verified.")
        tap("Back")
        tap("Files")
        tap("Favorites")
        XCTAssertTrue(app.buttons["Through the arch"].waitForExistence(timeout: 12))
        XCTAssertFalse(app.buttons["Poppy field"].exists)
        tap("Lock now")
        expectText("unlock.")
    }
    #endif

    #if VAULT_IDLE_REHEARSAL && targetEnvironment(simulator)
    func testIdleUnlockDraftExpires() {
        beginSetup()
        reviewFirstImport()
        finishFirstImport()
        tap("Settings")
        tap("Privacy & locking")
        tap("privacy.idle")
        tap("1 minute")
        tap("Back")
        tapVisibleLock()
        let button = app.buttons["Unlock"]
        for dot in pattern { tap("pattern.dot.\(dot)") }
        XCTAssertTrue(button.isEnabled)
        let last = app.buttons["pattern.dot.\(pattern.last!)"]
        XCTAssertTrue(last.isSelected)
        let expired = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == false"), object: button)
        XCTAssertEqual(XCTWaiter.wait(for: [expired], timeout: 75), .completed)
        XCTAssertFalse(last.isSelected)
        enter(pattern, submit: "Unlock")
        expectText("your files.")
    }

    // Use the real one-minute setting and an open sheet. No shortened timeout in the app.
    func testIdleLockFromGuide() {
        beginSetup()
        reviewFirstImport()
        finishFirstImport()
        tap("Settings")
        tap("Privacy & locking")
        tap("privacy.idle")
        tap("1 minute")
        tap("Back")
        tap("Offline guide")
        expectText("offline guide.")
        let locked = app.staticTexts["unlock."]
        XCTAssertFalse(locked.waitForExistence(timeout: 35))
        app.swipeUp()
        XCTAssertFalse(locked.waitForExistence(timeout: 35))
        XCTAssertTrue(locked.waitForExistence(timeout: 40))
        XCTAssertFalse(app.staticTexts["offline guide."].exists)
        enter(pattern, submit: "Unlock")
        expectText("your files.")
    }
    #endif

    func testWelcomeActions() {
        continueAfterFailure = false
        app.launchEnvironment["VAULT_UI_TEST_ID"] = UUID().uuidString
        app.launch()
        XCTAssertTrue(app.buttons["Create vault"].waitForExistence(timeout: 12))
        XCTAssertFalse(app.buttons["welcome.open"].exists)
        XCTAssertFalse(app.buttons["I have a vault"].exists)
        XCTAssertFalse(app.buttons["Close"].exists)
        XCTAssertFalse(app.buttons["Back"].exists)
        tap("Create vault")
        expectText("your pattern.")
        tap("Back")
        tap("welcome.restore")
        expectText("restore a backup.")
        tap("Back")
        tap("welcome.terms")
        expectText("notice.terms.md")
        tap("Close terms and conditions")
        tap("welcome.privacy")
        expectText("notice.privacy.md")
        tap("Close privacy notice")
        XCTAssertTrue(app.buttons["Create vault"].waitForExistence(timeout: 12))

        XCUIDevice.shared.press(.home)
        app.activate()
        expectText("unlock.")
        // The lock screen enters the accessibility tree before the foreground transition ends.
        XCTAssertTrue(app.buttons["Back"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        tap("Back")
        XCTAssertTrue(app.buttons["Create vault"].waitForExistence(timeout: 12))
        XCTAssertFalse(app.buttons["welcome.open"].exists)
        tap("Back")
        expectText("unlock.")
    }

    func testWelcomeLinksAtAccessibilitySize() {
        continueAfterFailure = false
        app.launchEnvironment["VAULT_UI_TEST_ID"] = UUID().uuidString
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        app.launch()
        let privacy = app.buttons["welcome.privacy"]
        let terms = app.buttons["welcome.terms"]
        XCTAssertTrue(terms.waitForExistence(timeout: 12))
        XCTAssertTrue(privacy.exists)
        XCTAssertGreaterThanOrEqual(privacy.frame.height, 44)
        XCTAssertGreaterThanOrEqual(terms.frame.height, 44)
        XCTAssertFalse(privacy.frame.intersects(terms.frame))
        tap("welcome.terms")
        expectText("notice.terms.md")
        XCTAssertTrue(app.buttons["Protecting your files"].exists)
        tap("Your legal rights")
        let rights = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Indian law")).firstMatch
        XCTAssertTrue(rights.waitForExistence(timeout: 5))
        tap("View privacy")
        expectText("notice.privacy.md")
        XCTAssertTrue(app.buttons["How to delete your files"].exists)
        tap("If you email support")
        expectText("https://improvmx.com/transparency/privacy-policy/")
        expectText("https://policies.google.com/privacy")
        tap("Close privacy notice")
        tap("welcome.privacy")
        expectText("notice.privacy.md")
    }

    func testOfflinePrivacyNoticeBeforeAndAfterSetup() {
        continueAfterFailure = false
        app.launchEnvironment["VAULT_UI_TEST_ID"] = UUID().uuidString
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"]
        app.launch()
        tap("welcome.privacy")
        expectText("notice.privacy.md")
        XCTAssertTrue(app.buttons["What stays on your device"].exists)
        tap("If you email support")
        expectText("https://improvmx.com/transparency/privacy-policy/")
        expectText("https://policies.google.com/privacy")
        tap("View terms")
        expectText("notice.terms.md")
        tap("Back to privacy")
        expectText("notice.privacy.md")
        tap("Close privacy notice")
        XCTAssertTrue(app.buttons["Create vault"].waitForExistence(timeout: 12))
        app.terminate()
        app.launchArguments = []
        beginSetup()
        reviewFirstImport()
        finishFirstImport()
        tap("Settings")
        tap("Privacy and deletion")
        expectText("notice.privacy.md")
        tap("If you email support")
        expectText("https://improvmx.com/transparency/privacy-policy/")
        expectText("https://policies.google.com/privacy")
        tap("View terms")
        expectText("notice.terms.md")
        XCTAssertTrue(app.buttons["Using Vault"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        capture("Terms")
        tap("Code license")
        expectText("notice.LICENSE")
        XCTAssertTrue(app.buttons["1. Definitions"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        capture("License")
        tap("Appendix")
        let example = app.staticTexts["Copyright [yyyy] [name of copyright owner]"]
        XCTAssertTrue(example.waitForExistence(timeout: 5))
        tap("Vault attribution")
        let credit = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Copyright 2026 Denel B John")).firstMatch
        XCTAssertTrue(credit.waitForExistence(timeout: 5))
        tap("Phosphor Icons")
        let icons = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Copyright (c) 2023 Phosphor Icons")).firstMatch
        XCTAssertTrue(icons.waitForExistence(timeout: 5))
        tap("Back to terms")
        tap("Branding policy")
        expectText("notice.BRANDING.md")
        let publisher = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "publisher of the official Vault app")).firstMatch
        XCTAssertTrue(publisher.wait(for: \.isHittable, toEqual: true, timeout: 5))
        capture("Branding")
        tap("Building your own app")
        let reserved = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "no claim of trademark registration")).firstMatch
        XCTAssertTrue(reserved.waitForExistence(timeout: 5))
        tap("Back to terms")
        tap("Back to privacy")
        expectText("notice.privacy.md")
        XCTAssertFalse(app.buttons["Done"].exists)
        let contact = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "vault@denelbjohn.in"))
        XCTAssertTrue(contact.firstMatch.exists)
        tapVisibleLock()
    }

    func testGuideAndPrivacyScreens() {
        beginSetup()
        reviewFirstImport()
        finishFirstImport()
        tap("Settings")
        tap("Offline guide")
        let question = app.buttons["What if I forget my pattern?"]
        XCTAssertTrue(question.wait(for: \.isHittable, toEqual: true, timeout: 5))
        XCTAssertEqual(question.value as? String, "Collapsed")
        capture("Guide")
        question.tap()
        let answer = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Tap Recover on the lock screen.")).firstMatch
        XCTAssertTrue(answer.wait(for: \.isHittable, toEqual: true, timeout: 5))
        capture("Answer")
        question.tap()
        XCTAssertTrue(answer.waitForNonExistence(timeout: 3))
        tap("Back")
        tap("Privacy and deletion")
        let deletion = app.buttons["How to delete your files"]
        XCTAssertTrue(deletion.wait(for: \.isHittable, toEqual: true, timeout: 5))
        capture("Privacy")
        deletion.tap()
        let instructions = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Delete permanently")).firstMatch
        XCTAssertTrue(instructions.wait(for: \.isHittable, toEqual: true, timeout: 5))
        capture("Deletion")
        deletion.tap()
        tap("Your privacy rights")
        expectText("vault@denelbjohn.in")
        tap("Back")
        expectText("vault settings.")
    }

    func testVaultSettingsDetails() {
        beginSetup()
        reviewFirstImport()
        finishFirstImport()
        tap("Settings")
        tap("Privacy & locking")
        expectText("privacy & locking.")
        XCTAssertTrue(app.switches["Hide filenames"].exists)
        XCTAssertTrue(app.switches["Hide pattern trail"].exists)
        XCTAssertTrue(app.buttons["privacy.idle"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        capture("Privacy")
        tap("privacy.idle")
        tap("5 minutes")
        tap("Back")
        XCTAssertEqual(app.buttons["Privacy & locking"].value as? String, "Locks after 5 minutes of inactivity")
        tap("Vault storage")
        expectText("vault storage.")
        XCTAssertTrue(app.buttons["storage.check"].wait(for: \.isHittable, toEqual: true, timeout: 5))
        capture("Storage")
        tap("storage.check")
        expectText("All originals verified.")
        tap("Back")
        tap("Backup & restore")
        expectText("backup & restore.")
        XCTAssertFalse(app.secureTextFields["backup.words"].exists)
        XCTAssertTrue(app.buttons["backup.test"].exists)
        XCTAssertTrue(app.buttons["Restore a backup"].exists)
        capture("Backups")
        tap("Save a backup")
        expectText("save a backup.")
        XCTAssertFalse(app.buttons["backup.files"].isEnabled)
        tap("Back")
        expectText("backup & restore.")
        tap("Back")
        expectText("vault settings.")
        tap("Change pattern")
        expectText("change pattern.")
        XCTAssertFalse(app.buttons["recover.restore"].exists)
        XCTAssertFalse(app.buttons["words.submit"].isEnabled)
        capture("Pattern")
        enterWords()
        let replacement = Array(pattern.reversed())
        enter(replacement, submit: "Continue")
        enter(replacement, submit: "Confirm pattern")
        expectText("your files.")
        XCTAssertTrue(app.buttons["Poppy field"].waitForExistence(timeout: 12))
    }

    func testSettingsAtAccessibilitySize() {
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        beginSetup()
        reviewFirstImport()
        finishFirstImport()
        tap("Settings")
        expectText("vault settings.")
        capture("Settings at accessibility size")
        let guide = app.buttons["Offline guide"]
        let notice = app.buttons["Privacy and deletion"]
        for _ in 0..<4 {
            if guide.isHittable && notice.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(guide.isHittable)
        XCTAssertTrue(notice.isHittable)
        capture("Settings footer at accessibility size")
        tapVisibleLock()
        enter(pattern, submit: "Unlock")
        expectText("your files.")
        tap("Settings")
        tap("Privacy & locking")
        expectText("privacy & locking.")
        XCTAssertTrue(app.switches["Hide filenames"].exists)
        XCTAssertTrue(app.buttons["privacy.idle"].exists)
        tap("Back")
        tap("Change pattern")
        expectText("change pattern.")
        XCTAssertTrue(app.secureTextFields["words.entry"].exists)
        tap("Back to lock screen")
        expectText("unlock.")
    }

    func testLockingAndOfflineGuide() {
        beginSetup()
        reviewFirstImport()
        finishFirstImport()
        tap("Settings")
        expectText("vault settings.")
        capture("Settings")
        tap("Privacy & locking")
        expectText("privacy & locking.")
        expectText("This vault")
        expectText("All vaults on this device")
        XCTAssertTrue(app.switches["Hide folder covers"].exists)
        capture("Privacy settings")
        tap("privacy.idle")
        tap("1 minute")
        tap("Back")
        expectText("vault settings.")
        XCTAssertEqual(app.buttons["Privacy & locking"].value as? String, "Locks after 1 minute of inactivity")
        tap("Offline guide")
        expectText("offline guide.")
        tap("What if I forget my pattern?")
        XCTAssertEqual(app.buttons["What if I forget my pattern?"].value as? String, "Expanded")
        XCUIDevice.shared.press(.home)
        app.activate()
        expectText("unlock.")
        XCTAssertFalse(app.staticTexts["offline guide."].exists)
    }

    func testBackupReviewAndRestoreEntry() {
        startFileBackup()
        cancelFilesPicker()
        expectText("save a backup.")
        tap("Back")
        expectText("backup & restore.")
        tap("Restore a backup")
        expectText("restore a backup.")
        XCTAssertTrue(app.buttons["backup.files"].isEnabled)
        XCTAssertFalse(app.secureTextFields["backup.words"].exists)
        tap("Back")
        expectText("unlock.")
        tap("Recover")
        tap("recover.restore")
        expectText("restore a backup.")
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
        let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"),
                                                  object: app.buttons["import.commit"])
        XCTAssertEqual(XCTWaiter.wait(for: [dismissed], timeout: 5), .completed)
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
        XCTAssertTrue(app.buttons["Create vault"].waitForExistence(timeout: 12))
        capture("Welcome")
        tap("Create vault")
        enter(pattern, submit: "Continue")
    }

    private func openFirstImport() {
        enter(pattern, submit: "Confirm pattern")
        let label = app.staticTexts["setup.words"]
        XCTAssertTrue(label.waitForExistence(timeout: 12))
        recoveryWords = label.label
        tap("setup.copy")
        XCTAssertEqual(app.buttons["setup.copy"].label, "Continue")
        tap("setup.copy")
        enterWords()
        tap("setup.continue")
        tap("Add your first items")
    }

    private func reviewFirstImport() {
        openFirstImport()
        tap("import.photos")
        tap("import.review")
    }

    private func finishFirstImport() {
        tap("import.commit")
        tap("import.viewFiles")
        // The library can appear in the accessibility tree while the cover is still dismissing.
        let first = app.buttons["Poppy field"]
        if !first.exists || !first.isHittable {
            let visible = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"),
                                                    object: first)
            XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: 12), .completed)
        }
    }

    private func enterWords(submit: String = "words.submit") {
        let field = app.secureTextFields["words.entry"]
        XCTAssertTrue(field.waitForExistence(timeout: 12))
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        // Return invokes the field's Done action without an offscreen keyboard-button lookup.
        field.typeText(recoveryWords + "\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        tap(submit)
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
        // Cropping to the app's portrait coordinates can clip landscape captures.
        let image = XCTAttachment(screenshot: app.frame.width > app.frame.height
            ? XCUIScreen.main.screenshot() : app.screenshot())
        image.name = title
        image.lifetime = .keepAlways
        add(image)
    }

    private func tapVisibleLock() {
        // A full-screen transition can leave the previous screen in the query tree.
        let locks = app.buttons.matching(NSPredicate(format: "label == %@", "Lock now"))
        let visible = locks.allElementsBoundByIndex.filter(\.isHittable)
        XCTAssertEqual(visible.count, 1, "Expected one directly tappable padlock")
        visible.first?.tap()
        expectText("unlock.")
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
