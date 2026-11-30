//
//  CustomActionsController.swift
//  ReactNativeGUITools
//

import AppKit
import Combine
import Foundation

@MainActor
final class CustomActionsController: ObservableObject {
    @Published var projectInfo: ProjectInfo? {
        didSet {
            reload()
        }
    }
    @Published private(set) var scripts: [ProjectInfo.CustomMenuScript] = []
    @Published var selectedScriptID: String?
    @Published var isPresentingEditor: Bool = false
    @Published private(set) var editingScriptID: String?
    @Published var editorName: String = ""
    @Published var editorScript: String = ""
    @Published var editorError: String?
    @Published var statusMessage: String?

    private let projectManager: ProjectInfoManager
    private let menuController: ProjectListMenuController

    init(
        projectManager: ProjectInfoManager = .shared,
        menuController: ProjectListMenuController = ProjectListMenuController()
    ) {
        self.projectManager = projectManager
        self.menuController = menuController
    }

    var selectedIndex: Int? {
        guard let selectedScriptID = selectedScriptID else { return nil }
        return scripts.firstIndex(where: { $0.id == selectedScriptID })
    }

    var canEditOrRemove: Bool {
        selectedIndex != nil
    }

    var canMoveUp: Bool {
        guard let idx = selectedIndex else { return false }
        return idx > 0
    }

    var canMoveDown: Bool {
        guard let idx = selectedIndex else { return false }
        return idx < scripts.count - 1
    }

    func reload() {
        scripts = projectInfo?.customMenuScripts ?? []
        if let selected = selectedScriptID, !scripts.contains(where: { $0.id == selected }) {
            selectedScriptID = scripts.first?.id
        } else if selectedScriptID == nil {
            selectedScriptID = scripts.first?.id
        }
    }

    func beginAdd() {
        editingScriptID = nil
        editorName = ""
        editorScript = ""
        editorError = nil
        isPresentingEditor = true
    }

    func beginEdit(id: String) {
        guard let script = scripts.first(where: { $0.id == id }) else { return }
        selectedScriptID = id
        editingScriptID = script.id
        editorName = script.name
        editorScript = script.script
        editorError = nil
        isPresentingEditor = true
    }

    func beginEditSelected() {
        guard let id = selectedScriptID else { return }
        beginEdit(id: id)
    }

    func browseScript() {
        let openPanel = NSOpenPanel()
        openPanel.canChooseFiles = true
        openPanel.canChooseDirectories = false
        openPanel.allowsMultipleSelection = false
        openPanel.canCreateDirectories = false
        if let projectPath = projectInfo?.path {
            openPanel.directoryURL = URL(fileURLWithPath: projectPath)
        }
        openPanel.begin { [weak self] response in
            guard response == .OK, let url = openPanel.url else { return }
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.editorScript = self.projectInfo?.customScriptPath(for: url.path) ?? url.path
            }
        }
    }

    @discardableResult
    func saveEditor() -> Bool {
        guard let projectInfo = projectInfo else { return false }
        do {
            let result = try ProjectInfo.CustomMenuScript.validated(
                name: editorName,
                script: editorScript,
                id: editingScriptID
            )
            if editingScriptID != nil {
                guard projectInfo.replaceCustomScript(result) else { return false }
            } else {
                projectInfo.appendCustomScript(result)
            }
            projectManager.update(with: projectInfo)
            reload()
            selectedScriptID = result.id
            editorError = nil
            isPresentingEditor = false
            return true
        } catch ProjectInfo.CustomMenuScript.ValidationError.emptyName {
            NSSound.beep()
            editorError = "Enter an action name."
            return false
        } catch {
            NSSound.beep()
            editorError = "Enter a shell command or script path."
            return false
        }
    }

    func cancelEditor() {
        editorError = nil
        isPresentingEditor = false
    }

    func removeSelected() {
        guard let idx = selectedIndex, let projectInfo = projectInfo else { return }
        guard projectInfo.removeCustomScript(at: idx) else { return }
        projectManager.update(with: projectInfo)
        reload()
        if !scripts.isEmpty {
            let nextIndex = min(idx, scripts.count - 1)
            selectedScriptID = scripts[nextIndex].id
        }
    }

    func remove(id: String) {
        guard let idx = scripts.firstIndex(where: { $0.id == id }), let projectInfo = projectInfo else { return }
        guard projectInfo.removeCustomScript(at: idx) else { return }
        projectManager.update(with: projectInfo)
        reload()
    }

    func moveSelectedUp() {
        guard let idx = selectedIndex, idx > 0, let projectInfo = projectInfo else { return }
        guard projectInfo.swapCustomScripts(at: idx, and: idx - 1) else { return }
        projectManager.update(with: projectInfo)
        reload()
    }

    func moveSelectedDown() {
        guard let idx = selectedIndex, idx < scripts.count - 1, let projectInfo = projectInfo else { return }
        guard projectInfo.swapCustomScripts(at: idx, and: idx + 1) else { return }
        projectManager.update(with: projectInfo)
        reload()
    }

    func moveScripts(fromOffsets source: IndexSet, toOffset destination: Int) {
        guard let projectInfo = projectInfo else { return }
        guard let sourceIndex = source.first else { return }
        let targetIndex = sourceIndex < destination ? destination - 1 : destination
        guard projectInfo.moveCustomScript(from: sourceIndex, to: targetIndex) else { return }
        projectManager.update(with: projectInfo)
        reload()
    }

    func runScript(id: String) {
        guard let projectInfo = projectInfo,
              let script = scripts.first(where: { $0.id == id }) else { return }
        statusMessage = menuController.perform(.runCustomScript(script), on: projectInfo)
    }
}
