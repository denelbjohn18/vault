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

    func testFullScreenPhotoBrowsing() {
        beginSetup()
        openFirstImport()
        tap("import.photos")
        tap("import.sample.12")
        tap("import.sample.1")
        tap("import.review")
        finishFirstImport()
        tap("Poppy field")
        let photo = app.images["viewer.photo"]
        XCTAssertTrue(photo.waitForExistence(timeout: 10))
        let center = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        capture("Photo controls")
        center.tap()
        XCTAssertTrue(app.buttons["Item details"].waitForNonExistence(timeout: 3))
        capture("Immersive photo")
        center.doubleTap()
        XCTAssertTrue(app.images.matching(NSPredicate(format: "identifier == %@ AND value == %@",
                                                   "viewer.photo", "250%")).firstMatch.waitForExistence(timeout: 4))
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
        app.swipeDown()
        expectText("your files.")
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
        XCTAssertEqual(photo.frame.width, app.frame.width, accuracy: 2)
        XCTAssertEqual(photo.frame.height, app.frame.width * 16 / 9, accuracy: 2)
        capture("Portrait test")
        photo.pinch(withScale: 2, velocity: 2)
        XCTAssertGreaterThan(photo.frame.width, app.frame.width)
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.frame.width > app.frame.height)
        XCTAssertEqual(photo.frame.height, app.frame.height, accuracy: 2)
        XCTAssertEqual(photo.frame.width, app.frame.height * 9 / 16, accuracy: 2)
    }
    #endif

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
        tap("Done")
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
        expectText("back up this vault.")
        let field = app.secureTextFields["backup.words"]
        XCTAssertTrue(field.waitForExistence(timeout: 12))
        XCTAssertFalse(app.buttons["backup.files"].isEnabled)
        field.tap()
        field.typeText(recoveryWords)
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
        expectText("Imported")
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
        expectText("Imported")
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
        expectText("Imported")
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
        expectText("Imported")
        tap("Lock now")
        enter(pattern, submit: "Unlock")
        XCTAssertTrue(movie.waitForExistence(timeout: 12))
        requestFileBackup()
        saveAndRestoreLocalArchive()
        expectText("Imported")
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
        tap("Done")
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
        expectText("back up this vault.")
        tap("Back")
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
        expectText("Imported")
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
        entry.tap()
        entry.typeText(recoveryWords)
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
        tap("Done")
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
        tap("Done")
        tap("Lock vault")
        expectText("unlock.")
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
        tap("Done")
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

    func testOfflinePrivacyNoticeBeforeAndAfterSetup() {
        continueAfterFailure = false
        app.launchEnvironment["VAULT_UI_TEST_ID"] = UUID().uuidString
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"]
        app.launch()
        tap("welcome.privacy")
        expectText("notice.privacy.md")
        expectText("What stays on your device")
        expectText("https://improvmx.com/transparency/privacy-policy/")
        expectText("https://policies.google.com/privacy")
        tap("View terms")
        expectText("notice.terms.md")
        tap("Back to privacy")
        expectText("notice.privacy.md")
        tap("Close privacy notice")
        XCTAssertTrue(app.buttons["Begin"].waitForExistence(timeout: 12))
        app.terminate()
        app.launchArguments = []
        beginSetup()
        reviewFirstImport()
        finishFirstImport()
        tap("Settings")
        tap("Privacy and deletion")
        expectText("notice.privacy.md")
        expectText("https://improvmx.com/transparency/privacy-policy/")
        expectText("https://policies.google.com/privacy")
        tap("View terms")
        expectText("notice.terms.md")
        tap("Code license")
        expectText("Apache License 2.0")
        tap("Back to terms")
        tap("Branding policy")
        expectText("notice.BRANDING.md")
        tap("Back to terms")
        tap("Back to privacy")
        expectText("notice.privacy.md")
        let done = app.buttons["Done"]
        for _ in 0..<32 {
            if done.exists && done.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(done.isHittable)
        let contact = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "vault@denelbjohn.in"))
        XCTAssertTrue(contact.firstMatch.exists)
        done.tap()
        tap("Lock vault")
        expectText("unlock.")
    }

    func testLockingAndOfflineGuide() {
        beginSetup()
        reviewFirstImport()
        finishFirstImport()
        tap("Settings")
        tap("Privacy & locking")
        expectText("privacy.")
        XCTAssertTrue(app.switches["Hide folder covers"].exists)
        tap("Done")
        tap("Offline guide")
        expectText("offline guide.")
        expectText("If you forget your pattern")
        XCUIDevice.shared.press(.home)
        app.activate()
        expectText("unlock.")
        XCTAssertFalse(app.staticTexts["offline guide."].exists)
    }

    func testBackupReviewAndRestoreEntry() {
        startFileBackup()
        cancelFilesPicker()
        expectText("back up this vault.")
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
        XCTAssertTrue(app.buttons["Begin"].waitForExistence(timeout: 12))
        capture("Welcome")
        tap("Begin")
        capture("Pattern")
        enter(pattern, submit: "Continue")
    }

    private func openFirstImport() {
        enter(pattern, submit: "Confirm pattern")
        let label = app.staticTexts["setup.words"]
        XCTAssertTrue(label.waitForExistence(timeout: 12))
        recoveryWords = label.label
        tap("setup.saved")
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
