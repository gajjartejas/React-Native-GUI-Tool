//
//  ToolSessionController.swift
//  ReactNativeGUITools
//

import AppKit
import Combine
import Foundation
import UniformTypeIdentifiers

enum ToolRunPhase: Equatable {
    case idle
    case running
    case succeeded
    case failed(Int32)
    case cancelled
}

enum ToolSessionScope {
    case project(
        operations: (ProjectInfo) throws -> [ToolOperation],
        plan: (String, [String: String], ProjectInfo) throws -> ToolPlan
    )
    case standalone(
        operations: () throws -> [ToolOperation],
        plan: (String, [String: String]) throws -> ToolPlan
    )

    func bind(to project: ProjectInfo?) -> (
        operations: () throws -> [ToolOperation],
        plan: (String, [String: String]) throws -> ToolPlan
    )? {
        switch self {
        case let .standalone(operations, plan):
            return (operations, plan)
        case let .project(operations, plan):
            guard let project = project else { return nil }
            return ({ try operations(project) }, { try plan($0, $1, project) })
        }
    }
}

@MainActor
final class ToolSessionController: ObservableObject {
    let title: String
    let subtitle: String

    @Published var projectInfo: ProjectInfo? {
        didSet {
            if oldValue?.id != projectInfo?.id || oldValue?.path != projectInfo?.path {
                cancel()
                fieldValues = [:]
                appliedInitials = [:]
                resultHeaders = []
                resultRows = []
                resultPath = nil
                logData = Data()
                consoleText = ""
                runPhase = .idle
                onProjectChanged?()
                reloadOperations()
            }
        }
    }

    @Published private(set) var operations: [ToolOperation] = []
    @Published var selectedOperationID: String? {
        didSet {
            guard selectedOperationID != oldValue else { return }
            resultHeaders = []
            resultRows = []
            resultPath = nil
            syncFieldsForSelectedOperation()
        }
    }
    @Published private(set) var activeFields: [ToolField] = []
    @Published var fieldValues: [String: String] = [:]
    @Published private(set) var resultPath: String?
    @Published private(set) var consoleText: String = ""
    @Published private(set) var statusText: String = "Select a project."
    @Published private(set) var runPhase: ToolRunPhase = .idle
    @Published private(set) var isRunning: Bool = false
    @Published private(set) var canRun: Bool = false
    @Published private(set) var resultHeaders: [String] = []
    @Published private(set) var resultRows: [[String]] = []
    @Published private(set) var runButtonTitle: String = "Run"
    @Published private(set) var cancelButtonTitle: String = "Cancel"

    var openOutputDirectory: (String) -> Bool = { NSWorkspace.shared.open(URL(fileURLWithPath: $0)) }
    var makeRunner: () -> ToolRunning = { StreamingToolRunner() }

    private let scope: ToolSessionScope
    private let readyStatusProvider: () -> String
    private let buttonTitlesProvider: (String) -> (run: String, cancel: String)
    private let onProjectChanged: (() -> Void)?
    private let onDidComplete: ((String, ToolRunResult, ToolSessionController) -> Void)?

    private var runner: ToolRunning?
    private var token = UUID()
    private var logData = Data()
    private var appliedInitials: [String: String] = [:]
    private var isCompletingRun = false

    init(
        title: String,
        subtitle: String,
        scope: ToolSessionScope,
        readyStatus: @escaping () -> String = { "Ready. Commands run in the selected project." },
        buttonTitles: @escaping (String) -> (run: String, cancel: String) = { _ in ("Run", "Cancel") },
        onProjectChanged: (() -> Void)? = nil,
        onDidComplete: ((String, ToolRunResult, ToolSessionController) -> Void)? = nil
    ) {
        self.title = title
        self.subtitle = subtitle
        self.scope = scope
        self.readyStatusProvider = readyStatus
        self.buttonTitlesProvider = buttonTitles
        self.onProjectChanged = onProjectChanged
        self.onDidComplete = onDidComplete
    }

