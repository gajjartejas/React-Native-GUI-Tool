//
//  AppWindowRouter.swift
//  ReactNativeGUITools
//

import AppKit
import Foundation
import SwiftUI

enum MainTool: String, CaseIterable, Identifiable {
    case adb, scrcpy, bundletool, keytool, systemInfo, apktool, installApk, fcmNotification, iapReceipt

    var id: String { rawValue }

    var title: String {
        switch self {
        case .adb: return "ADB"
        case .scrcpy: return "scrcpy"
        case .bundletool: return "Bundletool"
        case .keytool: return "Keytool"
        case .systemInfo: return "System Info"
        case .apktool: return "APK Tool"
        case .installApk: return "Install APK"
        case .fcmNotification: return "FCM Notification"
        case .iapReceipt: return "IAP Receipt Inspector"
        }
    }

    var symbolName: String {
        switch self {
        case .adb: return "cable.connector"
        case .scrcpy: return "display"
        case .bundletool: return "shippingbox"
        case .keytool: return "key"
        case .systemInfo: return "desktopcomputer"
        case .apktool: return "doc.zipper"
        case .installApk: return "arrow.down.app"
        case .fcmNotification: return "bell.badge"
        case .iapReceipt: return "doc.text.magnifyingglass"
        }
    }

    var kind: ToolKind? {
        switch self {
        case .adb: return .adb
        case .scrcpy: return .scrcpy
        case .bundletool: return .bundletool
        case .keytool: return .keytool
        case .apktool: return .apktool
        case .installApk, .systemInfo, .fcmNotification, .iapReceipt: return nil
        }
    }
}

@MainActor
final class MainToolsController: ObservableObject {
    @Published private(set) var selectedTool: MainTool?

    let diagnostics = SystemDiagnosticsController()
    let installApk = InstallApkController()
    let fcmNotification = FcmNotificationController()
    let iapReceipt = IapReceiptController()
    private var sessions: [MainTool: ToolSessionController] = [:]

    func session(for tool: MainTool) -> ToolSessionController? {
        sessions[tool]
    }

    func select(_ tool: MainTool?) {
        guard tool != selectedTool else { return }
        if selectedTool == .systemInfo { diagnostics.cancelActiveScan() }
        if let tool = tool, sessions[tool] == nil, let kind = tool.kind {
            let session = kind.makeController()
            sessions[tool] = session
            session.reloadOperations()
        }
        selectedTool = tool
        if tool == .systemInfo { diagnostics.scanIfNeeded() }
    }
}

@MainActor
final class AppWindowRouter {
    static let shared = AppWindowRouter()

    let mainToolsController = MainToolsController()
    let libraryController: ProjectLibraryController
    let settingsController: SettingsController

    private weak var libraryWindow: NSWindow?
    private let libraryWindowDelegate = LibraryWindowDelegate()
    private var settingsWindowController: NSWindowController?
    private var openSwiftUILibraryWindow: (() -> Void)?

    private init() {
        let loginService: LoginItemManaging
        if let testState = ProcessInfo.processInfo.environment["RNGUI_LOGIN_TEST_STATE"] {
            loginService = TestLoginItemService(initialState: testState)
        } else {
            loginService = LoginItemService()
        }

        self.libraryController = ProjectLibraryController()
        self.settingsController = SettingsController(loginService: loginService)

        libraryController.onOpenProject = { [weak self] project, tab in
            self?.openWorkspace(for: project, selectingTab: tab)
        }
        libraryController.onOpenSettings = { [weak self] in
            self?.showSettings()
        }
        libraryController.onWindowLevelChange = { [weak self] alwaysOnTop in
            self?.libraryWindow?.level = alwaysOnTop ? .floating : .normal
        }
    }

    func attachLibraryWindow(_ window: NSWindow) {
        guard libraryWindow !== window else { return }
        libraryWindow = window
        window.title = "RnGuiTools"
        window.isReleasedWhenClosed = false
        window.delegate = libraryWindowDelegate
        window.level = libraryController.isAlwaysOnTop ? .floating : .normal
    }

    func registerOpenLibraryAction(_ action: @escaping () -> Void) {
        openSwiftUILibraryWindow = action
    }

    func showLibraryWindow() {
        if let libraryWindow = libraryWindow {
            libraryWindow.makeKeyAndOrderFront(nil)
        } else {
            openSwiftUILibraryWindow?()
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func showTool(_ tool: MainTool) {
        mainToolsController.select(tool)
        showLibraryWindow()
    }

    func openWorkspace(for project: ProjectInfo, selectingTab tab: Int? = nil) {
        ToolsOutlineWC.show(project: project, selectingTab: tab)
    }

    func showSettings() {
        if let existing = settingsWindowController, let window = existing.window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let host = NSHostingController(rootView: SettingsView(controller: settingsController))
        let window = NSWindow(contentViewController: host)
        window.title = "Settings"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.setContentSize(NSSize(width: 560, height: 460))
        window.isReleasedWhenClosed = false
        if let frame = libraryWindow?.frame {
            let origin = NSPoint(
                x: frame.midX - window.frame.width / 2,
                y: frame.midY - window.frame.height / 2
            )
            window.setFrameOrigin(origin)
        } else {
            window.center()
        }
        let wc = NSWindowController(window: window)
        settingsWindowController = wc
        wc.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

private final class TestLoginItemService: LoginItemManaging {
    var state: LoginItemState
    private let shouldFail: Bool

    init(initialState: String) {
        switch initialState {
        case "enabled": self.state = .enabled
        case "approvalRequired": self.state = .approvalRequired
        case "unavailable": self.state = .unavailable
        default: self.state = .disabled
        }
        self.shouldFail = ProcessInfo.processInfo.environment["RNGUI_LOGIN_TEST_FAIL"] == "1"
    }

    func setEnabled(_ enabled: Bool) throws {
        if shouldFail {
            throw ToolInputError(message: "Simulated login item error.")
        }
        state = enabled ? .enabled : .disabled
    }
}
