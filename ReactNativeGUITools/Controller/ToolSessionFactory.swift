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

    @MainActor
    func makeController() -> ToolSessionController {
        switch self {
        case .npm:
            return ToolSessionController(
                title: "NPM",
                subtitle: "Manage packages, scripts, and security audits in this project.",
                operationProvider: { try PackageToolPolicy.operations(path: $0.path) },
                planBuilder: PackageToolPolicy.plan,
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
                operationProvider: { try PackageToolPolicy.yarnOperations(path: $0.path) },
                planBuilder: { operation, values, project in
                    try PackageToolPolicy.yarnPlan(operation: operation, values: values, project: project, major: detectedMajor)
                },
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
            return ToolSessionController(
                title: "Generate Build",
                subtitle: "Build Android APKs/AABs with Gradle or iOS archives with xcodebuild.",
                operationProvider: { try BuildToolPolicy.operations(project: $0, extraSchemes: schemes) },
                planBuilder: BuildToolPolicy.plan,
                onProjectChanged: {
                    schemes = []
                },
                onDidComplete: { operation, result, session in
                    if operation == "ios-schemes" && result.exitCode == 0 && !result.cancelled {
                        schemes = BuildToolPolicy.schemeNames(result.output)
                        session.reloadOperations()
                    }
                }
            )

        case .adb:
            var devices: [AdbDevice] = []
            return ToolSessionController(
                title: "ADB",
                subtitle: "Inspect connected Android devices, reverse ports, and stream filtered Logcat.",
                operationProvider: { _ in AdbToolPolicy.operations(devices: devices) },
                planBuilder: { operation, values, project in
                    try AdbToolPolicy.plan(operation: operation, values: values, project: project, devices: devices)
                },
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
                operationProvider: { _ in ScrcpyToolPolicy.operations(devices: devices) },
                planBuilder: { operation, values, project in
                    try ScrcpyToolPolicy.plan(operation: operation, values: values, project: project, devices: devices)
                },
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
                operationProvider: { BundletoolPolicy.operations(project: $0) },
                planBuilder: BundletoolPolicy.plan,
                readyStatus: {
                    "Use installed bundletool or select its JAR. Build Universal APKS before extracting universal.apk."
                }
            )

        case .keytool:
            return ToolSessionController(
                title: "Keytool",
                subtitle: "Generate, inspect, and convert Android signing keystores and certificates.",
                operationProvider: { KeytoolPolicy.operations(project: $0) },
                planBuilder: KeytoolPolicy.plan,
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
