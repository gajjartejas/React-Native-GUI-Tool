//
//  SettingsView.swift
//  ReactNativeGUITools
//

import SwiftUI

struct SettingsView: View {
    @ObservedObject var controller: SettingsController

    var body: some View {
        VStack(spacing: 0) {
            tabBar
            Divider()
            Group {
                switch controller.selectedTab {
                case .general:
                    GeneralSettingsView(controller: controller)
                case .locations:
                    LocationsSettingsView(controller: controller)
                case .drive:
                    DriveSettingsView(controller: controller)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            if let message = controller.statusMessage {
                let isSuccess = message.lowercased().hasPrefix("saved")
                Divider()
                HStack(spacing: DesignTokens.Spacing.s) {
                    Image(systemName: isSuccess ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(isSuccess ? DesignTokens.Colors.success : DesignTokens.Colors.warning)
                    Text(message)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textPrimary)
                    Spacer()
                    Button("Dismiss") { controller.statusMessage = nil }
                        .buttonStyle(.plain)
                        .font(DesignTokens.Typography.captionMedium)
                }
                .padding(.horizontal, DesignTokens.Spacing.m)
                .padding(.vertical, DesignTokens.Spacing.s)
                .background(DesignTokens.Colors.surfaceMuted)
            }
        }
        .background(DesignTokens.Colors.windowBackground)
        .tint(DesignTokens.Colors.accent)
        .frame(minWidth: 560, minHeight: 420)
    }

    private var tabBar: some View {
        HStack(spacing: DesignTokens.Spacing.s) {
            ForEach(SettingsTab.allCases) { tab in
                let isSelected = controller.selectedTab == tab
                Button {
                    controller.selectedTab = tab
                } label: {
                    VStack(spacing: DesignTokens.Spacing.xs) {
                        Image(systemName: tab.systemImage)
                            .font(.system(size: 16, weight: .medium))
                        Text(tab.rawValue)
                            .font(DesignTokens.Typography.captionMedium)
                    }
                    .foregroundStyle(isSelected ? DesignTokens.Colors.accent : DesignTokens.Colors.textSecondary)
                    .padding(.horizontal, DesignTokens.Spacing.m)
                    .padding(.vertical, DesignTokens.Spacing.s)
                    .background(isSelected ? DesignTokens.Colors.accentSubtle : Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.s))
                    .contentShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.s))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("settings.tab.\(tab.rawValue.lowercased())")
            }
            Spacer()
        }
        .padding(.horizontal, DesignTokens.Spacing.m)
        .padding(.vertical, DesignTokens.Spacing.s)
        .background(DesignTokens.Colors.surface)
    }
}

private struct GeneralSettingsView: View {
    @ObservedObject var controller: SettingsController

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.l) {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                    Text("Startup")
                        .font(DesignTokens.Typography.sectionTitle)
                        .foregroundStyle(DesignTokens.Colors.textPrimary)
                    Text("Control whether RnGuiTools opens automatically when you sign in to macOS.")
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }

                VStack(alignment: .leading, spacing: DesignTokens.Spacing.m) {
                    HStack(spacing: DesignTokens.Spacing.s) {
                        Toggle(
                            "Open RnGuiTools at login",
                            isOn: Binding(
                                get: { controller.isLoginEnabled },
                                set: { controller.setLoginEnabled($0) }
                            )
                        )
                        .disabled(controller.isLoginBusy)
                        .accessibilityIdentifier("settings.loginToggle")

                        if controller.isLoginBusy {
                            ProgressView()
                                .controlSize(.small)
                        }
                    }

                    HStack(alignment: .top, spacing: DesignTokens.Spacing.s) {
                        Image(systemName: statusIconName)
                            .foregroundStyle(statusColor)
                            .padding(.top, 1)
                        Text(controller.loginMessage)
                            .font(DesignTokens.Typography.body)
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("settings.loginMessage")
                    }
                    .padding(DesignTokens.Spacing.s + DesignTokens.Spacing.xs)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(DesignTokens.Colors.surfaceMuted)
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.s))

                    Button("Open Login Items Settings…") {
                        controller.openSystemLoginSettings()
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("settings.openLoginItemsButton")
                }
                .padding(DesignTokens.Spacing.m)
                .background(DesignTokens.Colors.surface)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.m))
                .overlay(
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.m)
                        .stroke(DesignTokens.Colors.border.opacity(0.6), lineWidth: 1)
                )

                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                    Text("Menu Bar & ADB")
                        .font(DesignTokens.Typography.sectionTitle)
                        .foregroundStyle(DesignTokens.Colors.textPrimary)
                    Text("Show connected Android devices in the status bar with automatic USB & Wi-Fi detection.")
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }

                VStack(alignment: .leading, spacing: DesignTokens.Spacing.m) {
                    Toggle(
                        "Show ADB menu in menu bar",
                        isOn: Binding(
                            get: { controller.showAdbStatusMenu },
                            set: { controller.setShowAdbStatusMenu($0) }
                        )
                    )
                    .accessibilityIdentifier("settings.adbMenuToggle")

                    Toggle(
                        "Notify when Android devices connect or disconnect",
                        isOn: Binding(
                            get: { controller.notifyAdbDeviceChanges },
                            set: { controller.setNotifyAdbDeviceChanges($0) }
                        )
                    )
                    .disabled(!controller.showAdbStatusMenu)
                    .accessibilityIdentifier("settings.adbNotifyToggle")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(DesignTokens.Spacing.m)
                .background(DesignTokens.Colors.surface)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.m))
                .overlay(
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.m)
                        .stroke(DesignTokens.Colors.border.opacity(0.6), lineWidth: 1)
                )
            }
            .padding(DesignTokens.Spacing.l)
        }
    }

    private var statusIconName: String {
        switch controller.loginState {
        case .enabled: return "checkmark.circle.fill"
        case .approvalRequired: return "exclamationmark.triangle.fill"
        case .unavailable: return "info.circle.fill"
        case .disabled: return "minus.circle"
        }
    }

    private var statusColor: Color {
        switch controller.loginState {
        case .enabled: return DesignTokens.Colors.success
        case .approvalRequired: return DesignTokens.Colors.warning
        case .unavailable: return DesignTokens.Colors.info
        case .disabled: return DesignTokens.Colors.textSecondary
        }
    }
}

