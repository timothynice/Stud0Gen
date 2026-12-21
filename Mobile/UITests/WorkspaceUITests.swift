import XCTest

final class WorkspaceUITests: XCTestCase {
    @MainActor func testVideoInputControlsAreCapabilityGated() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-preview"]
        app.launchEnvironment["STUDIO_REVIEW_VIDEO_INPUTS"] = "1"
        app.launch()
        let toggle = app.switches["Generate audio"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        if !toggle.isHittable { app.swipeUp() }
        XCTAssertTrue(app.buttons["Add timed keyframe…"].exists)
        XCTAssertFalse(app.buttons["Choose end image…"].isEnabled)
        XCTAssertTrue(app.descendants(matching: .any)["video-camera-motion"].exists)
        app.swipeUp(); app.swipeUp()
        let screenshot = XCTAttachment(screenshot: app.screenshot()); screenshot.lifetime = .keepAlways; add(screenshot)
    }
    override func setUpWithError() throws { continueAfterFailure = false }
    @MainActor func testStudioUsesDraftCanvasAndLibraryUsesFileType() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-preview"]
        app.launch()
        let canvas = app.buttons["draft-canvas-settings"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 10))
        XCTAssertTrue(canvas.label.contains("Image canvas"))
        XCTAssertFalse(app.buttons["Open last downloaded result"].exists)
        let video = app.segmentedControls.buttons["Video"]
        video.tap()
        XCTAssertTrue(video.isSelected)
        XCTAssertTrue(canvas.label.contains("Video canvas"))
        XCTAssertFalse(app.navigationBars["Your image"].exists)

        tab("Queue", in: app).tap()
        XCTAssertTrue(app.staticTexts["Ready when you are"].exists)
        XCTAssertFalse(app.staticTexts["Tall watercolor"].exists)

        tab("Library", in: app).tap()
        app.segmentedControls.buttons["Images"].tap()
        let image = app.buttons["Image, Tall watercolor, saved on this device"]
        XCTAssertTrue(image.exists)
        XCTAssertFalse(app.staticTexts["An animated shoreline"].exists)
        image.tap()
        XCTAssertTrue(app.navigationBars["Your image"].waitForExistence(timeout: 5))
        app.navigationBars.buttons["Done"].tap()
        app.buttons["Remove"].firstMatch.tap()
        let confirmation = app.alerts["Remove from this device?"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        XCTAssertTrue(confirmation.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Tall watercolor'")).firstMatch.exists)
        confirmation.buttons["Keep"].tap()
        XCTAssertTrue(image.exists)
        app.segmentedControls.buttons["Videos"].tap()
        XCTAssertTrue(app.buttons["Video, An animated shoreline, on Mac"].exists)
    }

    @MainActor func testQueueShowsReferenceAndSubmittedSettings() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-preview"]
        app.launchEnvironment["STUDIO_REVIEW_QUEUE"] = "1"
        app.launch()
        tab("Queue", in: app).tap()
        XCTAssertTrue(app.staticTexts["Paint a harbor"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Reference image"].exists)
        XCTAssertTrue(app.staticTexts["Negative prompt: Fog"].exists)
        let canvas = app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS %@ OR value CONTAINS %@", "512 × 768", "512 × 768")).firstMatch
        if !canvas.isHittable { app.swipeUp() }
        XCTAssertTrue(canvas.exists)
        let seed = app.descendants(matching: .any).matching(NSPredicate(
            format: "label == %@ OR value == %@ OR label CONTAINS %@", "42", "42", "Seed, 42")).firstMatch
        XCTAssertTrue(seed.exists)
        let actions = app.buttons["More actions"]
        if !actions.isHittable { app.swipeUp() }
        XCTAssertTrue(actions.exists)
        XCTAssertFalse(app.buttons["Cancel"].isEnabled, "The queued job is shown while disconnected, so it cannot be canceled yet.")
    }

    @MainActor func testReferenceMenuOpensWithoutMacCatalog() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-preview"]
        app.launch()
        let reference = app.buttons["reference-button"]
        XCTAssertTrue(reference.waitForExistence(timeout: 10))
        if !reference.isHittable { app.swipeUp() }
        reference.tap()
        XCTAssertTrue(app.buttons["Choose from Photos"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Choose from Files"].exists)
    }

    @MainActor func testReferenceAvailabilityFollowsSelectedModel() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-preview"]
        app.launchEnvironment["STUDIO_REVIEW_REFERENCE_CATALOG"] = "1"
        app.launch()
        let reference = app.buttons["reference-button"]
        XCTAssertTrue(reference.waitForExistence(timeout: 10))
        XCTAssertFalse(reference.isEnabled)
        XCTAssertTrue(app.staticTexts["ERNIE Image Turbo doesn’t support reference images."].exists)
        XCTAssertTrue(app.buttons["settings-button"].isEnabled)

        app.buttons["choose-model"].tap()
        app.buttons["model-sdxl"].tap()
        app.navigationBars.buttons["Done"].tap()
        XCTAssertTrue(reference.isEnabled)
        if !reference.isHittable { app.swipeUp() }
        reference.tap()
        XCTAssertTrue(app.buttons["Choose from Photos"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Choose from Files"].exists)
    }

    @MainActor func testOfflineNavigationAndDraftPersistence() throws {
        let app = XCUIApplication(); app.launch()
        XCTAssertTrue(app.buttons["connection-button"].waitForExistence(timeout: 10))
        tab("Library", in: app).tap()
        XCTAssertTrue(app.staticTexts["Your creations"].exists)
        capture(app, "library-empty")
        tab("Queue", in: app).tap()
        XCTAssertTrue(app.staticTexts["On your Mac"].exists)
        capture(app, "queue-empty")
        tab("Studio", in: app).tap()
        let prompt = app.textViews["prompt-editor"]
        prompt.tap(); prompt.typeText("A quiet glass sculpture in amber light")
        XCTAssertFalse(app.buttons["Connect your Mac"].exists)
        XCTAssertFalse(app.staticTexts["Your models. Your Mac. Your imagination."].exists)
        capture(app, "keyboard-footer-hidden")
        app.buttons["dismiss-keyboard"].tap()
        app.terminate(); app.launch()
        XCTAssertTrue(app.textViews["prompt-editor"].waitForExistence(timeout: 10))
        XCTAssertTrue((app.textViews["prompt-editor"].value as? String ?? "").contains("quiet glass sculpture"))
        capture(app, "studio-offline")
        app.buttons["settings-button"].tap()
        XCTAssertTrue(app.navigationBars["Shape the result"].waitForExistence(timeout: 5))
        capture(app, "settings-slate")
        app.buttons["settings-done"].tap()
        app.buttons["connection-button"].tap()
        XCTAssertTrue(app.staticTexts["Your Mac.\nWithin reach."].waitForExistence(timeout: 5))
        capture(app, "connection")
    }
    @MainActor func testConnectedPollingDoesNotInterruptActionsOrQueueLayout() throws {
        let port = ProcessInfo.processInfo.environment["STUDIO_REVIEW_PORT"] ?? ""
        try XCTSkipUnless(UInt16(port) != nil, "Requires the isolated Reach host fixture.")
        let app = XCUIApplication(); app.launchArguments = ["--integration-review"]
        app.launchEnvironment["STUDIO_REVIEW_PORT"] = port; app.launch()
        let approve = app.buttons["approve-pairing"]
        if approve.waitForExistence(timeout: 5) { approve.tap() }
        else { app.buttons["connection-button"].tap() }
        XCTAssertTrue(app.staticTexts["Connected for generation and file transfer. Desktop control stays in Reach."].waitForExistence(timeout: 30))
        app.navigationBars.buttons["Done"].tap()
        let prompt = app.textViews["prompt-editor"]; prompt.tap(); prompt.typeText("A quiet landscape")
        XCTAssertFalse(app.buttons["generate-button"].exists)
        app.buttons["dismiss-keyboard"].tap()
        let generate = app.buttons["generate-button"]
        XCTAssertTrue(generate.waitForExistence(timeout: 10))
        // Sample across several four-second polls; no generation is submitted.
        let deadline = Date().addingTimeInterval(13)
        while Date() < deadline {
            XCTAssertTrue(generate.isEnabled, "A background read must not disable Generate.")
            Thread.sleep(forTimeInterval: 0.1)
        }
        tab("Queue", in: app).tap()
        let heading = app.staticTexts["On your Mac"]
        let frame = heading.frame
        let queueDeadline = Date().addingTimeInterval(9)
        while Date() < queueDeadline {
            XCTAssertFalse(app.staticTexts["Checking your Mac"].exists)
            XCTAssertEqual(heading.frame, frame)
            Thread.sleep(forTimeInterval: 0.1)
        }
        capture(app, "queue-steady-polling")
    }
    @MainActor func testRealMacGenerationAndReconnect() throws {
        let port = ProcessInfo.processInfo.environment["STUDIO_REVIEW_PORT"] ?? ""
        try XCTSkipUnless(UInt16(port) != nil, "Live host integration is an explicit separate run.")
        let app = XCUIApplication(); app.launchArguments = ["--integration-review"]; app.launchEnvironment["STUDIO_REVIEW_PORT"] = port; app.launch()
        // The isolated host compares both ephemeral codes before approving its side.
        let approve = app.buttons["approve-pairing"]
        if approve.waitForExistence(timeout: 5) { approve.tap() }
        else { app.buttons["connection-button"].tap() }
        XCTAssertTrue(app.staticTexts["Connected for generation and file transfer. Desktop control stays in Reach."].waitForExistence(timeout: 30))
        app.navigationBars.buttons["Done"].tap()
        if ProcessInfo.processInfo.environment["STUDIO_REVIEW_RESUME"] != "1" {
        app.buttons["choose-model"].tap()
        XCTAssertTrue(app.buttons["model-sdxl"].waitForExistence(timeout: 10)); app.buttons["model-sdxl"].tap()
        if app.navigationBars["Choose a model"].exists { app.navigationBars.buttons["Done"].tap() }
        let prompt = app.textViews["prompt-editor"]; prompt.tap()
        prompt.press(forDuration: 1.2)
        // Replace any persisted draft through the normal text selection menu.
        if app.menuItems["Select All"].waitForExistence(timeout: 2) { app.menuItems["Select All"].tap() }
        else { prompt.tap(withNumberOfTaps: 3, numberOfTouches: 1) }
        prompt.typeText("An elegant amber glass sculpture on a dark slate pedestal, warm cinematic studio light, beautiful product photography.")
        app.buttons["dismiss-keyboard"].tap()
        XCTAssertTrue(app.buttons["generate-button"].isEnabled); app.buttons["generate-button"].tap()
        XCTAssertTrue(app.staticTexts["On your Mac"].waitForExistence(timeout: 10))
        capture(app, "queue-live")
        // A second deliberate job exercises queue cancellation while the first runs.
        tab("Studio", in: app).tap()
        app.buttons["generate-button"].tap()
        } else { tab("Queue", in: app).tap() }
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 15))
        XCTAssertTrue(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: cancel)], timeout: 40) == .completed)
        cancel.tap()
        app.buttons["Cancel generation"].tap()
        XCTAssertFalse(app.staticTexts["Finished"].exists)
        XCUIDevice.shared.press(.home); app.activate()
        tab("Library", in: app).tap()
        let view = app.buttons.matching(NSPredicate(format: "label CONTAINS 'saved on this device'")).firstMatch
        XCTAssertTrue(view.waitForExistence(timeout: 420), "The completed image should download automatically after reconnect.")
        view.tap()
        XCTAssertTrue(app.buttons["Share"].waitForExistence(timeout: 10)); capture(app, "result-downloaded")
        app.navigationBars.buttons["Done"].tap()
        capture(app, "library-live")
        tab("Studio", in: app).tap(); capture(app, "studio-live")
        // Keep the fixture identity but drop the direct-port override to verify discovery and reconnect.
        app.terminate(); app.launchEnvironment = [:]; app.launch()
        let connected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS 'Mac connected'"), object: app.buttons["connection-button"])
        XCTAssertEqual(XCTWaiter.wait(for: [connected], timeout: 45), .completed)
        tab("Library", in: app).tap()
        let remove = app.buttons["Remove"].firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 10)); remove.tap()
        let confirmation = app.alerts["Remove from this device?"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.buttons["Remove"].tap()
        XCTAssertTrue(app.staticTexts["Room for your imagination"].waitForExistence(timeout: 10))
        app.terminate(); app.launch()
        tab("Library", in: app).tap()
        XCTAssertTrue(app.staticTexts["Room for your imagination"].waitForExistence(timeout: 10))
        let refreshDeadline = Date().addingTimeInterval(9)
        while Date() < refreshDeadline {
            XCTAssertTrue(app.staticTexts["Room for your imagination"].exists, "Removed jobs must stay hidden after reconnect and polling.")
            Thread.sleep(forTimeInterval: 0.2)
        }
        capture(app, "library-after-removal")
    }
    @MainActor private func tab(_ name: String, in app: XCUIApplication) -> XCUIElement {
        let tabBarButton = app.tabBars.buttons[name]
        return tabBarButton.exists ? tabBarButton : app.buttons[name].firstMatch
    }
    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot()); attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
}
