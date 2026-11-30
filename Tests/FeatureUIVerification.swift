import Cocoa
import SwiftUI

@MainActor
enum FeatureUIVerification {
    static func wait(_ timeout: TimeInterval = 5, _ predicate: () -> Bool) {
        let end = Date(timeIntervalSinceNow: timeout)
        while !predicate() && Date() < end { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.02)) }
        precondition(predicate(), "UI operation did not complete")
    }
    static func run(issue: String, project: ProjectInfo, root: URL, output: URL) throws {
        if issue == "89" {
            let folder = URL(fileURLWithPath: project.path)
            try Data(#"{"name":"Fixture","version":"1.2.3","private":true,"dependencies":{"react-native":"0.75.0","react":"18.3"},"devDependencies":{"jest":"29"}}"#.utf8).write(to: folder.appendingPathComponent("package.json"))
            let android = folder.appendingPathComponent("android/app")
            try FileManager.default.createDirectory(at: android, withIntermediateDirectories: true)
            try Data("applicationId = \"com.fixture.app\"".utf8).write(to: android.appendingPathComponent("build.gradle.kts"))
            let ios = folder.appendingPathComponent("ios/Fixture.xcodeproj")
            try FileManager.default.createDirectory(at: ios, withIntermediateDirectories: true)
            try Data("PRODUCT_BUNDLE_IDENTIFIER = com.fixture.ios;".utf8).write(to: ios.appendingPathComponent("project.pbxproj"))
            let metadata = try ProjectMetadata.read(path: project.path, home: root.path)
            precondition(metadata.summary.contains("com.fixture.app") && metadata.summary.contains("com.fixture.ios") && metadata.summary.contains("~/Beta"))
            precondition(metadata.filtered("jest").count == 1 && metadata.filtered("no-match").isEmpty)
            let ic = ProjectInfoController()
            ic.projectInfo = project
            let host = NSHostingController(rootView: ProjectInfoSwiftUIView(controller: ic))
            _ = host.view
            wait { ic.statusText.contains("3 dependencies") }
            ic.searchQuery = "react-native"
            precondition(ic.filteredDependencies.count == 1)
            var actions: [ProjectShortcut] = []
            ic.performShortcut = { action, selected in precondition(selected.id == project.id); actions.append(action) }
            for action in ProjectShortcut.allCases where action != .refresh { ic.triggerShortcut(action) }
            precondition(actions.count == 5)
            let window = NSWindow(contentViewController: host); window.setContentSize(NSSize(width: 800, height: 650)); window.makeKeyAndOrderFront(nil)
            try UIVerification.snapshot(host.view, to: output)
            print("PASS: Project Info metadata, native identifiers, search and five shortcuts")
        } else if issue == "91" {
            try ToolRunnerTests.run(root: root)
            let sc = ToolKind.npm.makeController()
            sc.projectInfo = project
            let runner = RecordingToolRunner(); sc.makeRunner = { runner }
            let host = NSHostingController(rootView: ToolConsoleSwiftUIView(controller: sc))
            _ = host.view; wait { sc.canRun }
            sc.selectOperation("add"); sc.setValue("@fixture/pkg@^1", for: "package"); sc.setValue("true", for: "dev")
            sc.runOperation()
            precondition(runner.plans.last?.commands[0].arguments == ["install", "@fixture/pkg@^1", "--save-dev"])
            precondition(runner.plans.last?.commands[0].directory == project.path && sc.consoleText.contains("fixture output"))
            sc.cancel(); wait { sc.statusText == "Cancelled" }
            sc.selectOperation("run"); sc.setValue("start", for: "script"); sc.setValue(#"["--port","9000"]"#, for: "arguments")
            sc.runOperation(); precondition(runner.plans.last?.commands[0].arguments == ["run", "start", "--", "--port", "9000"]); runner.finish(); wait { sc.canRun }
            for op in ["install", "outdated", "audit", "audit-fix", "cache-clean", "cache-verify"] {
                let plan = try PackageToolPolicy.plan(operation: op, values: ["ci":"true","legacy":"true"], project: project)
                precondition(plan.commands[0].executable == "npm")
            }
            let window = NSWindow(contentViewController: host); window.setContentSize(NSSize(width: 800, height: 650)); window.makeKeyAndOrderFront(nil)
            try UIVerification.snapshot(host.view, to: output)
            print("PASS: NPM add/dev, script arguments, cancellation, console and all operation plans")
        } else if issue == "92" {
            let classic = try PackageToolPolicy.yarnPlan(operation: "install", values: ["frozen":"true"], project: project, major: 1)
            let modern = try PackageToolPolicy.yarnPlan(operation: "install", values: ["frozen":"true"], project: project, major: 4)
            precondition(classic.commands[0].arguments == ["install", "--frozen-lockfile"] && modern.commands[0].arguments == ["install", "--immutable"])
            precondition(PackageToolPolicy.yarnMajor("4.6.0\n") == 4 && PackageToolPolicy.yarnMajor("not installed") == nil)
            let sc = ToolKind.yarn.makeController()
            sc.projectInfo = project; let runner = RecordingToolRunner(); sc.makeRunner = { runner }
            let host = NSHostingController(rootView: ToolConsoleSwiftUIView(controller: sc))
            _ = host.view; wait { sc.canRun }
            sc.runOperation(); precondition(runner.plans.last?.commands[0].arguments == ["--version"])
            runner.finish(output: "4.6.0"); wait { sc.statusText.contains("Modern") }
            sc.selectOperation("upgrade"); sc.setValue("react-native@latest", for: "package"); sc.runOperation()
            precondition(runner.plans.last?.commands[0].arguments == ["up", "react-native@latest"])
            sc.cancel(); wait { sc.canRun }
            sc.selectOperation("install"); sc.setValue("true", for: "frozen"); sc.runOperation()
            precondition(runner.plans.last?.commands[0].arguments == ["install", "--immutable"]); runner.finish()
            wait { sc.canRun }
            let window = NSWindow(contentViewController: host); window.setContentSize(NSSize(width: 800, height: 650)); window.makeKeyAndOrderFront(nil)
            try UIVerification.snapshot(host.view, to: output)
            print("PASS: Yarn version detection, Classic/Modern lock flags, upgrade and cancellation")
        } else if issue == "66" {
            let service = FixtureLoginService()
            let sc = SettingsController(loginService: service)
            let host = NSHostingController(rootView: SettingsView(controller: sc))
            _ = host.view; wait { !sc.isLoginBusy }
            precondition(!sc.isLoginEnabled)
            sc.setLoginEnabled(true); wait { !sc.isLoginBusy }
            precondition(service.changes == [true] && sc.isLoginEnabled)
            service.state = .approvalRequired; sc.refreshLoginState(enabled: nil); wait { !sc.isLoginBusy }
            precondition(sc.isLoginApprovalRequired && sc.loginMessage.contains("Approval"))
            service.failure = true; sc.setLoginEnabled(false); wait { !sc.isLoginBusy }
            precondition(sc.loginMessage.contains("Unable to change"))
            service.failure = false; sc.setLoginEnabled(false); wait { !sc.isLoginBusy }
            precondition(!sc.isLoginEnabled)
            sc.selectedTab = .general
            let window = NSWindow(contentViewController: host); window.setContentSize(NSSize(width: 560, height: 440)); window.makeKeyAndOrderFront(nil)
            try UIVerification.snapshot(host.view, to: output)
            print("PASS: login-item enable/disable, approval-required and error states; no real registration changed")
        } else if issue == "94" {
            try ToolRunnerTests.run(root: root)
            let listing = "List of devices attached\nserial1 device model:Pixel_8 transport_id:1\nserial2 unauthorized model:Other\n"
            let devices = AdbToolPolicy.devices(listing); precondition(devices.count == 2 && devices[0].model == "Pixel 8")
            let values = ["device":devices[0].label, "port":"8081", "package":"com.fixture.app", "level":"I", "tag":"ReactNative"]
            let reverse = try AdbToolPolicy.plan(operation: "reverse", values: values, project: project, devices: devices)
            precondition(reverse.commands[0].arguments == ["-s", "serial1", "reverse", "tcp:8081", "tcp:8081"])
            let logs = try AdbToolPolicy.plan(operation: "logcat", values: values, project: project, devices: devices)
            let stream = try logs.next!("1234\n")
            precondition(stream.commands[0].arguments.contains("--pid") && stream.commands[0].arguments.contains("1234"))
            do { _ = try AdbToolPolicy.selected(["device":devices[1].label], devices: devices); preconditionFailure("Unauthorized device accepted") } catch {}
            let sc = ToolKind.adb.makeController()
            sc.projectInfo = project; let runner = RecordingToolRunner(); sc.makeRunner = { runner }
            let host = NSHostingController(rootView: ToolConsoleSwiftUIView(controller: sc)); _ = host.view
            wait { sc.canRun }; sc.runOperation(); runner.finish(output: listing)
            wait { sc.resultRows.count == 2 && sc.canRun }
            sc.selectOperation("dev-menu"); sc.runOperation()
            precondition(runner.plans.last?.commands[0].arguments == ["-s", "serial1", "shell", "input", "keyevent", "82"])
            runner.finish(); wait { sc.canRun }
            let window = NSWindow(contentViewController: host); window.setContentSize(NSSize(width: 800, height: 700)); window.makeKeyAndOrderFront(nil)
            try UIVerification.snapshot(host.view, to: output)
            print("PASS: device parsing/table, online selection, reverse, dev menu and package-PID Logcat")
        } else if issue == "93" {
            let folder = URL(fileURLWithPath: project.path)
            try FileManager.default.createDirectory(at: folder.appendingPathComponent("ios/Fixture.xcworkspace"), withIntermediateDirectories: true)
            let android = try BuildToolPolicy.plan(operation: "android-debug", values: ["flavor":"demo"], project: project)
            precondition(android.commands[0].arguments == ["assembleDemoDebug"] && android.commands[0].directory.hasSuffix("/android"))
            let simulator = try BuildToolPolicy.plan(operation: "ios-simulator", values: ["container":folder.path + "/ios/Fixture.xcworkspace", "scheme":"Fixture", "output":folder.path + "/build/ios"], project: project)
            precondition(simulator.commands[0].arguments.contains("CODE_SIGNING_ALLOWED=NO") && simulator.commands[0].arguments.contains("generic/platform=iOS Simulator"))
            let export = try BuildToolPolicy.plan(operation: "ios-export", values: ["archive":folder.path + "/Archive.xcarchive", "plist":folder.path + "/Export.plist", "output":folder.path + "/ipa"], project: project)
            precondition(export.commands[0].arguments.contains("-exportOptionsPlist"))
            let sc = ToolKind.build.makeController()
            sc.projectInfo = project; let runner = RecordingToolRunner(); sc.makeRunner = { runner }
            var revealed = ""; sc.openOutputDirectory = { revealed = $0; return true }
            let host = NSHostingController(rootView: ToolConsoleSwiftUIView(controller: sc))
            _ = host.view; wait { sc.canRun }
            sc.selectOperation("android-release"); sc.setValue("true", for: "reveal"); sc.runOperation()
            precondition(runner.plans.last?.commands[0].arguments == ["assembleRelease"]); runner.finish(output: "BUILD SUCCESSFUL")
            wait { revealed.hasSuffix("/android/app/build/outputs/apk") }
            let window = NSWindow(contentViewController: host); window.setContentSize(NSSize(width: 800, height: 650)); window.makeKeyAndOrderFront(nil)
            try UIVerification.snapshot(host.view, to: output)
            print("PASS: Android flavors, iOS simulator/export arguments, build console and output-folder route")
        } else if issue == "95" {
            let sc = ToolKind.scrcpy.makeController()
            sc.projectInfo = project; let runner = RecordingToolRunner(); sc.makeRunner = { runner }
            let host = NSHostingController(rootView: ToolConsoleSwiftUIView(controller: sc)); _ = host.view
            wait { sc.canRun }; sc.selectOperation("devices"); sc.runOperation()
            runner.finish(output: "List of devices attached\nserial1 device model:Pixel_8\n"); wait { sc.resultRows.count == 1 && sc.canRun }
            sc.selectOperation("start")
            precondition(sc.runButtonTitle == "Start Mirroring" && sc.cancelButtonTitle == "Stop Mirroring")
            sc.setValue("true", for: "awake"); sc.setValue(root.path + "/recording.mp4", for: "record")
            sc.runOperation()
            let args = runner.plans.last!.commands[0].arguments
            precondition(args.contains("--serial") && args.contains("--stay-awake") && args.contains("--video-bit-rate") && args.contains(root.path + "/recording.mp4"))
            sc.cancel(); wait { runner.cancelled && sc.canRun }
            let window = NSWindow(contentViewController: host); window.setContentSize(NSSize(width: 800, height: 800)); window.makeKeyAndOrderFront(nil)
            try UIVerification.snapshot(host.view, to: output)
            window.setContentSize(NSSize(width: 500, height: 500)); host.view.layoutSubtreeIfNeeded()
            precondition(!host.view.hasAmbiguousLayout)
            print("PASS: Scrcpy device selection, supported launch flags, recording, stop and compact form layout")
        } else if issue == "98" {
            try KeytoolVerification.run(project: project, root: root)
            let sc = ToolKind.keytool.makeController()
            sc.projectInfo = project; let runner = RecordingToolRunner(); sc.makeRunner = { runner }
            let host = NSHostingController(rootView: ToolConsoleSwiftUIView(controller: sc)); _ = host.view
            wait { sc.canRun }; sc.selectOperation("fingerprints")
            sc.setValue(root.path + "/fixture.jks", for: "keystore"); sc.setValue("fixture-only", for: "storepass"); sc.setValue("fixture", for: "alias")
            sc.runOperation(); precondition(!runner.plans.last!.commands[0].display.contains("fixture-only"))
            runner.finish(output: "-----BEGIN CERTIFICATE-----\nYWJj\n-----END CERTIFICATE-----")
            wait { sc.consoleText.contains("MD5:") && sc.consoleText.contains("SHA-256:") }
            let window = NSWindow(contentViewController: host); window.setContentSize(NSSize(width: 800, height: 650)); window.makeKeyAndOrderFront(nil)
            try UIVerification.snapshot(host.view, to: output)
            sc.selectOperation("generate"); RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1)); host.view.layoutSubtreeIfNeeded()
            func descendants(_ view: NSView) -> [NSView] { view.subviews + view.subviews.flatMap(descendants) }
            let scrollableForms = descendants(host.view).compactMap { $0 as? NSScrollView }.filter {
                ($0.documentView?.bounds.height ?? 0) > $0.contentSize.height + 1
            }
            precondition(!scrollableForms.isEmpty, "Long key-generation form is not scrollable")
            print("PASS: Keytool secure fields, certificate parsing, fingerprints and long-form scrolling")
        } else if issue == "97" {
            try BundletoolVerification.run(project: project, root: root)
            let sc = ToolKind.bundletool.makeController()
            sc.projectInfo = project; let runner = RecordingToolRunner(); sc.makeRunner = { runner }
            let host = NSHostingController(rootView: ToolConsoleSwiftUIView(controller: sc)); _ = host.view
            wait { sc.canRun }; sc.selectOperation("build")
            sc.setValue(root.path + "/fixture.aab", for: "bundle"); sc.setValue(root.path + "/result.apks", for: "output"); sc.setValue("Universal", for: "mode")
            sc.runOperation(); precondition(runner.plans.last?.commands[0].arguments.contains("--mode=universal") == true); runner.finish()
            wait { sc.canRun }
            let window = NSWindow(contentViewController: host); window.setContentSize(NSSize(width: 800, height: 700)); window.makeKeyAndOrderFront(nil)
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2)); host.view.layoutSubtreeIfNeeded()
            func descendants(_ view: NSView) -> [NSView] { view.subviews + view.subviews.flatMap(descendants) }
            for button in descendants(host.view).compactMap({ $0 as? NSButton }) where button.title == "Browse…" {
                precondition(button.convert(button.bounds, to: host.view).maxX <= host.view.bounds.maxX + 1, "Browse button is clipped")
            }
            try UIVerification.snapshot(host.view, to: output)
            print("PASS: Bundletool build/install models, Universal APKS extraction, protected passwords and controller flow")
        } else { fatalError("Unsupported feature issue") }
    }
}

private final class FixtureLoginService: LoginItemManaging {
    var state: LoginItemState = .disabled
    var changes: [Bool] = []
    var failure = false
    func setEnabled(_ enabled: Bool) throws {
        if failure { throw ToolInputError(message: "fixture registration failure") }
        changes.append(enabled); state = enabled ? .enabled : .disabled
    }
}
