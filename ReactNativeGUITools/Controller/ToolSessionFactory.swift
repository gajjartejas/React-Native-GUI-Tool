//
//  ToolSessionFactory.swift
//  ReactNativeGUITools
//

import Foundation

enum ToolKind: CaseIterable {
    case npm
    case yarn
    case build
    case adb
    case scrcpy
    case bundletool
    case keytool
    case apktool

    @MainActor
    func makeController() -> ToolSessionController {
        switch self {
        case .npm:
            return ToolSessionController(
                title: "NPM",
                subtitle: "Manage packages, scripts, and security audits in this project.",
                scope: .project(
                    operations: { try PackageToolPolicy.operations(path: $0.path) },
                    plan: PackageToolPolicy.plan
                ),
                onDidComplete: { operation, result, session in
                    if result.exitCode == 0 && !result.cancelled && ["add", "remove", "install", "audit-fix"].contains(operation) {
                        session.reloadOperations()
                    }
                }
            )

        case .yarn:
            var detectedMajor: Int?
            return ToolSessionController(
                title: "Yarn",
                subtitle: "Detect Yarn Classic vs Modern and run project dependency commands.",
                scope: .project(
                    operations: { try PackageToolPolicy.yarnOperations(path: $0.path) },
                    plan: { operation, values, project in
                        try PackageToolPolicy.yarnPlan(operation: operation, values: values, project: project, major: detectedMajor)
                    }
                ),
                readyStatus: {
                    detectedMajor.map { "Yarn \($0) (\($0 == 1 ? "Classic" : "Modern")). Ready." }
                        ?? "Check Yarn installation/version before install or upgrade."
                },
                onProjectChanged: {
                    detectedMajor = nil
                },
                onDidComplete: { operation, result, session in
                    if operation == "version" {
                        detectedMajor = result.exitCode == 0 && !result.cancelled ? PackageToolPolicy.yarnMajor(result.output) : nil
                        session.reloadOperations()
                    } else if result.exitCode == 0 && !result.cancelled && ["add", "remove", "install", "upgrade"].contains(operation) {
                        session.reloadOperations()
                    }
                }
            )

        case .build:
            var schemes: [String] = []
            var activeProject: ProjectInfo?
            var lastBuildWasBundle = false
            let driveService = DriveUploadService()
            return ToolSessionController(
                title: "Generate Build",
                subtitle: "Build Android APKs/AABs with Gradle or iOS archives with xcodebuild.",
                scope: .project(
                    operations: { project in
                        activeProject = project
                        return try BuildToolPolicy.operations(
                            project: project,
                            extraSchemes: schemes,
                            autoUploadDefault: MainSettingsManager.shared.mainSettings.driveUpload.autoUploadAfterBuild
                        )
                    },
                    plan: { operation, values, project in
                        activeProject = project
                        lastBuildWasBundle = operation == "android-bundle" || values["format"] == "AAB"
                        return try BuildToolPolicy.plan(operation: operation, values: values, project: project)
                    }
                ),
                onProjectChanged: {
                    schemes = []
                    activeProject = nil
                    lastBuildWasBundle = false
                },
                onDidComplete: { operation, result, session in
                    if operation == "ios-schemes" && result.exitCode == 0 && !result.cancelled {
                        schemes = BuildToolPolicy.schemeNames(result.output)
                        session.reloadOperations()
                    } else if operation.hasPrefix("android-") && result.exitCode == 0 && !result.cancelled,
                              let project = activeProject,
                              session.value(for: "uploadToDrive") == "true" {
                        let settings = MainSettingsManager.shared.mainSettings.driveUpload
                        let outputRoot = URL(fileURLWithPath: project.path)
                            .appendingPathComponent("android/app/build/outputs")
                            .appendingPathComponent(lastBuildWasBundle ? "bundle" : "apk")
                        guard let artifactURL = DriveUploadPolicy.detectLatestArtifact(in: outputRoot, isBundle: lastBuildWasBundle) else {
                            session.appendConsole("\n[Drive Upload] No generated APK/AAB found under \(outputRoot.path).\n")
                            session.setStatus("Build succeeded; no APK/AAB found to upload.")
                            return
                        }
                        do {
                            let appName = project.name ?? URL(fileURLWithPath: project.path).lastPathComponent
                            let metadata = try DriveUploadPolicy.prepareArtifact(
                                fileURL: artifactURL,
                                projectPath: project.path,
                                appName: appName
                            )
                            session.appendConsole("\n[Drive Upload] Uploading \(metadata.uploadFilename) (SHA-256: \(metadata.sha256))…\n")
                            session.setStatus("Uploading \(metadata.uploadFilename) to Drive…")
                            driveService.upload(artifact: metadata, settings: settings) { uploadResult in
                                switch uploadResult {
                                case .success(let receipt):
                                    session.appendConsole("[Drive Upload] Uploaded to \(receipt.destinationDescription)\n")
                                    session.setStatus("Uploaded \(receipt.artifactFilename) (SHA-256: \(metadata.shortChecksum))")
                                case .failure(let error):
                                    session.appendConsole("[Drive Upload] Error: \(error.localizedDescription)\n")
                                    session.setStatus("Drive upload failed: \(error.localizedDescription)")
                                }
                            }
                        } catch {
                            session.appendConsole("\n[Drive Upload] Error: \(error.localizedDescription)\n")
                            session.setStatus("Drive upload failed: \(error.localizedDescription)")
                        }
                    }
                }
            )

        case .adb:
            var devices: [AdbDevice] = []
            return ToolSessionController(
                title: "ADB",
                subtitle: "Inspect connected Android devices, reverse ports, and stream filtered Logcat.",
                scope: .standalone(
                    operations: { AdbToolPolicy.operations(devices: devices) },
                    plan: { operation, values in
                        try AdbToolPolicy.plan(operation: operation, values: values, devices: devices)
                    }
                ),
                readyStatus: {
                    "Refresh devices before running device actions. Offline and unauthorized devices cannot be selected."
                },
                onDidComplete: { operation, result, session in
                    if operation == "devices" && result.exitCode == 0 && !result.cancelled {
                        devices = AdbToolPolicy.devices(result.output)
                        session.showRows(
                            headers: ["Serial", "Model", "Status"],
                            rows: devices.map { [$0.serial, $0.model, $0.state] }
                        )
                        session.reloadOperations()
                    }
                }
            )

        case .scrcpy:
            var devices: [AdbDevice] = []
            return ToolSessionController(
                title: "Scrcpy",
                subtitle: "Mirror and record connected Android devices with configurable quality.",
                scope: .standalone(
                    operations: { ScrcpyToolPolicy.operations(devices: devices) },
                    plan: { operation, values in
                        try ScrcpyToolPolicy.plan(operation: operation, values: values, devices: devices)
                    }
                ),
                readyStatus: { "Refresh connected devices before starting mirroring." },
                buttonTitles: { operationID in
                    operationID == "start" ? ("Start Mirroring", "Stop Mirroring") : ("Run", "Cancel")
                },
                onDidComplete: { operation, result, session in
                    if operation == "devices" && result.exitCode == 0 && !result.cancelled {
                        devices = AdbToolPolicy.devices(result.output)
                        session.showRows(
                            headers: ["Serial", "Model", "Status"],
                            rows: devices.map { [$0.serial, $0.model, $0.state] }
                        )
                        session.reloadOperations()
                    }
                }
            )

        case .bundletool:
            return ToolSessionController(
                title: "Bundletool",
                subtitle: "Build APKS archives, extract universal APKs, and install on connected devices.",
                scope: .standalone(
                    operations: BundletoolPolicy.operations,
                    plan: { try BundletoolPolicy.plan(operation: $0, values: $1) }
                ),
                readyStatus: {
                    "Use installed bundletool or select its JAR. Build Universal APKS before extracting universal.apk."
                }
            )

        case .apktool:
            return ToolSessionController(
                title: "APK Tool",
                subtitle: "Decode an APK or rebuild an unsigned APK from a decoded folder.",
                scope: .standalone(operations: ApktoolPolicy.operations, plan: ApktoolPolicy.plan),
                readyStatus: { "Use Check Apktool to find its version or get installation guidance." },
                buttonTitles: { operation in
                    switch operation {
                    case "decode": return ("Decode APK", "Cancel")
                    case "rebuild": return ("Rebuild APK", "Cancel")
                    default: return ("Check Version", "Cancel")
                    }
                }
            )

        case .keytool:
            return ToolSessionController(
                title: "Keytool",
                subtitle: "Generate, inspect, and convert Android signing keystores and certificates.",
                scope: .standalone(
                    operations: KeytoolPolicy.operations,
                    plan: { try KeytoolPolicy.plan(operation: $0, values: $1) }
                ),
                readyStatus: { "Choose a keystore or select where to save a new one." },
                onDidComplete: { operation, result, session in
                    if operation == "fingerprints" && result.exitCode == 0 && !result.cancelled {
                        do {
                            let described = CertificateFingerprints.describe(try KeytoolPolicy.certificateData(result.output))
                            session.appendConsole("\n" + described + "\n")
                        } catch {
                            session.setStatus(error.localizedDescription)
                        }
                    }
                }
            )
        }
    }
}
