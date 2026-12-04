//
//  AdbStatusBarController.swift
//  ReactNativeGUITools
//

import AppKit
import Combine
import Foundation
import SwiftUI
import UserNotifications

protocol AdbDeviceNotifying: AnyObject {
    func notify(changeSet: AdbDeviceChangeSet)
}

final class UserNotificationAdbNotifier: AdbDeviceNotifying {
    private var requestedAuthorization = false

    func notify(changeSet: AdbDeviceChangeSet) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let center = UNUserNotificationCenter.current()
        if !requestedAuthorization {
            requestedAuthorization = true
            center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }

        for device in changeSet.connected {
            post(
                center: center,
                identifier: "adb.connect.\(device.serial)",
                title: "Android Device Connected",
                body: "\(device.displayName) (\(device.transport.displayName)) is ready."
            )
        }
        for device in changeSet.disconnected {
            post(
                center: center,
                identifier: "adb.disconnect.\(device.serial)",
                title: "Android Device Disconnected",
                body: "\(device.displayName) was disconnected."
            )
        }
    }

    private func post(center: UNUserNotificationCenter, identifier: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        center.add(request)
    }
}

enum AdbWirelessMode: String, CaseIterable, Identifiable {
    case connect = "Connect"
    case pairQR = "Pair QR"
    case pairCode = "Pair Code"

    var id: String { rawValue }
}

@MainActor
final class AdbStatusBarController: NSObject, ObservableObject, NSPopoverDelegate {
    @Published private(set) var devices: [AdbDevice] = []
    @Published private(set) var isRefreshing: Bool = false
    @Published private(set) var adbAvailable: Bool = true
    @Published var lastEventBanner: String?
    @Published var actionFeedback: String?
    @Published var actionFeedbackIsError: Bool = false
    @Published var isWirelessConnectExpanded: Bool = false
    @Published var wirelessMode: AdbWirelessMode = .connect
    @Published var wirelessHostInput: String = ""
    @Published var pairingHostInput: String = ""
    @Published var pairingCodeInput: String = ""
    @Published private(set) var qrPairingSession: AdbQrPairingSession?
    @Published private(set) var qrPairingImage: NSImage?
    @Published private(set) var qrPairingStatus: String = "Waiting for QR scan…"
    @Published private(set) var isPairingListening: Bool = false
    @Published private(set) var isPairingInProgress: Bool = false
    @Published private(set) var notifyDeviceChanges: Bool
    @Published private(set) var showAdbStatusMenu: Bool
    @Published private(set) var scrcpyPresets: [ScrcpyPreset] = ScrcpyPreset.defaults
    @Published var selectedScrcpyPresetID: String
    @Published private(set) var activeMirroringSerials: Set<String> = []
    @Published var isCustomPresetEditorVisible: Bool = false
    @Published var customPresetName: String = ""
    @Published var customPresetMaxSize: Int = 1080
    @Published var customPresetMaxFps: Int = 60
    @Published var customPresetBitrate: String = "8M"
    @Published var customPresetCodec: String = "h264"
    @Published var customPresetStayAwake: Bool = true
    @Published var customPresetTurnScreenOff: Bool = false
    @Published var customPresetShowTouches: Bool = false
    @Published var customPresetAlwaysOnTop: Bool = false

    var onOpenStandaloneTool: ((MainTool) -> Void)?
    var onOpenSettings: (() -> Void)?

    private let monitor: AdbDeviceMonitoring
    private let pairingService: AdbWirelessPairingServing
    private let runnerFactory: () -> ToolRunning
    private let notifier: AdbDeviceNotifying
    private let settingsManager: MainSettingsManager
    private let installStatusItem: Bool
    private var mirrorRunners: [String: ToolRunning] = [:]

    private var statusBarItem: NSStatusItem?
    private lazy var popover: NSPopover = {
        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        popover.contentSize = NSSize(width: 400, height: 340)
        popover.contentViewController = NSHostingController(rootView: AdbStatusPopoverView(controller: self))
        return popover
    }()

    private var hasReceivedInitialSnapshot = false
    private var settingsObserver: NSObjectProtocol?

