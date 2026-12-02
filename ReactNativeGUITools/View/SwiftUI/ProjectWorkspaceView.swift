//
//  ProjectWorkspaceView.swift
//  ReactNativeGUITools
//

import SwiftUI

struct ProjectWorkspaceView: View {
    @ObservedObject var controller: ProjectWorkspaceController

    var body: some View {
        NavigationSplitView {
            List(selection: $controller.selectedTab) {
                ForEach(WorkspaceSection.defaultSections) { section in
                    Section(section.title) {
                        ForEach(section.tabs) { tab in
                            Label(tab.title, systemImage: tab.symbolName)
                                .font(DesignTokens.Typography.body)
                                .tag(tab)
                                .accessibilityIdentifier("workspace.sidebar.\(tab.rawValue)")
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 185, ideal: 215, max: 260)
            .accessibilityIdentifier("workspace.sidebar")
        } detail: {
            detailView
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .tint(DesignTokens.Colors.accent)
        .frame(minWidth: 720, minHeight: 500)
    }

    @ViewBuilder
    private var detailView: some View {
        switch controller.selectedTab {
        case .projectInfo:
            ProjectInfoSwiftUIView(controller: controller.projectInfoController)
        case .npm:
            ToolConsoleSwiftUIView(controller: controller.npmController)
        case .yarn:
            ToolConsoleSwiftUIView(controller: controller.yarnController)
        case .generateBuild:
            ToolConsoleSwiftUIView(controller: controller.buildController)
        case .customActions:
            CustomActionsView(controller: controller.customActionsController)
        }
    }
}
