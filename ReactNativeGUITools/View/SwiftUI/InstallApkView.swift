//
//  InstallApkView.swift
//  ReactNativeGUITools
//

import SwiftUI
import UniformTypeIdentifiers

struct InstallApkView: View {
    @ObservedObject var controller: InstallApkController
    @State private var isDropTargeted = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.m) {
                deviceBar
                apkInstallCard
                packagesCard
                if let status = controller.statusMessage {
                    statusBanner(status, isError: controller.statusIsError)
                }
                if !controller.consoleOutput.isEmpty {
                    consoleCard
                }
            }
            .padding(DesignTokens.Spacing.l)
        }
        .background(DesignTokens.Colors.windowBackground)
        .tint(DesignTokens.Colors.accent)
        .onAppear {
            if controller.devices.isEmpty {
                controller.refreshDevices()
            }
        }
    }

    private var deviceBar: some View {
        HStack(spacing: DesignTokens.Spacing.s) {
            Image(systemName: "cable.connector")
                .foregroundStyle(DesignTokens.Colors.accent)
            Text("Target Device")
                .font(DesignTokens.Typography.itemTitle)

            if controller.onlineDevices.isEmpty {
                Text("No online devices")
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            } else {
                Picker("Device", selection: $controller.selectedDeviceSerial) {
                    ForEach(controller.onlineDevices, id: \.serial) { device in
                        Text("\(device.model == "Unknown model" ? device.serial : device.model) (\(device.serial))").tag(device.serial)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 280)
                .accessibilityIdentifier("installApk.devicePicker")
            }

            Spacer()

            if controller.isBusy {
                ProgressView()
                    .controlSize(.small)
            }

            Button {
                controller.refreshDevices()
            } label: {
                Label("Refresh", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(controller.isBusy)
            .accessibilityIdentifier("installApk.refreshDevicesButton")
        }
        .padding(DesignTokens.Spacing.m)
        .background(DesignTokens.Colors.surface)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.m))
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.m)
                .stroke(DesignTokens.Colors.border.opacity(0.6), lineWidth: 1)
        )
    }

    private var apkInstallCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.s) {
            HStack {
                Text("Install APK")
                    .font(DesignTokens.Typography.sectionTitle)
                    .foregroundStyle(DesignTokens.Colors.textPrimary)
                Spacer()
                Button("Choose APK…") {
                    controller.chooseApkFile()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityIdentifier("installApk.chooseFileButton")
            }

            VStack(spacing: DesignTokens.Spacing.xs) {
                Image(systemName: controller.selectedApkPath.isEmpty ? "arrow.down.doc" : "doc.badge.gearshape")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(isDropTargeted || !controller.selectedApkPath.isEmpty ? DesignTokens.Colors.accent : DesignTokens.Colors.textTertiary)

                Text(
                    controller.selectedApkPath.isEmpty
                        ? "Drag & drop an .apk file here"
                        : URL(fileURLWithPath: controller.selectedApkPath).lastPathComponent
                )
                .font(DesignTokens.Typography.itemTitle)
                .foregroundStyle(DesignTokens.Colors.textPrimary)

                if !controller.selectedApkPath.isEmpty {
                    Text(controller.selectedApkPath)
                        .font(DesignTokens.Typography.captionMono)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .accessibilityIdentifier("installApk.selectedApkPath")
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, DesignTokens.Spacing.m)
            .padding(.horizontal, DesignTokens.Spacing.s)
            .background(isDropTargeted ? DesignTokens.Colors.accentSubtle : DesignTokens.Colors.surfaceMuted)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.s))
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.s)
                    .strokeBorder(
                        isDropTargeted ? DesignTokens.Colors.accent : DesignTokens.Colors.border,
                        style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                    )
            )
            .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                controller.handleApkDrop(providers: providers)
            }

            HStack(spacing: DesignTokens.Spacing.m) {
                Toggle("Replace existing (-r)", isOn: $controller.replaceExisting)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                Toggle("Grant permissions (-g)", isOn: $controller.grantPermissions)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)

                Spacer()

                Button {
                    controller.installSelectedApk()
                } label: {
                    Label("Install APK", systemImage: "arrow.down.app")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(controller.selectedApkPath.isEmpty || controller.selectedDevice == nil || controller.isBusy)
                .accessibilityIdentifier("installApk.installButton")
            }
        }
        .padding(DesignTokens.Spacing.m)
        .background(DesignTokens.Colors.surface)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.m))
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.m)
                .stroke(DesignTokens.Colors.border.opacity(0.6), lineWidth: 1)
        )
    }

    private var packagesCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.s) {
            HStack(spacing: DesignTokens.Spacing.s) {
                Text("Installed Packages")
                    .font(DesignTokens.Typography.sectionTitle)
                    .foregroundStyle(DesignTokens.Colors.textPrimary)

                if !controller.allPackages.isEmpty {
                    Text("\(controller.filteredPackages.count)")
                        .font(DesignTokens.Typography.captionMono)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(DesignTokens.Colors.surfaceMuted)
                        .clipShape(Capsule())
                }

                Spacer()

                Toggle("3rd-party", isOn: $controller.thirdPartyOnly)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)

                Button {
                    controller.loadPackages()
                } label: {
                    Label("Load Packages", systemImage: "shippingbox")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(controller.selectedDevice == nil || controller.isBusy)
                .accessibilityIdentifier("installApk.loadPackagesButton")
            }

            TextField("Filter packages (e.g. com.example)", text: $controller.packageSearchQuery)
                .textFieldStyle(.roundedBorder)
                .font(DesignTokens.Typography.bodyMono)
                .accessibilityIdentifier("installApk.packageSearchField")

            if controller.filteredPackages.isEmpty {
                Text(controller.allPackages.isEmpty ? "Load packages from the selected device to inspect, export, or uninstall." : "No packages match \"\(controller.packageSearchQuery)\".")
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                    .padding(.vertical, DesignTokens.Spacing.s)
            } else {
                VStack(spacing: DesignTokens.Spacing.xs) {
                    ForEach(controller.filteredPackages) { pkg in
                        HStack(spacing: DesignTokens.Spacing.s) {
                            Text(pkg.packageName)
                                .font(DesignTokens.Typography.bodyMono)
                                .foregroundStyle(DesignTokens.Colors.textPrimary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .help(pkg.apkPath ?? pkg.packageName)

                            Spacer()

                            Button {
                                controller.exportApk(for: pkg)
                            } label: {
                                Label("APK", systemImage: "square.and.arrow.down")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                            .help("Export APK to folder")

                            Button {
                                controller.exportData(for: pkg)
                            } label: {
                                Label("Data", systemImage: "tray.and.arrow.down")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                            .help("Export debuggable app data (.tar)")

                            Button {
                                controller.uninstallPackage(pkg)
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(DesignTokens.Colors.error)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                            .help("Uninstall \(pkg.packageName)")
                        }
                        .padding(.horizontal, DesignTokens.Spacing.s)
                        .padding(.vertical, 6)
                        .background(DesignTokens.Colors.surfaceMuted)
                        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.s))
                    }
                }
            }
        }
        .padding(DesignTokens.Spacing.m)
        .background(DesignTokens.Colors.surface)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.m))
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.m)
                .stroke(DesignTokens.Colors.border.opacity(0.6), lineWidth: 1)
        )
    }

    private func statusBanner(_ text: String, isError: Bool) -> some View {
        HStack(spacing: DesignTokens.Spacing.s) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? DesignTokens.Colors.error : DesignTokens.Colors.success)
            Text(text)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textPrimary)
                .accessibilityIdentifier("installApk.statusMessage")
            Spacer()
        }
        .padding(DesignTokens.Spacing.s)
        .background(DesignTokens.Colors.surfaceMuted)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.s))
    }

    private var consoleCard: some View {
        ScrollView {
            Text(controller.consoleOutput)
                .font(DesignTokens.Typography.captionMono)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
        }
        .frame(maxHeight: 110)
        .padding(DesignTokens.Spacing.s)
        .background(DesignTokens.Colors.consoleBackground)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.s))
    }
}
