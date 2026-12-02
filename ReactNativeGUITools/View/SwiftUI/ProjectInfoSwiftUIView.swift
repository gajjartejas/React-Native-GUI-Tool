//
//  ProjectInfoSwiftUIView.swift
//  ReactNativeGUITools
//

import SwiftUI

struct ProjectInfoSwiftUIView: View {
    @ObservedObject var controller: ProjectInfoController

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.s + DesignTokens.Spacing.xs) {
            headerSection
            shortcutsBar
            summarySection
            dependenciesSection
            statusFooter
        }
        .padding(DesignTokens.Spacing.m)
        .background(DesignTokens.Colors.windowBackground)
        .tint(DesignTokens.Colors.accent)
        .frame(minWidth: 420, minHeight: 380)
        .background(
            Button("") { controller.triggerShortcut(.refresh) }
                .keyboardShortcut("r", modifiers: .command)
                .hidden()
        )
    }

    private var headerSection: some View {
        HStack(spacing: DesignTokens.Spacing.s) {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                Text(controller.projectInfo?.name ?? "Project Info")
                    .font(DesignTokens.Typography.windowTitle)
                    .foregroundStyle(DesignTokens.Colors.textPrimary)
                if let path = controller.projectInfo?.path {
                    Text(path)
                        .font(DesignTokens.Typography.captionMono)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }
            }
            Spacer()
            if controller.isLoading {
                ProgressView()
                    .controlSize(.small)
            }
        }
    }

    private var shortcutsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DesignTokens.Spacing.s) {
                ForEach(ProjectShortcut.allCases, id: \.rawValue) { shortcut in
                    Button {
                        controller.triggerShortcut(shortcut)
                    } label: {
                        Label(shortcut.rawValue, systemImage: iconName(for: shortcut))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(controller.projectInfo == nil)
                    .accessibilityIdentifier("projectInfo.shortcut.\(shortcut.rawValue)")
                }
            }
        }
    }

    private var summarySection: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text("Manifest & Native Identifiers")
                .font(DesignTokens.Typography.captionMedium)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
            ScrollView {
                Text(controller.summaryText.isEmpty ? "No metadata loaded." : controller.summaryText)
                    .font(DesignTokens.Typography.bodyMono)
                    .foregroundStyle(DesignTokens.Colors.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(DesignTokens.Spacing.s + DesignTokens.Spacing.xs)
            }
            .frame(height: 156)
            .background(DesignTokens.Colors.consoleBackground)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.s))
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.s)
                    .stroke(DesignTokens.Colors.border.opacity(0.6), lineWidth: 1)
            )
            .accessibilityIdentifier("projectInfo.summary")
        }
    }

    private var dependenciesSection: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.s) {
            HStack(spacing: DesignTokens.Spacing.s) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                    .font(.system(size: 12))
                TextField("Search dependencies, versions or scope", text: $controller.searchQuery)
                    .textFieldStyle(.plain)
                    .font(DesignTokens.Typography.body)
                    .accessibilityIdentifier("projectInfo.dependencySearch")
                if !controller.searchQuery.isEmpty {
                    Button {
                        controller.clearSearch()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear dependency search")
                }
            }
            .padding(.horizontal, DesignTokens.Spacing.s + DesignTokens.Spacing.xs)
            .padding(.vertical, DesignTokens.Spacing.s)
            .background(DesignTokens.Colors.surfaceElevated)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.s))
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.s)
                    .stroke(DesignTokens.Colors.border.opacity(0.6), lineWidth: 1)
            )

            VStack(spacing: 0) {
                HStack {
                    Text("Dependency")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("Version")
                        .frame(width: 140, alignment: .leading)
                    Text("Scope")
                        .frame(width: 128, alignment: .leading)
                }
                .font(DesignTokens.Typography.captionMedium)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .padding(.horizontal, DesignTokens.Spacing.s + DesignTokens.Spacing.xs)
                .padding(.vertical, DesignTokens.Spacing.s)
                .background(DesignTokens.Colors.surfaceMuted)

                Divider()

                if controller.filteredDependencies.isEmpty {
                    Text(controller.metadata == nil ? "Dependencies will appear once metadata loads." : "No dependencies match \"\(controller.searchQuery)\".")
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textTertiary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(DesignTokens.Spacing.m)
                } else {
                    List(controller.filteredDependencies, id: \.name) { dep in
                        HStack {
                            Text(dep.name)
                                .font(DesignTokens.Typography.body)
                                .foregroundStyle(DesignTokens.Colors.textPrimary)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(dep.version)
                                .font(DesignTokens.Typography.captionMono)
                                .foregroundStyle(DesignTokens.Colors.textSecondary)
                                .lineLimit(1)
                                .frame(width: 140, alignment: .leading)
                            Text(dep.scope)
                                .font(DesignTokens.Typography.captionMedium)
                                .foregroundStyle(DesignTokens.Colors.textSecondary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, DesignTokens.Spacing.s)
                                .padding(.vertical, 2)
                                .background(DesignTokens.Colors.surfaceMuted)
                                .clipShape(Capsule())
                                .frame(width: 128, alignment: .leading)
                        }
                        .padding(.vertical, 2)
                    }
                    .listStyle(.plain)
                    .accessibilityIdentifier("projectInfo.dependencyTable")
                }
            }
            .background(DesignTokens.Colors.surface)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.s))
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.s)
                    .stroke(DesignTokens.Colors.border.opacity(0.6), lineWidth: 1)
            )
        }
    }

    private var statusFooter: some View {
        Text(controller.statusText)
            .font(DesignTokens.Typography.caption)
            .foregroundStyle(DesignTokens.Colors.textSecondary)
            .lineLimit(2)
            .accessibilityIdentifier("projectInfo.status")
    }

    private func iconName(for shortcut: ProjectShortcut) -> String {
        switch shortcut {
        case .finder: return "folder"
        case .terminal: return "terminal"
        case .editor: return "chevron.left.forwardslash.chevron.right"
        case .xcode: return "hammer"
        case .android: return "cpu"
        case .refresh: return "arrow.clockwise"
        }
    }
}
