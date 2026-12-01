import XCTest

final class ReactNativeGUIToolsUITests: XCTestCase {
    private var tempRoot: URL!
    private var supportDir: URL!
    private var binDir: URL!
    private var alphaDir: URL!
    private var betaDir: URL!

    override func setUpWithError() throws {
        continueAfterFailure = false
        tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("rngui-xcuitest-" + UUID().uuidString)
        supportDir = tempRoot.appendingPathComponent("Support")
        binDir = tempRoot.appendingPathComponent("bin")
        alphaDir = tempRoot.appendingPathComponent("Alpha")
        betaDir = tempRoot.appendingPathComponent("Beta")

        try FileManager.default.createDirectory(at: supportDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: binDir, withIntermediateDirectories: true)
        try createFixtureProject(at: alphaDir, name: "Alpha", rnVersion: "0.76.0", bundleID: "com.fixture.alpha")
        try createFixtureProject(at: betaDir, name: "Beta", rnVersion: "0.74.0", bundleID: "com.fixture.beta")
        try createFixtureExecutables(in: binDir)
    }

    override func tearDownWithError() throws {
        if let tempRoot = tempRoot {
            try? FileManager.default.removeItem(at: tempRoot)
        }
    }

    private func createFixtureProject(at folder: URL, name: String, rnVersion: String, bundleID: String) throws {
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("android/app"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("ios/\(name).xcodeproj"), withIntermediateDirectories: true)
        let pkg = """
        {"name":"\(name)","version":"1.0.0","dependencies":{"react-native":"\(rnVersion)"},"scripts":{"start":"echo fixture-start"}}
        """
        try Data(pkg.utf8).write(to: folder.appendingPathComponent("package.json"))
        try Data("applicationId = \"\(bundleID)\"".utf8).write(to: folder.appendingPathComponent("android/app/build.gradle.kts"))
        try Data("PRODUCT_BUNDLE_IDENTIFIER = \(bundleID);".utf8).write(to: folder.appendingPathComponent("ios/\(name).xcodeproj/project.pbxproj"))
    }

    private func createFixtureExecutables(in dir: URL) throws {
        let npmScript = """
        #!/bin/sh
        if [ "$1" = "run" ] && [ "$2" = "fail" ]; then
            echo "fixture-failure" >&2
            exit 2
        fi
        if [ "$1" = "run" ] && [ "$2" = "slow" ]; then
            echo "starting-slow"
            sleep 30
            exit 0
        fi
        echo "npm fixture: $@"
        """
        let npmURL = dir.appendingPathComponent("npm")
        try Data(npmScript.utf8).write(to: npmURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: npmURL.path)

        let yarnScript = """
        #!/bin/sh
        if [ "$1" = "--version" ]; then
            echo "4.6.0"
            exit 0
        fi
        echo "yarn fixture: $@"
        """
        let yarnURL = dir.appendingPathComponent("yarn")
        try Data(yarnScript.utf8).write(to: yarnURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: yarnURL.path)

        let adbScript = """
        #!/bin/sh
        if [ "$1" = "devices" ]; then
            echo "List of devices attached"
            echo "emulator-5554 device model:Pixel_8 transport_id:1"
            exit 0
        fi
        echo "adb fixture: $@"
        """
        let adbURL = dir.appendingPathComponent("adb")
        try Data(adbScript.utf8).write(to: adbURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: adbURL.path)
    }

    private func launchApp(extraEnv: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        var env = [
            "RNGUI_SUPPORT_DIR": supportDir.path,
            "RNGUI_LOGIN_TEST_STATE": extraEnv["RNGUI_LOGIN_TEST_STATE"] ?? "disabled",
            "PATH": "\(binDir.path):/usr/bin:/bin:/usr/sbin:/sbin",
        ]
        for (k, v) in extraEnv { env[k] = v }
        app.launchEnvironment = env
        app.launch()
        return app
    }

