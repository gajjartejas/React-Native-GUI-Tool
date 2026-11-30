//
//  ProjectWorkspaceController.swift
//  ReactNativeGUITools
//

import Combine
import Foundation

enum WorkspaceTab: Int, CaseIterable, Identifiable {
    case projectInfo = 0
    case systemInfo = 1
    case npm = 2
    case yarn = 3
    case generateBuild = 4
    case adb = 5
    case scrcpy = 6
    case apktool = 7
    case bundletool = 8
    case keytool = 9
    case fcmNotification = 10
    case iapReceipt = 11
    case customActions = 12

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .projectInfo: return "Project Info"
        case .systemInfo: return "System Info"
        case .npm: return "NPM"
        case .yarn: return "Yarn"
        case .generateBuild: return "Generate Build"
        case .adb: return "ADB"
        case .scrcpy: return "Scrcpy"
        case .apktool: return "Apk tool"
        case .bundletool: return "Bundletool"
        case .keytool: return "Keytool"
        case .fcmNotification: return "FCM Notification"
        case .iapReceipt: return "Decrypt IAP Receipt"
        case .customActions: return "Custom Actions"
        }
    }

    var symbolName: String {
        switch self {
        case .projectInfo: return "info.circle"
        case .systemInfo: return "desktopcomputer"
        case .npm: return "shippingbox"
        case .yarn: return "cube.box"
        case .generateBuild: return "hammer"
        case .adb: return "iphone.and.arrow.forward"
        case .scrcpy: return "display"
        case .apktool: return "doc.zipper"
        case .bundletool: return "archivebox"
        case .keytool: return "key"
        case .fcmNotification: return "bell.badge"
        case .iapReceipt: return "doc.text.magnifyingglass"
        case .customActions: return "bolt.square"
        }
    }
}

struct WorkspaceSection: Identifiable {
    let id: String
    let title: String
    let tabs: [WorkspaceTab]

    static let defaultSections: [WorkspaceSection] = [
        WorkspaceSection(id: "info", title: "Info", tabs: [.projectInfo, .systemInfo]),
        WorkspaceSection(id: "package", title: "Package Manager", tabs: [.npm, .yarn]),
        WorkspaceSection(id: "tools", title: "Tools", tabs: [
            .generateBuild, .adb, .scrcpy, .apktool, .bundletool, .keytool, .fcmNotification, .iapReceipt
        ]),
        WorkspaceSection(id: "settings", title: "Project Settings", tabs: [.customActions]),
    ]
}

@MainActor
final class ProjectWorkspaceController: ObservableObject {
    @Published var projectInfo: ProjectInfo {
        didSet {
            propagateProject()
        }
    }
    @Published var selectedTab: WorkspaceTab = .projectInfo

    let projectInfoController = ProjectInfoController()
    let systemDiagnosticsController = SystemDiagnosticsController()
    let customActionsController = CustomActionsController()

    let npmController = ToolKind.npm.makeController()
    let yarnController = ToolKind.yarn.makeController()
    let buildController = ToolKind.build.makeController()
    let adbController = ToolKind.adb.makeController()
    let scrcpyController = ToolKind.scrcpy.makeController()
    let bundletoolController = ToolKind.bundletool.makeController()
    let keytoolController = ToolKind.keytool.makeController()

    private var allToolControllers: [ToolSessionController] {
        [npmController, yarnController, buildController, adbController, scrcpyController, bundletoolController, keytoolController]
    }

    init(projectInfo: ProjectInfo, initialTab: WorkspaceTab = .projectInfo) {
        self.projectInfo = projectInfo
        self.selectedTab = initialTab
        propagateProject()
    }

    private func propagateProject() {
        projectInfoController.projectInfo = projectInfo
        customActionsController.projectInfo = projectInfo
        for controller in allToolControllers {
            controller.projectInfo = projectInfo
        }
    }

    func selectTab(index: Int) {
        if let tab = WorkspaceTab(rawValue: index) {
            selectedTab = tab
        }
    }

    func cancelAllWork() {
        systemDiagnosticsController.cancelActiveScan()
        for controller in allToolControllers {
            controller.cancel()
        }
    }
}
