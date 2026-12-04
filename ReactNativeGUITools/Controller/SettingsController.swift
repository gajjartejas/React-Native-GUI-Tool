//
//  SettingsController.swift
//  ReactNativeGUITools
//

import AppKit
import Combine
import Foundation

enum SettingsTab: String, CaseIterable, Identifiable {
    case general = "General"
    case locations = "Locations"
    case drive = "Drive"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .general: return "gearshape"
        case .locations: return "folder.badge.gearshape"
        case .drive: return "icloud.and.arrow.up"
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
    @Published var showAdbStatusMenu: Bool = true
    @Published var notifyAdbDeviceChanges: Bool = true
    @Published var driveUpload: DriveUploadSettings = DriveUploadSettings()
    @Published var driveApiToken: String = ""
    @Published private(set) var isLoadingLocations: Bool = false
    @Published var statusMessage: String?

    var loginService: LoginItemManaging
    var openLoginSettings: () -> Void

    private let settingsManager: MainSettingsManager
    private let driveTokenStore: DriveTokenStoring
    private var loginRequest = UUID()
    private var locationsRequest = UUID()

    init(
        settingsManager: MainSettingsManager = .shared,
        loginService: LoginItemManaging = LoginItemService(),
        driveTokenStore: DriveTokenStoring = KeychainDriveTokenStore(),
        openLoginSettings: @escaping () -> Void = LoginItemService.openSettings
    ) {
        self.settingsManager = settingsManager
        self.loginService = loginService
        self.driveTokenStore = driveTokenStore
        self.openLoginSettings = openLoginSettings
        reloadLocations()
        refreshLoginState(enabled: nil)
    }

    func reloadLocations() {
        let settings = settingsManager.mainSettings
        selectedCodeEditorPath = settings.defaultCodeEditor?.path ?? ""
        selectedXcodePath = settings.defaultXcodePath?.path ?? ""
        selectedAndroidStudioPath = settings.defaultAndroidStudio?.path ?? ""
        showAdbStatusMenu = settings.showAdbStatusMenu
        notifyAdbDeviceChanges = settings.notifyAdbDeviceChanges
        driveUpload = settings.driveUpload
        driveApiToken = driveTokenStore.loadToken() ?? ""

        let token = UUID()
        locationsRequest = token
        isLoadingLocations = true

        DispatchQueue.global(qos: .utility).async { [weak self] in
            let editors = settings.getCodeEditorsaths()
            let xcodes = settings.getXcodesPaths()
            let studios = settings.getAndroidStudioPaths()
            DispatchQueue.main.async {
                guard let self = self, self.locationsRequest == token else { return }
                self.codeEditors = editors
                self.xcodeVersions = xcodes
                self.androidStudios = studios
                self.isLoadingLocations = false
            }
        }
    }

    func setShowAdbStatusMenu(_ enabled: Bool) {
        showAdbStatusMenu = enabled
        settingsManager.setShowAdbStatusMenu(enabled)
    }

    func setNotifyAdbDeviceChanges(_ enabled: Bool) {
        notifyAdbDeviceChanges = enabled
        settingsManager.setNotifyAdbDeviceChanges(enabled)
    }

    func updateDriveUpload(_ updated: DriveUploadSettings) {
        driveUpload = updated
        settingsManager.setDriveUpload(updated)
        statusMessage = nil
    }

    func chooseDriveFolder() {
        let panel = NSOpenPanel()
        panel.prompt = "Select Drive Folder"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            var next = driveUpload
            next.folderPath = url.path
            updateDriveUpload(next)
        }
    }

    func saveDriveApiToken() {
        driveTokenStore.saveToken(driveApiToken)
        statusMessage = "Saved Google Drive token to Keychain."
    }

    func setInstalledTools(
        codeEditors: [PathVersion]? = nil,
        xcodeVersions: [PathVersion]? = nil,
        androidStudios: [PathVersion]? = nil
    ) {
        locationsRequest = UUID()
        isLoadingLocations = false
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