private struct LocationsSettingsView: View {
    @ObservedObject var controller: SettingsController

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.m) {
                HStack {
                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                        Text("Default Developer Applications")
                            .font(DesignTokens.Typography.sectionTitle)
                            .foregroundStyle(DesignTokens.Colors.textPrimary)
                        Text("Choose which installed tools open from project menus and quick shortcuts.")
                            .font(DesignTokens.Typography.caption)
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                    }
                    Spacer()
                    if controller.isLoadingLocations {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Button {
                        controller.reloadLocations()
                    } label: {
                        Label("Rescan", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(controller.isLoadingLocations)
                }

                ToolLocationRow(
                    title: "Code Editor",
                    icon: "chevron.left.forwardslash.chevron.right",
                    options: controller.codeEditors,
                    selectedPath: controller.selectedCodeEditorPath,
                    pickerIdentifier: "settings.codeEditorPicker",
                    pathIdentifier: "settings.codeEditorPath",
                    onSelect: { controller.selectCodeEditor(path: $0) },
                    onReveal: { controller.revealToolInFinder(path: controller.selectedCodeEditorPath) }
                )

                ToolLocationRow(
                    title: "Xcode",
                    icon: "hammer",
                    options: controller.xcodeVersions,
                    selectedPath: controller.selectedXcodePath,
                    pickerIdentifier: "settings.xcodePicker",
                    pathIdentifier: "settings.xcodePath",
                    onSelect: { controller.selectXcode(path: $0) },
                    onReveal: { controller.revealToolInFinder(path: controller.selectedXcodePath) }
                )

                ToolLocationRow(
                    title: "Android Studio",
                    icon: "cpu",
                    options: controller.androidStudios,
                    selectedPath: controller.selectedAndroidStudioPath,
                    pickerIdentifier: "settings.androidStudioPicker",
                    pathIdentifier: "settings.androidStudioPath",
                    onSelect: { controller.selectAndroidStudio(path: $0) },
                    onReveal: { controller.revealToolInFinder(path: controller.selectedAndroidStudioPath) }
                )
            }
            .padding(DesignTokens.Spacing.l)
        }
    }
}