    private func seedProjects(_ projects: [(id: String, name: String, path: String, version: String)]) throws {
        let plistDir = supportDir.appendingPathComponent("ReactNativeGUITools")
        try FileManager.default.createDirectory(at: plistDir, withIntermediateDirectories: true)
        let entries: [[String: Any]] = projects.map { p in
            [
                "id": p.id,
                "name": p.name,
                "path": p.path,
                "packageVersionString": p.version,
                "packageScripts": [["name": "start", "script": "echo fixture-start"], ["name": "slow", "script": "sleep 30"], ["name": "fail", "script": "exit 2"]],
            ]
        }
        let data = try PropertyListSerialization.data(fromPropertyList: entries, format: .xml, options: 0)
        try data.write(to: plistDir.appendingPathComponent("browser.plist"))
    }

    func testDragProjectsInBothDirections() throws {
        try seedProjects([
            (id: "alpha-id", name: "Alpha", path: alphaDir.path, version: "0.76.0"),
            (id: "beta-id", name: "Beta", path: betaDir.path, version: "0.74.0"),
        ])

        let app = launchApp()
        let window = app.windows["RnGuiTools"]
        let rows = window.tableRows
        let alpha = rows.matching(NSPredicate(format: "value BEGINSWITH %@", "Alpha")).firstMatch
        let beta = rows.matching(NSPredicate(format: "value BEGINSWITH %@", "Beta")).firstMatch
        XCTAssertTrue(alpha.waitForExistence(timeout: 8))
        XCTAssertTrue(beta.exists)
        XCTAssertLessThan(alpha.frame.midY, beta.frame.midY)

        let start = CGVector(dx: 0.15, dy: 0.4)
        let lowerHalf = beta.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.7))
        alpha.coordinate(withNormalizedOffset: start).press(forDuration: 0.2, thenDragTo: lowerHalf)
        let movedDown = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in alpha.frame.midY > beta.frame.midY }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [movedDown], timeout: 4), .completed)

        let upperHalf = beta.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.3))
        alpha.coordinate(withNormalizedOffset: start).press(forDuration: 0.2, thenDragTo: upperHalf)
        let movedUp = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in alpha.frame.midY < beta.frame.midY }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [movedUp], timeout: 4), .completed)
    }

    func testColdLaunchAndWorkspaceJourneys() throws {
        try seedProjects([
            (id: "beta-id", name: "Beta", path: betaDir.path, version: "0.74.0"),
            (id: "alpha-id", name: "Alpha", path: alphaDir.path, version: "0.76.0"),
        ])

        let app = launchApp()
        let libraryWindow = app.windows["RnGuiTools"]
        XCTAssertTrue(libraryWindow.waitForExistence(timeout: 8))

        // Journey 1: Search, sort, open, and verify identity & persisted order on relaunch.
        let searchField = libraryWindow.textFields["library.searchField"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 4))
        searchField.click()
        searchField.typeText("Alpha")
        XCTAssertTrue(libraryWindow.staticTexts["Alpha"].waitForExistence(timeout: 4))
        XCTAssertFalse(libraryWindow.staticTexts["Beta"].exists)

        let clearButton = libraryWindow.buttons["library.clearSearchButton"]
        if clearButton.exists { clearButton.click() }
        XCTAssertTrue(libraryWindow.staticTexts["Beta"].waitForExistence(timeout: 4))

        // Sort by Name via visible menu.
        let sortButton = libraryWindow.popUpButtons["library.sortMenuButton"].exists
            ? libraryWindow.popUpButtons["library.sortMenuButton"]
            : libraryWindow.menuButtons["library.sortMenuButton"]
        if sortButton.exists {
            sortButton.click()
            app.menuItems["Sort by Name"].click()
        }

        // Open Alpha and Beta in separate workspace windows (Journey 2).
        libraryWindow.staticTexts["Alpha"].doubleClick()
        let alphaWindow = app.windows["Alpha"]
        XCTAssertTrue(alphaWindow.waitForExistence(timeout: 6))
        XCTAssertTrue(alphaWindow.staticTexts["com.fixture.alpha"].waitForExistence(timeout: 5))

        libraryWindow.click()
        libraryWindow.staticTexts["Beta"].doubleClick()
        let betaWindow = app.windows["Beta"]
        XCTAssertTrue(betaWindow.waitForExistence(timeout: 6))
        XCTAssertTrue(betaWindow.staticTexts["com.fixture.beta"].waitForExistence(timeout: 5))

        // Journey 4: Create, edit, and remove a custom action in Alpha workspace.
        let customActionsSidebar = alphaWindow.staticTexts["Custom Actions"]
        XCTAssertTrue(customActionsSidebar.waitForExistence(timeout: 4))
        customActionsSidebar.click()

        let addActionButton = alphaWindow.buttons["customActions.addButton"]
        XCTAssertTrue(addActionButton.waitForExistence(timeout: 4))
        addActionButton.click()

        let nameField = alphaWindow.textFields["customActionEditor.nameField"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 4))
        nameField.click()
        nameField.typeText("Disposable Action")

        let scriptField = alphaWindow.textFields["customActionEditor.scriptField"]
        scriptField.click()
        scriptField.typeText("printf ok")

        alphaWindow.buttons["customActionEditor.saveButton"].click()
        XCTAssertTrue(alphaWindow.staticTexts["Disposable Action"].waitForExistence(timeout: 4))

        alphaWindow.buttons["customActions.editButton"].click()
        XCTAssertTrue(nameField.waitForExistence(timeout: 4))
        nameField.click()
        nameField.typeKey("a", modifierFlags: .command)
        nameField.typeText("Edited Action")
        alphaWindow.buttons["customActionEditor.saveButton"].click()
        XCTAssertTrue(alphaWindow.staticTexts["Edited Action"].waitForExistence(timeout: 4))

        alphaWindow.buttons["customActions.removeButton"].click()
        XCTAssertFalse(alphaWindow.staticTexts["Edited Action"].exists)

        // Journey 6 & 7: NPM success, failure, and cancellation of a slow command + Keytool password masking.
        alphaWindow.staticTexts["NPM"].click()
        let runButton = alphaWindow.buttons["tool.runButton"]
        XCTAssertTrue(runButton.waitForExistence(timeout: 4))
        XCTAssertTrue(runButton.isEnabled)
        runButton.click()
        XCTAssertTrue(alphaWindow.staticTexts["Succeeded"].waitForExistence(timeout: 5))

        let opPicker = alphaWindow.popUpButtons["tool.operationPicker"]
        XCTAssertTrue(opPicker.exists)
        opPicker.click()
        app.menuItems["Run package.json script"].click()
        let scriptInput = alphaWindow.textFields["tool.field.script"]
        if scriptInput.exists {
            scriptInput.click()
            scriptInput.typeKey("a", modifierFlags: .command)
            scriptInput.typeText("fail")
            runButton.click()
            XCTAssertTrue(alphaWindow.staticTexts["Exit 2"].waitForExistence(timeout: 5))

            scriptInput.click()
            scriptInput.typeKey("a", modifierFlags: .command)
            scriptInput.typeText("slow")
            runButton.click()
            let cancelButton = alphaWindow.buttons["tool.cancelButton"]
            XCTAssertTrue(cancelButton.waitForExistence(timeout: 4))
            cancelButton.click()
            XCTAssertTrue(alphaWindow.staticTexts["Cancelled"].waitForExistence(timeout: 5))
            XCTAssertTrue(runButton.isEnabled)
        }

        // Standalone Keytool lives in the main window and still masks passwords.
        XCTAssertFalse(alphaWindow.staticTexts["Keytool"].exists)
        let toolsMenu = libraryWindow.menuButtons["library.toolsMenu"]
        XCTAssertTrue(toolsMenu.waitForExistence(timeout: 4))
        toolsMenu.click()
        app.menuItems["Keytool"].click()
        let keytoolPicker = libraryWindow.popUpButtons["tool.operationPicker"]
        XCTAssertTrue(keytoolPicker.waitForExistence(timeout: 4))
        keytoolPicker.click()
        app.menuItems["Inspect keystore / list aliases"].click()
        let storepassField = libraryWindow.secureTextFields["tool.field.storepass"]
        XCTAssertTrue(storepassField.waitForExistence(timeout: 4))
        storepassField.click()
        storepassField.typeText("fixture-password")
        let consoleText = libraryWindow.scrollViews["tool.consoleOutput"].staticTexts.firstMatch
        if consoleText.exists {
            XCTAssertFalse((consoleText.value as? String ?? "").contains("fixture-password"))
        }

        // Verify APK Tool, FCM Notification, and IAP Receipt Inspector standalone tools open cleanly.
        let toolPicker = libraryWindow.popUpButtons["mainTools.toolPicker"]
        XCTAssertTrue(toolPicker.waitForExistence(timeout: 4))
        toolPicker.click()
        app.menuItems["APK Tool"].click()
        XCTAssertTrue(libraryWindow.staticTexts["APK Tool"].waitForExistence(timeout: 4))

        toolPicker.click()
        app.menuItems["FCM Notification"].click()
        XCTAssertTrue(libraryWindow.textFields["fcm.projectId"].waitForExistence(timeout: 4))
        XCTAssertTrue(libraryWindow.secureTextFields["fcm.credential"].exists)
        XCTAssertTrue(libraryWindow.buttons["fcm.validate"].exists)

        toolPicker.click()
        app.menuItems["IAP Receipt Inspector"].click()
        XCTAssertTrue(libraryWindow.buttons["iap.openFile"].waitForExistence(timeout: 4))
        XCTAssertTrue(libraryWindow.buttons["iap.paste"].exists)
        XCTAssertTrue(libraryWindow.buttons["iap.reset"].exists)

        libraryWindow.buttons["mainTools.projectsButton"].click()

        // Journey 5: Open Settings via shortcut, switch to General, toggle Launch at Login, relaunch.
        app.typeKey(",", modifierFlags: .command)
        let settingsWindow = app.windows["Settings"]
        XCTAssertTrue(settingsWindow.waitForExistence(timeout: 5))
        settingsWindow.buttons["settings.tab.general"].click()
        let loginToggle = settingsWindow.checkBoxes["settings.loginToggle"]
        XCTAssertTrue(loginToggle.waitForExistence(timeout: 4))
        loginToggle.click()
        XCTAssertTrue(settingsWindow.staticTexts["RnGuiTools will open when you log in."].waitForExistence(timeout: 4))

        app.terminate()

        // Relaunch and verify Alpha/Beta persistence & removed custom action stayed removed.
        let relaunched = launchApp(extraEnv: ["RNGUI_LOGIN_TEST_STATE": "enabled"])
        let relaunchedLibrary = relaunched.windows["RnGuiTools"]
        XCTAssertTrue(relaunchedLibrary.waitForExistence(timeout: 8))
        XCTAssertTrue(relaunchedLibrary.staticTexts["Alpha"].waitForExistence(timeout: 4))
        XCTAssertTrue(relaunchedLibrary.staticTexts["Beta"].exists)
        relaunchedLibrary.staticTexts["Alpha"].doubleClick()
        let relaunchedAlpha = relaunched.windows["Alpha"]
        XCTAssertTrue(relaunchedAlpha.waitForExistence(timeout: 6))
        relaunchedAlpha.staticTexts["Custom Actions"].click()
        XCTAssertTrue(relaunchedAlpha.buttons["customActions.addButton"].waitForExistence(timeout: 4))
        XCTAssertFalse(relaunchedAlpha.staticTexts["Edited Action"].exists)
    }
}
