//
//  ProjectInfoController.swift
//  ReactNativeGUITools
//

import AppKit
import Combine
import Foundation

@MainActor
final class ProjectInfoController: ObservableObject {
    @Published var projectInfo: ProjectInfo? {
        didSet {
            reload()
        }
    }
    @Published var searchQuery: String = "" {
        didSet {
            applyFilter()
        }
    }
    @Published private(set) var metadata: ProjectMetadata?
    @Published private(set) var filteredDependencies: [ProjectMetadata.Dependency] = []
    @Published private(set) var summaryText: String = ""
    @Published private(set) var statusText: String = "Open a project to inspect its metadata."
    @Published private(set) var isLoading: Bool = false

    var performShortcut: ((ProjectShortcut, ProjectInfo) -> Void)?

    private var requestToken = UUID()
    private let menuController = ProjectListMenuController()

    func reload() {
        let token = UUID()
        requestToken = token
        metadata = nil
        filteredDependencies = []

        guard let project = projectInfo else {
            summaryText = ""
            statusText = "Open a project to inspect its metadata."
            isLoading = false
            return
        }

        summaryText = "Loading…"
        statusText = "Reading package.json and native identifiers…"
        isLoading = true
        let path = project.path

        DispatchQueue.global(qos: .utility).async { [weak self] in
            let result = Result { try ProjectMetadata.read(path: path) }
            DispatchQueue.main.async {
                guard let self = self, self.requestToken == token else { return }
                self.isLoading = false
                switch result {
                case .success(let value):
                    self.metadata = value
                    self.summaryText = value.summary
                    self.statusText = "\(value.dependencies.count) dependencies. Native build-setting expressions are shown as declared."
                    self.applyFilter()
                case .failure(let error):
                    self.summaryText = "Unable to read project metadata."
                    self.statusText = error.localizedDescription
                }
            }
        }
    }

    private func applyFilter() {
        filteredDependencies = metadata?.filtered(searchQuery) ?? []
    }

    func clearSearch() {
        searchQuery = ""
    }

    func triggerShortcut(_ shortcut: ProjectShortcut) {
        guard let project = projectInfo else { return }
        if shortcut == .refresh {
            reload()
            return
        }
        if let performShortcut = performShortcut {
            performShortcut(shortcut, project)
            return
        }
        let action: ProjectAction
        switch shortcut {
        case .finder: action = .showInFinder
        case .terminal: action = .openInTerminal
        case .editor: action = .openInCodeEditor
        case .xcode: action = .openInXcode
        case .android: action = .openInAndroidStudio
        case .refresh: return
        }
        if let message = menuController.perform(action, on: project) {
            statusText = message
        }
    }
}
