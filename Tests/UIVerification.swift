import Cocoa
import SwiftUI

/// Runs real SwiftUI views and controllers against temporary data; never drives other apps.
@MainActor
enum UIVerification {
    static func run(issue: String, output: URL) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rngui-ui-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        var projects: [ProjectInfo] = []
        for name in ["Beta", "Alpha"] {
            let folder = root.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data("{\"name\":\"\(name)\",\"dependencies\":{\"react-native\":\"0.75.0\"},\"scripts\":{\"start\":\"printf fixture\"}}".utf8)
                .write(to: folder.appendingPathComponent("package.json"))
            projects.append(ProjectInfo(id: name.lowercased(), path: folder.path))
        }
        let manager = ProjectInfoManager.shared
        manager.append(contentsOf: projects)
        let libraryController = ProjectLibraryController()
        libraryController.onOpenProject = { project, tab in
            ToolsOutlineWC.show(project: project, selectingTab: tab)
        }
        let host = NSHostingController(rootView: ProjectLibraryView(controller: libraryController))
        let window = NSWindow(contentViewController: host)
        window.setContentSize(NSSize(width: 480, height: 520))
        window.makeKeyAndOrderFront(nil)
        _ = host.view
        if ["89", "91", "92", "66", "94", "93", "95", "96", "98", "97", "99", "100"].contains(issue) {
            try FeatureUIVerification.run(issue: issue, project: projects[0], root: root, output: output)
            return
        }
        if issue == "67" {
            let status = ProjectListStatusBarMenuController(projectInfos: projects)
            if Bundle.main.bundlePath.hasSuffix(".app") {
                precondition(status.statusBarItem.button?.image?.isTemplate == true)
                precondition(status.statusBarItem.button?.image?.size == NSSize(width: 18, height: 18))
            }
            status.searchView.onSearch?("Alpha")
            precondition(status.projectInfos.map(\.id) == ["alpha"])
            precondition(manager.get(type: .list).count == 2)
            precondition(status.statusBarMenu.items.filter { $0.submenu != nil }.map(\.title) == ["Alpha"])
            status.searchView.onSearch?("no matches")
            precondition(status.statusBarMenu.items.contains { $0.title == "No matching projects" })
            status.searchView.onSearch?("")
            precondition(status.projectInfos.count == 2 && ProjectInfo.readArrayFromStorage()?.count == 2)
            status.searchView.searchField.stringValue = "Alpha"
            status.searchView.onSearch?("Alpha")
            try snapshotReport(title: "Status menu search — #67", lines: ["Query: Alpha", "Visible project: " + status.projectInfos[0].name!, "PASS: main list and saved registrations remain unchanged", "PASS: no-match message and clearing search"], to: output)
            NSStatusBar.system.removeStatusItem(status.statusBarItem)
            return
        } else if issue == "101" {
            libraryController.setSearchQuery("Alpha")
            libraryController.sort(by: .name)
            precondition(libraryController.items.map(\.id) == ["alpha"])
            precondition(ProjectInfo.readArrayFromStorage()?.count == 2)
            libraryController.clearSearch()
            precondition(libraryController.items.map(\.id) == ["alpha", "beta"])
        } else if issue == "104" {
            let actionsController = CustomActionsController()
            actionsController.projectInfo = projects[0]
            actionsController.beginAdd()
            actionsController.editorName = "Quoted command"
            actionsController.editorScript = "printf \"hello\\n\""
            let command = projects[0].terminalCommand(.custom(actionsController.editorScript))
            let result = try fixtureShell(command)
            precondition(result == "hello\n")
            var error: NSDictionary?
            precondition(NSAppleScript(source: terminalAppleScriptSource(command: command))!.compileAndReturnError(&error))
            let editor = NSHostingController(rootView: CustomActionEditorSheet(controller: actionsController))
            let editorWindow = NSWindow(contentViewController: editor)
            editorWindow.makeKeyAndOrderFront(nil)
            try snapshot(editor.view, to: output)
            print("PASS: custom command executed and Terminal AppleScript compiled; screenshot \(output.path)")
            return
        } else if issue == "87" {
            let sc = SettingsController()
            let host = NSHostingController(rootView: SettingsView(controller: sc))
            _ = host.view
            let editor = PathVersion(path: "/Fixture/Editor.app", version: "1", bundleId: .vscode)
            let xcode = PathVersion(path: "/Fixture/Xcode.app", version: "16", bundleId: .xcode)
            let android = PathVersion(path: "/Fixture/Android Studio.app", version: "2025", bundleId: .androidStudio)
            sc.setInstalledTools(codeEditors: [editor], xcodeVersions: [xcode], androidStudios: [android])
            sc.selectCodeEditor(path: editor.path)
            sc.setInstalledTools(codeEditors: [])
            sc.selectXcode(path: xcode.path)
            sc.selectAndroidStudio(path: android.path)
            let saved = MainSettings.readFromStorage()!
            precondition(saved.defaultCodeEditor?.path == editor.path)
            precondition(saved.defaultXcodePath?.path == xcode.path && sc.selectedXcodePath == xcode.path)
            precondition(saved.defaultAndroidStudio?.path == android.path && sc.selectedAndroidStudioPath == android.path)
            sc.setInstalledTools(xcodeVersions: [])
            sc.selectXcode(path: "")
            precondition(MainSettings.readFromStorage()?.defaultXcodePath?.path == xcode.path)
            sc.setInstalledTools(xcodeVersions: [xcode])
            sc.selectedTab = .locations
            let settingsWindow = NSWindow(contentViewController: host)
            settingsWindow.setContentSize(NSSize(width: 560, height: 440))
            settingsWindow.makeKeyAndOrderFront(nil)
            try snapshot(host.view, to: output)
            print("PASS: settings select and persist each tool independently; empty selection is safe; screenshot \(output.path)")
            return
        } else if issue == "88" {
            var paths: [String] = []
            let menuController = ProjectListMenuController(trashFolder: { paths.append($0) })
            let menu = menuController.createMenuFrom(projectInfos: projects, row: 0)
            let android = menu.items.first { $0.title == "Clean" }!.submenu!.items.first { $0.title == "Clean Android" }!.submenu!
            let appBuild = android.items.first { $0.title == "app/build" }!
            precondition(appBuild.action == #selector(ProjectListMenuController.cleanAndroidAppBuildFolder(_:)))
            precondition((appBuild.target as? ProjectListMenuController) === menuController)
            _ = menuController.perform(appBuild.action!, with: appBuild)
            precondition(paths == [projects[0].path + "/android/app/build"])
            menuController.cleanAndroidBuildFolder(NSMenuItem())
            precondition(paths.last == projects[0].path + "/android/build")
            try snapshotReport(title: "Android cleanup routing — #88", lines: [
                "PASS: app/build menu -> cleanAndroidAppBuildFolder",
                "Target: " + paths[0],
                "PASS: build menu remains distinct",
                "Target: " + paths[1],
                "Trash adapter replaced by a recording spy. No folders deleted."
            ], to: output)
            print("PASS: actual menu selectors dispatch distinct Android cleanup targets; screenshot \(output.path)")
            return
        } else if issue == "102" {
            for name in ["Gamma", "Delta", "Epsilon"] {
                try FileManager.default.createDirectory(at: root.appendingPathComponent(name), withIntermediateDirectories: true)
                try Data("{\"name\":\"\(name)\",\"dependencies\":{\"react-native\":\"0.75.0\"}}".utf8)
                    .write(to: root.appendingPathComponent(name).appendingPathComponent("package.json"))
            }
            let gamma = ProjectInfo(id: "gamma", path: root.appendingPathComponent("Gamma").path)
            gamma.name = "Gamma"
            let delta = ProjectInfo(id: "delta", path: root.appendingPathComponent("Delta").path)
            delta.name = "Delta"
            var prompts = 0
            precondition(libraryController.importProjects([gamma, delta, gamma], at: 0, confirmDuplicate: { _ in prompts += 1; return false }))
            precondition(prompts == 0 && manager.get(type: .all).map(\.id) == ["gamma", "delta", "beta", "alpha"])
            let duplicate = ProjectInfo(id: "duplicate", path: projects[0].path)
            let epsilon = ProjectInfo(id: "epsilon", path: root.appendingPathComponent("Epsilon").path)
            epsilon.name = "Epsilon"
            precondition(libraryController.importProjects([duplicate, epsilon], at: 0, confirmDuplicate: { _ in
                prompts += 1
                precondition(manager.get(type: .all).count == 4, "Mutated before duplicate validation finished")
                return false
            }))
            precondition(prompts == 1 && manager.get(type: .all).first?.id == "epsilon")
            precondition(libraryController.importProjects([duplicate], at: 0, confirmDuplicate: { _ in true }))
            precondition(manager.get(type: .all).filter { $0.path == duplicate.path }.count == 2)
            precondition(ProjectInfo.readArrayFromStorage()?.count == 6)
            print("PASS: fresh batch, repeated input, cancel/accept existing duplicate, and atomic persistence")
        } else if issue == "103" {
            projects[0].appendCustomScript(try .validated(name: "Beta action", script: "printf beta"))
            projects[1].appendCustomScript(try .validated(name: "Alpha action", script: "printf alpha"))
            libraryController.openProject(id: libraryController.items[0].id)
            let beta = NSWindowController.getAllControllers().compactMap { $0 as? ToolsOutlineWC }.first!
            precondition(beta.projectInfo?.id == "beta")
            libraryController.setSearchQuery("Alpha")
            libraryController.openProject(id: libraryController.items[0].id)
            let windows = NSWindowController.getAllControllers().compactMap { $0 as? ToolsOutlineWC }
            precondition(windows.count == 2)
            let alpha = windows.first { $0.projectInfo?.id == "alpha" }!
            let alphaProject = manager.project(withID: "alpha")!
            libraryController.openProject(id: alphaProject.id, selectingTab: 12)
            precondition(alpha.workspaceController?.projectInfo.id == "alpha" && alpha.workspaceController?.selectedTab == .customActions)
            precondition(alpha.workspaceController?.customActionsController.scripts.first?.name == "Alpha action")
            precondition(beta.workspaceController?.selectedTab == .projectInfo)
            let status = ProjectListStatusBarMenuController(projectInfos: manager.get(type: .menu))
            status.projectListMenu(didSelectOpenMenuItem: NSMenuItem(), at: 0)
            precondition(NSWindowController.getAllControllers().compactMap { $0 as? ToolsOutlineWC }.count == 2)
            NSStatusBar.system.removeStatusItem(status.statusBarItem)
            libraryController.clearSearch()
            libraryController.sort(by: .name)
            libraryController.openProject(id: libraryController.items[1].id)
            precondition(ToolsOutlineWC.show(project: projects[0]) === beta)
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2))
            try snapshot(alpha.contentViewController!.view, to: output)
            print("PASS: filtered row collision creates distinct windows; status/menu/sort reuse stable IDs; screenshot \(output.path)")
            return
        } else if issue == "105" {
            var commands: [String] = []
            let menuController = ProjectListMenuController(runTerminal: { path, command in
                precondition(path == projects[0].path)
                commands.append(command)
            })
            let menu = menuController.createMenuFrom(projectInfos: projects, row: 0)
            let npm = menu.items.first { $0.title == "NPM" }!.submenu!
            let reset = npm.items.first { $0.action == #selector(ProjectListMenuController.npmStartResetCache(_:)) }!
            _ = menuController.perform(reset.action!, with: reset)
            precondition(commands.count == 1)
            let result = try fixtureShell("npm() { printf '%s\\n' \"$@\"; }; " + commands[0])
            precondition(result == "start\n--\n--reset-cache\n")
            try snapshotReport(title: "NPM reset-cache menu — #105", lines: [
                "PASS: NPM / " + reset.title,
                "Command: " + commands[0],
                "Captured npm arguments: " + result.replacingOccurrences(of: "\n", with: " | "),
                "Terminal adapter recorded the action. Metro was not started."
            ], to: output)
            print("PASS: actual reset-cache menu invokes npm with start -- --reset-cache; screenshot \(output.path)")
            return
        } else if issue == "106" {
            let external = root.appendingPathComponent("Beta-other/task's script.sh")
            try FileManager.default.createDirectory(at: external.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("#!/bin/sh\nprintf external".utf8).write(to: external)
            let actionsController = CustomActionsController()
            actionsController.projectInfo = projects[0]
            actionsController.beginAdd()
            actionsController.editorName = "External sibling script"
            actionsController.editorScript = projects[0].customScriptPath(for: external.path)
            precondition(actionsController.editorScript == external.path)
            precondition(actionsController.saveEditor())
            let action = projects[0].customMenuScripts!.first!
            precondition(action.isFileScript)
            precondition(ProjectInfo.readArrayFromStorage()?.first?.customMenuScripts?.first?.script == external.path)
            let command = projects[0].terminalCommand(.customFile(action.script))
            precondition(command.hasSuffix(shellQuoted(external.path)))
            actionsController.beginEdit(id: action.id)
            let editor = NSHostingController(rootView: CustomActionEditorSheet(controller: actionsController))
            let editorWindow = NSWindow(contentViewController: editor)
            editorWindow.makeKeyAndOrderFront(nil)
            try snapshot(editor.view, to: output)
            print("PASS: sibling script retains its absolute path through editor, persistence, and command construction; screenshot \(output.path)")
            return
        } else if issue == "108" {
            let parsed = readPackageJSON(atPath: projects[0].path)
            precondition(parsed.name == "Beta" && parsed.version == "0.75.0" && parsed.scriptsArray?.count == 1)
            try snapshotReport(title: "Package manifest verification — #108", lines: [
                "PASS: valid package.json parsed successfully",
                "Name: " + (parsed.name ?? "missing"),
                "React Native: " + (parsed.version ?? "missing"),
                "Scripts: " + (parsed.scriptsArray?.map(\.name).joined(separator: ", ") ?? "missing"),
                "Runner checks captured stdout/stderr for the legacy false diagnostic."
            ], to: output)
            print("PASS: valid manifest metadata rendered; stdout/stderr captured by runner; screenshot \(output.path)")
            return
        } else if issue == "90" {
            let dc = SystemDiagnosticsController()
            let first = ControlledDiagnosticsScanner()
            let second = ControlledDiagnosticsScanner()
            var scanners: [SystemDiagnosticsScanning] = [first, second]
            dc.makeScanner = { scanners.removeFirst() }
            var copied = ""
            dc.writeReportToPasteboard = { copied = $0 }
            let host = NSHostingController(rootView: SystemInfoSwiftUIView(controller: dc))
            _ = host.view
            precondition(!dc.canCopy)
            dc.refreshDiagnostics()
            precondition(dc.isScanning && !dc.canCopy)
            dc.refreshDiagnostics()
            precondition(first.cancellations == 1)
            let fixture = SystemDiagnosticsReport(results: [
                .init(title: "macOS", status: .available, detail: "macOS fixture"),
                .init(title: "CPU architecture", status: .available, detail: "Apple Silicon (arm64)"),
                .init(title: "Node.js", status: .available, detail: "v22.11.0"),
                .init(title: "npm", status: .available, detail: "10.9.0"),
                .init(title: "Yarn", status: .missing, detail: "yarn not found. Install it or add its directory to PATH, then refresh."),
                .init(title: "Watchman", status: .available, detail: "2026.11.01"),
                .init(title: "Watchman service", status: .failed, detail: "Service is not running. Diagnostics does not start it."),
                .init(title: "Command-line tools", status: .available, detail: "/Applications/Xcode.app/Contents/Developer"),
                .init(title: "Xcode", status: .available, detail: "Xcode fixture"),
                .init(title: "iOS / platform SDKs", status: .available, detail: "iOS fixture SDK"),
                .init(title: "CocoaPods", status: .available, detail: "1.16.2"),
                .init(title: "Java / JDK", status: .available, detail: "OpenJDK 17 fixture"),
                .init(title: "Android SDK / ANDROID_HOME", status: .available, detail: "~/Library/Android/sdk\nPlatforms: android-35\nBuild tools: 35.0.0")
            ])
            first.finish(SystemDiagnosticsReport(results: []))
            precondition(dc.isScanning, "Stale completion replaced active scan")
            second.finish(fixture)
            precondition(dc.reportText == fixture.text && dc.canCopy && !dc.isScanning)
            dc.copyDiagnostics()
            precondition(copied == fixture.text)
            let systemWindow = NSWindow(contentViewController: host)
            systemWindow.setContentSize(NSSize(width: 760, height: 900))
            systemWindow.makeKeyAndOrderFront(nil)
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2))
            precondition(!host.view.hasAmbiguousLayout)
            try snapshot(host.view, to: output)
            systemWindow.setContentSize(NSSize(width: 450, height: 500))
            host.view.layoutSubtreeIfNeeded()
            precondition(!host.view.hasAmbiguousLayout)
            let third = ControlledDiagnosticsScanner()
            dc.makeScanner = { third }
            dc.refreshDiagnostics()
            dc.cancelActiveScan()
            precondition(third.cancellations == 1 && !dc.isScanning)
            third.finish(SystemDiagnosticsReport(results: []))
            precondition(dc.reportText == fixture.text, "Hidden screen accepted cancelled output")
            if let home = ProcessInfo.processInfo.environment["RNGUI_LIVE_DIAGNOSTICS_HOME"] {
                _ = try SystemDiagnosticsTests.liveScan(home: home)
            }
            print("PASS: System Info SwiftUI, Refresh/Copy actions, scan state, stale callback, and resizing; screenshot \(output.path)")
            return
        } else if issue == "137" {
            final class NoopMonitor: AdbDeviceMonitoring {
                var onSnapshot: ((AdbMonitorSnapshot) -> Void)?
                func start() {}
                func stop() {}
                func refreshNow() {}
            }
            final class NoopPairing: AdbWirelessPairingServing {
                var onDiscoveredEndpoint: ((String, Int) -> Void)?
                var onError: ((String) -> Void)?
                func startBrowsing(serviceName: String) {}
                func stop() {}
            }
            let adbController = AdbStatusBarController(monitor: NoopMonitor(), pairingService: NoopPairing(), installStatusItem: false)
            adbController.setDevicesForPreview(
                [
                    AdbDevice(serial: "R5CT12345AB", model: "Pixel 8", state: "device", transport: .usb),
                    AdbDevice(serial: "192.168.1.42:5555", model: "Galaxy S24", state: "device", transport: .wifi),
                    AdbDevice(serial: "emulator-5554", model: "sdk_gphone64_arm64", state: "device", transport: .emulator),
                    AdbDevice(serial: "FA89A1234567", model: "OnePlus 12", state: "unauthorized", transport: .usb)
                ],
                adbAvailable: true,
                banner: "Connected: Galaxy S24"
            )
            adbController.isWirelessConnectExpanded = true
            adbController.setWirelessMode(.pairQR)
            let popoverHost = NSHostingController(rootView: AdbStatusPopoverView(controller: adbController))
            let popoverWindow = NSWindow(contentViewController: popoverHost)
            popoverWindow.setContentSize(NSSize(width: 400, height: 500))
            popoverWindow.makeKeyAndOrderFront(nil)
            try snapshot(popoverHost.view, to: output)
            popoverWindow.close()
            print("PASS: ADB status bar popover renders USB/Wi-Fi/Emulator/Unauthorized devices; screenshot \(output.path)")
            return
        } else if issue == "138" {
            final class NoopMonitor: AdbDeviceMonitoring {
                var onSnapshot: ((AdbMonitorSnapshot) -> Void)?
                func start() {}
                func stop() {}
                func refreshNow() {}
            }
            final class NoopPairing: AdbWirelessPairingServing {
                var onDiscoveredEndpoint: ((String, Int) -> Void)?
                var onError: ((String) -> Void)?
                func startBrowsing(serviceName: String) {}
                func stop() {}
            }
            let adbController = AdbStatusBarController(monitor: NoopMonitor(), pairingService: NoopPairing(), installStatusItem: false)
            adbController.setDevicesForPreview(
                [
                    AdbDevice(serial: "R5CT12345AB", model: "Pixel 8", state: "device", transport: .usb),
                    AdbDevice(serial: "192.168.1.42:5555", model: "Galaxy S24", state: "device", transport: .wifi),
                    AdbDevice(serial: "emulator-5554", model: "sdk_gphone64_arm64", state: "device", transport: .emulator)
                ],
                adbAvailable: true
            )
            adbController.selectScrcpyPreset(id: "high-quality")
            adbController.isCustomPresetEditorVisible = true
            let popoverHost = NSHostingController(rootView: AdbStatusPopoverView(controller: adbController))
            let popoverWindow = NSWindow(contentViewController: popoverHost)
            popoverWindow.setContentSize(NSSize(width: 400, height: 470))
            popoverWindow.makeKeyAndOrderFront(nil)
            try snapshot(popoverHost.view, to: output)
            popoverWindow.close()
            print("PASS: Scrcpy preset selector and device mirror buttons rendered; screenshot \(output.path)")
        } else if issue == "139" {
            let installController = InstallApkController()
            installController.setPreviewState(
                devices: [AdbDevice(serial: "R5CT12345AB", model: "Pixel 8", state: "device")],
                packages: [
                    InstalledPackage(packageName: "com.reactnative.demo", apkPath: "/data/app/com.reactnative.demo/base.apk"),
                    InstalledPackage(packageName: "com.example.shopapp", apkPath: "/data/app/com.example.shopapp/base.apk")
                ],
                apkPath: "/Users/developer/Builds/app-release.apk"
            )
            let installHost = NSHostingController(rootView: InstallApkView(controller: installController))
            let installWindow = NSWindow(contentViewController: installHost)
            installWindow.setContentSize(NSSize(width: 620, height: 560))
            installWindow.makeKeyAndOrderFront(nil)
            try snapshot(installHost.view, to: output)
            installWindow.close()
            print("PASS: Install APK section renders drop zone, package list, export & uninstall actions; screenshot \(output.path)")
        } else if issue == "140" {
            let sc = SettingsController()
            var drive = DriveUploadSettings()
            drive.autoUploadAfterBuild = true
            drive.destinationKind = .syncedFolder
            drive.folderPath = "/Users/developer/Google Drive/My Drive/RnBuilds"
            drive.includeChecksumFile = true
            sc.updateDriveUpload(drive)
            sc.selectedTab = .drive
            let settingsHost = NSHostingController(rootView: SettingsView(controller: sc))
            let settingsWindow = NSWindow(contentViewController: settingsHost)
            settingsWindow.setContentSize(NSSize(width: 560, height: 420))
            settingsWindow.makeKeyAndOrderFront(nil)
            try snapshot(settingsHost.view, to: output)
            settingsWindow.close()
            print("PASS: Settings Drive upload tab renders folder/checksum/auto-upload options; screenshot \(output.path)")
            return
        } else {
            fatalError("Unsupported UI verification issue \(issue)")
        }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2))
        try snapshot(host.view, to: output)
        print("PASS: SwiftUI verification #\(issue); screenshot \(output.path)")
        window.close()
    }

    static func snapshotReport(title: String, lines: [String], to output: URL) throws {
        let text = NSTextView(frame: NSRect(x: 0, y: 0, width: 1000, height: 320))
        text.font = .monospacedSystemFont(ofSize: 14, weight: .regular)
        text.textContainerInset = NSSize(width: 20, height: 20)
        text.string = title + "\n\n" + lines.joined(separator: "\n\n")
        text.textColor = .labelColor
        text.backgroundColor = .textBackgroundColor
        let reportWindow = NSWindow(contentRect: text.frame, styleMask: [.titled], backing: .buffered, defer: false)
        reportWindow.contentView = text
        reportWindow.makeKeyAndOrderFront(nil)
        try snapshot(text, to: output)
    }

    static func snapshot(_ view: NSView, to output: URL) throws {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.15))
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            throw CocoaError(.fileWriteUnknown)
        }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        guard let data = bitmap.representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: output)
    }
}

/// Executes only explicit, test-owned shell snippets in temporary fixtures.
func fixtureShell(_ command: String) throws -> String {
    let process = Process()
    let pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: "/bin/sh")
    process.arguments = ["-c", command]
    process.standardOutput = pipe
    process.standardError = pipe
    try process.run()
    let output = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { throw CocoaError(.executableRuntimeMismatch) }
    return String(decoding: output, as: UTF8.self)
}
