//
//  InstallApkController.swift
//  ReactNativeGUITools
//

import AppKit
import Combine
import Foundation
import UniformTypeIdentifiers

@MainActor
final class InstallApkController: ObservableObject {
    @Published private(set) var devices: [AdbDevice] = []
    @Published var selectedDeviceSerial: String = ""
    @Published var selectedApkPath: String = ""
    @Published var replaceExisting: Bool = true
    @Published var grantPermissions: Bool = false
    @Published var thirdPartyOnly: Bool = true
    @Published var packageSearchQuery: String = "" {
        didSet { updateFilteredPackages() }
    }
    @Published private(set) var allPackages: [InstalledPackage] = []
    @Published private(set) var filteredPackages: [InstalledPackage] = []
    @Published private(set) var isBusy: Bool = false
    @Published var statusMessage: String?
    @Published var statusIsError: Bool = false
    @Published private(set) var consoleOutput: String = ""

    private let runnerFactory: () -> ToolRunning
    private let chooseFile: () -> URL?
    private let chooseDirectory: (String) -> URL?

    init(
        runnerFactory: @escaping () -> ToolRunning = { StreamingToolRunner() },
        chooseFile: (@MainActor () -> URL?)? = nil,
        chooseDirectory: (@MainActor (String) -> URL?)? = nil
    ) {
        self.runnerFactory = runnerFactory
        self.chooseFile = chooseFile ?? { Self.defaultChooseApk() }
        self.chooseDirectory = chooseDirectory ?? { Self.defaultChooseDirectory(prompt: $0) }
    }

    var onlineDevices: [AdbDevice] {
        devices.filter { $0.state == "device" }
    }

    var selectedDevice: AdbDevice? {
        onlineDevices.first(where: { $0.serial == selectedDeviceSerial }) ?? onlineDevices.first
    }

    func setPreviewState(devices: [AdbDevice], packages: [InstalledPackage], apkPath: String = "") {
        self.devices = devices
        self.selectedDeviceSerial = devices.first(where: { $0.state == "device" })?.serial ?? ""
        self.allPackages = packages
        self.selectedApkPath = apkPath
        updateFilteredPackages()
    }

    func refreshDevices() {
        runPlan(InstallApkPolicy.listDevicesPlan(), statusOnSuccess: nil) { [weak self] result in
            guard let self = self, result.exitCode == 0 else { return }
            self.devices = AdbToolPolicy.devices(result.output)
            if !self.onlineDevices.contains(where: { $0.serial == self.selectedDeviceSerial }) {
                self.selectedDeviceSerial = self.onlineDevices.first?.serial ?? ""
            }
            if self.onlineDevices.isEmpty {
                self.setStatus("No online Android devices found.", isError: false)
            } else {
                self.setStatus("Found \(self.onlineDevices.count) online device(s).", isError: false)
            }
        }
    }

    func chooseApkFile() {
        guard let url = chooseFile() else { return }
        applyApkURL(url)
    }

    func handleApkDrop(providers: [NSItemProvider]) -> Bool {
        let matching = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard let provider = matching.first else { return false }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { [weak self] item, _ in
            let url: URL?
            if let data = item as? Data {
                url = URL(dataRepresentation: data, relativeTo: nil)
            } else if let direct = item as? URL {
                url = direct
            } else {
                url = nil
            }
            guard let url = url else { return }
            Task { @MainActor [weak self] in
                self?.applyApkURL(url)
            }
        }
        return true
    }

    func installSelectedApk() {
        guard let device = selectedDevice else {
            setStatus("Select an online Android device first.", isError: true)
            return
        }
        do {
            let plan = try InstallApkPolicy.installApkPlan(
                device: device,
                apkPath: selectedApkPath,
                replaceExisting: replaceExisting,
                grantPermissions: grantPermissions
            )
            runPlan(plan, statusOnSuccess: "Installed APK on \(device.model == "Unknown model" ? device.serial : device.model).") { [weak self] result in
                if result.exitCode == 0 {
                    self?.loadPackages()
                }
            }
        } catch {
            setStatus(error.localizedDescription, isError: true)
        }
    }