    func reloadOperations() {
        let id = UUID()
        token = id
        guard let context = scope.bind(to: projectInfo) else {
            operations = []
            activeFields = []
            statusText = "Open a project first."
            canRun = false
            return
        }

        let provider = context.operations
        let preservingStatus = isCompletingRun
        if !preservingStatus {
            statusText = "Loading operations…"
        }
        canRun = false

        DispatchQueue.global(qos: .utility).async { [weak self] in
            let result = Result { try provider() }
            DispatchQueue.main.async {
                guard let self = self, self.token == id else { return }
                switch result {
                case .success(let loaded):
                    let previous = self.selectedOperationID
                    self.operations = loaded
                    if let previous = previous, loaded.contains(where: { $0.id == previous }) {
                        self.selectedOperationID = previous
                    } else {
                        self.selectedOperationID = loaded.first?.id
                    }
                    self.syncFieldsForSelectedOperation()
                    if !preservingStatus {
                        self.statusText = self.readyStatusProvider()
                    }
                    self.canRun = !self.isRunning && self.selectedOperationID != nil
                case .failure(let error):
                    self.operations = []
                    self.activeFields = []
                    self.statusText = error.localizedDescription
                    self.canRun = false
                }
            }
        }
    }

    func selectOperation(_ id: String) {
        guard operations.contains(where: { $0.id == id }) else { return }
        if selectedOperationID != id {
            selectedOperationID = id
        } else {
            resultHeaders = []
            resultRows = []
            resultPath = nil
            syncFieldsForSelectedOperation()
        }
    }

    func setValue(_ value: String, for fieldID: String) {
        fieldValues[fieldID] = value
    }

    func value(for fieldID: String) -> String {
        fieldValues[fieldID] ?? ""
    }

    private func syncFieldsForSelectedOperation() {
        let opID = selectedOperationID ?? ""
        let fields = operations.first(where: { $0.id == opID })?.fields ?? []
        activeFields = fields
        for field in fields {
            switch field.kind {
            case .choice(let choices):
                let current = fieldValues[field.id]
                if let current = current, choices.contains(current) {
                    continue
                }
                fieldValues[field.id] = choices.contains(field.initial) ? field.initial : (choices.first ?? "")
            default:
                let current = fieldValues[field.id]
                if current == nil || current == appliedInitials[field.id] {
                    fieldValues[field.id] = field.initial
                }
                appliedInitials[field.id] = field.initial
            }
        }
        let titles = buttonTitlesProvider(opID)
        runButtonTitle = titles.run
        cancelButtonTitle = titles.cancel
        canRun = !isRunning && selectedOperationID != nil
    }

    func runOperation() {
        guard runner == nil, canRun, let context = scope.bind(to: projectInfo),
              let operation = selectedOperationID else { return }
        resultPath = nil
        do {
            var submittedValues: [String: String] = [:]
            for field in activeFields {
                submittedValues[field.id] = fieldValues[field.id] ?? field.initial
            }
            let plan = try context.plan(operation, submittedValues)
            guard !plan.commands.isEmpty else {
                throw ToolInputError(message: "No commands to run.")
            }

            let activeRunner = makeRunner()
            runner = activeRunner
            let id = UUID()
            token = id
            logData = Data()
            consoleText = ""
            runPhase = .running
            isRunning = true
            canRun = false
            statusText = "Running…"

            activeRunner.run(plan, onOutput: { [weak self] data in
                if Thread.isMainThread {
                    MainActor.assumeIsolated {
                        self?.appendStreamingData(data, token: id)
                    }
                } else {
                    DispatchQueue.main.async { [weak self] in
                        self?.appendStreamingData(data, token: id)
                    }
                }
            }, completion: { [weak self] result in
                if Thread.isMainThread {
                    MainActor.assumeIsolated {
                        self?.finishRun(result, operation: operation, plan: plan, token: id)
                    }
                } else {
                    DispatchQueue.main.async { [weak self] in
                        self?.finishRun(result, operation: operation, plan: plan, token: id)
                    }
                }
            })
        } catch {
            runPhase = .idle
            statusText = error.localizedDescription
        }
    }

    private func appendStreamingData(_ data: Data, token id: UUID) {
        guard self.token == id else { return }
        logData.append(data)
        StreamingToolRunner.trimUTF8Buffer(&logData)
        consoleText = String(decoding: logData, as: UTF8.self)
    }

