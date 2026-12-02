//
//  SettingsController.swift
//  ReactNativeGUITools
//

import AppKit
import Combine
import Foundation
import UniformTypeIdentifiers

enum SettingsTab: String, CaseIterable, Identifiable {
    case general = "General"
    case locations = "Locations"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .general: return "gearshape"
        case .locations: return "folder.badge.gearshape"
        }
    }
}

@MainActor
final class SettingsController: ObservableObject {
    @Published var selectedTab: SettingsTab = .locations

    @Published private(set) var codeEditors: [PathVersion] = []
    @Published var selectedCodeEditorPath: String = ""

    @Published private(set) var xcodeVersions: [PathVersion] = []
    @Published var selectedXcodePath: String = ""

    @Published private(set) var androidStudios: [PathVersion] = []
    @Published var selectedAndroidStudioPath: String = ""

    @Published private(set) var loginState: LoginItemState = .disabled
    @Published private(set) var loginMessage: String = "Reading login-item status…"
    @Published private(set) var isLoginBusy: Bool = false
    @Published var statusMessage: String?

    var loginService: LoginItemManaging
    var openLoginSettings: () -> Void

    private let settingsManager: MainSettingsManager
    private var loginRequest = UUID()

    init(
        settingsManager: MainSettingsManager = .shared,
        loginService: LoginItemManaging = LoginItemService(),
        openLoginSettings: @escaping () -> Void = LoginItemService.openSettings
    ) {
        self.settingsManager = settingsManager
        self.loginService = loginService
        self.openLoginSettings = openLoginSettings
        reloadLocations()
        refreshLoginState(enabled: nil)
    }

    func reloadLocations() {
        let settings = settingsManager.mainSettings
        codeEditors = settings.getCodeEditorsaths()
        xcodeVersions = settings.getXcodesPaths()
        androidStudios = settings.getAndroidStudioPaths()

        selectedCodeEditorPath = settings.defaultCodeEditor?.path ?? ""
        selectedXcodePath = settings.defaultXcodePath?.path ?? ""
        selectedAndroidStudioPath = settings.defaultAndroidStudio?.path ?? ""
    }

    func setInstalledTools(
        codeEditors: [PathVersion]? = nil,
        xcodeVersions: [PathVersion]? = nil,
        androidStudios: [PathVersion]? = nil
    ) {
        if let codeEditors = codeEditors { self.codeEditors = codeEditors }
        if let xcodeVersions = xcodeVersions { self.xcodeVersions = xcodeVersions }
        if let androidStudios = androidStudios { self.androidStudios = androidStudios }
    }

    func selectCodeEditor(path: String) {
        guard let item = codeEditors.first(where: { $0.path == path }) else { return }
        settingsManager.setDefaultCodeEditor(item: item)
        selectedCodeEditorPath = item.path
        statusMessage = nil
    }

    func selectXcode(path: String) {
        guard let item = xcodeVersions.first(where: { $0.path == path }) else { return }
        settingsManager.setDefaultXcodePath(item: item)
        selectedXcodePath = item.path
        statusMessage = nil
    }

    func selectAndroidStudio(path: String) {
        guard let item = androidStudios.first(where: { $0.path == path }) else { return }
        settingsManager.setDefaultAndroidStudio(item: item)
        selectedAndroidStudioPath = item.path
        statusMessage = nil
    }

    func revealToolInFinder(path: String) {
        guard !path.isEmpty else {
            statusMessage = "No application path selected."
            return
        }
        guard FileManager.default.fileExists(atPath: path) else {
            statusMessage = "Application not found at \(path)."
            return
        }
        statusMessage = nil
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    func browseApplication(for category: String) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            let bundle = Bundle(url: url)
            let version = (bundle?.infoDictionary?["CFBundleShortVersionString"] as? String) ?? ""
            let rawID = (bundle?.infoDictionary?["CFBundleIdentifier"] as? String) ?? ""
            let bundleID = AppBundleIdentifier(rawValue: rawID) ?? .custom
            let item = PathVersion(path: url.path, version: version, bundleId: bundleID)
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                switch category {
                case "editor":
                    self.settingsManager.setDefaultCodeEditor(item: item)
                    if !self.codeEditors.contains(where: { $0.path == item.path }) {
                        self.codeEditors.append(item)
                    }
                    self.selectedCodeEditorPath = item.path
                case "xcode":
                    self.settingsManager.setDefaultXcodePath(item: item)
                    if !self.xcodeVersions.contains(where: { $0.path == item.path }) {
                        self.xcodeVersions.append(item)
                    }
                    self.selectedXcodePath = item.path
                case "android":
                    self.settingsManager.setDefaultAndroidStudio(item: item)
                    if !self.androidStudios.contains(where: { $0.path == item.path }) {
                        self.androidStudios.append(item)
                    }
                    self.selectedAndroidStudioPath = item.path
                default:
                    break
                }
                self.statusMessage = nil
            }
        }
    }

    var isLoginEnabled: Bool {
        loginState == .enabled
    }

    var isLoginApprovalRequired: Bool {
        loginState == .approvalRequired
    }

    func setLoginEnabled(_ enabled: Bool) {
        refreshLoginState(enabled: enabled)
    }

    func refreshLoginState(enabled: Bool? = nil) {
        let token = UUID()
        loginRequest = token
        nonisolated(unsafe) let service = loginService
        isLoginBusy = true

        DispatchQueue.global(qos: .utility).async { [weak self] in
            var failure: String?
            if let enabled = enabled {
                do {
                    try service.setEnabled(enabled)
                } catch {
                    failure = error.localizedDescription
                }
            }
            let state = service.state
            DispatchQueue.main.async {
                guard let self = self, self.loginRequest == token else { return }
                self.loginState = state
                self.loginMessage = failure.map { "Unable to change login item: " + $0 } ?? state.message
                self.isLoginBusy = false
            }
        }
    }

    func openSystemLoginSettings() {
        openLoginSettings()
    }
}
