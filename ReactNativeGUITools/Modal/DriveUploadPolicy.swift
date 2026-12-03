//
//  DriveUploadPolicy.swift
//  ReactNativeGUITools
//

import CryptoKit
import Foundation

enum DriveUploadDestinationKind: String, Codable, CaseIterable, Identifiable {
    case syncedFolder = "syncedFolder"
    case googleDriveAPI = "googleDriveAPI"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .syncedFolder: return "Synced Drive Folder"
        case .googleDriveAPI: return "Google Drive API"
        }
    }
}

struct DriveUploadSettings: Codable, Equatable {
    var autoUploadAfterBuild: Bool = false
    var destinationKind: DriveUploadDestinationKind = .syncedFolder
    var folderPath: String = ""
    var driveFolderID: String = ""
    var includeChecksumFile: Bool = true
}

struct BuildArtifactMetadata: Equatable {
    let sourceURL: URL
    let appName: String
    let version: String
    let sha256: String

    var shortChecksum: String {
        String(sha256.prefix(8))
    }

    var uploadFilename: String {
        let safeName = DriveUploadPolicy.sanitizeComponent(appName.isEmpty ? "app" : appName)
        let safeVersion = DriveUploadPolicy.sanitizeComponent(version.isEmpty ? "1.0.0" : version)
        let ext = sourceURL.pathExtension.isEmpty ? "apk" : sourceURL.pathExtension.lowercased()
        return "\(safeName)-v\(safeVersion)-\(shortChecksum).\(ext)"
    }

    var checksumFilename: String {
        uploadFilename + ".sha256"
    }

    var checksumContent: String {
        "\(sha256)  \(uploadFilename)\n"
    }
}

struct DriveUploadReceipt: Equatable {
    let destinationDescription: String
    let artifactFilename: String
    let sha256: String
}

enum DriveUploadPolicy {
    static func sanitizeComponent(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-()"))
        let mapped = raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
        let collapsed = String(mapped).trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return collapsed.isEmpty ? "artifact" : collapsed
    }

    static func readAndroidVersion(projectPath: String) -> String {
        let root = URL(fileURLWithPath: projectPath)
        let gradleCandidates = [
            root.appendingPathComponent("android/app/build.gradle"),
            root.appendingPathComponent("android/app/build.gradle.kts")
        ]
        for gradleURL in gradleCandidates {
            if let text = try? String(contentsOf: gradleURL, encoding: .utf8) {
                let versionName = firstMatch(in: text, pattern: #"versionName\s*(?:=|\s)\s*["']([^"']+)["']"#)
                let versionCode = firstMatch(in: text, pattern: #"versionCode\s*(?:=|\s)\s*([0-9]+)"#)
                if let versionName = versionName, !versionName.isEmpty {
                    if let versionCode = versionCode, !versionCode.isEmpty {
                        return "\(versionName)(\(versionCode))"
                    }
                    return versionName
                }
            }
        }
        let packageJSON = root.appendingPathComponent("package.json")
        if let data = try? Data(contentsOf: packageJSON),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let version = json["version"] as? String, !version.isEmpty {
            return version
        }
        return "1.0.0"
    }

    static func detectLatestArtifact(in outputRoot: URL, isBundle: Bool) -> URL? {
        let expectedExt = isBundle ? "aab" : "apk"
        guard let enumerator = FileManager.default.enumerator(
            at: outputRoot,
            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }
        var bestURL: URL?
        var bestDate = Date.distantPast
        for case let url as URL in enumerator {
            guard url.pathExtension.lowercased() == expectedExt else { continue }
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .contentModificationDateKey])
            guard values?.isRegularFile == true else { continue }
            let modified = values?.contentModificationDate ?? Date.distantPast
            if bestURL == nil || modified > bestDate {
                bestURL = url
                bestDate = modified
            }
        }
        return bestURL
    }

    static func sha256Hex(for fileURL: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        var hasher = SHA256()
        while autoreleasepool(invoking: {
            let chunk = handle.readData(ofLength: 65_536)
            if chunk.isEmpty { return false }
            hasher.update(data: chunk)
            return true
        }) {}
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func prepareArtifact(fileURL: URL, projectPath: String, appName: String) throws -> BuildArtifactMetadata {
        let sha = try sha256Hex(for: fileURL)
        let version = readAndroidVersion(projectPath: projectPath)
        return BuildArtifactMetadata(sourceURL: fileURL, appName: appName, version: version, sha256: sha)
    }

    static func validateSettings(_ settings: DriveUploadSettings, apiToken: String?) throws {
        switch settings.destinationKind {
        case .syncedFolder:
            var isDir = ObjCBool(false)
            guard !settings.folderPath.isEmpty,
                  FileManager.default.fileExists(atPath: settings.folderPath, isDirectory: &isDir),
                  isDir.boolValue else {
                throw ToolInputError(message: "Choose an existing Drive folder in Settings → Drive.")
            }
        case .googleDriveAPI:
            let folderID = settings.driveFolderID.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !folderID.isEmpty else {
                throw ToolInputError(message: "Enter a Google Drive Folder ID in Settings → Drive.")
            }
            let token = (apiToken ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !token.isEmpty else {
                throw ToolInputError(message: "Enter a Google Drive OAuth access token in Settings → Drive.")
            }
        }
    }

    static func buildMultipartBody(
        filename: String,
        mimeType: String,
        folderID: String,
        description: String,
        fileData: Data,
        boundary: String
    ) throws -> Data {
        let metadata: [String: Any] = [
            "name": filename,
            "parents": [folderID],
            "description": description
        ]
        let json = try JSONSerialization.data(withJSONObject: metadata, options: [.sortedKeys])
        var body = Data()
        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(Data("Content-Type: application/json; charset=UTF-8\r\n\r\n".utf8))
        body.append(json)
        body.append(Data("\r\n--\(boundary)\r\n".utf8))
        body.append(Data("Content-Type: \(mimeType)\r\n\r\n".utf8))
        body.append(fileData)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        return body
    }

    private static func firstMatch(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return String(text[range])
    }
}
