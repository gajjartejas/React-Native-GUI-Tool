import Cocoa
import CryptoKit
import UniformTypeIdentifiers

private struct TestFailure: Error, CustomStringConvertible {
    let description: String
}

private func expect(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw TestFailure(description: message) }
}

private final class MenuDelegateSpy: ProjectListMenuDelegate {
    var events: [String] = []
    func projectListMenuNeedsUpdate(_ menu: NSMenu) { events.append("refresh") }
    func projectListMenu(didSelectOpenMenuItem menuItem: NSMenuItem, at row: Int) { events.append("open:\(row)") }
    func projectListMenu(didSelectRenameMenuItem menuItem: NSMenuItem, at row: Int) { events.append("rename:\(row)") }
    func projectListMenu(didSelectRemoveMenuItem menuItem: NSMenuItem, at row: Int) { events.append("remove:\(row)") }
}

/// Standalone regression runner; never launches Terminal or reads/writes app settings.
@main
private struct MVCRegressionTests {
    static func main() throws {
        _ = NSApplication.shared
        if let issue = ProcessInfo.processInfo.environment["RNGUI_UI_ISSUE"],
           let output = ProcessInfo.processInfo.environment["RNGUI_UI_SCREENSHOT"] {
            try UIVerification.run(issue: issue, output: URL(fileURLWithPath: output))
            return
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let manifest = directory.appendingPathComponent("package.json")
        try Data("""
        {"name":"Fixture", "dependencies":{"react-native":"0.75.0"},
         "scripts":{"z-extra":"echo z", "ios":"react-native run-ios", "start":"react-native start", "test":"jest"}}
        """.utf8).write(to: manifest)
        let project = ProjectInfo(id: "project-id", path: directory.path)
        try expect(project.name == "Fixture" && project.packageVersionString == "0.75.0", "Manifest metadata was lost")
        try expect(project.orderedPackageJsonScripts?.map(\.name) == ["start", "test", "ios", "z-extra"], "Package scripts lost their presentation order")
        let missingManifest = readPackageJSON(atPath: directory.appendingPathComponent("missing").path)
        try expect(missingManifest.name == nil && missingManifest.scriptsArray == nil, "Missing manifest should return no metadata")
        let noDependencies = directory.appendingPathComponent("no-dependencies")
        try FileManager.default.createDirectory(at: noDependencies, withIntermediateDirectories: true)
        try Data("{\"name\":\"Plain package\",\"scripts\":{\"test\":\"printf fixture\"}}".utf8)
            .write(to: noDependencies.appendingPathComponent("package.json"))
        let plain = readPackageJSON(atPath: noDependencies.path)
        try expect(plain.name == "Plain package" && plain.version == nil && plain.scriptsArray?.count == 1, "Optional dependencies should not prevent metadata parsing")
        print("PASS: manifest parsing and package-script ordering")

        do {
            _ = try ProjectInfo.CustomMenuScript.validated(name: " \n", script: "echo hello")
            throw TestFailure(description: "Blank action name accepted")
        } catch ProjectInfo.CustomMenuScript.ValidationError.emptyName {}
        do {
            _ = try ProjectInfo.CustomMenuScript.validated(name: "Run", script: " \n")
            throw TestFailure(description: "Blank action script accepted")
        } catch ProjectInfo.CustomMenuScript.ValidationError.emptyScript {}
        let first = try ProjectInfo.CustomMenuScript.validated(name: " One ", script: " ./one.sh ", id: "one")
        let second = try ProjectInfo.CustomMenuScript.validated(name: "Two", script: "echo two", id: "two")
        try expect(first.name == "One" && first.script == "./one.sh" && first.isFileScript, "Script normalization changed")
        try expect(!second.isFileScript, "Inline command classified as a file")
        print("PASS: model validation and script classification")

        project.appendCustomScript(first)
        project.appendCustomScript(second)
        let edited = try ProjectInfo.CustomMenuScript.validated(name: "Edited", script: "echo edited", id: "one")
        try expect(project.replaceCustomScript(edited), "Existing action could not be edited")
        try expect(project.swapCustomScripts(at: 0, and: 1), "Move-down failed")
        try expect(project.customMenuScripts?.map(\.id) == ["two", "one"], "Move-down changed action identity")
        try expect(project.moveCustomScript(from: 1, to: 0), "Drag reorder failed")
        try expect(project.customMenuScripts?.map(\.id) == ["one", "two"], "Drag reorder changed action identity")
        try expect(!project.moveCustomScript(from: 8, to: 0), "Invalid source index accepted")
        try expect(!project.removeCustomScript(at: -1), "Invalid removal accepted")
        try expect(project.removeCustomScript(at: 1), "Removal failed")
        try expect(project.customMenuScripts?.first?.name == "Edited", "Edit was lost through reordering")
        print("PASS: custom-action lifecycle and invalid selections")

        let other = ProjectInfo(id: "other-id", path: directory.path)
        let third = ProjectInfo(id: "third-id", path: directory.path)
        let projects = [project, other, third]
        try expect(ProjectOrdering.moving(projects, fromOffsets: IndexSet(integer: 0), toOffset: 3).map(\.id) == ["other-id", "third-id", "project-id"], "Downward project move lost identity/order")
        try expect(ProjectOrdering.moving(projects, fromOffsets: IndexSet([1, 2]), toOffset: 0).map(\.id) == ["other-id", "third-id", "project-id"], "Multi-project move lost relative order")
        try expect(ProjectOrdering.moving(projects, fromOffsets: IndexSet(integer: 1), toOffset: 2).map(\.id) == projects.map(\.id), "Drop immediately after source should preserve order")
        try expect(!project.rename(to: " \n") && project.name == "Fixture", "Blank rename changed the project")
        try expect(project.rename(to: " Renamed ") && project.name == "Renamed", "Rename normalization failed")
        print("PASS: project ordering and rename policy")

        let manager = ProjectInfoManager.shared
        project.name = "Beta"
        other.name = "Alpha"
        project.packageVersionString = "0.75.0"
        other.packageVersionString = "0.76.0"
        manager.append(contentsOf: [project, other])
        manager.searchBy("Beta", type: .list)
        manager.searchBy("Alpha", type: .menu)
        for key: ProjectInfoManager.SortKey in [.name, .path, .versionString] {
            manager.sorted(by: key)
            try expect(manager.get(type: .all).count == 2, "Sorting discarded hidden projects")
            try expect(ProjectInfo.readArrayFromStorage()?.count == 2, "Sorting persisted a filtered subset")
            try expect(manager.get(type: .list).map(\.id) == [project.id], "Sort lost list filter")
            try expect(manager.get(type: .menu).map(\.id) == [other.id], "Sort lost menu filter")
        }
        manager.clearSearch(type: .list)
        manager.clearSearch(type: .menu)
        try expect(manager.get(type: .list).count == 2 && manager.get(type: .menu).count == 2, "Clearing search lost registrations")
        print("PASS: filtered sorting preserves storage and independent projections")

        let quotedFolder = directory.appendingPathComponent("App's space Ω $(printf unsafe)")
        try FileManager.default.createDirectory(at: quotedFolder, withIntermediateDirectories: true)
        let quotedProject = ProjectInfo(id: "quoted", path: quotedFolder.path)
        let quotedCommand = quotedProject.terminalCommand(.custom("printf '%s\\n' \"$PWD\" \"$PROJECT_ROOT\""))
        let shellOutput = try fixtureShell(quotedCommand)
        try expect(shellOutput == quotedFolder.path + "\n" + quotedFolder.path + "\n", "Shell changed project path data")
        let argumentOutput = try fixtureShell("npm() { printf '%s\\n' \"$@\"; }; " + quotedProject.terminalCommand(.runScript("a; printf unsafe")))
        try expect(argumentOutput == "run\na; printf unsafe\n", "Package script name became shell code")
        let fileCommand = quotedProject.terminalCommand(.customFile("$PROJECT_ROOT/task's file.sh"))
        try expect(fileCommand.hasSuffix(shellQuoted(quotedFolder.path + "/task's file.sh")), "File script path was not quoted")
        let appleValue = quotedCommand + "\n" + "printf \"hello\\n\""
        var appleError: NSDictionary?
        let echoScript = NSAppleScript(source: "return \"\(appleScriptStringContents(appleValue))\"")!
        let echoed = echoScript.executeAndReturnError(&appleError).stringValue
        try expect(appleError == nil && echoed == appleValue, "AppleScript changed command quotes or newlines")
        let terminalScript = NSAppleScript(source: terminalAppleScriptSource(command: appleValue))!
        try expect(terminalScript.compileAndReturnError(&appleError), "Terminal AppleScript did not compile")
        print("PASS: shell paths, script arguments, and AppleScript quoting")

        let pathProject = ProjectInfo(id: "path-policy", path: directory.path + "/App/")
        try expect(pathProject.customScriptPath(for: directory.path + "/App/scripts/task.sh") == "$PROJECT_ROOT/scripts/task.sh", "Descendant script lost its project-relative path")
        let siblingPath = directory.path + "/App-other/task.sh"
        try expect(pathProject.customScriptPath(for: siblingPath) == siblingPath, "Sibling folder was treated as a project child")
        let parentPath = directory.path + "/App/../task.sh"
        try expect(pathProject.customScriptPath(for: parentPath) == parentPath, "Parent traversal was treated as a project child")
        try expect(pathProject.customScriptPath(for: directory.path + "/App") == "$PROJECT_ROOT", "Project root/trailing slash normalization failed")
        try expect(pathProject.customScriptPath(for: directory.path + "/App/scripts/../Ω task.sh") == "$PROJECT_ROOT/Ω task.sh", "Normalized Unicode child path changed")
        print("PASS: component-aware script containment and normalized paths")

        let encoder = PropertyListEncoder()
        let decoder = PropertyListDecoder()
        let data = try encoder.encode(project)
        let decoded = try decoder.decode(ProjectInfo.self, from: data)
        try expect(decoded.id == project.id && decoded.path == project.path, "Project identity changed during persistence")
        try expect(decoded.customMenuScripts?.first?.id == "one", "Custom action identity was not persisted")
        try expect(decoded.packageJsonScripts?.count == 4, "Existing packageScripts coding key no longer round-trips")
        guard var legacy = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            throw TestFailure(description: "Encoded project was not a property-list dictionary")
        }
        legacy.removeValue(forKey: "customMenuScripts")
        let legacyData = try PropertyListSerialization.data(fromPropertyList: legacy, format: .xml, options: 0)
        let legacyProject = try decoder.decode(ProjectInfo.self, from: legacyData)
        try expect(legacyProject.customMenuScripts == nil && legacyProject.id == "project-id", "Legacy plist without custom scripts no longer decodes")
        print("PASS: plist round-trip and legacy compatibility")

        let controller = ProjectListMenuController()
        let spy = MenuDelegateSpy()
        controller.delegate = spy
        let menu = controller.createMenuFrom(projectInfos: [project], row: 0)
        try verifyActions(in: menu, target: controller)
        try expect(menu.items.first(where: { $0.title == "Script" })?.submenu?.items.first?.title == "start", "Menu did not render model script order")
        controller.openAction(menu.items[0])
        controller.renameAction(menu.items[0])
        controller.removeAction(menu.items[0])
        controller.menuNeedsUpdate(menu)
        try expect(spy.events == ["open:0", "rename:0", "remove:0", "refresh"], "Menu intent was not delegated to its owner")
        controller.refreshMenu(menu)
        try verifyActions(in: menu, target: controller)
        let customItem = menu.items.first(where: { $0.title == "Custom Actions" })?.submenu?.items.first
        try expect((customItem?.representedObject as? ProjectInfo.CustomMenuScript)?.id == "one", "Refreshed action lost its model identity")
        let emptyMenu = controller.createMenuFrom(projectInfos: [], row: nil)
        try expect(emptyMenu.items.first(where: { $0.title == "Script" })?.isEnabled == false, "Empty menu script state changed")
        try verifyActions(in: emptyMenu, target: controller)
        print("PASS: menu rendering, action targets, refresh, and delegated intent")

        try MainActor.assumeIsolated {
            let missingFolder = directory.appendingPathComponent("missing-project")
            let missingProject = ProjectInfo(id: "missing-id", path: missingFolder.path)
            missingProject.name = "MissingApp"
            manager.append(contentsOf: [missingProject])
            let library = ProjectLibraryController()
            let missingItem = library.items.first { $0.id == "missing-id" }
            let availableItem = library.items.first { $0.id == project.id }
            try expect(missingItem?.isAvailable == false && missingItem?.monogram == "?", "Library controller ignored unavailable project state")
            try expect(availableItem?.isAvailable == true && availableItem?.monogram != "?", "Library controller did not render available project state")
            library.selectedProjectID = project.id
            try expect(library.moveProject(id: project.id, relativeTo: "missing-id", after: true), "Downward project move was rejected")
            try expect(library.items.last?.id == project.id, "Dropping at the end did not reorder the list")
            try expect(library.selectedProjectID == project.id, "Reordering changed selection")
            try expect(library.moveProject(id: project.id, relativeTo: other.id, after: false), "Upward project move was rejected")
            try expect(library.items.first?.id == project.id, "Upward move used an incorrect insertion index")
            try expect(!library.canMoveSelectedProjectUp && library.canMoveSelectedProjectDown, "Move controls were incorrect at the top")
            library.moveSelectedProject(after: true)
            try expect(library.items[1].id == project.id && library.selectedProjectID == project.id, "Move Down did not move the selected project one row")
            library.moveSelectedProject(after: false)
            try expect(library.items.first?.id == project.id, "Move Up did not move the selected project one row")
            let savedOrder = manager.get(type: .all).map(\.id)
            try expect(ProjectInfo.readArrayFromStorage()?.map(\.id) == savedOrder, "Drag order was not persisted")
            try expect(manager.get(type: .menu).map(\.id) == savedOrder, "Menu order did not follow the project list")
            try expect(!library.moveProject(id: "stale-id", relativeTo: other.id, after: true), "Removed project was moved")
            try expect(!library.moveProject(id: project.id, relativeTo: "stale-target", after: false), "Removed target was accepted")
            library.setSearchQuery("Beta")
            try expect(!library.canReorderProjects, "Filtered project drag was accepted")
            try expect(!library.moveProject(id: project.id, relativeTo: other.id, after: true), "Filtered projects were reordered")
            library.clearSearch()
            library.beginRename(id: project.id)
            try expect(!library.canReorderProjects, "Rename field allowed project dragging")
            library.cancelRename()
            try expect(manager.get(type: .all).map(\.id) == savedOrder, "Rejected move changed the saved order")
            print("PASS: project upward/downward order, persistence, selection, and filtered guards")
            library.beginRename(id: project.id)
            library.setSearchQuery("MissingApp")
            try expect(library.renamingProjectID == nil, "Filtering out a row left its rename active")
            library.commitRename(id: project.id, newName: "Stale draft")
            try expect(project.name == "Beta", "A discarded rename overwrote the project name")
            library.clearSearch()
            library.beginRename(id: "missing-id")
            manager.remove(id: "missing-id")
            try expect(library.renamingProjectID == nil && library.canReorderProjects, "Removing the rename target left reordering disabled")
            manager.append(missingProject)
            print("PASS: disappearing projects dismiss inline rename and reject stale drafts")
            let action = try ProjectInfo.CustomMenuScript.validated(name: "Second", script: "echo fixture", id: "drag-action")
            project.appendCustomScript(action)
            manager.update(with: project)
            let actions = CustomActionsController()
            actions.projectInfo = project
            try expect(actions.moveScript(id: action.id, relativeTo: "one", after: false), "Custom action move was rejected")
            try expect(actions.scripts.map(\.id) == [action.id, "one"], "Custom action order did not change")
            try expect(actions.selectedScriptID == action.id, "Moved custom action was not selected")
            try expect(ProjectInfo.readArrayFromStorage()?.first(where: { $0.id == project.id })?
                .customMenuScripts?.map(\.id) == [action.id, "one"], "Custom action order was not persisted")
            print("PASS: custom-action drop, selection, and persisted order")
            let firstFolder = directory.appendingPathComponent("First Finder Drop")
            let secondFolder = directory.appendingPathComponent("Second Finder Drop")
            for folder in [firstFolder, secondFolder] {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try Data(#"{"dependencies":{"react-native":"0.75.0"}}"#.utf8)
                    .write(to: folder.appendingPathComponent("package.json"))
            }
            let slowProvider = NSItemProvider()
            slowProvider.registerItem(forTypeIdentifier: UTType.fileURL.identifier) { completion, _, _ in
                DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) {
                    completion?(firstFolder as NSURL, nil)
                }
            }
            let fastProvider = NSItemProvider(item: secondFolder as NSURL, typeIdentifier: UTType.fileURL.identifier)
            try expect(library.handleDrop(providers: [slowProvider, fastProvider], at: 0), "Finder drop was rejected")
            try expect(library.moveProject(id: project.id, relativeTo: "missing-id", after: true), "Could not move the pending drop target")
            let dropPaths = [firstFolder.path, secondFolder.path, project.path]
            let dropDeadline = Date().addingTimeInterval(3)
            while library.items.count < 5 && Date() < dropDeadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            }
            try expect(library.items.suffix(3).map(\.path) == dropPaths, "Finder drop lost item order or moved away from its target")
            print("PASS: asynchronous Finder drop preserves provider order and target identity")
            manager.remove(id: "missing-id")
            print("PASS: library controller renders authoritative availability")
        }
        try MainActor.assumeIsolated {
            let tools = MainToolsController()
            let standalone: [(MainTool, String, String)] = [
                (.adb, "devices", "adb"), (.scrcpy, "version", "scrcpy"),
                (.bundletool, "version", "bundletool"), (.keytool, "version", "keytool")
            ]
            for (tool, operation, executable) in standalone {
                tools.select(tool)
                guard let session = tools.session(for: tool) else {
                    throw TestFailure(description: "Missing session for \(tool.title)")
                }
                FeatureUIVerification.wait { session.canRun }
                try expect(session.projectInfo == nil, "\(tool.title) was given a project")
                let runner = RecordingToolRunner()
                session.makeRunner = { runner }
                session.selectOperation(operation)
                session.runOperation()
                let command = runner.plans.last?.commands.first
                try expect(command?.executable == executable && command?.directory == NSHomeDirectory(),
                           "\(tool.title) could not run without a project")
                runner.finish()
                tools.select(nil)
                tools.select(tool)
                try expect(tools.session(for: tool) === session, "Reopening \(tool.title) lost the running session")
            }
            let workspace = ProjectWorkspaceController(projectInfo: project)
            try expect(workspace.npmController.projectInfo?.id == project.id &&
                       workspace.yarnController.projectInfo?.id == project.id &&
                       workspace.buildController.projectInfo?.id == project.id, "Project tools lost their project context")
            print("PASS: standalone command sessions launch without projects and project tools remain scoped")
        }
        let apk = directory.appendingPathComponent("Fixture Ω.apk")
        try Data("fixture".utf8).write(to: apk)
        let decodedFolder = directory.appendingPathComponent("decoded Ω")
        let decode = try ApktoolPolicy.plan(operation: "decode", values: [
            "apk": apk.path, "outputFolder": decodedFolder.path, "sources": "false", "resources": "false",
        ])
        try expect(decode.commands[0].arguments == ["d", apk.path, "-o", decodedFolder.path, "--no-src", "--no-res"] &&
                   decode.commands[0].newFiles == [decodedFolder.path], "APK decode lost flags or output protection")
        try FileManager.default.createDirectory(at: decodedFolder, withIntermediateDirectories: true)
        try Data().write(to: decodedFolder.appendingPathComponent("apktool.yml"))
        let rebuilt = directory.appendingPathComponent("rebuilt.apk")
        let plan = try ApktoolPolicy.plan(operation: "rebuild", values: ["decodedFolder": decodedFolder.path, "outputAPK": rebuilt.path])
        try expect(plan.resultPath == rebuilt.path && plan.commands[0].arguments == ["b", decodedFolder.path, "-o", rebuilt.path],
                   "APK rebuild did not preserve the expected paths")
        try FileManager.default.createSymbolicLink(at: rebuilt, withDestinationURL: directory.appendingPathComponent("missing"))
        try expect((try? ApktoolPolicy.plan(operation: "rebuild", values: ["decodedFolder": decodedFolder.path, "outputAPK": rebuilt.path])) == nil,
                   "APK tool accepted a dangling symlink as a destination")
        try expect((try? ApktoolPolicy.plan(operation: "decode", values: ["apk": apk.path, "outputFolder": decodedFolder.path])) == nil,
                   "APK tool accepted an existing decode destination")
        try MainActor.assumeIsolated {
            let session = ToolKind.apktool.makeController()
            session.reloadOperations()
            FeatureUIVerification.wait { session.canRun }
            let provider = NSItemProvider(item: apk as NSURL, typeIdentifier: UTType.fileURL.identifier)
            try expect(session.receiveFile([provider], for: "apk"), "APK drop rejected file URL")
            FeatureUIVerification.wait { session.value(for: "apk") == apk.path }
            session.selectOperation("rebuild")
            let dirProvider = NSItemProvider(item: decodedFolder as NSURL, typeIdentifier: UTType.fileURL.identifier)
            try expect(session.receiveFile([dirProvider], for: "decodedFolder"), "Decoded folder drop rejected directory URL")
            FeatureUIVerification.wait { session.value(for: "decodedFolder") == decodedFolder.path }
            let apkForDirProvider = NSItemProvider(item: apk as NSURL, typeIdentifier: UTType.fileURL.identifier)
            try expect(session.receiveFile([apkForDirProvider], for: "decodedFolder"), "Directory field did not accept file drop for validation")
            FeatureUIVerification.wait { session.statusText == "Drop a folder." }
        }
        print("PASS: APK command plans, existing file and symlink rejection, and APK drop handling")
        try verifyFcmNotificationContract()
        try verifyIapReceiptInspector()
        try verifyCodeEditorDiscoveryAndPersistence(in: directory)
        try verifyAdbStatusMenuContract()
        try verifyInstallApkSectionContract(in: directory)
        try verifyDriveAutoUploadContract(in: directory)
        try verifyMainThreadResponsivenessContract()
        try SystemDiagnosticsTests.run(directory: directory)
        print("All MVC regression groups passed.")
    }

    private static func verifyCodeEditorDiscoveryAndPersistence(in root: URL) throws {
        let appsDir = root.appendingPathComponent("Applications")
        let userAppsDir = root.appendingPathComponent("UserApplications")
        try FileManager.default.createDirectory(at: appsDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: userAppsDir, withIntermediateDirectories: true)

        func makeAppBundle(in dir: URL, name: String, bundleID: String, version: String) throws -> String {
            let contents = dir.appendingPathComponent("\(name).app/Contents")
            try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
            let plist: [String: Any] = [
                "CFBundleIdentifier": bundleID,
                "CFBundleName": name,
                "CFBundleShortVersionString": version,
            ]
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: contents.appendingPathComponent("Info.plist"))
            return dir.appendingPathComponent("\(name).app").path
        }

        let expectedBundles: [(dir: URL, name: String, bundleID: String, version: String)] = [
            (appsDir, "Antigravity", "com.google.antigravity", "2.37.0"),
            (appsDir, "Antigravity IDE", "com.google.antigravity-ide", "2.9.0"),
            (appsDir, "Codex", "com.openai.codex", "1.0.0"),
            (userAppsDir, "Cursor", "com.todesktop.230313mzl4w4u92", "0.45.0"),
            (appsDir, "Claude", "com.anthropic.claudefordesktop", "0.9.0"),
            (userAppsDir, "Claude Code", "com.anthropic.claude-code", "1.2.0"),
            (appsDir, "Windsurf", "com.exafunction.windsurf", "1.4.0"),
            (appsDir, "Trae", "com.trae.app", "1.1.0"),
            (appsDir, "Kiro", "dev.kiro.app", "0.3.0"),
            (appsDir, "Void", "com.voideditor.void", "1.99.0"),
            (appsDir, "PearAI", "com.trypear.app", "1.5.0"),
            (appsDir, "Visual Studio Code - Insiders", "com.microsoft.VSCodeInsiders", "1.98.0"),
        ]
        var expectedPaths: [String] = []
        for entry in expectedBundles {
            expectedPaths.append(try makeAppBundle(in: entry.dir, name: entry.name, bundleID: entry.bundleID, version: entry.version))
        }
        _ = try makeAppBundle(in: appsDir, name: "UnrelatedApp", bundleID: "com.example.unrelated", version: "1.0.0")

        let settings = MainSettings()
        let discovered = settings.getCodeEditorsaths(in: [appsDir.path, userAppsDir.path])
        try expect(discovered.count == expectedBundles.count, "Expected \(expectedBundles.count) editors, got \(discovered.count)")
        for path in expectedPaths {
            try expect(discovered.contains(where: { $0.path == path }), "Missing discovered editor at \(path)")
        }
        try expect(!discovered.contains(where: { $0.bundleId == .custom }), "Discovered unexpected app bundle")

        // Unknown bundle ID in persisted plist must decode safely to .custom
        let unknownJSON = Data(#"{"path":"/Applications/FutureAI.app","version":"1.0","bundleId":"com.future.ai"}"#.utf8)
        let decodedFallback = try JSONDecoder().decode(PathVersion.self, from: unknownJSON)
        try expect(decodedFallback.bundleId == .custom && decodedFallback.nameAndVersion == "FutureAI (1.0)",
                   "Unknown AppBundleIdentifier did not decode safely to .custom")

        // Verify SettingsController selection + persistence with an AI editor
        try MainActor.assumeIsolated {
            let controller = SettingsController()
            controller.setInstalledTools(codeEditors: discovered)
            let antigravityIDE = discovered.first { $0.bundleId == .antigravityIDE }!
            controller.selectCodeEditor(path: antigravityIDE.path)
            try expect(controller.selectedCodeEditorPath == antigravityIDE.path &&
                       MainSettings.readFromStorage()?.defaultCodeEditor?.bundleId == .antigravityIDE,
                       "SettingsController failed to persist Antigravity IDE selection")
        }
        print("PASS: AI and code editor discovery, fallback decoding, and settings persistence")
    }

    private static func verifyFcmNotificationContract() throws {
        var draft = FcmDraft()
        try expect(!FcmNotificationPolicy.validate(draft).isValid, "Empty FCM draft validated")
        draft.projectId = "demo-qa"
        draft.credential = "ya29.super-secret-oauth-bearer"
        draft.recipientKind = .deviceToken
        draft.deviceToken = "secret-registration-token-xyz"
        draft.title = "Release Check"
        draft.body = "Tap to open"
        draft.imageUrl = "http://insecure.example.com/a.png"
        try expect(FcmNotificationPolicy.validate(draft).imageUrl != nil, "Non-HTTPS image URL was accepted")
        draft.imageUrl = "https://cdn.example.com/a.png"
        draft.dataEntries = [
            FcmDataEntry(key: "route", value: "orders"),
            FcmDataEntry(key: "route", value: "home"),
        ]
        try expect(FcmNotificationPolicy.validate(draft).dataKeys != nil, "Duplicate data keys were accepted")
        draft.dataEntries = [FcmDataEntry(key: "route", value: "orders")]
        draft.apnsBadge = "-1"
        try expect(FcmNotificationPolicy.validate(draft).apnsBadge != nil, "Negative badge was accepted")
        draft.apnsBadge = "3"
        draft.androidChannelId = "high_importance"
        draft.androidPriority = .high
        draft.apnsSound = "default"
        try expect(FcmNotificationPolicy.validate(draft).isValid, "Valid FCM draft failed validation")

        let validateRequest = try FcmNotificationPolicy.buildURLRequest(for: draft, validateOnly: true)
        try expect(validateRequest.url?.absoluteString == "https://fcm.googleapis.com/v1/projects/demo-qa/messages:send", "Wrong FCM v1 endpoint")
        try expect(validateRequest.value(forHTTPHeaderField: "Authorization") == "Bearer ya29.super-secret-oauth-bearer", "Missing bearer header")
        let decodedBody = try JSONSerialization.jsonObject(with: validateRequest.httpBody!) as! [String: Any]
        try expect((decodedBody["validate_only"] as? Bool) == true, "Missing validate_only flag")
        let messageDict = decodedBody["message"] as! [String: Any]
        try expect((messageDict["token"] as? String) == "secret-registration-token-xyz", "Missing device token")

        let masked = FcmNotificationPolicy.maskedPreviewJSON(for: draft, validateOnly: true)
        try expect(!masked.contains("ya29.super-secret-oauth-bearer") && !masked.contains("secret-registration-token-xyz"), "Masked preview leaked secrets")

        if case .failure(.authentication) = FcmNotificationPolicy.mapHTTPResponse(statusCode: 401, data: Data()) {} else {
            throw TestFailure(description: "401 did not map to authentication error")
        }
        if case .failure(.permissionDenied) = FcmNotificationPolicy.mapHTTPResponse(statusCode: 403, data: Data()) {} else {
            throw TestFailure(description: "403 did not map to permission error")
        }
        if case .failure(.invalidRecipient) = FcmNotificationPolicy.mapHTTPResponse(
            statusCode: 404,
            data: Data(#"{"error":{"code":404,"message":"Requested entity was not found.","status":"NOT_FOUND","details":[{"errorCode":"UNREGISTERED"}]}}"#.utf8)
        ) {} else {
            throw TestFailure(description: "404 UNREGISTERED did not map to invalid recipient")
        }
        if case .failure(.quotaExceeded) = FcmNotificationPolicy.mapHTTPResponse(statusCode: 429, data: Data()) {} else {
            throw TestFailure(description: "429 did not map to quota error")
        }

        try MainActor.assumeIsolated {
            let service = FixtureFcmService()
            service.deferCompletion = true
            let adc = FixtureAdcReader(token: "ya29.loaded-adc")
            let controller = FcmNotificationController(sender: service, adcReader: adc)
            controller.loadAdcToken()
            FeatureUIVerification.wait { controller.draft.credential == "ya29.loaded-adc" }
            controller.draft.projectId = "demo-qa"
            controller.draft.recipientKind = .topic
            controller.draft.topic = "/topics/releases"
            controller.draft.title = "Alert"
            controller.draft.body = "Build 42"

            controller.validate()
            controller.requestSendTest() // Must be ignored while sending is in flight
            try expect(controller.isSending && service.requests.count == 1 && !controller.isShowingSendConfirmation, "Concurrent FCM submission was not blocked")
            controller.cancelActiveRequest()
            try expect(service.lastTask?.cancelled == true && !controller.isSending && controller.status == .failed(FcmErrorKind.cancelled.message), "Cancellation did not abort active task")

            service.deferCompletion = false
            service.nextResult = .failure(NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut))
            controller.validate()
            FeatureUIVerification.wait { !controller.isSending }
            try expect(controller.status == .failed(FcmErrorKind.timeout.message), "Timeout did not report timeout status")

            service.nextResult = .success((200, Data(#"{"name":"projects/demo-qa/messages/0:99"}"#.utf8)))
            controller.requestSendTest()
            try expect(controller.isShowingSendConfirmation, "Send Test skipped confirmation dialog")
            controller.confirmSendTest()
            FeatureUIVerification.wait { !controller.isSending }
            try expect(controller.status == .sent(messageId: "projects/demo-qa/messages/0:99"), "Send Test did not report accepted message ID")
            try expect(controller.sessionHistory.count == 1, "Send Test did not append session history")

            let item = controller.sessionHistory[0]
            controller.draft.credential = ""
            controller.draft.deviceToken = ""
            controller.draft.topic = ""
            controller.draft.title = ""
            controller.restoreMessage(from: item)
            try expect(controller.draft.title == "Alert" && controller.draft.topic.isEmpty && controller.draft.credential.isEmpty && service.requests.count == 3,
                       "Restoring history mutated credentials/recipients or triggered resend")
        }
        print("PASS: FCM validation, HTTP v1 serialization, error mapping, cancellation, timeout, redaction and session history")
    }

    private static func verifyIapReceiptInspector() throws {
        let (jws, publicKey) = try FixtureIapBuilder.makeSignedJWS(
            bundleId: "com.example.trusted",
            productId: "com.example.trusted.annual",
            environment: "Production",
            purchaseMs: 1_796_126_400_000,
            expiresMs: 1_827_662_400_000
        )

        // 1. Default local mode decodes cleanly and NEVER shows as verified
        guard case .success(let localReport) = IapReceiptInspector.inspect(text: jws) else {
            throw TestFailure(description: "Failed to decode valid StoreKit JWS")
        }
        try expect(!localReport.trustStatus.isVerified && localReport.trustStatus.title == "Decoded · Signature not verified",
                   "Local inspection marked an unverified JWS as verified")
        try expect(localReport.bundleId == "com.example.trusted" && localReport.transactions.first?.offerSummary == "Introductory",
                   "JWS fields decoded inaccurately")

        // 2. Trusted key + matching bundle ID succeeds; wrong app ID or tampered JWS fails
        let verifier = TrustedKeyJwsIapVerifier(publicKey: publicKey)
        guard case .success(let trustedReport) = IapReceiptInspector.inspect(text: jws, expectedBundleId: "com.example.trusted", verifier: verifier) else {
            throw TestFailure(description: "Trusted JWS failed to parse")
        }
        try expect(trustedReport.trustStatus.isVerified, "Trusted JWS with matching bundleId was not verified")

        guard case .success(let wrongAppReport) = IapReceiptInspector.inspect(text: jws, expectedBundleId: "com.example.other", verifier: verifier) else {
            throw TestFailure(description: "Wrong-app JWS check failed to produce failure status")
        }
        try expect(!wrongAppReport.trustStatus.isVerified && wrongAppReport.trustStatus.title.contains("Verification failed"),
                   "Wrong-app fixture appeared verified")

        let tamperedParts = jws.split(separator: ".").map(String.init)
        let fakePayload = FixtureIapBuilder.base64URL(Data(#"{"bundleId":"com.example.trusted","productId":"free.upgrade","transactionId":"1"}"#.utf8))
        let tamperedJws = "\(tamperedParts[0]).\(fakePayload).\(tamperedParts[2])"
        guard case .success(let tamperedReport) = IapReceiptInspector.inspect(text: tamperedJws, expectedBundleId: "com.example.trusted", verifier: verifier) else {
            throw TestFailure(description: "Tampered JWS check failed to decode structure")
        }
        try expect(!tamperedReport.trustStatus.isVerified && tamperedReport.trustStatus.title.contains("Verification failed"),
                   "Tampered JWS appeared verified")

        // 3. Legacy PKCS#7 ASN.1 receipt (raw + base64)
        let der = FixtureIapBuilder.makeLegacyPKCS7Receipt(bundleId: "com.example.app", productId: "com.example.app.unlock")
        guard case .success(let legacyReport) = IapReceiptInspector.inspect(data: der) else {
            throw TestFailure(description: "Failed to parse synthetic legacy PKCS#7 receipt")
        }
        try expect(legacyReport.format == .legacyPKCS7 && legacyReport.bundleId == "com.example.app" &&
                   legacyReport.appVersion == "1.4.0" && legacyReport.transactions.count == 1 &&
                   legacyReport.transactions[0].offerSummary == "Introductory period" &&
                   !legacyReport.trustStatus.isVerified,
                   "Legacy PKCS#7 receipt decoded inaccurately or wrongly verified")

        // 4. Reject oversized and malformed inputs cleanly
        let huge = String(repeating: "A", count: IapReceiptInspector.maxInputBytes + 16)
        if case .failure(.oversized) = IapReceiptInspector.inspect(text: huge) {} else {
            throw TestFailure(description: "Oversized receipt input was accepted")
        }
        if case .failure = IapReceiptInspector.inspect(text: "invalid.jws.payload") {} else {
            throw TestFailure(description: "Malformed JWS was accepted")
        }

        try MainActor.assumeIsolated {
            var clip: String? = der.base64EncodedString()
            let controller = IapReceiptController(readClipboard: { clip })
            controller.inspectPastedString()
            try expect(controller.report?.bundleId == "com.example.app", "Paste failed to decode base64 legacy receipt")
            clip = "bad-data"
            controller.inspectPastedString()
            try expect(controller.report == nil && controller.errorMessage != nil, "Failing input did not clear previous report")
            controller.reset()
            try expect(controller.report == nil && controller.errorMessage == nil, "Reset did not clear inspector state")
        }
        print("PASS: IAP JWS and legacy PKCS#7 decoding, trust checks, tampered/wrong-app rejection, bounds and privacy reset")
    }

    private static func verifyAdbStatusMenuContract() throws {
        let adbOutput = """
        * daemon started successfully
        List of devices attached
        R5CT12345AB            device usb:1-1 product:oriole model:Pixel_8 device:oriole transport_id:1
        192.168.1.42:5555      device product:e1q model:Galaxy_S24 device:e1q transport_id:2
        adb-XYZ._adb-tls-connect._tcp device model:Pixel_9_Pro transport_id:3
        emulator-5554          device product:sdk_gphone64_arm64 model:sdk_gphone64_arm64 device:emu64a transport_id:4
        FA89A1234567           unauthorized usb:1-2 transport_id:5
        """
        let parsed = AdbToolPolicy.devices(adbOutput)
        try expect(parsed.count == 5, "Expected 5 parsed ADB devices, got \(parsed.count)")
        try expect(parsed[0].transport == .usb && parsed[0].displayName == "Pixel 8" && parsed[0].isOnline, "USB device misparsed")
        try expect(parsed[1].transport == .wifi && parsed[1].displayName == "Galaxy S24", "IP:port Wi-Fi device misparsed")
        try expect(parsed[2].transport == .wifi && parsed[2].displayName == "Pixel 9 Pro", "mDNS wireless debugging device misparsed")
        try expect(parsed[3].transport == .emulator, "Emulator device misparsed")
        try expect(parsed[4].transport == .usb && !parsed[4].isOnline && parsed[4].state == "unauthorized", "Unauthorized USB device misparsed")

        let diff = AdbToolPolicy.diff(previous: [parsed[0], parsed[1]], current: [parsed[0], parsed[2]])
        try expect(diff.connected == [parsed[2]], "Diff missed newly connected Wi-Fi device")
        try expect(diff.disconnected == [parsed[1]], "Diff missed disconnected Wi-Fi device")
        try expect(diff.stateChanged.isEmpty, "Unexpected state change")

        let reloadPlan = try AdbToolPolicy.quickPlan(action: .reload, device: parsed[0])
        try expect(reloadPlan.commands.first?.arguments == ["-s", "R5CT12345AB", "shell", "input", "text", "RR"], "Unexpected reload plan")
        let disconnectPlan = try AdbToolPolicy.quickPlan(action: .disconnect, device: parsed[1])
        try expect(disconnectPlan.commands.first?.arguments == ["disconnect", "192.168.1.42:5555"], "Unexpected wireless disconnect plan")

        let defaults = MainSettings()
        try expect(defaults.showAdbStatusMenu && defaults.notifyAdbDeviceChanges, "ADB status menu and notification defaults must be true")

        final class SpyMonitor: AdbDeviceMonitoring {
            var onSnapshot: ((AdbMonitorSnapshot) -> Void)?
            var started = false
            var stopped = false
            var refreshes = 0
            func start() { started = true }
            func stop() { stopped = true }
            func refreshNow() { refreshes += 1 }
        }
        final class SpyNotifier: AdbDeviceNotifying {
            var changes: [AdbDeviceChangeSet] = []
            func notify(changeSet: AdbDeviceChangeSet) { changes.append(changeSet) }
        }
        final class StubRunner: ToolRunning {
            var ranPlans: [ToolPlan] = []
            func run(_ plan: ToolPlan, onOutput: @escaping (Data) -> Void, completion: @escaping (ToolRunResult) -> Void) {
                ranPlans.append(plan)
                completion(.init(exitCode: 0, cancelled: false, output: "connected to 192.168.1.99:5555"))
            }
            func cancel() {}
        }

        try MainActor.assumeIsolated {
            let monitor = SpyMonitor()
            let notifier = SpyNotifier()
            let runner = StubRunner()
            let controller = AdbStatusBarController(
                monitor: monitor,
                runnerFactory: { runner },
                notifier: notifier,
                installStatusItem: false
            )
            try expect(monitor.started, "Monitor did not start when showAdbStatusMenu is true")

            // Initial snapshot should populate without spamming connect notifications.
            monitor.onSnapshot?(AdbMonitorSnapshot(devices: [parsed[0]], adbAvailable: true, errorMessage: nil))
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
            try expect(controller.devices == [parsed[0]] && notifier.changes.isEmpty, "Initial snapshot should not emit connect notifications")

            // Subsequent snapshot adding a wireless device should update banner & notify.
            monitor.onSnapshot?(AdbMonitorSnapshot(devices: [parsed[0], parsed[1]], adbAvailable: true, errorMessage: nil))
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
            try expect(controller.devices.count == 2, "Controller did not update devices")
            try expect(controller.lastEventBanner?.contains("Galaxy S24") == true, "Missing connect banner")
            try expect(notifier.changes.count == 1 && notifier.changes[0].connected == [parsed[1]], "Notifier did not receive connect event")

            controller.wirelessHostInput = "192.168.1.99:5555"
            controller.connectWirelessDevice()
            try expect(runner.ranPlans.last?.commands.first?.arguments == ["connect", "192.168.1.99:5555"], "Wireless connect plan mismatch")

            let qrSession = AdbQrPairingSession.generate()
            try expect(qrSession.qrPayload.hasPrefix("WIFI:T:ADB;S:studio-") && qrSession.qrPayload.hasSuffix(";;"), "QR payload format mismatch")
            try expect(QrCodeImageRenderer.makeImage(from: qrSession.qrPayload) != nil, "QR image failed to render")
            let pairPlan = try AdbToolPolicy.pairPlan(host: "192.168.1.42", port: 37123, password: qrSession.password)
            try expect(pairPlan.commands.map(\.arguments) == [["start-server"], ["pair", "192.168.1.42:37123", qrSession.password]], "Pair command mismatch")

            final class SpyPairingService: AdbWirelessPairingServing {
                var onDiscoveredEndpoint: ((String, Int) -> Void)?
                var onError: ((String) -> Void)?
                var browsedService: String?
                var stoppedCount = 0
                func startBrowsing(serviceName: String) { browsedService = serviceName }
                func stop() { stoppedCount += 1 }
            }
            let pairing = SpyPairingService()
            let qrController = AdbStatusBarController(
                monitor: monitor,
                pairingService: pairing,
                runnerFactory: { runner },
                notifier: notifier,
                installStatusItem: false
            )
            qrController.isWirelessConnectExpanded = true
            qrController.setWirelessMode(.pairQR)
            try expect(pairing.browsedService == qrController.qrPairingSession?.serviceName && qrController.qrPairingImage != nil && qrController.isPairingListening, "QR pairing session did not start browsing")
            let expectedPassword = qrController.qrPairingSession?.password ?? ""
            pairing.onDiscoveredEndpoint?("192.168.1.77", 41234)
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
            try expect(runner.ranPlans.last?.commands.last?.arguments == ["pair", "192.168.1.77:41234", expectedPassword], "QR discovery did not execute adb pair")
            try expect(!qrController.isWirelessConnectExpanded && !qrController.isPairingListening && pairing.stoppedCount >= 1, "QR pairing did not clean up after pairing")

            qrController.isWirelessConnectExpanded = true
            qrController.pairingHostInput = "192.168.1.88:37999"
            qrController.pairingCodeInput = "123456"
            qrController.pairWithCode()
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
            try expect(runner.ranPlans.last?.commands.last?.arguments == ["pair", "192.168.1.88:37999", "123456"], "Pair with code command mismatch")

            let presentationPreset = ScrcpyPreset.resolve(id: "presentation")
            let scrcpyPlan = try ScrcpyToolPolicy.mirrorPlan(device: parsed[0], preset: presentationPreset)
            let scrcpyArgs = scrcpyPlan.commands.first?.arguments ?? []
            try expect(scrcpyArgs.contains("--max-fps") && scrcpyArgs.contains("60") && scrcpyArgs.contains("--video-codec") && scrcpyArgs.contains("h264") && scrcpyArgs.contains("--show-touches") && scrcpyArgs.contains("--always-on-top"), "Scrcpy preset plan missing expected flags")

            qrController.selectScrcpyPreset(id: "high-quality")
            try expect(MainSettings.readFromStorage()?.selectedScrcpyPresetID == "high-quality", "Scrcpy preset selection did not persist")
            qrController.toggleMirror(for: parsed[0])
            try expect(runner.ranPlans.last?.commands.first?.executable == "scrcpy", "Mirror toggle did not invoke scrcpy")
            try expect((runner.ranPlans.last?.commands.first?.arguments ?? []).contains("h265"), "Mirror toggle did not use persisted high-quality preset codec")

            // Custom preset creation, persistence, execution, and deletion
            qrController.customPresetName = "My AV1 720p"
            qrController.customPresetMaxSize = 720
            qrController.customPresetCodec = "av1"
            qrController.customPresetBitrate = "6M"
            qrController.customPresetMaxFps = 90
            qrController.saveCustomScrcpyPreset()
            try expect(qrController.selectedScrcpyPreset.name == "My AV1 720p" && qrController.selectedScrcpyPreset.isCustom, "Custom preset was not selected")
            try expect(MainSettings.readFromStorage()?.customScrcpyPresets.count == 1, "Custom preset did not persist")
            qrController.toggleMirror(for: parsed[1])
            let customArgs = runner.ranPlans.last?.commands.first?.arguments ?? []
            try expect(customArgs.contains("av1") && customArgs.contains("720") && customArgs.contains("6M") && customArgs.contains("90"), "Custom preset args mismatch")
            qrController.deleteSelectedCustomPreset()
            try expect(MainSettings.readFromStorage()?.customScrcpyPresets.isEmpty == true && qrController.selectedScrcpyPresetID == ScrcpyPreset.defaultID, "Custom preset deletion failed")
        }
        print("PASS: ADB transport parsing, USB/Wi-Fi connect-disconnect diffing, quick actions, QR pairing, Scrcpy presets, and status controller")
    }

    private static func verifyInstallApkSectionContract(in root: URL) throws {
        let apkFile = root.appendingPathComponent("app-release.apk")
        let badFile = root.appendingPathComponent("notes.txt")
        let exportDir = root.appendingPathComponent("exports")
        try Data("PK".utf8).write(to: apkFile)
        try Data("hi".utf8).write(to: badFile)
        try FileManager.default.createDirectory(at: exportDir, withIntermediateDirectories: true)

        let validatedPath = try InstallApkPolicy.validateApkURL(apkFile)
        try expect(validatedPath == apkFile.resolvingSymlinksInPath().path, "Valid APK URL rejected")
        do {
            _ = try InstallApkPolicy.validateApkURL(badFile)
            throw TestFailure(description: "Non-APK file accepted")
        } catch {}

        let packages = InstallApkPolicy.parsePackages("""
        package:/data/app/~~abc==/com.demo.app-1==/base.apk=com.demo.app
        package:/data/app/~~def==/com.alpha.tool-1==/base.apk=com.alpha.tool
        """)
        try expect(packages.map(\.packageName) == ["com.alpha.tool", "com.demo.app"], "Package parsing/sorting failed")

        let device = AdbDevice(serial: "R5CT123", model: "Pixel 8", state: "device")
        let installPlan = try InstallApkPolicy.installApkPlan(device: device, apkPath: apkFile.path, replaceExisting: true, grantPermissions: true)
        try expect(installPlan.commands.first?.arguments == ["-s", "R5CT123", "install", "-r", "-g", apkFile.resolvingSymlinksInPath().path], "Install plan mismatch")

        let uninstallPlan = try InstallApkPolicy.uninstallPackagePlan(device: device, packageName: "com.demo.app")
        try expect(uninstallPlan.commands.first?.arguments == ["-s", "R5CT123", "uninstall", "com.demo.app"], "Uninstall plan mismatch")

        let exportApk = try InstallApkPolicy.exportApkPlan(device: device, packageName: "com.demo.app", destinationFolder: exportDir.path)
        let pullStep = try exportApk.next?("package:/data/app/com.demo.app/base.apk\n")
        try expect(pullStep?.commands.first?.arguments == ["-s", "R5CT123", "pull", "/data/app/com.demo.app/base.apk", exportDir.appendingPathComponent("com.demo.app.apk").path], "Export APK pull plan mismatch")

        let exportData = try InstallApkPolicy.exportAppDataPlan(device: device, packageName: "com.demo.app", destinationFolder: exportDir.path)
        try expect(exportData.commands.count == 3 && exportData.commands[0].arguments.contains("run-as"), "Export data plan mismatch")

        final class StubRunner: ToolRunning {
            var commands: [[String]] = []
            func run(_ plan: ToolPlan, onOutput: @escaping (Data) -> Void, completion: @escaping (ToolRunResult) -> Void) {
                if let args = plan.commands.first?.arguments {
                    commands.append(args)
                }
                let output: String
                if plan.commands.first?.arguments == ["devices", "-l"] {
                    output = "List of devices attached\nR5CT123 device model:Pixel_8\n"
                } else if plan.commands.first?.arguments.contains("packages") == true {
                    output = "package:/data/app/com.demo.app/base.apk=com.demo.app\n"
                } else {
                    output = "Success\n"
                }
                completion(.init(exitCode: 0, cancelled: false, output: output))
            }
            func cancel() {}
        }

        try MainActor.assumeIsolated {
            let runner = StubRunner()
            let controller = InstallApkController(
                runnerFactory: { runner },
                chooseFile: { apkFile },
                chooseDirectory: { _ in exportDir }
            )
            controller.refreshDevices()
            try expect(controller.onlineDevices.count == 1, "Refresh devices failed")
            controller.chooseApkFile()
            controller.installSelectedApk()
            try expect(controller.allPackages.map(\.packageName) == ["com.demo.app"], "Install did not reload packages")
            controller.exportApk(for: controller.allPackages[0])
            controller.exportData(for: controller.allPackages[0])
            controller.uninstallPackage(controller.allPackages[0])
            try expect(controller.allPackages.isEmpty, "Uninstall did not remove package")
        }
        print("PASS: Install APK drag/drop validation, package list, uninstall, export APK, and export data")
    }

    private static func verifyDriveAutoUploadContract(in root: URL) throws {
        let proj = root.appendingPathComponent("DriveFixtureApp")
        let gradleDir = proj.appendingPathComponent("android/app")
        let apkOutDir = proj.appendingPathComponent("android/app/build/outputs/apk/release")
        let driveDir = root.appendingPathComponent("DriveSync")
        try FileManager.default.createDirectory(at: gradleDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: apkOutDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: driveDir, withIntermediateDirectories: true)

        try Data("""
        android {
            defaultConfig {
                versionCode 42
                versionName "2.4.0"
            }
        }
        """.utf8).write(to: gradleDir.appendingPathComponent("build.gradle"))

        let apkURL = apkOutDir.appendingPathComponent("app-release.apk")
        try Data("fixture-apk-binary".utf8).write(to: apkURL)

        let detected = DriveUploadPolicy.detectLatestArtifact(in: proj.appendingPathComponent("android/app/build/outputs/apk"), isBundle: false)
        try expect(detected?.resolvingSymlinksInPath().path == apkURL.resolvingSymlinksInPath().path, "Failed to detect generated APK")

        let metadata = try DriveUploadPolicy.prepareArtifact(fileURL: apkURL, projectPath: proj.path, appName: "DemoApp")
        try expect(metadata.version == "2.4.0(42)", "Unexpected parsed Android version: \(metadata.version)")
        try expect(metadata.sha256.count == 64, "Invalid SHA-256 hex length")
        try expect(metadata.uploadFilename == "DemoApp-v2.4.0(42)-\(metadata.shortChecksum).apk", "Unexpected upload filename: \(metadata.uploadFilename)")

        let multipart = try DriveUploadPolicy.buildMultipartBody(
            filename: metadata.uploadFilename,
            mimeType: "application/vnd.android.package-archive",
            folderID: "folder123",
            description: "SHA-256: \(metadata.sha256)",
            fileData: Data("abc".utf8),
            boundary: "b123"
        )
        let multipartText = String(decoding: multipart, as: UTF8.self)
        try expect(multipartText.contains("folder123") && multipartText.contains(metadata.uploadFilename), "Multipart body missing metadata")

        var uploadSettings = DriveUploadSettings()
        uploadSettings.autoUploadAfterBuild = true
        uploadSettings.destinationKind = .syncedFolder
        uploadSettings.folderPath = driveDir.path
        uploadSettings.includeChecksumFile = true

        final class MemoryTokenStore: DriveTokenStoring {
            var token: String?
            func loadToken() -> String? { token }
            func saveToken(_ token: String?) { self.token = token }
        }

        let service = DriveUploadService(tokenStore: MemoryTokenStore())
        var receipt: DriveUploadReceipt?
        var uploadError: Error?
        var finished = false
        service.upload(artifact: metadata, settings: uploadSettings) { result in
            switch result {
            case .success(let r): receipt = r
            case .failure(let e): uploadError = e
            }
            finished = true
        }
        let deadline = Date(timeIntervalSinceNow: 3.0)
        while !finished && Date() < deadline {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
        }
        try expect(finished && uploadError == nil && receipt?.artifactFilename == metadata.uploadFilename, "Synced Drive upload failed")
        try expect(FileManager.default.fileExists(atPath: driveDir.appendingPathComponent(metadata.uploadFilename).path), "Uploaded APK missing in Drive folder")
        let sidecar = try String(contentsOf: driveDir.appendingPathComponent(metadata.checksumFilename), encoding: .utf8)
        try expect(sidecar == metadata.checksumContent, "Checksum sidecar content mismatch")

        try MainActor.assumeIsolated {
            let tokenStore = MemoryTokenStore()
            let sc = SettingsController(driveTokenStore: tokenStore)
            sc.updateDriveUpload(uploadSettings)
            try expect(MainSettings.readFromStorage()?.driveUpload == uploadSettings, "Drive upload settings did not persist")
            sc.driveApiToken = "secret-oauth-token"
            sc.saveDriveApiToken()
            try expect(tokenStore.token == "secret-oauth-token", "Drive token store did not save token")
        }
        print("PASS: Drive auto-upload version/SHA-256 naming, synced folder copy, sidecar checksum, multipart API body, and settings persistence")
    }

    private static func verifyMainThreadResponsivenessContract() throws {
        final class BurstRunner: ToolRunning {
            func run(_ plan: ToolPlan, onOutput: @escaping (Data) -> Void, completion: @escaping (ToolRunResult) -> Void) {
                for i in 0..<40 {
                    onOutput(Data("line-\(i)\n".utf8))
                }
                completion(.init(exitCode: 0, cancelled: false, output: "done"))
            }
            func cancel() {}
        }

        try MainActor.assumeIsolated {
            let session = ToolSessionController(
                title: "Throttle Check",
                subtitle: "",
                scope: .standalone(
                    operations: { [.init(id: "noop", title: "Noop")] },
                    plan: { _, _ in .init(commands: [.init(executable: "echo", arguments: ["ok"], directory: NSHomeDirectory())]) }
                )
            )
            session.makeRunner = { BurstRunner() }
            session.reloadOperations()
            let deadline = Date(timeIntervalSinceNow: 2.0)
            while session.operations.isEmpty && Date() < deadline {
                RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.02))
            }
            try expect(!session.operations.isEmpty, "Session operations did not load")
            session.runOperation()
            try expect(session.consoleText.contains("line-0") && session.consoleText.contains("line-39"), "Streaming flush dropped final console lines")

            let sc = SettingsController()
            try expect(sc.isLoadingLocations, "SettingsController.reloadLocations should run asynchronously")
            let scDeadline = Date(timeIntervalSinceNow: 3.0)
            while sc.isLoadingLocations && Date() < scDeadline {
                RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
            }
            try expect(!sc.isLoadingLocations, "Async SettingsController location scan did not finish")
        }
        print("PASS: Streaming console throttling/flush and async Settings location scan")
    }

    private static func verifyActions(in menu: NSMenu, target: ProjectListMenuController) throws {
        for item in menu.items {
            if item.submenu == nil, item.isEnabled, let action = item.action {
                try expect((item.target as AnyObject?) === target, "Wrong action target for \(item.title)")
                try expect(target.responds(to: action), "Unimplemented selector for \(item.title)")
            }
            if let submenu = item.submenu { try verifyActions(in: submenu, target: target) }
        }
    }
}
