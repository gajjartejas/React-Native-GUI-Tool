//
//  ProjectLibraryController.swift
//  ReactNativeGUITools
//

import AppKit
import Combine
import Foundation
import UniformTypeIdentifiers

struct ProjectLibraryItem: Identifiable {
    let id: String
    let name: String
    let path: String
    let displayPath: String
    let versionString: String
    let monogram: String
    let isAvailable: Bool
    let packageScripts: [ProjectInfo.PackageJsonScript]
    let customScripts: [ProjectInfo.CustomMenuScript]
}

@MainActor
final class ProjectLibraryController: ObservableObject {
    @Published private(set) var items: [ProjectLibraryItem] = []
    @Published private(set) var totalProjectCount: Int = 0
    @Published var searchQuery: String = "" {
        didSet {
            guard searchQuery != appliedSearchQuery else { return }
            appliedSearchQuery = searchQuery
            projectManager.searchBy(searchQuery, type: .list)
        }
    }
    @Published var selectedProjectID: String?
    @Published private(set) var renamingProjectID: String?
    @Published var isAlwaysOnTop: Bool = false {
        didSet {
            onWindowLevelChange?(isAlwaysOnTop)
        }
    }
    @Published var statusMessage: String?

    var isSearching: Bool {
        !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var onOpenProject: ((ProjectInfo, Int?) -> Void)?
    var onOpenSettings: (() -> Void)?
    var onWindowLevelChange: ((Bool) -> Void)?
    var onQuit: (() -> Void)?

    let menuController: ProjectListMenuController
    private let projectManager: ProjectInfoManager
    private var appliedSearchQuery: String = ""
    private var observers: [NSObjectProtocol] = []

    init(
        projectManager: ProjectInfoManager = .shared,
        menuController: ProjectListMenuController = ProjectListMenuController()
    ) {
        self.projectManager = projectManager
        self.menuController = menuController

        self.menuController.onOpenProject = { [weak self] project, tab in
            self?.open(project: project, selectingTab: tab)
        }

        let changeObserver = NotificationCenter.default.addObserver(
            forName: ProjectInfoManager.NotificationNames.projectInfoDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.refresh() }
            } else {
                DispatchQueue.main.async { [weak self] in self?.refresh() }
            }
        }
        let activeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.refresh() }
            } else {
                DispatchQueue.main.async { [weak self] in self?.refresh() }
            }
        }
        observers = [changeObserver, activeObserver]
        refresh()
    }

    deinit {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    func refresh() {
        let visible = projectManager.get(type: .list)
        let all = projectManager.get(type: .all)
        totalProjectCount = all.count
        items = visible.map { project in
            let available = FileManager.default.fileExists(atPath: project.path)
            let name = project.name ?? "-"
            let monogram = available ? getShortenedString(from: project.name).uppercased() : "?"
            let displayPath = convertToRelativePaths(from: project.path) ?? project.path
            return ProjectLibraryItem(
                id: project.id,
                name: name,
                path: project.path,
                displayPath: displayPath,
                versionString: project.packageVersionString ?? "-",
                monogram: monogram.isEmpty ? "-" : monogram,
                isAvailable: available,
                packageScripts: project.orderedPackageJsonScripts ?? [],
                customScripts: project.customMenuScripts ?? []
            )
        }
        if let rename = renamingProjectID, !items.contains(where: { $0.id == rename }) {
            cancelRename()
        }
        if let selected = selectedProjectID, !items.contains(where: { $0.id == selected }) {
            selectedProjectID = items.first?.id
        }
    }

    func setSearchQuery(_ query: String) {
        searchQuery = query
    }

    func clearSearch() {
        searchQuery = ""
    }

    func sort(by key: ProjectInfoManager.SortKey) {
        projectManager.sorted(by: key)
    }

    var canReorderProjects: Bool {
        !isSearching && renamingProjectID == nil && items.count > 1
    }

    @discardableResult
    func moveProject(id: String, relativeTo targetID: String, after: Bool) -> Bool {
        guard canReorderProjects else { return false }
        return projectManager.move(id: id, relativeTo: targetID, after: after)
    }

    private var selectedProjectIndex: Int? {
        guard canReorderProjects, let id = selectedProjectID else { return nil }
        return items.firstIndex { $0.id == id }
    }

    var canMoveSelectedProjectUp: Bool {
        selectedProjectIndex.map { $0 > 0 } ?? false
    }

    var canMoveSelectedProjectDown: Bool {
        selectedProjectIndex.map { $0 < items.count - 1 } ?? false
    }

    func moveSelectedProject(after: Bool) {
        guard let index = selectedProjectIndex else { return }
        let target = index + (after ? 1 : -1)
        guard items.indices.contains(target) else { return }
        moveProject(id: items[index].id, relativeTo: items[target].id, after: after)
    }

    func browseAndImportProjects() {
        let openPanel = NSOpenPanel()
        openPanel.title = "Select Project(s)"
        openPanel.message = "Select React Native project folder(s)"
        openPanel.canChooseDirectories = true
        openPanel.canChooseFiles = false
        openPanel.allowsMultipleSelection = true
        openPanel.canCreateDirectories = true

        openPanel.begin { [weak self] response in
            guard response == .OK else { return }
            let candidates = openPanel.urls.map { url in
                ProjectInfo(id: UUID().uuidString, path: url.path)
            }
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.importProjects(candidates, at: self.items.count)
            }
        }
    }

    @discardableResult
    func importProjects(
        _ projects: [ProjectInfo],
        at index: Int,
        confirmDuplicate: ((ProjectInfo) -> Bool)? = nil
    ) -> Bool {
        let targetIndex = min(max(0, index), projectManager.get(type: .list).count)
        let ok = projectManager.importProjects(projects, at: targetIndex) { project in
            if let confirmDuplicate = confirmDuplicate {
                return confirmDuplicate(project)
            }
            var approved = false
            _ = ConfirmAlertView(
                message: "Duplicate Project",
                informativeText: "A project \(project.name ?? "") with the same path already exists. Do you want to add it again?",
                confirmButtonTitle: "OK",
                cancelButtonTitle: "Cancel",
                confirmAction: { approved = true },
                cancelAction: {}
            )
            return approved
        }
        if let first = projects.first, ok {
            if let imported = projectManager.get(type: .all).first(where: { $0.path == first.path }) {
                selectedProjectID = imported.id
            }
        }
        return ok
    }

    func handleDrop(providers: [NSItemProvider], at index: Int?) -> Bool {
        let urlProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !urlProviders.isEmpty else { return false }

        let targetID = index.flatMap { items.indices.contains($0) ? items[$0].id : nil }
        let group = DispatchGroup()
        var urls = Array<URL?>(repeating: nil, count: urlProviders.count)
        let lock = NSLock()

        for (position, provider) in urlProviders.enumerated() {
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                defer { group.leave() }
                let resolvedURL: URL?
                if let data = item as? Data {
                    resolvedURL = URL(dataRepresentation: data, relativeTo: nil)
                } else if let url = item as? URL {
                    resolvedURL = url
                } else if let str = item as? String {
                    resolvedURL = URL(string: str)
                } else {
                    resolvedURL = nil
                }
                if let url = resolvedURL, url.isFileURL {
                    lock.lock()
                    urls[position] = url
                    lock.unlock()
                }
            }
        }

        group.notify(queue: .main) { [weak self] in
            guard let self = self else { return }
            let candidates = urls.compactMap { url -> ProjectInfo? in
                guard let url = url, ProjectInfo.isDirectory(atPath: url.path) else { return nil }
                return ProjectInfo(id: UUID().uuidString, path: url.path)
            }
            guard !candidates.isEmpty else { return }
            let targetIndex = targetID.flatMap { id in self.items.firstIndex { $0.id == id } } ?? self.items.count
            self.importProjects(candidates, at: targetIndex)
        }
        return true
    }

    func openProject(id: String, selectingTab tab: Int? = nil) {
        guard let project = projectManager.project(withID: id) else { return }
        open(project: project, selectingTab: tab)
    }

    func openSelectedProject() {
        guard let selectedProjectID = selectedProjectID else { return }
        openProject(id: selectedProjectID)
    }

    private func open(project: ProjectInfo, selectingTab tab: Int?) {
        guard FileManager.default.fileExists(atPath: project.path) else {
            statusMessage = "Project folder is missing at \(project.path)."
            return
        }
        statusMessage = nil
        if let onOpenProject = onOpenProject {
            onOpenProject(project, tab)
        } else {
            ToolsOutlineWC.show(project: project, selectingTab: tab)
        }
    }

    func beginRename(id: String) {
        guard items.contains(where: { $0.id == id }) else { return }
        renamingProjectID = id
        selectedProjectID = id
    }

    func commitRename(id: String, newName: String) {
        guard renamingProjectID == id else { return }
        renamingProjectID = nil
        _ = projectManager.rename(id: id, to: newName)
    }

    func cancelRename() {
        renamingProjectID = nil
    }

    func removeProject(id: String) {
        _ = projectManager.remove(id: id)
    }

    func removeSelectedProject() {
        guard let selectedProjectID = selectedProjectID else { return }
        removeProject(id: selectedProjectID)
    }

    func performAction(_ action: ProjectAction, for projectID: String) {
        guard let project = projectManager.project(withID: projectID) else { return }
        statusMessage = menuController.perform(action, on: project)
    }

    func toggleAlwaysOnTop() {
        isAlwaysOnTop.toggle()
    }

    func openSettings() {
        if let onOpenSettings = onOpenSettings {
            onOpenSettings()
        } else {
            AppWindowRouter.shared.showSettings()
        }
    }

    func openGitHub() {
        if let url = URL(string: "https://github.com/gajjartejas/React-Native-GUI-Tool") {
            NSWorkspace.shared.open(url)
        }
    }

    func openSponsor() {
        if let url = URL(string: "https://github.com/sponsors/gajjartejas") {
            NSWorkspace.shared.open(url)
        }
    }

    func quitApp() {
        if let onQuit = onQuit {
            onQuit()
        } else {
            NSApplication.shared.terminate(nil)
        }
    }
}
