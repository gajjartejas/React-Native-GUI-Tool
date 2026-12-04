//
//  AdbStatusPopoverView.swift
//  ReactNativeGUITools
//

import SwiftUI

struct AdbStatusPopoverView: View {
    @ObservedObject var controller: AdbStatusBarController

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()

            if controller.isWirelessConnectExpanded {
                wirelessConnectBar
                Divider()
            }

            if let banner = controller.actionFeedback ?? controller.lastEventBanner {
                feedbackBanner(
                    text: banner,
                    isError: controller.actionFeedback != nil && controller.actionFeedbackIsError
                )
                Divider()
            }

            if !controller.devices.isEmpty || controller.isCustomPresetEditorVisible {
                scrcpyPresetBar
                Divider()
            }

            if controller.isCustomPresetEditorVisible {
                customPresetEditor
                Divider()
            }

            deviceListContent

            Divider()
            footer
        }
        .frame(width: 400)
        .background(DesignTokens.Colors.windowBackground)
        .tint(DesignTokens.Colors.accent)
    }

    private var header: some View {
        HStack(spacing: DesignTokens.Spacing.s) {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                HStack(spacing: DesignTokens.Spacing.s) {
                    Text("Android Devices")
                        .font(DesignTokens.Typography.sectionTitle)
                        .foregroundStyle(DesignTokens.Colors.textPrimary)

                    if !controller.devices.isEmpty {
                        Text("\(controller.onlineCount)/\(controller.devices.count)")
                            .font(DesignTokens.Typography.captionMedium)
                            .foregroundStyle(controller.onlineCount > 0 ? DesignTokens.Colors.success : DesignTokens.Colors.textSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(DesignTokens.Colors.surfaceMuted)
                            .clipShape(Capsule())
                    }
                }

                HStack(spacing: 5) {
                    Circle()
                        .fill(controller.adbAvailable ? DesignTokens.Colors.success : DesignTokens.Colors.warning)
                        .frame(width: 6, height: 6)
                    Text(controller.adbAvailable ? "USB & wireless auto-detect active" : "ADB executable not found")
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }
            }

            Spacer()

            Button {
                withAnimation(.easeInOut(duration: 0.15)) {
                    controller.toggleWirelessPanel()
                }
            } label: {
                Image(systemName: "wifi")
                    .foregroundStyle(controller.isWirelessConnectExpanded ? DesignTokens.Colors.accent : DesignTokens.Colors.textSecondary)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("Connect over Wi-Fi (Wireless Debugging)")
            .accessibilityIdentifier("adbPopover.wirelessButton")

            Button {
                controller.toggleNotifyDeviceChanges()
            } label: {
                Image(systemName: controller.notifyDeviceChanges ? "bell.fill" : "bell.slash")
                    .foregroundStyle(controller.notifyDeviceChanges ? DesignTokens.Colors.accent : DesignTokens.Colors.textSecondary)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help(controller.notifyDeviceChanges ? "Device notifications enabled" : "Device notifications muted")
            .accessibilityIdentifier("adbPopover.notifyButton")

            Button {
                controller.refreshDevices()
            } label: {
                if controller.isRefreshing {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: "arrow.clockwise")
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("Refresh devices")
            .accessibilityIdentifier("adbPopover.refreshButton")
        }
        .padding(.horizontal, DesignTokens.Spacing.m)
        .padding(.vertical, DesignTokens.Spacing.s + DesignTokens.Spacing.xs)
        .background(DesignTokens.Colors.surface)
    }

    private var wirelessConnectBar: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.s) {
            Picker(
                "Wireless Mode",
                selection: Binding(
                    get: { controller.wirelessMode },
                    set: { controller.setWirelessMode($0) }
                )
            ) {
                ForEach(AdbWirelessMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .accessibilityIdentifier("adbPopover.wirelessModePicker")

            switch controller.wirelessMode {
            case .connect:
                HStack(spacing: DesignTokens.Spacing.s) {
                    Image(systemName: "wifi")
                        .foregroundStyle(DesignTokens.Colors.accent)
                    TextField("Host or IP:port (e.g. 192.168.1.42:5555)", text: $controller.wirelessHostInput)
                        .textFieldStyle(.roundedBorder)
                        .font(DesignTokens.Typography.bodyMono)
                        .onSubmit {
                            controller.connectWirelessDevice()
                        }
                        .accessibilityIdentifier("adbPopover.wirelessHostField")

                    Button("Connect") {
                        controller.connectWirelessDevice()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(controller.wirelessHostInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("adbPopover.wirelessConnectSubmit")
                }

            case .pairQR:
                HStack(alignment: .center, spacing: DesignTokens.Spacing.m) {
                    if let qrImage = controller.qrPairingImage {
                        Image(nsImage: qrImage)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 112, height: 112)
                            .padding(6)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.s))
                            .accessibilityIdentifier("adbPopover.qrCodeImage")
                    } else {
                        RoundedRectangle(cornerRadius: DesignTokens.Radius.s)
                            .fill(DesignTokens.Colors.surface)
                            .frame(width: 124, height: 124)
                            .overlay(ProgressView().controlSize(.small))
                    }

                    VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                        Text("Pair with QR Code")
                            .font(DesignTokens.Typography.itemTitle)
                            .foregroundStyle(DesignTokens.Colors.textPrimary)

                        Text("Settings → Developer options → Wireless debugging → Pair device with QR code.")
                            .font(DesignTokens.Typography.caption)
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: 6) {
                            if controller.isPairingListening || controller.isPairingInProgress {
                                ProgressView()
                                    .controlSize(.mini)
                            }
                            Text(controller.qrPairingStatus)
                                .font(DesignTokens.Typography.caption)
                                .foregroundStyle(
                                    controller.isPairingListening || controller.isPairingInProgress
                                        ? DesignTokens.Colors.textSecondary
                                        : DesignTokens.Colors.error
                                )
                                .lineLimit(2)
                        }
                        .padding(.top, 2)

                        Button {
                            controller.regenerateQrPairing()
                        } label: {
                            Label("New Code", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .accessibilityIdentifier("adbPopover.regenerateQrButton")
                    }
                }

            case .pairCode:
                HStack(spacing: DesignTokens.Spacing.s) {
                    TextField("IP:port", text: $controller.pairingHostInput)
                        .textFieldStyle(.roundedBorder)
                        .font(DesignTokens.Typography.bodyMono)
                        .accessibilityIdentifier("adbPopover.pairHostField")

                    TextField("6-digit code", text: $controller.pairingCodeInput)
                        .textFieldStyle(.roundedBorder)
                        .font(DesignTokens.Typography.bodyMono)
                        .frame(width: 105)
                        .onSubmit {
                            controller.pairWithCode()
                        }
                        .accessibilityIdentifier("adbPopover.pairCodeField")

                    Button("Pair") {
                        controller.pairWithCode()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(
                        controller.pairingHostInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || controller.pairingCodeInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    )
                    .accessibilityIdentifier("adbPopover.pairCodeSubmit")
                }
            }
        }
        .padding(.horizontal, DesignTokens.Spacing.m)
        .padding(.vertical, DesignTokens.Spacing.s)
        .background(DesignTokens.Colors.surfaceMuted)
    }

    private func feedbackBanner(text: String, isError: Bool) -> some View {
        HStack(spacing: DesignTokens.Spacing.s) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? DesignTokens.Colors.error : DesignTokens.Colors.success)
                .font(.system(size: 12))
            Text(text)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer()
            Button {
                controller.actionFeedback = nil
                controller.lastEventBanner = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, DesignTokens.Spacing.m)
        .padding(.vertical, DesignTokens.Spacing.xs + 2)
        .background(DesignTokens.Colors.surfaceMuted)
    }

    private var scrcpyPresetBar: some View {
        HStack(spacing: DesignTokens.Spacing.xs + 2) {
            Image(systemName: "display")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(DesignTokens.Colors.accent)
            Text("Preset")
                .font(DesignTokens.Typography.captionMedium)
                .foregroundStyle(DesignTokens.Colors.textSecondary)

            Picker(
                "Scrcpy Preset",
                selection: Binding(
                    get: { controller.selectedScrcpyPresetID },
                    set: { controller.selectScrcpyPreset(id: $0) }
                )
            ) {
                ForEach(controller.scrcpyPresets) { preset in
                    Text(preset.name).tag(preset.id)
                }
            }
            .labelsHidden()
            .controlSize(.small)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityIdentifier("adbPopover.scrcpyPresetPicker")

            Spacer(minLength: 2)

            Text(controller.selectedScrcpyPreset.summary)
                .font(.system(size: 10, weight: .regular, design: .monospaced))
                .foregroundStyle(DesignTokens.Colors.textTertiary)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(controller.selectedScrcpyPreset.summary)
                .accessibilityIdentifier("adbPopover.scrcpyPresetSummary")

            if controller.selectedScrcpyPreset.isCustom {
                Button {
                    controller.deleteSelectedCustomPreset()
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11))
                }
                .buttonStyle(.borderless)
                .foregroundStyle(DesignTokens.Colors.error)
                .help("Delete selected custom preset")
                .accessibilityIdentifier("adbPopover.deletePresetButton")
            }

            Button {
                withAnimation(.easeInOut(duration: 0.15)) {
                    controller.isCustomPresetEditorVisible.toggle()
                }
            } label: {
                Image(systemName: controller.isCustomPresetEditorVisible ? "minus" : "plus")
                    .font(.system(size: 11, weight: .semibold))
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
            .help("Create custom Scrcpy preset")
            .accessibilityIdentifier("adbPopover.addPresetButton")
        }
        .padding(.horizontal, DesignTokens.Spacing.m)
        .padding(.vertical, DesignTokens.Spacing.xs + 2)
        .background(DesignTokens.Colors.surface)
    }

    private var customPresetEditor: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.s) {
            HStack(spacing: DesignTokens.Spacing.s) {
                TextField("Preset name (e.g. Demo 1080p)", text: $controller.customPresetName)
                    .textFieldStyle(.roundedBorder)
                    .font(DesignTokens.Typography.body)
                    .accessibilityIdentifier("adbPopover.customPresetName")
            }

            HStack(spacing: DesignTokens.Spacing.s) {
                Picker("Resolution", selection: $controller.customPresetMaxSize) {
                    ForEach(ScrcpyPreset.resolutionPresets, id: \.maxSize) { item in
                        Text(item.label).tag(item.maxSize)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .help("Max resolution")

                Picker("Codec", selection: $controller.customPresetCodec) {
                    ForEach(ScrcpyToolPolicy.supportedCodecs, id: \.self) { codec in
                        Text(codec.uppercased()).tag(codec)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 74)
                .help("Video codec")

                Picker("Bitrate", selection: $controller.customPresetBitrate) {
                    ForEach(ScrcpyPreset.bitratePresets, id: \.self) { rate in
                        Text(rate).tag(rate)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 66)
                .help("Video bit rate")

                Picker("FPS", selection: $controller.customPresetMaxFps) {
                    ForEach(ScrcpyPreset.fpsPresets, id: \.self) { fps in
                        Text("\(fps)fps").tag(fps)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 72)
                .help("Max frame rate")
            }

            HStack(spacing: DesignTokens.Spacing.s) {
                Toggle("Awake", isOn: $controller.customPresetStayAwake)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                Toggle("Screen off", isOn: $controller.customPresetTurnScreenOff)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                Toggle("Touches", isOn: $controller.customPresetShowTouches)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                Toggle("On top", isOn: $controller.customPresetAlwaysOnTop)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
            }
            .font(DesignTokens.Typography.caption)

            HStack {
                Spacer()
                Button("Cancel") {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        controller.isCustomPresetEditorVisible = false
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button("Save Preset") {
                    controller.saveCustomScrcpyPreset()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(controller.customPresetName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("adbPopover.saveCustomPresetButton")
            }
        }
        .padding(.horizontal, DesignTokens.Spacing.m)
        .padding(.vertical, DesignTokens.Spacing.s)
        .background(DesignTokens.Colors.surfaceMuted)
    }

    @ViewBuilder
    private var deviceListContent: some View {
        if controller.devices.isEmpty {
            VStack(spacing: DesignTokens.Spacing.s) {
                Image(systemName: controller.adbAvailable ? "cable.connector.slash" : "exclamationmark.triangle")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(controller.adbAvailable ? DesignTokens.Colors.textTertiary : DesignTokens.Colors.warning)

                Text(controller.adbAvailable ? "No Android Devices Connected" : "ADB Not Found")
                    .font(DesignTokens.Typography.itemTitle)
                    .foregroundStyle(DesignTokens.Colors.textPrimary)

                Text(
                    controller.adbAvailable
                        ? "Plug in a USB device, start an emulator, or connect over Wi-Fi."
                        : "Install Android SDK Platform-Tools or configure ANDROID_HOME."
                )
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .multilineTextAlignment(.center)

                HStack(spacing: DesignTokens.Spacing.s) {
                    if controller.adbAvailable {
                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                controller.isWirelessConnectExpanded = true
                                controller.setWirelessMode(.pairQR)
                            }
                        } label: {
                            Label("Pair QR", systemImage: "qrcode")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                controller.isWirelessConnectExpanded = true
                                controller.setWirelessMode(.connect)
                            }
                        } label: {
                            Label("Connect Wi-Fi", systemImage: "wifi")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    } else {
                        Button("Settings…") {
                            controller.openSettings()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, DesignTokens.Spacing.l)
            .padding(.vertical, DesignTokens.Spacing.l)
            .accessibilityIdentifier("adbPopover.emptyState")
        } else {
            ScrollView {
                VStack(spacing: DesignTokens.Spacing.xs) {
                    ForEach(controller.devices) { device in
                        AdbDeviceRow(
                            device: device,
                            isMirroring: controller.activeMirroringSerials.contains(device.serial),
                            onToggleMirror: { controller.toggleMirror(for: device) },
                            onAction: { controller.runQuickAction($0, for: device) },
                            onCopySerial: { controller.copySerial(device.serial) }
                        )
                    }
                }
                .padding(DesignTokens.Spacing.s + DesignTokens.Spacing.xs)
            }
            .frame(maxHeight: 260)
        }
    }

    private var footer: some View {
        HStack(spacing: DesignTokens.Spacing.s) {
            Button {
                controller.restartAdbServer()
            } label: {
                Label("Restart ADB", systemImage: "arrow.triangle.2.circlepath")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("Kill and restart the ADB server")
            .accessibilityIdentifier("adbPopover.restartButton")

            Spacer()

            Button {
                controller.openScrcpyTool()
            } label: {
                Label("Mirror", systemImage: "display")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("Open Scrcpy screen mirroring")

            Button {
                controller.openFullAdbTool()
            } label: {
                Label("ADB Tool", systemImage: "terminal")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("Open full ADB console")
        }
        .padding(.horizontal, DesignTokens.Spacing.m)
        .padding(.vertical, DesignTokens.Spacing.s)
        .background(DesignTokens.Colors.surface)
    }
}

private struct AdbDeviceRow: View {
    let device: AdbDevice
    let isMirroring: Bool
    let onToggleMirror: () -> Void
    let onAction: (AdbQuickAction) -> Void
    let onCopySerial: () -> Void

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.s) {
            Image(systemName: transportIcon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(statusColor)
                .frame(width: 18)
                .help("\(device.transport.displayName) • \(device.state)")

            Text(device.displayName)
                .font(DesignTokens.Typography.itemTitle)
                .foregroundStyle(DesignTokens.Colors.textPrimary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

            Text(device.serial)
                .font(DesignTokens.Typography.captionMono)
                .foregroundStyle(DesignTokens.Colors.textTertiary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(-1)
                .help("\(device.model) — \(device.serial) [\(device.state)]")

            if device.isOnline {
                HStack(spacing: 4) {
                    Button(action: onToggleMirror) {
                        Image(systemName: isMirroring ? "stop.circle.fill" : "display")
                            .font(.system(size: 11, weight: .medium))
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(isMirroring ? DesignTokens.Colors.accent : DesignTokens.Colors.textSecondary)
                    .help(isMirroring ? "Stop Scrcpy mirroring" : "Mirror screen with selected Scrcpy preset")
                    actionButton("arrow.clockwise", help: "Reload app (RR)") { onAction(.reload) }
                    actionButton("slider.horizontal.3", help: "Open React Native dev menu") { onAction(.devMenu) }
                    actionButton("arrow.left.arrow.right", help: "Reverse Metro port 8081") { onAction(.reverseMetro) }
                    if device.transport == .usb {
                        actionButton("wifi", help: "Enable TCP/IP (port 5555) for Wi-Fi") { onAction(.tcpip) }
                    } else if device.transport == .wifi {
                        actionButton("xmark.circle", help: "Disconnect wireless device") { onAction(.disconnect) }
                    }
                    actionButton("doc.on.doc", help: "Copy serial") { onCopySerial() }
                }
            } else {
                HStack(spacing: DesignTokens.Spacing.xs) {
                    Text(device.state)
                        .font(DesignTokens.Typography.captionMedium)
                        .foregroundStyle(statusColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(statusColor.opacity(0.14))
                        .clipShape(Capsule())
                    actionButton("doc.on.doc", help: "Copy serial") { onCopySerial() }
                }
            }
        }
        .frame(minHeight: 24)
        .padding(.horizontal, DesignTokens.Spacing.s + DesignTokens.Spacing.xs)
        .padding(.vertical, DesignTokens.Spacing.s)
        .background(DesignTokens.Colors.surface)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.s + 2))
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.s + 2)
                .stroke(DesignTokens.Colors.border.opacity(0.5), lineWidth: 1)
        )
    }

    private var transportIcon: String {
        switch device.transport {
        case .usb: return "cable.connector"
        case .wifi: return "wifi"
        case .emulator: return "desktopcomputer"
        case .unknown: return "candybarphone"
        }
    }

    private var statusColor: Color {
        if device.isOnline {
            return device.transport == .wifi ? DesignTokens.Colors.info : DesignTokens.Colors.success
        }
        return device.state == "unauthorized" ? DesignTokens.Colors.warning : DesignTokens.Colors.error
    }

    private func actionButton(_ systemImage: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .medium))
                .frame(width: 20, height: 20)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(DesignTokens.Colors.textSecondary)
        .help(help)
    }
}
