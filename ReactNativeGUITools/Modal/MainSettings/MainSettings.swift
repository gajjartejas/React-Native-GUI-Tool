//
//  MainSettings.swift
//  ReactNativeGUITools
//
//  Created by Tejas on 08/06/24.
//

import Foundation

enum AppBundleIdentifier: String, Codable {
    case vscode = "com.microsoft.VSCode"
    case vscodeInsiders = "com.microsoft.VSCodeInsiders"
    case antigravity = "com.google.antigravity"
    case antigravityIDE = "com.google.antigravity-ide"
    case codex = "com.openai.codex"
    case cursor = "com.todesktop.230313mzl4w4u92"
    case claude = "com.anthropic.claudefordesktop"
    case claudeCode = "com.anthropic.claude-code"
    case windsurf = "com.exafunction.windsurf"
    case trae = "com.trae.app"
    case traeCN = "cn.trae.app"
    case kiro = "dev.kiro.app"
    case void = "com.voideditor.void"
    case pearAI = "com.trypear.app"
    case webStorm = "com.jetbrains.WebStorm"
    case webStormEAP = "com.jetbrains.WebStorm-EAP"
    case atom = "com.github.atom"
    case sublimeText = "com.sublimetext.4"
    case nova = "com.panic.Nova"
    case xcode = "com.apple.dt.Xcode"
    case androidStudio = "com.google.android.studio"
    case zed = "dev.zed.Zed"
    case custom = "custom"

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self)
        self = AppBundleIdentifier(rawValue: rawValue) ?? .custom
    }
}

extension AppBundleIdentifier {
    var appName: String {
        switch self {
        case .vscode:
            return "Visual Studio Code"
        case .vscodeInsiders:
            return "Visual Studio Code - Insiders"
        case .antigravity:
            return "Antigravity"
        case .antigravityIDE:
            return "Antigravity IDE"
        case .codex:
            return "Codex"
        case .cursor:
            return "Cursor"
        case .claude:
            return "Claude"
        case .claudeCode:
            return "Claude Code"
        case .windsurf:
            return "Windsurf"
        case .trae:
            return "Trae"
        case .traeCN:
            return "Trae CN"
        case .kiro:
            return "Kiro"
        case .void:
            return "Void"
        case .pearAI:
            return "PearAI"
        case .webStorm:
            return "WebStorm"
        case .webStormEAP:
            return "WebStorm(EAP)"
        case .atom:
            return "Atom"
        case .sublimeText:
            return "Sublime Text"
        case .nova:
            return "Nova"
        case .xcode:
            return "Xcode"
        case .androidStudio:
            return "Android Studio"
        case .zed:
            return "Zed"
        case .custom:
            return "Custom App"
        }
    }
}

struct PathVersion: Codable {
    var path: String
    var version: String
    var bundleId: AppBundleIdentifier

    var nameAndVersion: String {
        let name = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        return version.isEmpty ? name : "\(name) (\(version))"
    }

    var description: String {
        return "\(path)(\(version))"
    }
}

class MainSettings: Codable, PlistStorable {
    static var plistFileName: String {
        return "ReactNativeGUITools/mainSettings.plist"
    }

    static let supportedCodeEditorBundleIdentifiers: [AppBundleIdentifier] = [
        .vscode,
        .vscodeInsiders,
        .antigravity,
        .antigravityIDE,
        .codex,
        .cursor,
        .claude,
        .claudeCode,
        .windsurf,
        .trae,
        .traeCN,
        .kiro,
        .void,
        .pearAI,
        .webStorm,
        .webStormEAP,
        .atom,
        .sublimeText,
        .nova,
        .zed,
    ]

    static var defaultApplicationSearchDirectories: [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return [
            "/Applications",
            home + "/Applications",
            home + "/Applications/JetBrains Toolbox",
        ]
    }

    var defaultCodeEditor: PathVersion? = nil
    var defaultXcodePath: PathVersion? = nil
    var defaultAndroidStudio: PathVersion? = nil
    var showAdbStatusMenu: Bool = true
    var notifyAdbDeviceChanges: Bool = true
    var selectedScrcpyPresetID: String = ScrcpyPreset.defaultID
    var customScrcpyPresets: [ScrcpyPreset] = []
    var driveUpload: DriveUploadSettings = DriveUploadSettings()

    enum CodingKeys: String, CodingKey {
        case defaultCodeEditor
        case defaultXcodePath
        case defaultAndroidStudio
        case showAdbStatusMenu
        case notifyAdbDeviceChanges
        case selectedScrcpyPresetID
        case customScrcpyPresets
        case driveUpload
    }

