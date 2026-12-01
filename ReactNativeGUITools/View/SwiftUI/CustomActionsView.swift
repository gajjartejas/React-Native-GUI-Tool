//
//  CustomActionsView.swift
//  ReactNativeGUITools
//

import SwiftUI

struct CustomActionsView: View {
    @ObservedObject var controller: CustomActionsController
    @State private var reorder = RowReorderState()
    @FocusState private var isActionListFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()
            contentArea
            if let message = controller.statusMessage {
                Divider()
                HStack(spacing: DesignTokens.Spacing.s) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(DesignTokens.Colors.warning)
                    Text(message)
                        .font(DesignTokens.Typography.caption)
                    Spacer()
                    Button("Dismiss") { controller.statusMessage = nil }
                        .buttonStyle(.plain)
                        .font(DesignTokens.Typography.captionMedium)
                }
                .padding(.horizontal, DesignTokens.Spacing.m)
                .padding(.vertical, DesignTokens.Spacing.s)
                .background(DesignTokens.Colors.surfaceMuted)
            }
            Divider()
            bottomBar
        }
        .background(DesignTokens.Colors.windowBackground)
        .tint(DesignTokens.Colors.accent)
        .sheet(isPresented: $controller.isPresentingEditor) {
            CustomActionEditorSheet(controller: controller)
        }
    }

    private var headerBar: some View {
        HStack(spacing: DesignTokens.Spacing.s) {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                Text("Custom Actions")
                    .font(DesignTokens.Typography.sectionTitle)
                    .foregroundStyle(DesignTokens.Colors.textPrimary)
                Text("Saved per project and available in both the project context menu and status menu.")
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
            Spacer()
            Button {
                controller.beginAdd()
            } label: {
                Label("Add Action", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .disabled(controller.projectInfo == nil)
            .accessibilityIdentifier("customActions.addButton")
        }
        .padding(.horizontal, DesignTokens.Spacing.m)
        .padding(.vertical, DesignTokens.Spacing.s + DesignTokens.Spacing.xs)
    }

    @ViewBuilder
    private var contentArea: some View {
        if controller.projectInfo == nil {
            VStack(spacing: DesignTokens.Spacing.s) {
                Image(systemName: "folder")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
                Text("Open a project to manage custom actions.")
                    .font(DesignTokens.Typography.body)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if controller.scripts.isEmpty {
            VStack(spacing: DesignTokens.Spacing.m) {
                Image(systemName: "terminal")
                    .font(.system(size: 32, weight: .light))
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
                VStack(spacing: DesignTokens.Spacing.xs) {
                    Text("No Custom Actions Yet")
                        .font(DesignTokens.Typography.sectionTitle)
                        .foregroundStyle(DesignTokens.Colors.textPrimary)
                    Text("Create reusable shell commands or link scripts relative to $PROJECT_ROOT.")
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }
                Button("Add Custom Action…") {
                    controller.beginAdd()
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(DesignTokens.Spacing.xl)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityIdentifier("customActions.emptyView")
        } else {
            List(selection: $controller.selectedScriptID) {
                ForEach(controller.scripts, id: \.id) { script in
                    HStack(spacing: DesignTokens.Spacing.s + DesignTokens.Spacing.xs) {
                        Image(systemName: script.isFileScript ? "doc.text" : "terminal")
                            .foregroundStyle(DesignTokens.Colors.accent)
                            .frame(width: 20)

                        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                            HStack(spacing: DesignTokens.Spacing.s) {
                                Text(script.name)
                                    .font(DesignTokens.Typography.itemTitle)
                                    .foregroundStyle(DesignTokens.Colors.textPrimary)
                                Text(script.isFileScript ? "Script File" : "Command")
                                    .font(DesignTokens.Typography.captionMedium)
                                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                                    .padding(.horizontal, DesignTokens.Spacing.xs + 2)
                                    .padding(.vertical, 1)
                                    .background(DesignTokens.Colors.surfaceMuted)
                                    .clipShape(Capsule())
                            }
                            Text(script.script)
                                .font(DesignTokens.Typography.captionMono)
                                .foregroundStyle(DesignTokens.Colors.textSecondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        Spacer()

                        Button {
                            controller.runScript(id: script.id)
                        } label: {
                            Label("Run", systemImage: "play.fill")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help("Run in Terminal")
                        .accessibilityIdentifier("customActions.runButton.\(script.id)")
                    }
                    .padding(.vertical, DesignTokens.Spacing.xs)
                    .contentShape(Rectangle())
                    .modifier(ListRowActivation(
                        select: {
                            controller.selectedScriptID = script.id
                            isActionListFocused = true
                        },
                        activate: { controller.beginEdit(id: script.id) }
                    ))
                    .modifier(ReorderableRow(id: script.id, isEnabled: controller.scripts.count > 1, state: $reorder) { target, after in
                        controller.moveScript(id: script.id, relativeTo: target, after: after)
                    })
                    .tag(script.id)
                    .contextMenu {
                        Button("Run in Terminal") { controller.runScript(id: script.id) }
                        Button("Edit…") { controller.beginEdit(id: script.id) }
                        Divider()
                        Button("Remove", role: .destructive) { controller.remove(id: script.id) }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("customActions.row.\(script.id)")
                }
            }
            .listStyle(.inset)
            .focused($isActionListFocused)
            .onDeleteCommand {
                controller.removeSelected()
            }
            .accessibilityIdentifier("customActions.list")
        }
    }

    private var bottomBar: some View {
        HStack(spacing: DesignTokens.Spacing.s) {
            Button("Edit…") {
                controller.beginEditSelected()
            }
            .buttonStyle(.bordered)
            .disabled(!controller.canEditOrRemove)
            .accessibilityIdentifier("customActions.editButton")

            Button("Remove") {
                controller.removeSelected()
            }
            .buttonStyle(.bordered)
            .disabled(!controller.canEditOrRemove)
            .accessibilityIdentifier("customActions.removeButton")

            Spacer()

            HStack(spacing: DesignTokens.Spacing.xs) {
                Button {
                    controller.moveSelectedUp()
                } label: {
                    Image(systemName: "chevron.up")
                }
                .buttonStyle(.bordered)
                .disabled(!controller.canMoveUp)
                .help("Move up")
                .accessibilityLabel("Move custom action up")
                .accessibilityIdentifier("customActions.moveUpButton")

                Button {
                    controller.moveSelectedDown()
                } label: {
                    Image(systemName: "chevron.down")
                }
                .buttonStyle(.bordered)
                .disabled(!controller.canMoveDown)
                .help("Move down")
                .accessibilityLabel("Move custom action down")
                .accessibilityIdentifier("customActions.moveDownButton")
            }
        }
        .padding(.horizontal, DesignTokens.Spacing.m)
        .padding(.vertical, DesignTokens.Spacing.s)
    }
}

struct CustomActionEditorSheet: View {
    @ObservedObject var controller: CustomActionsController
    @FocusState private var focusedField: Field?

    enum Field {
        case name
        case script
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.m) {
            Text(controller.editingScriptID == nil ? "New Custom Action" : "Edit Custom Action")
                .font(DesignTokens.Typography.windowTitle)
                .foregroundStyle(DesignTokens.Colors.textPrimary)

            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                Text("Menu Name")
                    .font(DesignTokens.Typography.captionMedium)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                TextField("e.g. Clean Watchman & Start", text: $controller.editorName)
                    .textFieldStyle(.roundedBorder)
                    .focused($focusedField, equals: .name)
                    .accessibilityLabel("Menu Name")
                    .accessibilityIdentifier("customActionEditor.nameField")
            }

            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                Text("Shell Command or Script Path")
                    .font(DesignTokens.Typography.captionMedium)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                HStack(spacing: DesignTokens.Spacing.s) {
                    TextField("e.g. $PROJECT_ROOT/scripts/setup.sh", text: $controller.editorScript)
                        .textFieldStyle(.roundedBorder)
                        .font(DesignTokens.Typography.bodyMono)
                        .focused($focusedField, equals: .script)
                        .accessibilityLabel("Shell Command or Script Path")
                        .accessibilityIdentifier("customActionEditor.scriptField")
                    Button("Browse…") {
                        controller.browseScript()
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("customActionEditor.browseButton")
                }
                Text("Commands run with PROJECT_ROOT set to the project directory.")
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }

            if let error = controller.editorError {
                HStack(spacing: DesignTokens.Spacing.s) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(DesignTokens.Colors.error)
                    Text(error)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.error)
                }
                .accessibilityIdentifier("customActionEditor.errorText")
            }

            HStack {
                Spacer()
                Button("Cancel") {
                    controller.cancelEditor()
                }
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("customActionEditor.cancelButton")

                Button(controller.editingScriptID == nil ? "Add Action" : "Save Changes") {
                    if !controller.saveEditor() {
                        if controller.editorName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            focusedField = .name
                        } else {
                            focusedField = .script
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("customActionEditor.saveButton")
            }
        }
        .padding(DesignTokens.Spacing.l)
        .frame(width: 460)
        .background(DesignTokens.Colors.windowBackground)
        .tint(DesignTokens.Colors.accent)
        .onAppear {
            focusedField = .name
        }
    }
}