    init(
        monitor: AdbDeviceMonitoring = AdbDeviceMonitor(),
        pairingService: AdbWirelessPairingServing = AdbWirelessPairingService(),
        runnerFactory: @escaping () -> ToolRunning = { StreamingToolRunner() },
        notifier: AdbDeviceNotifying = UserNotificationAdbNotifier(),
        settingsManager: MainSettingsManager = .shared,
        installStatusItem: Bool = true
    ) {
        self.monitor = monitor
        self.pairingService = pairingService
        self.runnerFactory = runnerFactory
        self.notifier = notifier
        self.settingsManager = settingsManager
        self.installStatusItem = installStatusItem
        self.showAdbStatusMenu = settingsManager.mainSettings.showAdbStatusMenu
        self.notifyDeviceChanges = settingsManager.mainSettings.notifyAdbDeviceChanges
        let customPresets = settingsManager.mainSettings.customScrcpyPresets
        self.scrcpyPresets = ScrcpyPreset.allPresets(custom: customPresets)
        self.selectedScrcpyPresetID = ScrcpyPreset.resolve(
            id: settingsManager.mainSettings.selectedScrcpyPresetID,
            custom: customPresets
        ).id
        super.init()

        monitor.onSnapshot = { [weak self] snapshot in
            Task { @MainActor [weak self] in
                self?.applySnapshot(snapshot)
            }
        }

        pairingService.onDiscoveredEndpoint = { [weak self] host, port in
            Task { @MainActor [weak self] in
                self?.handleDiscoveredPairingEndpoint(host: host, port: port)
            }
        }

        pairingService.onError = { [weak self] message in
            Task { @MainActor [weak self] in
                self?.qrPairingStatus = message
            }
        }

        settingsObserver = NotificationCenter.default.addObserver(
            forName: MainSettingsManager.NotificationNames.mainSettingsDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.syncSettings()
            }
        }

