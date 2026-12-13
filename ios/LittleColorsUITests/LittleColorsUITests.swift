import XCTest

final class LittleColorsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor private func openMenu() -> XCUIApplication {
        let app = XCUIApplication()
        app.launch()
        if app.otherElements["play-screen"].exists {
            app.buttons["home-hold"].press(forDuration: 2.2)
        }
        XCTAssertTrue(app.buttons["section-coloring"].waitForExistence(timeout: 10))
        app.buttons["section-coloring"].tap()
        return app
    }

    @MainActor
    func testFreehandThemeFinishAndCancelledHomeHold() {
        let app = openMenu()
        app.swipeUp()
        app.buttons["mode-freehand"].tap()
        app.buttons["start-play"].tap()
        XCTAssertTrue(app.buttons["home-hold"].waitForExistence(timeout: 5))
        app.buttons["home-hold"].press(forDuration: 0.3)
        XCTAssertTrue(app.buttons["camera"].exists)
        app.buttons["theme-hold"].press(forDuration: 1.4)
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4))
        start.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5)))
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["finish-hold"].isHittable)
        XCTAssertTrue(app.buttons["camera"].isHittable)
        XCUIDevice.shared.orientation = .portrait
        app.buttons["finish-hold"].press(forDuration: 1.7)
        XCTAssertTrue(app.buttons["again"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["share-completed"].exists)
        app.buttons["home-hold"].press(forDuration: 2.2)
        XCTAssertTrue(app.buttons["section-coloring"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testGalleryAndLearningRemainReachableAfterRotation() {
        let app = openMenu()
        app.swipeUp()
        app.buttons["open-gallery"].tap()
        XCTAssertTrue(app.buttons["gallery.done"].waitForExistence(timeout: 5))
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["gallery.filter.learning"].exists)
        XCUIDevice.shared.orientation = .portrait
        let done = app.buttons["gallery.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        app.swipeDown()
        app.buttons["section-learning"].tap()
        app.buttons["book-numbers"].tap()
        app.buttons["lesson-3"].tap()
        app.swipeUp()
        app.buttons["mode-assisted"].tap()
        app.buttons["start-play"].tap()
        XCTAssertTrue(app.buttons["replay-narration"].waitForExistence(timeout: 5))
        app.buttons["replay-narration"].tap()
        let introGone = expectation(for: NSPredicate(format: "exists == false"),
                                    evaluatedWith: app.staticTexts["lesson-intro"])
        wait(for: [introGone], timeout: 5)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).press(forDuration: 8)
        XCTAssertTrue(app.buttons["count-object-2"].waitForExistence(timeout: 5))
        app.buttons["count-object-2"].tap()
        XCTAssertEqual(app.buttons["count-object-2"].value as? String, "Count 1")
        app.buttons["reveal-caption"].tap()
        app.buttons["count-object-2"].tap()
        XCTAssertEqual(app.buttons["count-object-2"].value as? String, "Count 1")
        app.buttons["count-object-0"].tap()
        XCTAssertEqual(app.buttons["count-object-0"].value as? String, "Count 2")
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertEqual(app.buttons["count-object-0"].value as? String, "Count 2")
        XCTAssertTrue(app.buttons["replay-narration"].isHittable)
        XCUIDevice.shared.orientation = .portrait
        app.buttons["count-object-1"].tap()
        XCTAssertEqual(app.buttons["count-object-1"].value as? String, "Count 3")
        app.buttons["count-object-0"].tap()
        XCTAssertEqual(app.buttons["count-object-0"].value as? String, "Count 1")
        app.buttons["home-hold"].press(forDuration: 2.2)
        XCTAssertTrue(app.buttons["section-coloring"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testAssistedPickerKeepsParentControlsAndCompletesPainting() {
        let app = openMenu()
        app.buttons["picture-0"].tap()
        app.swipeUp()
        app.buttons["mode-assisted"].tap()
        app.buttons["start-play"].tap()
        XCTAssertTrue(app.buttons["camera"].waitForExistence(timeout: 5))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).press(forDuration: 8)
        XCTAssertTrue(app.buttons["swatch-rose"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["home-hold"].exists)
        app.buttons["theme-hold"].press(forDuration: 1.4)
        app.buttons["swatch-rose"].tap()
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).press(forDuration: 18)
        XCTAssertTrue(app.buttons["next"].waitForExistence(timeout: 5))
        app.buttons["end-hold"].press(forDuration: 5.2)
        XCTAssertTrue(app.buttons["section-coloring"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testSystemFilesExportAndShareCancellationPreserveTheKeepsake() {
        let app = openMenu()
        app.swipeUp()
        app.buttons["mode-freehand"].tap()
        app.buttons["start-play"].tap()
        XCTAssertTrue(app.buttons["camera"].waitForExistence(timeout: 5))
        app.buttons["camera"].tap()
        app.buttons["home-hold"].press(forDuration: 2.2)
        app.swipeUp()
        app.buttons["open-gallery"].tap()
        let item = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'gallery.item.'")).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        item.tap()
        XCTAssertTrue(app.buttons["gallery.files"].waitForExistence(timeout: 5))
        app.buttons["gallery.files"].tap()
        let save = app.buttons["Save"].firstMatch
        let export = app.buttons["Export"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5) || export.exists, app.debugDescription)
        if app.buttons["On My iPhone"].exists { app.buttons["On My iPhone"].tap() }
        if app.buttons["On My iPad"].exists { app.buttons["On My iPad"].tap() }
        let commit = save.exists ? save : export
        XCTAssertTrue(commit.isEnabled, app.debugDescription)
        commit.tap()
        if app.buttons["Replace"].waitForExistence(timeout: 1) { app.buttons["Replace"].tap() }
        XCTAssertTrue(app.buttons["gallery.share"].waitForExistence(timeout: 10), app.debugDescription)
        app.buttons["gallery.share"].tap()
        XCTAssertTrue(app.cells["Copy"].waitForExistence(timeout: 5) || app.buttons["Copy"].exists,
                      app.debugDescription)
        if app.otherElements["PopoverDismissRegion"].exists {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.12)).tap()
        } else if app.buttons["Close"].exists { app.buttons["Close"].tap() }
        else { app.swipeDown() }
        XCTAssertTrue(app.buttons["gallery.delete"].waitForExistence(timeout: 5))
    }
}
