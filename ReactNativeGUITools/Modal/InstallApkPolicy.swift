//
//  InstallApkPolicy.swift
//  ReactNativeGUITools
//

import Foundation

struct InstalledPackage: Identifiable, Equatable {
    var id: String { packageName }
    let packageName: String
    let apkPath: String?
}

enum InstallApkPolicy {
    static func validateApkURL(_ url: URL) throws -> String {
        let resolved = url.resolvingSymlinksInPath()
        var isDir = ObjCBool(false)
        guard FileManager.default.fileExists(atPath: resolved.path, isDirectory: &isDir),
              !isDir.boolValue,
              FileManager.default.isReadableFile(atPath: resolved.path) else {
            throw ToolInputError(message: "Choose a readable APK file.")
        }
        guard resolved.pathExtension.lowercased() == "apk" else {
            throw ToolInputError(message: "Drop or select a .apk file.")
        }
        return resolved.path
    }

    static func parsePackages(_ output: String, filter: String = "") -> [InstalledPackage] {
        let query = filter.trimmingCharacters(in: .whitespacesAndNewlines)
        var seen = Set<String>()
        var result: [InstalledPackage] = []

        for rawLine in output.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard line.hasPrefix("package:") else { continue }
            let payload = String(line.dropFirst("package:".count))
            let packageName: String
            let apkPath: String?
            if let eqIndex = payload.lastIndex(of: "=") {
                apkPath = String(payload[..<eqIndex])
                packageName = String(payload[payload.index(after: eqIndex)...])
            } else {
                apkPath = nil
                packageName = payload
            }
            guard !packageName.isEmpty, seen.insert(packageName).inserted else { continue }
            if !query.isEmpty && !packageName.localizedCaseInsensitiveContains(query) {
                continue
            }
            result.append(InstalledPackage(packageName: packageName, apkPath: apkPath))
        }

        return result.sorted {
            $0.packageName.localizedCaseInsensitiveCompare($1.packageName) == .orderedAscending
        }
    }

    static func listDevicesPlan(workingDirectory: String = NSHomeDirectory()) -> ToolPlan {
        ToolPlan(commands: [.init(executable: "adb", arguments: ["devices", "-l"], directory: workingDirectory)])
    }

    static func installApkPlan(
        device: AdbDevice,
        apkPath: String,
        replaceExisting: Bool = true,
        grantPermissions: Bool = false,
        workingDirectory: String = NSHomeDirectory()
    ) throws -> ToolPlan {
        guard device.state == "device" else {
            throw ToolInputError(message: "Select an authorized online Android device.")
        }
        let validatedPath = try validateApkURL(URL(fileURLWithPath: apkPath))
        var args = ["-s", device.serial, "install"]
        if replaceExisting { args.append("-r") }
        if grantPermissions { args.append("-g") }
        args.append(validatedPath)
        return ToolPlan(commands: [.init(executable: "adb", arguments: args, directory: workingDirectory)])
    }

    static func listPackagesPlan(
        device: AdbDevice,
        thirdPartyOnly: Bool = true,
        workingDirectory: String = NSHomeDirectory()
    ) throws -> ToolPlan {
        guard device.state == "device" else {
            throw ToolInputError(message: "Select an authorized online Android device.")
        }
        var args = ["-s", device.serial, "shell", "pm", "list", "packages", "-f"]
        if thirdPartyOnly { args.append("-3") }
        return ToolPlan(commands: [.init(executable: "adb", arguments: args, directory: workingDirectory)])
    }

    static func uninstallPackagePlan(
        device: AdbDevice,
        packageName: String,
        keepData: Bool = false,
        workingDirectory: String = NSHomeDirectory()
    ) throws -> ToolPlan {
        guard device.state == "device" else {
            throw ToolInputError(message: "Select an authorized online Android device.")
        }
        let validID = try AdbToolPolicy.applicationID(packageName)
        var args = ["-s", device.serial, "uninstall"]
        if keepData { args.append("-k") }
        args.append(validID)
        return ToolPlan(commands: [.init(executable: "adb", arguments: args, directory: workingDirectory)])
    }

    static func exportApkPlan(
        device: AdbDevice,
        packageName: String,
        destinationFolder: String,
        workingDirectory: String = NSHomeDirectory()
    ) throws -> ToolPlan {
        guard device.state == "device" else {
            throw ToolInputError(message: "Select an authorized online Android device.")
        }
        let validID = try AdbToolPolicy.applicationID(packageName)
        let folder = try validatedDirectory(destinationFolder)
        let localFile = URL(fileURLWithPath: folder).appendingPathComponent("\(validID).apk").path
        return ToolPlan(
            commands: [.init(executable: "adb", arguments: ["-s", device.serial, "shell", "pm", "path", validID], directory: workingDirectory)],
            next: { output in
                guard let remotePath = parseRemoteApkPath(output) else {
                    throw ToolInputError(message: "Could not locate APK path on device for \(validID).")
                }
                return ToolPlan(
                    commands: [.init(executable: "adb", arguments: ["-s", device.serial, "pull", remotePath, localFile], directory: workingDirectory)],
                    resultPath: localFile
                )
            }
        )
    }

    static func exportAppDataPlan(
        device: AdbDevice,
        packageName: String,
        destinationFolder: String,
        workingDirectory: String = NSHomeDirectory()
    ) throws -> ToolPlan {
        guard device.state == "device" else {
            throw ToolInputError(message: "Select an authorized online Android device.")
        }
        let validID = try AdbToolPolicy.applicationID(packageName)
        let folder = try validatedDirectory(destinationFolder)
        let remoteTemp = "/sdcard/Download/\(validID)-data.tar"
        let localFile = URL(fileURLWithPath: folder).appendingPathComponent("\(validID)-data.tar").path
        return ToolPlan(
            commands: [
                .init(executable: "adb", arguments: ["-s", device.serial, "shell", "run-as", validID, "tar", "-cf", remoteTemp, "."], directory: workingDirectory),
                .init(executable: "adb", arguments: ["-s", device.serial, "pull", remoteTemp, localFile], directory: workingDirectory),
                .init(executable: "adb", arguments: ["-s", device.serial, "shell", "rm", "-f", remoteTemp], directory: workingDirectory)
            ],
            resultPath: localFile
        )
    }

    static func parseRemoteApkPath(_ output: String) -> String? {
        for rawLine in output.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.hasPrefix("package:") {
                let path = String(line.dropFirst("package:".count))
                if !path.isEmpty { return path }
            }
        }
        return nil
    }

    private static func validatedDirectory(_ path: String) throws -> String {
        var isDir = ObjCBool(false)
        guard !path.isEmpty,
              FileManager.default.fileExists(atPath: path, isDirectory: &isDir),
              isDir.boolValue else {
            throw ToolInputError(message: "Choose a valid destination folder.")
        }
        return path
    }
}