    init() {
        if defaultCodeEditor == nil {
            defaultCodeEditor = getCodeEditorsaths().first
        }
        if defaultXcodePath == nil {
            defaultXcodePath = getXcodesPaths().first
        }
        if defaultAndroidStudio == nil {
            defaultAndroidStudio = getAndroidStudioPaths().first
        }
    }

    required init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        defaultCodeEditor = try container.decodeIfPresent(PathVersion.self, forKey: .defaultCodeEditor)
        defaultXcodePath = try container.decodeIfPresent(PathVersion.self, forKey: .defaultXcodePath)
        defaultAndroidStudio = try container.decodeIfPresent(PathVersion.self, forKey: .defaultAndroidStudio)
        showAdbStatusMenu = try container.decodeIfPresent(Bool.self, forKey: .showAdbStatusMenu) ?? true
        notifyAdbDeviceChanges = try container.decodeIfPresent(Bool.self, forKey: .notifyAdbDeviceChanges) ?? true
        selectedScrcpyPresetID = try container.decodeIfPresent(String.self, forKey: .selectedScrcpyPresetID) ?? ScrcpyPreset.defaultID
        customScrcpyPresets = try container.decodeIfPresent([ScrcpyPreset].self, forKey: .customScrcpyPresets) ?? []
        driveUpload = try container.decodeIfPresent(DriveUploadSettings.self, forKey: .driveUpload) ?? DriveUploadSettings()
    }

    func getCodeEditorsaths(in searchDirectories: [String] = MainSettings.defaultApplicationSearchDirectories) -> [PathVersion] {
        let paths = getAppPathsAndVersions(
            for: [],
            withBundleIdentifiers: Self.supportedCodeEditorBundleIdentifiers,
            in: searchDirectories)
        return paths.sorted {
            $0.nameAndVersion.localizedCaseInsensitiveCompare($1.nameAndVersion) == .orderedAscending
        }
    }

    func getXcodesPaths() -> [PathVersion] {
        let paths = getAppPathsAndVersions(for: ["xcode"], withBundleIdentifiers: [.xcode])
        return paths
    }

    func getAndroidStudioPaths() -> [PathVersion] {
        let paths = getAppPathsAndVersions(for: ["android", "studio"], withBundleIdentifiers: [.androidStudio])
        return paths
    }

    func getAppPathsAndVersions(
        for appNames: [String],
        withBundleIdentifiers bundleIdentifiers: [AppBundleIdentifier],
        in searchDirectories: [String] = MainSettings.defaultApplicationSearchDirectories
    ) -> [PathVersion] {
        let fileManager = FileManager.default
        var seenPaths = Set<String>()
        var appPathsAndVersions = [PathVersion]()

        for directory in searchDirectories where fileManager.fileExists(atPath: directory) {
            guard let items = try? fileManager.contentsOfDirectory(atPath: directory) else { continue }
            for item in items where item.hasSuffix(".app") {
                if !appNames.isEmpty && !appNames.contains(where: { item.localizedCaseInsensitiveContains($0) }) {
                    continue
                }
                let fullPath = URL(fileURLWithPath: directory).appendingPathComponent(item).path
                guard seenPaths.insert(fullPath).inserted else { continue }
                if let bid = isApp(at: fullPath, withBundleIdentifiers: bundleIdentifiers) {
                    let version = getAppVersion(at: fullPath) ?? ""
                    appPathsAndVersions.append(PathVersion(path: fullPath, version: version, bundleId: bid))
                }
            }
        }

        return appPathsAndVersions
    }

    private func getAppVersion(at path: String) -> String? {
        let bundle = Bundle(path: path)
        return bundle?.infoDictionary?["CFBundleShortVersionString"] as? String
    }

    private func isApp(at path: String, withBundleIdentifiers bundleIdentifiers: [AppBundleIdentifier]) -> AppBundleIdentifier? {
        let bundle = Bundle(path: path)
        if let bundleIdentifier = bundle?.infoDictionary?["CFBundleIdentifier"] as? String {
            return bundleIdentifiers.first(where: { $0.rawValue == bundleIdentifier })
        }
        return nil
    }
}

enum LoginItemState {
    case disabled, enabled, approvalRequired, unavailable
    var message: String {
        switch self {
        case .disabled: return "Launch at login is off."
        case .enabled: return "RnGuiTools will open when you log in."
        case .approvalRequired: return "Approval required in System Settings → General → Login Items."
        case .unavailable: return "Login item unavailable. Run the installed application from Applications."
        }
    }
}
protocol LoginItemManaging: AnyObject {
    var state: LoginItemState { get }
    func setEnabled(_ enabled: Bool) throws
}
