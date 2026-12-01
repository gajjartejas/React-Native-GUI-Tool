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
            let reverse = try AdbToolPolicy.plan(operation: "reverse", values: values, workingDirectory: root.path, devices: devices)
            precondition(reverse.commands[0].arguments == ["-s", "serial1", "reverse", "tcp:8081", "tcp:8081"])
            let logs = try AdbToolPolicy.plan(operation: "logcat", values: values, workingDirectory: root.path, devices: devices)
            let stream = try logs.next!("1234\n")
            precondition(stream.commands[0].arguments.contains("--pid") && stream.commands[0].arguments.contains("1234"))
            do { _ = try AdbToolPolicy.selected(["device":devices[1].label], devices: devices); preconditionFailure("Unauthorized device accepted") } catch {}
            let sc = ToolKind.adb.makeController()
            sc.reloadOperations(); let runner = RecordingToolRunner(); sc.makeRunner = { runner }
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
            sc.reloadOperations(); let runner = RecordingToolRunner(); sc.makeRunner = { runner }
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
            try KeytoolVerification.run(root: root)
            let sc = ToolKind.keytool.makeController()
            sc.reloadOperations(); let runner = RecordingToolRunner(); sc.makeRunner = { runner }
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
            try BundletoolVerification.run(root: root)
            let sc = ToolKind.bundletool.makeController()
            sc.reloadOperations(); let runner = RecordingToolRunner(); sc.makeRunner = { runner }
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
        } else if issue == "96" {
            let apk = root.appendingPathComponent("Fixture.apk")
            try Data("apk".utf8).write(to: apk)
            let decodedFolder = root.appendingPathComponent("decoded-apk")
            let sc = ToolKind.apktool.makeController()
            sc.reloadOperations(); let runner = RecordingToolRunner(); sc.makeRunner = { runner }
            let host = NSHostingController(rootView: ToolConsoleSwiftUIView(controller: sc, usesSegmentedOperations: true)); _ = host.view
            wait { sc.canRun }; sc.selectOperation("decode")
            sc.setValue(apk.path, for: "apk"); sc.setValue(decodedFolder.path, for: "outputFolder")
            sc.runOperation()
            precondition(runner.plans.last?.commands[0].arguments == ["d", apk.path, "-o", decodedFolder.path])
            try FileManager.default.createDirectory(at: decodedFolder, withIntermediateDirectories: true)
            try Data("apkFileName: Fixture.apk\n".utf8).write(to: decodedFolder.appendingPathComponent("apktool.yml"))
            runner.finish(output: "I: Decoding values... done\n")
            wait { sc.resultPath == decodedFolder.path && sc.canRun }
            let window = NSWindow(contentViewController: host); window.setContentSize(NSSize(width: 800, height: 650)); window.makeKeyAndOrderFront(nil)
            try UIVerification.snapshot(host.view, to: output)
            sc.selectOperation("rebuild")
            precondition(sc.resultPath == nil)
            let rebuilt = root.appendingPathComponent("rebuilt.apk")
            sc.setValue(decodedFolder.path, for: "decodedFolder"); sc.setValue(rebuilt.path, for: "outputAPK")
            sc.runOperation()
            precondition(runner.plans.last?.commands[0].arguments == ["b", decodedFolder.path, "-o", rebuilt.path])
            try Data("rebuilt".utf8).write(to: rebuilt)
            runner.finish(output: "I: Building apk...\n")
            wait { sc.resultPath == rebuilt.path && sc.canRun }
            print("PASS: APK decode/rebuild segmented flow, Show in Finder state, and operation switch reset")
        } else if issue == "99" {
            let fcmService = FixtureFcmService()
            let adcReader = FixtureAdcReader(token: "ya29.adc-short-lived-token")
            let fc = FcmNotificationController(sender: fcmService, adcReader: adcReader)
            fc.draft.projectId = "demo-qa"
            fc.draft.credential = "ya29.secret-oauth-token"
            fc.draft.recipientKind = .deviceToken
            fc.draft.deviceToken = "fcm-registration-secret-token"
            fc.draft.title = "Smoke test"
            fc.draft.body = "Check the notification on the test device."
            fc.draft.dataEntries = [FcmDataEntry(key: "env", value: "staging")]
            fc.draft.androidChannelId = "default_channel"
            fc.draft.androidPriority = .high
            fc.draft.apnsSound = "default"
            fc.draft.apnsBadge = "1"
            let host = NSHostingController(rootView: FcmNotificationView(controller: fc))
            _ = host.view
            fc.validate()
            wait { fc.status == .validated }
            precondition(!fc.previewJSON.contains("ya29.secret-oauth-token") && !fc.previewJSON.contains("fcm-registration-secret-token"))
            let window = NSWindow(contentViewController: host); window.setContentSize(NSSize(width: 720, height: 540)); window.makeKeyAndOrderFront(nil)
            try UIVerification.snapshot(host.view, to: output)
            fc.draft.recipientKind = .topic
            fc.draft.topic = "/topics/qa-alerts"
            fc.requestSendTest()
            precondition(fc.isShowingSendConfirmation)
            fc.confirmSendTest()
            wait { if case .sent = fc.status { return true }; return false }
            precondition(fc.sessionHistory.count == 2)
            window.setContentSize(NSSize(width: 440, height: 400)); host.view.layoutSubtreeIfNeeded()
            precondition(!host.view.hasAmbiguousLayout)
            print("PASS: FCM compose, validate-only, topic confirmation, masked preview, and compact layout")
        } else if issue == "100" {
            let (jws, _) = try FixtureIapBuilder.makeSignedJWS(
                bundleId: "com.example.demo",
                productId: "com.example.demo.monthly",
                environment: "Sandbox",
                purchaseMs: 1_796_126_400_000, // Dec 1, 2026
                expiresMs: 1_798_804_800_000   // Jan 1, 2027
            )
            let jwsFile = root.appendingPathComponent("demo-transaction.jws")
            try Data(jws.utf8).write(to: jwsFile)
            var clipboardValue: String? = nil
            let ic = IapReceiptController(readClipboard: { clipboardValue })
            let host = NSHostingController(rootView: IapReceiptInspectorView(controller: ic))
            _ = host.view
            // Automatic appearance/focus must never read clipboard
            precondition(ic.report == nil && ic.errorMessage == nil)
            ic.loadFile(at: jwsFile)
            precondition(ic.report?.trustStatus.title == "Decoded · Signature not verified")
            precondition(ic.report?.transactions.first?.productId == "com.example.demo.monthly")
            let window = NSWindow(contentViewController: host); window.setContentSize(NSSize(width: 720, height: 540)); window.makeKeyAndOrderFront(nil)
            try UIVerification.snapshot(host.view, to: output)

            clipboardValue = FixtureIapBuilder.makeLegacyPKCS7Receipt(bundleId: "com.example.legacy", productId: "com.example.legacy.pro").base64EncodedString()
            ic.inspectPastedString()
            precondition(ic.report?.format == .legacyPKCS7 && ic.report?.bundleId == "com.example.legacy")
            precondition(ic.report?.transactions.first?.productId == "com.example.legacy.pro")
            clipboardValue = "not-a-valid-receipt"
            ic.inspectPastedString()
            precondition(ic.report == nil && ic.errorMessage != nil, "Invalid paste left stale result")
            ic.reset()
            precondition(ic.report == nil && ic.errorMessage == nil)
            window.setContentSize(NSSize(width: 440, height: 400)); host.view.layoutSubtreeIfNeeded()
            precondition(!host.view.hasAmbiguousLayout)
            print("PASS: IAP JWS & legacy PKCS#7 inspection, unverified trust status, explicit paste, error reset, and compact layout")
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

final class FixtureFcmTask: FcmCancellableTask {
    var cancelled = false
    func cancel() { cancelled = true }
}

final class FixtureFcmService: FcmNotificationSending {
    var requests: [URLRequest] = []
    var nextResult: Result<(Int, Data), Error> = .success((200, Data(#"{"name":"projects/demo-qa/messages/0:1700000000"}"#.utf8)))
    var deferCompletion = false
    var pendingCompletion: ((Result<(Int, Data), Error>) -> Void)?
    var lastTask: FixtureFcmTask?

    func send(
        request: URLRequest,
        completion: @escaping @Sendable (Result<(Int, Data), Error>) -> Void
    ) -> FcmCancellableTask {
        requests.append(request)
        let task = FixtureFcmTask()
        lastTask = task
        if deferCompletion {
            pendingCompletion = completion
        } else {
            completion(nextResult)
        }
        return task
    }
}

import CryptoKit

enum FixtureIapBuilder {
    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func makeSignedJWS(
        bundleId: String,
        productId: String,
        environment: String,
        purchaseMs: Int64,
        expiresMs: Int64
    ) throws -> (String, P256.Signing.PublicKey) {
        let key = P256.Signing.PrivateKey()
        let header = try JSONSerialization.data(withJSONObject: ["alg": "ES256", "typ": "JWT"])
        let payload = try JSONSerialization.data(withJSONObject: [
            "bundleId": bundleId,
            "productId": productId,
            "environment": environment,
            "transactionId": "2000000123456789",
            "originalTransactionId": "2000000123456789",
            "purchaseDate": purchaseMs,
            "expiresDate": expiresMs,
            "type": "Auto-Renewable Subscription",
            "offerType": 1,
        ])
        let input = "\(base64URL(header)).\(base64URL(payload))"
        let signature = try key.signature(for: Data(input.utf8))
        return ("\(input).\(base64URL(signature.rawRepresentation))", key.publicKey)
    }

    static func makeLegacyPKCS7Receipt(bundleId: String, productId: String) -> Data {
        func tlv(_ tag: UInt8, _ bytes: Data) -> Data {
            var out = Data([tag])
            let count = bytes.count
            if count < 0x80 {
                out.append(UInt8(count))
            } else {
                var lenBytes: [UInt8] = []
                var value = count
                while value > 0 {
                    lenBytes.insert(UInt8(value & 0xFF), at: 0)
                    value >>= 8
                }
                out.append(0x80 | UInt8(lenBytes.count))
                out.append(contentsOf: lenBytes)
            }
            out.append(bytes)
            return out
        }

        func integer(_ val: Int) -> Data {
            var v = val
            var bytes: [UInt8] = []
            repeat {
                bytes.insert(UInt8(v & 0xFF), at: 0)
                v >>= 8
            } while v > 0
            if (bytes[0] & 0x80) != 0 {
                bytes.insert(0x00, at: 0)
            }
            return tlv(0x02, Data(bytes))
        }

        func attr(_ type: Int, value: Data) -> Data {
            tlv(0x30, integer(type) + integer(1) + tlv(0x04, value))
        }

        let inAppSet = tlv(0x31,
            attr(1701, value: integer(1))
            + attr(1702, value: tlv(0x0C, Data(productId.utf8)))
            + attr(1703, value: tlv(0x0C, Data("1000000999".utf8)))
            + attr(1704, value: tlv(0x16, Data("2026-12-01T12:00:00Z".utf8)))
            + attr(1708, value: tlv(0x16, Data("2027-01-01T12:00:00Z".utf8)))
            + attr(1719, value: integer(1))
        )

        let receiptSet = tlv(0x31,
            attr(0, value: tlv(0x0C, Data("ProductionSandbox".utf8)))
            + attr(2, value: tlv(0x0C, Data(bundleId.utf8)))
            + attr(3, value: tlv(0x0C, Data("1.4.0".utf8)))
            + attr(12, value: tlv(0x16, Data("2026-12-01T12:00:00Z".utf8)))
            + attr(17, value: inAppSet)
        )

        // OID 1.2.840.113549.1.7.1 (data)
        let dataOid = Data([0x06, 0x09, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x07, 0x01])
        // OID 1.2.840.113549.1.7.2 (signedData)
        let signedDataOid = Data([0x06, 0x09, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x07, 0x02])

        let encapContentInfo = tlv(0x30, dataOid + tlv(0xA0, tlv(0x04, receiptSet)))
        let signedData = tlv(0x30, integer(1) + tlv(0x31, Data()) + encapContentInfo)
        return tlv(0x30, signedDataOid + tlv(0xA0, signedData))
    }
}

final class FixtureAdcReader: FcmAdcTokenReading {
    let token: Result<String, Error>
    init(token: String) { self.token = .success(token) }
    init(error: Error) { self.token = .failure(error) }
    func readAccessToken(completion: @escaping @Sendable (Result<String, Error>) -> Void) {
        completion(token)
    }
}