private struct DriveSettingsView: View {
    @ObservedObject var controller: SettingsController

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.m) {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                    Text("Auto Upload to Drive")
                        .font(DesignTokens.Typography.sectionTitle)
                        .foregroundStyle(DesignTokens.Colors.textPrimary)
                    Text("Automatically upload generated Android APKs and App Bundles with app version and SHA-256 checksum.")
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }

                VStack(alignment: .leading, spacing: DesignTokens.Spacing.m) {
                    Toggle(
                        "Auto-upload after Android APK / Bundle build",
                        isOn: Binding(
                            get: { controller.driveUpload.autoUploadAfterBuild },
                            set: {
                                var next = controller.driveUpload
                                next.autoUploadAfterBuild = $0
                                controller.updateDriveUpload(next)
                            }
                        )
                    )
                    .accessibilityIdentifier("settings.driveAutoUploadToggle")

                    Picker(
                        "Destination",
                        selection: Binding(
                            get: { controller.driveUpload.destinationKind },
                            set: {
                                var next = controller.driveUpload
                                next.destinationKind = $0
                                controller.updateDriveUpload(next)
                            }
                        )
                    ) {
                        ForEach(DriveUploadDestinationKind.allCases) { kind in
                            Text(kind.title).tag(kind)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("settings.driveDestinationPicker")

                    if controller.driveUpload.destinationKind == .syncedFolder {
                        HStack(spacing: DesignTokens.Spacing.s) {
                            Text(controller.driveUpload.folderPath.isEmpty ? "No Drive folder selected" : controller.driveUpload.folderPath)
                                .font(DesignTokens.Typography.captionMono)
                                .foregroundStyle(controller.driveUpload.folderPath.isEmpty ? DesignTokens.Colors.textTertiary : DesignTokens.Colors.textSecondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .accessibilityIdentifier("settings.driveFolderPath")

                            Button("Choose Folder…") {
                                controller.chooseDriveFolder()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .accessibilityIdentifier("settings.driveChooseFolderButton")
                        }
                    } else {
                        TextField(
                            "Google Drive Folder ID",
                            text: Binding(
                                get: { controller.driveUpload.driveFolderID },
                                set: {
                                    var next = controller.driveUpload
                                    next.driveFolderID = $0
                                    controller.updateDriveUpload(next)
                                }
                            )
                        )
                        .textFieldStyle(.roundedBorder)
                        .font(DesignTokens.Typography.bodyMono)
                        .accessibilityIdentifier("settings.driveFolderIdField")

                        HStack(spacing: DesignTokens.Spacing.s) {
                            SecureField("OAuth Access Token (stored in Keychain)", text: $controller.driveApiToken)
                                .textFieldStyle(.roundedBorder)
                                .font(DesignTokens.Typography.bodyMono)
                                .accessibilityIdentifier("settings.driveTokenField")

                            Button("Save Token") {
                                controller.saveDriveApiToken()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }

                    Toggle(
                        "Include .sha256 checksum sidecar file",
                        isOn: Binding(
                            get: { controller.driveUpload.includeChecksumFile },
                            set: {
                                var next = controller.driveUpload
                                next.includeChecksumFile = $0
                                controller.updateDriveUpload(next)
                            }
                        )
                    )
                    .accessibilityIdentifier("settings.driveChecksumToggle")
                }
                .padding(DesignTokens.Spacing.m)
                .background(DesignTokens.Colors.surface)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.m))
                .overlay(
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.m)
                        .stroke(DesignTokens.Colors.border.opacity(0.6), lineWidth: 1)
                )
            }
            .padding(DesignTokens.Spacing.l)
        }
    }
}

private struct ToolLocationRow: View {
    let title: String
    let icon: String
    let options: [PathVersion]
    let selectedPath: String
    let pickerIdentifier: String
    let pathIdentifier: String
    let onSelect: (String) -> Void
    let onReveal: () -> Void

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.s) {
            HStack(spacing: DesignTokens.Spacing.s) {
                Image(systemName: icon)
                    .foregroundStyle(DesignTokens.Colors.accent)
                    .frame(width: 18)
                Text(title)
                    .font(DesignTokens.Typography.itemTitle)
                    .foregroundStyle(DesignTokens.Colors.textPrimary)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .frame(minWidth: 120, alignment: .leading)

            Text(selectedPath.isEmpty ? "Not configured" : selectedPath)
                .font(DesignTokens.Typography.captionMono)
                .foregroundStyle(selectedPath.isEmpty ? DesignTokens.Colors.textTertiary : DesignTokens.Colors.textSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(-1)
                .help(selectedPath.isEmpty ? "No application selected" : selectedPath)
                .accessibilityIdentifier(pathIdentifier)

            if options.isEmpty {
                Text("Not found")
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                    .fixedSize(horizontal: true, vertical: false)
                    .help("No compatible apps found in /Applications")
            } else {
                Picker(
                    title,
                    selection: Binding(
                        get: { selectedPath },
                        set: { onSelect($0) }
                    )
                ) {
                    if selectedPath.isEmpty {
                        Text("Select \(title)…").tag("")
                    }
                    ForEach(options, id: \.path) { option in
                        Text(option.nameAndVersion).tag(option.path)
                    }
                }
                .labelsHidden()
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier(pickerIdentifier)
            }

            Button(action: onReveal) {
                Image(systemName: "folder")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(selectedPath.isEmpty)
            .help(selectedPath.isEmpty ? "Show in Finder" : "Show in Finder: \(selectedPath)")
            .accessibilityLabel("Show \(title) in Finder")
        }
        .frame(minHeight: 24)
        .padding(.horizontal, DesignTokens.Spacing.m)
        .padding(.vertical, DesignTokens.Spacing.s)
        .background(DesignTokens.Colors.surface)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.m))
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.m)
                .stroke(DesignTokens.Colors.border.opacity(0.6), lineWidth: 1)
        )
    }
}
