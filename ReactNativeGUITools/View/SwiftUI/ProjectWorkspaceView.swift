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
        .onReceive(controller.$selectedTab) { tab in
            if tab == .systemInfo {
                controller.systemDiagnosticsController.scanIfNeeded()
            } else {
                controller.systemDiagnosticsController.cancelActiveScan()
            }
        }
    }

    @ViewBuilder
    private var detailView: some View {
        switch controller.selectedTab {
        case .projectInfo:
            ProjectInfoSwiftUIView(controller: controller.projectInfoController)
        case .systemInfo:
            SystemInfoSwiftUIView(controller: controller.systemDiagnosticsController)
                .onAppear {
                    controller.systemDiagnosticsController.scanIfNeeded()
                }
        case .npm:
            ToolConsoleSwiftUIView(controller: controller.npmController)
        case .yarn:
            ToolConsoleSwiftUIView(controller: controller.yarnController)
        case .generateBuild:
            ToolConsoleSwiftUIView(controller: controller.buildController)
        case .adb:
            ToolConsoleSwiftUIView(controller: controller.adbController)
        case .scrcpy:
            ToolConsoleSwiftUIView(controller: controller.scrcpyController)
        case .apktool:
            ToolPlaceholderView(
                title: "APK Tool",
                symbolName: "doc.zipper",
                description: "APK decompilation and inspection was a placeholder in the baseline app and has not been implemented yet."
            )
        case .bundletool:
            ToolConsoleSwiftUIView(controller: controller.bundletoolController)
        case .keytool:
            ToolConsoleSwiftUIView(controller: controller.keytoolController)
        case .fcmNotification:
            ToolPlaceholderView(
                title: "FCM Notification",
                symbolName: "bell.badge",
                description: "Firebase Cloud Messaging test dispatch was a placeholder in the baseline app and has not been implemented yet."
            )
        case .iapReceipt:
            ToolPlaceholderView(
                title: "Decrypt IAP Receipt",
                symbolName: "doc.text.magnifyingglass",
                description: "In-App Purchase receipt decoding was a placeholder in the baseline app and has not been implemented yet."
            )
        case .customActions:
            CustomActionsView(controller: controller.customActionsController)
        }
    }
}

struct ToolPlaceholderView: View {
    let title: String
    let symbolName: String
    let description: String

    var body: some View {
        VStack(spacing: DesignTokens.Spacing.m) {
            Image(systemName: symbolName)
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(DesignTokens.Colors.textTertiary)
            Text(title)
                .font(DesignTokens.Typography.windowTitle)
                .foregroundStyle(DesignTokens.Colors.textPrimary)
            Text(description)
                .font(DesignTokens.Typography.body)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            Text("Not Yet Implemented")
                .font(DesignTokens.Typography.captionMedium)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .padding(.horizontal, DesignTokens.Spacing.s + DesignTokens.Spacing.xs)
                .padding(.vertical, DesignTokens.Spacing.xs)
                .background(DesignTokens.Colors.surfaceMuted)
                .clipShape(Capsule())
        }
        .padding(DesignTokens.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DesignTokens.Colors.windowBackground)
    }
}