        syncStatusBarVisibility()
    }

    deinit {
        if let observer = settingsObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        pairingService.stop()
        monitor.stop()
    }

    var onlineCount: Int {
        devices.filter(\.isOnline).count
    }

    func setDevicesForPreview(_ previewDevices: [AdbDevice], adbAvailable: Bool = true, banner: String? = nil) {
        devices = previewDevices
        self.adbAvailable = adbAvailable
        lastEventBanner = banner
        updateStatusItemAppearance()
    }

    func refreshDevices() {
        isRefreshing = true
        actionFeedback = nil
        monitor.refreshNow()
    }

    func setNotifyDeviceChanges(_ enabled: Bool) {
        notifyDeviceChanges = enabled
        settingsManager.setNotifyAdbDeviceChanges(enabled)
    }

    var selectedScrcpyPreset: ScrcpyPreset {
        ScrcpyPreset.resolve(id: selectedScrcpyPresetID, custom: settingsManager.mainSettings.customScrcpyPresets)
    }

    func selectScrcpyPreset(id: String) {
        let resolved = ScrcpyPreset.resolve(id: id, custom: settingsManager.mainSettings.customScrcpyPresets)
        selectedScrcpyPresetID = resolved.id
        settingsManager.setSelectedScrcpyPresetID(resolved.id)
    }

    func saveCustomScrcpyPreset() {
        do {
            let preset = try ScrcpyPreset.validatedCustom(
                name: customPresetName,
                maxSize: customPresetMaxSize,
                maxFps: customPresetMaxFps,
                bitrate: customPresetBitrate,
                videoCodec: customPresetCodec,
                stayAwake: customPresetStayAwake,
                turnScreenOff: customPresetTurnScreenOff,
                showTouches: customPresetShowTouches,
                alwaysOnTop: customPresetAlwaysOnTop
            )
            settingsManager.addCustomScrcpyPreset(preset)
            scrcpyPresets = ScrcpyPreset.allPresets(custom: settingsManager.mainSettings.customScrcpyPresets)
            selectedScrcpyPresetID = preset.id
            customPresetName = ""
            isCustomPresetEditorVisible = false
            showFeedback("Saved preset \"\(preset.name)\"", isError: false)
        } catch {
            showFeedback(error.localizedDescription, isError: true)
        }
    }

    func deleteSelectedCustomPreset() {
        let current = selectedScrcpyPreset
        guard current.isCustom else { return }
        settingsManager.removeCustomScrcpyPreset(id: current.id)
        scrcpyPresets = ScrcpyPreset.allPresets(custom: settingsManager.mainSettings.customScrcpyPresets)
        selectedScrcpyPresetID = settingsManager.mainSettings.selectedScrcpyPresetID
        showFeedback("Removed preset \"\(current.name)\"", isError: false)
    }

    func toggleMirror(for device: AdbDevice) {
        if let activeRunner = mirrorRunners[device.serial] {
            activeRunner.cancel()
            mirrorRunners[device.serial] = nil
            activeMirroringSerials.remove(device.serial)
            showFeedback("Stopped mirroring \(device.displayName)", isError: false)
            return
        }

        let preset = selectedScrcpyPreset
        do {
            let plan = try ScrcpyToolPolicy.mirrorPlan(device: device, preset: preset)
            let runner = runnerFactory()
            mirrorRunners[device.serial] = runner
            activeMirroringSerials.insert(device.serial)
            showFeedback("Mirroring \(device.displayName) (\(preset.name))", isError: false)

            runner.run(plan, onOutput: { _ in }) { [weak self] result in
                guard let self = self else { return }
                self.mirrorRunners[device.serial] = nil
                self.activeMirroringSerials.remove(device.serial)
                if result.exitCode != 0 && !result.cancelled {
                    let message = Self.cleanCommandError(result.output)
                    self.showFeedback(message.isEmpty ? "Scrcpy failed for \(device.displayName)." : message, isError: true)
                }
            }
        } catch {
            showFeedback(error.localizedDescription, isError: true)
        }
    }

    func toggleNotifyDeviceChanges() {
        setNotifyDeviceChanges(!notifyDeviceChanges)
    }

    func runQuickAction(_ action: AdbQuickAction, for device: AdbDevice) {
        do {
            let plan = try AdbToolPolicy.quickPlan(action: action, device: device)
            executePlan(
                plan,
                successMessage: successText(for: action, device: device),
                refreshAfter: action == .disconnect
            )
        } catch {
            showFeedback(error.localizedDescription, isError: true)
        }
    }

    func connectWirelessDevice() {
        let host = wirelessHostInput.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let plan = try AdbToolPolicy.plan(operation: "connect", values: ["host": host], devices: devices)
            executePlan(plan, successMessage: "Connected to \(host)", refreshAfter: true) { [weak self] succeeded in
                if succeeded {
                    self?.wirelessHostInput = ""
                    self?.isWirelessConnectExpanded = false
                }
            }
        } catch {
            showFeedback(error.localizedDescription, isError: true)
        }
    }

    func toggleWirelessPanel() {
        isWirelessConnectExpanded.toggle()
        if isWirelessConnectExpanded && wirelessMode == .pairQR {
            startQrPairing()
        } else if !isWirelessConnectExpanded {
            stopQrPairing()
        }
    }

    func setWirelessMode(_ mode: AdbWirelessMode) {
        wirelessMode = mode
        if isWirelessConnectExpanded && mode == .pairQR {
            startQrPairing()
        } else {
            stopQrPairing()
        }
    }

    func regenerateQrPairing() {
        startQrPairing()
    }

    func startQrPairing() {
        let session = AdbQrPairingSession.generate()
        qrPairingSession = session
        qrPairingImage = QrCodeImageRenderer.makeImage(from: session.qrPayload, size: 150)
        isPairingInProgress = false
        isPairingListening = true
        qrPairingStatus = "Waiting for QR scan…"
        pairingService.startBrowsing(serviceName: session.serviceName)
    }

    func stopQrPairing() {
        pairingService.stop()
        isPairingListening = false
        isPairingInProgress = false
    }

    func pairWithCode() {
        let rawHost = pairingHostInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let code = pairingCodeInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = rawHost.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2, let port = Int(parts[1]) else {
            showFeedback("Enter IP:port (e.g. 192.168.1.42:37123).", isError: true)
            return
        }
        do {
            let plan = try AdbToolPolicy.pairPlan(host: parts[0], port: port, password: code)
            executePlan(plan, successMessage: "Paired with \(rawHost)", refreshAfter: true) { [weak self] succeeded in
                guard let self = self, succeeded else { return }
                self.pairingHostInput = ""
                self.pairingCodeInput = ""
                self.isWirelessConnectExpanded = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                    self?.refreshDevices()
                }
            }
        } catch {
            showFeedback(error.localizedDescription, isError: true)
        }
    }

    private func handleDiscoveredPairingEndpoint(host: String, port: Int, attempt: Int = 0) {
        guard let session = qrPairingSession else {
            print("[ADB-QR] handleDiscoveredPairingEndpoint ignored: no active qrPairingSession")
            return
        }
        if attempt == 0 && isPairingInProgress {
            print("[ADB-QR] handleDiscoveredPairingEndpoint ignored: pairing already in progress")
            return
        }
        isPairingListening = false
        isPairingInProgress = true
        qrPairingStatus = "Pairing with \(host):\(port)…"
        print("[ADB-QR] Attempt \(attempt + 1)/3: adb pair \(host):\(port) (service=\(session.serviceName), passwordLength=\(session.password.count))")
        do {
            let plan = try AdbToolPolicy.pairPlan(host: host, port: port, password: session.password)
            let runner = runnerFactory()
            runner.run(plan, onOutput: { _ in }) { [weak self] result in
                guard let self = self else { return }
                let cleanedOutput = Self.cleanCommandError(result.output)
                print("[ADB-QR] Attempt \(attempt + 1) finished: exitCode=\(result.exitCode) cancelled=\(result.cancelled) output=\(cleanedOutput)")
                if result.exitCode == 0 && !result.cancelled {
                    self.showFeedback("Paired with \(host):\(port)", isError: false)
                    self.isPairingInProgress = false
                    self.stopQrPairing()
                    self.isWirelessConnectExpanded = false
                    self.refreshDevices()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                        self?.refreshDevices()
                    }
                    return
                }
                let feedback = cleanedOutput.isEmpty ? "ADB pairing failed." : cleanedOutput
                self.showFeedback(feedback, isError: true)
                let lower = feedback.lowercased()
                let isTransient = lower.contains("protocol fault")
                    || lower.contains("connection")
                    || lower.contains("timed out")
                if attempt < 2 && isTransient && self.isWirelessConnectExpanded && self.wirelessMode == .pairQR {
                    self.qrPairingStatus = "Retrying pairing with \(host):\(port)…"
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) { [weak self] in
                        self?.handleDiscoveredPairingEndpoint(host: host, port: port, attempt: attempt + 1)
                    }
                } else {
                    self.isPairingInProgress = false
                    self.qrPairingStatus = "Pairing failed — tap New Code to retry"
                }
            }
        } catch {
            print("[ADB-QR] Pair plan error: \(error.localizedDescription)")
            isPairingInProgress = false
            qrPairingStatus = error.localizedDescription
            showFeedback(error.localizedDescription, isError: true)
        }
    }

    func restartAdbServer() {
        do {
            let plan = try AdbToolPolicy.plan(operation: "restart", values: [:], devices: devices)
            executePlan(plan, successMessage: "ADB server restarted", refreshAfter: true)
        } catch {
            showFeedback(error.localizedDescription, isError: true)
        }
    }

    func copySerial(_ serial: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(serial, forType: .string)
        showFeedback("Copied \(serial)", isError: false)
    }

    func openFullAdbTool() {
        popover.performClose(nil)
        onOpenStandaloneTool?(.adb)
    }

    func openScrcpyTool() {
        popover.performClose(nil)
        onOpenStandaloneTool?(.scrcpy)
    }

    func openSettings() {
        popover.performClose(nil)
        onOpenSettings?()
    }

    func popoverWillShow(_ notification: Notification) {
        refreshDevices()
    }

    func popoverDidClose(_ notification: Notification) {
        stopQrPairing()
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusBarItem?.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func syncSettings() {
        let settings = settingsManager.mainSettings
        notifyDeviceChanges = settings.notifyAdbDeviceChanges
        scrcpyPresets = ScrcpyPreset.allPresets(custom: settings.customScrcpyPresets)
        selectedScrcpyPresetID = ScrcpyPreset.resolve(id: settings.selectedScrcpyPresetID, custom: settings.customScrcpyPresets).id
        if showAdbStatusMenu != settings.showAdbStatusMenu {
            showAdbStatusMenu = settings.showAdbStatusMenu
            syncStatusBarVisibility()
        }
    }

    private func syncStatusBarVisibility() {
        if showAdbStatusMenu {
            if installStatusItem && statusBarItem == nil {
                let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
                item.button?.target = self
                item.button?.action = #selector(togglePopover(_:))
                item.button?.toolTip = "Android Devices (ADB)"
                statusBarItem = item
                updateStatusItemAppearance()
            }
            monitor.start()
        } else {
            popover.performClose(nil)
            monitor.stop()
            if let item = statusBarItem {
                NSStatusBar.system.removeStatusItem(item)
                statusBarItem = nil
            }
        }
    }

    private func applySnapshot(_ snapshot: AdbMonitorSnapshot) {
        isRefreshing = false
        adbAvailable = snapshot.adbAvailable

        let previous = devices
        let changeSet = AdbToolPolicy.diff(previous: previous, current: snapshot.devices)
        devices = snapshot.devices

        if !snapshot.adbAvailable, let errorMessage = snapshot.errorMessage {
            showFeedback(errorMessage, isError: true)
        } else if hasReceivedInitialSnapshot && changeSet.hasChanges {
            lastEventBanner = bannerText(for: changeSet)
            if notifyDeviceChanges {
                notifier.notify(changeSet: changeSet)
            }
        }

        hasReceivedInitialSnapshot = true
        updateStatusItemAppearance()
    }

    private func updateStatusItemAppearance() {
        guard let button = statusBarItem?.button else { return }
        let symbolName = devices.contains(where: { $0.transport == .wifi && $0.isOnline }) && !devices.contains(where: { $0.transport == .usb && $0.isOnline })
            ? "wifi"
            : "cable.connector"
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Android Devices")
        image?.isTemplate = true
        button.image = image
        button.imagePosition = onlineCount > 0 ? .imageLeading : .imageOnly
        button.title = onlineCount > 0 ? " \(onlineCount)" : ""
    }

    private func executePlan(
        _ plan: ToolPlan,
        successMessage: String,
        refreshAfter: Bool,
        completion: ((Bool) -> Void)? = nil
    ) {
        let runner = runnerFactory()
        runner.run(plan, onOutput: { _ in }) { [weak self] result in
            guard let self = self else { return }
            if result.exitCode == 0 && !result.cancelled {
                self.showFeedback(successMessage, isError: false)
                if refreshAfter {
                    self.refreshDevices()
                }
                completion?(true)
            } else {
                let message = Self.cleanCommandError(result.output)
                self.showFeedback(message.isEmpty ? "ADB command failed." : message, isError: true)
                completion?(false)
            }
        }
    }

    private static func cleanCommandError(_ output: String) -> String {
        output
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("$ ") }
            .joined(separator: " ")
    }

    private func showFeedback(_ message: String, isError: Bool) {
        actionFeedback = message
        actionFeedbackIsError = isError
    }

    private func bannerText(for changeSet: AdbDeviceChangeSet) -> String? {
        if let connected = changeSet.connected.first {
            let extra = changeSet.connected.count > 1 ? " (+\(changeSet.connected.count - 1) more)" : ""
            return "Connected: \(connected.displayName)\(extra)"
        }
        if let disconnected = changeSet.disconnected.first {
            let extra = changeSet.disconnected.count > 1 ? " (+\(changeSet.disconnected.count - 1) more)" : ""
            return "Disconnected: \(disconnected.displayName)\(extra)"
        }
        if let changed = changeSet.stateChanged.first {
            return "\(changed.displayName) is now \(changed.state)"
        }
        return nil
    }

    private func successText(for action: AdbQuickAction, device: AdbDevice) -> String {
        switch action {
        case .reload: return "Sent Reload (RR) to \(device.displayName)"
        case .devMenu: return "Opened Dev Menu on \(device.displayName)"
        case .reverseMetro: return "Reversed tcp:8081 for \(device.displayName)"
        case .tcpip: return "Enabled TCP/IP (5555) on \(device.displayName)"
        case .disconnect: return "Disconnected \(device.displayName)"
        }
    }
}