    private func finishRun(_ result: ToolRunResult, operation: String, plan: ToolPlan, token id: UUID) {
        guard self.token == id else { return }
        runner = nil
        isRunning = false
        canRun = selectedOperationID != nil
        if result.cancelled {
            runPhase = .cancelled
            statusText = "Cancelled"
        } else if result.exitCode == 0 {
            runPhase = .succeeded
            statusText = "Completed successfully"
        } else {
            runPhase = .failed(result.exitCode)
            statusText = "Command failed (exit \(result.exitCode)). See output."
        }
        if let path = plan.resultPath, FileManager.default.fileExists(atPath: path) {
            if result.exitCode == 0 && !result.cancelled {
                resultPath = path
                statusText = "Saved \(URL(fileURLWithPath: path).lastPathComponent)."
            } else {
                appendConsole("\nCheck for partial output at: \(path)\n")
            }
        } else if plan.resultPath != nil && result.exitCode == 0 && !result.cancelled {
            runPhase = .failed(1)
            statusText = "The tool finished without creating the selected output."
        }
        isCompletingRun = true
        onDidComplete?(operation, result, self)
        isCompletingRun = false
        if result.exitCode == 0 && !result.cancelled, let output = plan.outputDirectory {
            if !openOutputDirectory(output) {
                statusText = "Build completed; unable to open the output directory."
            }
        }
    }

    func cancel() {
        runner?.cancel()
    }

    func showRows(headers: [String], rows: [[String]]) {
        resultHeaders = headers
        resultRows = rows
    }

    func appendConsole(_ text: String) {
        logData.append(Data(text.utf8))
        StreamingToolRunner.trimUTF8Buffer(&logData)
        consoleText = String(decoding: logData, as: UTF8.self)
    }

    func clearConsole() {
        logData = Data()
        consoleText = ""
    }

    func copyConsoleOutput() {
        guard !consoleText.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(consoleText, forType: .string)
    }

    func setStatus(_ message: String) {
        statusText = message
    }

    func revealResult() {
        guard let resultPath = resultPath, FileManager.default.fileExists(atPath: resultPath) else {
            self.resultPath = nil
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: resultPath)])
    }

    func browseFile(for fieldID: String, save: Bool) {
        guard let field = activeFields.first(where: { $0.id == fieldID }) else { return }
        let panel: NSSavePanel = save ? NSSavePanel() : NSOpenPanel()
        panel.allowedContentTypes = field.fileExtensions.compactMap { UTType(filenameExtension: $0) }
        let currentPath = (fieldValues[fieldID] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !currentPath.isEmpty {
            let currentURL = URL(fileURLWithPath: currentPath)
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: currentURL.path, isDirectory: &isDir), isDir.boolValue {
                panel.directoryURL = currentURL
            } else {
                let parent = currentURL.deletingLastPathComponent()
                if FileManager.default.fileExists(atPath: parent.path, isDirectory: &isDir), isDir.boolValue {
                    panel.directoryURL = parent
                }
                if save && !currentURL.lastPathComponent.isEmpty {
                    panel.nameFieldStringValue = currentURL.lastPathComponent
                }
            }
        }
        if let openPanel = panel as? NSOpenPanel {
            if case .openDirectory = field.kind {
                openPanel.canChooseDirectories = true
                openPanel.canChooseFiles = false
            } else {
                openPanel.canChooseDirectories = false
                openPanel.canChooseFiles = true
            }
            openPanel.allowsMultipleSelection = false
        }
        panel.begin { [weak self] result in
            guard result == .OK, let path = panel.url?.path else { return }
            Task { @MainActor [weak self] in
                self?.setValue(path, for: fieldID)
            }
        }
    }

    func receiveFile(_ providers: [NSItemProvider], for fieldID: String) -> Bool {
        guard !isRunning, providers.count == 1, let provider = providers.first,
              let field = activeFields.first(where: { $0.id == fieldID }),
              provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) else { return false }
        let expectsDirectory: Bool
        switch field.kind {
        case .openFile:
            guard !field.fileExtensions.isEmpty else { return false }
            expectsDirectory = false
        case .openDirectory:
            expectsDirectory = true
        default:
            return false
        }
        let operation = selectedOperationID
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { [weak self] item, _ in
            let url = (item as? URL) ?? (item as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) }
            Task { @MainActor [weak self] in
                guard let self = self, !self.isRunning, self.selectedOperationID == operation else { return }
                guard let url = url, url.isFileURL else {
                    self.setStatus(expectsDirectory ? "Drop a folder." : "Drop a \(field.fileExtensions.joined(separator: ", ")) file.")
                    return
                }
                var isDirectory: ObjCBool = false
                if expectsDirectory {
                    guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
                        self.setStatus("Drop a folder.")
                        return
                    }
                } else {
                    guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), !isDirectory.boolValue,
                          field.fileExtensions.contains(url.pathExtension.lowercased()) else {
                        self.setStatus("Drop a \(field.fileExtensions.joined(separator: ", ")) file.")
                        return
                    }
                }
                self.setValue(url.path, for: fieldID)
            }
        }
        return true
    }

    deinit {
        runner?.cancel()
    }
}
