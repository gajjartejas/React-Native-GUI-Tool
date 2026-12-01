//
//  ProjectWorkspaceController.swift
//  ReactNativeGUITools
//

import Combine
import Foundation

enum WorkspaceTab: Int, CaseIterable, Identifiable {
    case projectInfo = 0
    case npm = 2
    case yarn = 3
    case generateBuild = 4
    case customActions = 12

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .projectInfo: return "Project Info"
        case .npm: return "NPM"
        case .yarn: return "Yarn"
        case .generateBuild: return "Generate Build"
        case .customActions: return "Custom Actions"
        }
    }

    var symbolName: String {
        switch self {
        case .projectInfo: return "info.circle"
        case .npm: return "shippingbox"
        case .yarn: return "cube.box"
        case .generateBuild: return "hammer"
        case .customActions: return "bolt.square"
        }
    }
}

struct WorkspaceSection: Identifiable {
    let id: String
    let title: String
    let tabs: [WorkspaceTab]

    static let defaultSections: [WorkspaceSection] = [
        WorkspaceSection(id: "info", title: "Info", tabs: [.projectInfo]),
        WorkspaceSection(id: "package", title: "Package Manager", tabs: [.npm, .yarn]),
        WorkspaceSection(id: "tools", title: "Tools", tabs: [.generateBuild]),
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
    let customActionsController = CustomActionsController()

    let npmController = ToolKind.npm.makeController()
    let yarnController = ToolKind.yarn.makeController()
    let buildController = ToolKind.build.makeController()

    private var allToolControllers: [ToolSessionController] {
        [npmController, yarnController, buildController]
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
        for controller in allToolControllers {
            controller.cancel()
        }
    }
}