    func loadPackages() {
        guard let device = selectedDevice else {
            setStatus("Select an online Android device first.", isError: true)
            return
        }
        do {
            let plan = try InstallApkPolicy.listPackagesPlan(device: device, thirdPartyOnly: thirdPartyOnly)
            runPlan(plan, statusOnSuccess: nil) { [weak self] result in
                guard let self = self, result.exitCode == 0 else { return }
                self.allPackages = InstallApkPolicy.parsePackages(result.output)
                self.updateFilteredPackages()
                self.setStatus("Loaded \(self.allPackages.count) package(s) from \(device.model == "Unknown model" ? device.serial : device.model).", isError: false)
            }
        } catch {
            setStatus(error.localizedDescription, isError: true)
        }
    }

    func uninstallPackage(_ package: InstalledPackage) {
        guard let device = selectedDevice else {
            setStatus("Select an online Android device first.", isError: true)
            return
        }
        do {
            let plan = try InstallApkPolicy.uninstallPackagePlan(device: device, packageName: package.packageName)
            runPlan(plan, statusOnSuccess: "Uninstalled \(package.packageName).") { [weak self] result in
                guard let self = self, result.exitCode == 0 else { return }
                self.allPackages.removeAll { $0.packageName == package.packageName }
                self.updateFilteredPackages()
            }
        } catch {
            setStatus(error.localizedDescription, isError: true)
        }
    }

    func exportApk(for package: InstalledPackage) {
        guard let device = selectedDevice else {
            setStatus("Select an online Android device first.", isError: true)
            return
        }
        guard let folderURL = chooseDirectory("Export APK for \(package.packageName)") else { return }
        do {
            let plan = try InstallApkPolicy.exportApkPlan(
                device: device,
                packageName: package.packageName,
                destinationFolder: folderURL.path
            )
            runPlan(plan, statusOnSuccess: "Exported \(package.packageName).apk to \(folderURL.lastPathComponent).")
        } catch {
            setStatus(error.localizedDescription, isError: true)
        }
    }

    func exportData(for package: InstalledPackage) {
        guard let device = selectedDevice else {
            setStatus("Select an online Android device first.", isError: true)
            return
        }
        guard let folderURL = chooseDirectory("Export App Data for \(package.packageName)") else { return }
        do {
            let plan = try InstallApkPolicy.exportAppDataPlan(
                device: device,
                packageName: package.packageName,
                destinationFolder: folderURL.path
            )
            runPlan(plan, statusOnSuccess: "Exported \(package.packageName)-data.tar to \(folderURL.lastPathComponent).")
        } catch {
            setStatus(error.localizedDescription, isError: true)
        }
    }

    private func applyApkURL(_ url: URL) {
        do {
            selectedApkPath = try InstallApkPolicy.validateApkURL(url)
            setStatus("Ready to install \(URL(fileURLWithPath: selectedApkPath).lastPathComponent).", isError: false)
        } catch {
            setStatus(error.localizedDescription, isError: true)
        }
    }

    private func updateFilteredPackages() {
        let query = packageSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty {
            filteredPackages = allPackages
        } else {
            filteredPackages = allPackages.filter { $0.packageName.localizedCaseInsensitiveContains(query) }
        }
    }

    private func runPlan(
        _ plan: ToolPlan,
        statusOnSuccess: String?,
        completion: ((ToolRunResult) -> Void)? = nil
    ) {
        isBusy = true
        consoleOutput = ""
        let runner = runnerFactory()
        runner.run(plan, onOutput: { [weak self] data in
            guard let self = self else { return }
            self.consoleOutput += String(decoding: data, as: UTF8.self)
        }) { [weak self] result in
            guard let self = self else { return }
            self.isBusy = false
            if result.exitCode == 0 && !result.cancelled {
                if let statusOnSuccess = statusOnSuccess {
                    self.setStatus(statusOnSuccess, isError: false)
                }
            } else {
                let message = Self.cleanError(result.output)
                self.setStatus(message.isEmpty ? "ADB operation failed." : message, isError: true)
            }
            completion?(result)
        }
    }

    private func setStatus(_ message: String, isError: Bool) {
        statusMessage = message
        statusIsError = isError
    }

    private static func cleanError(_ output: String) -> String {
        output
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("$ ") }
            .last ?? ""
    }

    private static func defaultChooseApk() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [UTType(filenameExtension: "apk") ?? .data]
        return panel.runModal() == .OK ? panel.url : nil
    }

    private static func defaultChooseDirectory(prompt: String) -> URL? {
        let panel = NSOpenPanel()
        panel.prompt = "Export Here"
        panel.message = prompt
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        return panel.runModal() == .OK ? panel.url : nil
    }
}
