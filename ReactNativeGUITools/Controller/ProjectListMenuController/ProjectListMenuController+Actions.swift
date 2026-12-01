//
//  ProjectListMenuController+Actions.swift
//  ReactNativeGUITools
//
//  Created by Tejas on 01/06/24.
//

import Cocoa

extension ProjectListMenuController: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        delegate?.projectListMenuNeedsUpdate(menu)
    }
}

extension ProjectListMenuController {
    // MARK: - Shared Action Routing

    /// Executes a project action directly against a resolved `ProjectInfo` instance.
    /// Returns an optional status message if a precondition (missing path or default app) fails.
    @discardableResult
    func perform(_ action: ProjectAction, on projectInfo: ProjectInfo) -> String? {
        switch action {
        case .copyPath:
            let pasteboard = NSPasteboard.general
            pasteboard.declareTypes([.string], owner: nil)
            pasteboard.setString(projectInfo.path, forType: .string)
            return nil
        case .metroReload:
            requestMetroEndpoint("http://localhost:8081/reload", label: "metroReload")
            return nil
        case .metroLaunchDevtools:
            requestMetroEndpoint("http://localhost:8081/launch-js-devtools", label: "metroLaunchDevtools")
            return nil
        case .metroDebug:
            requestMetroEndpoint("http://localhost:8081/debug", label: "metroDebug")
            return nil
        case .metroViewiOSSource:
            if let url = URL(string: "http://localhost:8081/index.bundle?platform=ios&dev=true") {
                NSWorkspace.shared.open(url)
            }
            return nil
        case .metroViewAndroidSource:
            if let url = URL(string: "http://localhost:8081/index.bundle?platform=android&dev=true") {
                NSWorkspace.shared.open(url)
            }
            return nil
        default:
            break
        }

        guard FileManager.default.fileExists(atPath: projectInfo.path) else {
            return "Project folder is missing at \(projectInfo.path)."
        }

        switch action {
        case .showInFinder:
            NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: projectInfo.path)
        case .openInTerminal:
            openTerminal(at: projectInfo.path)
        case .openInCodeEditor:
            guard let defaultCodeEditor = MainSettingsManager.shared.mainSettings.defaultCodeEditor else {
                return "Select a default Code Editor in Settings → Locations first."
            }
            launchApplication(at: projectInfo.path, using: defaultCodeEditor)
        case .openInAndroidStudio:
            guard let defaultAndroidStudio = MainSettingsManager.shared.mainSettings.defaultAndroidStudio else {
                return "Select a default Android Studio in Settings → Locations first."
            }
            launchApplication(at: projectInfo.path + "/android", using: defaultAndroidStudio)
        case .openInXcode:
            guard let defaultXcode = MainSettingsManager.shared.mainSettings.defaultXcodePath else {
                return "Select a default Xcode in Settings → Locations first."
            }
            let path = projectInfo.path + "/ios"
            guard let xcodeProjectName = findXcodeProjectFile(atPath: path) else {
                return "No Xcode workspace or project found in ios/."
            }
            launchApplication(at: path + "/\(xcodeProjectName)", using: defaultXcode)
        case .runPackageScript(let name):
            let script = projectInfo.terminalCommand(.runScript(name))
            runTerminal(projectInfo.path, script)
        case .clean(let target):
            projectInfo.cleanupPaths(for: target).forEach(trashFolder)
        case .terminalCommand(let command):
            let script = projectInfo.terminalCommand(command)
            runTerminal(projectInfo.path, script)
        case .runCustomScript(let customScript):
            let terminalScript = projectInfo.terminalCommand(
                customScript.isFileScript ? .customFile(customScript.script) : .custom(customScript.script)
            )
            runTerminal(projectInfo.path, terminalScript)
        case .copyPath, .metroReload, .metroLaunchDevtools, .metroDebug, .metroViewiOSSource, .metroViewAndroidSource:
            break
        }
        return nil
    }

    private func requestMetroEndpoint(_ urlString: String, label: String) {
        guard let url = URL(string: urlString) else { return }
        URLSession.shared.get(url) { result in
            switch result {
            case let .success(data):
                if let dataString = String(data: data, encoding: .utf8) {
                    print("\(label): \(dataString)")
                }
            case let .failure(error):
                print("\(label): \(error)")
            }
        }
    }

    // MARK: - Actions

    @objc func openAction(_ sender: NSMenuItem) {
        guard let row = clickedRow, projectInfos.indices.contains(row) else { return }
        delegate?.projectListMenu(didSelectOpenMenuItem: sender, at: row)
    }

    @objc func showInFinderAction(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        perform(.showInFinder, on: projectInfo)
    }

    @objc func openInTerminalAction(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        perform(.openInTerminal, on: projectInfo)
    }

    @objc func copyPathAction(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        perform(.copyPath, on: projectInfo)
    }

    @objc func renameAction(_ sender: NSMenuItem) {
        guard let row = clickedRow, projectInfos.indices.contains(row) else { return }
        delegate?.projectListMenu(didSelectRenameMenuItem: sender, at: row)
    }

    @objc func removeAction(_ sender: NSMenuItem) {
        guard let row = clickedRow, projectInfos.indices.contains(row) else { return }
        delegate?.projectListMenu(didSelectRemoveMenuItem: sender, at: row)
    }

    @objc func runScript(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        perform(.runPackageScript(sender.title), on: projectInfo)
    }

    @objc func openInCodeEditorAction(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        perform(.openInCodeEditor, on: projectInfo)
    }

    @objc func openInAndroidStudioAction(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        perform(.openInAndroidStudio, on: projectInfo)
    }

    @objc func openInXcodeAction(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        perform(.openInXcode, on: projectInfo)
    }

    @objc func cleaniOSAllFolders(_ sender: NSMenuItem) {
        trashFolders(.cleaniOSAllFolders)
    }

    @objc func cleaniOSBuildFolder(_ sender: NSMenuItem) {
        trashFolders(.cleaniOSBuildFolder)
    }

    @objc func cleaniOSPodsFolder(_ sender: NSMenuItem) {
        trashFolders(.cleaniOSPodsFolder)
    }

    @objc func cleanAndroidAllFolders(_ sender: NSMenuItem) {
        trashFolders(.cleanAndroidAllFolders)
    }

    @objc func cleanAndroidBuildFolder(_ sender: NSMenuItem) {
        trashFolders(.cleanAndroidBuildFolder)
    }

    @objc func cleanAndroidAppBuildFolder(_ sender: NSMenuItem) {
        trashFolders(.cleanAndroidAppBuildFolder)
    }

    @objc func cleanAndroidAppReleaseFolder(_ sender: NSMenuItem) {
        trashFolders(.cleanAndroidAppReleaseFolder)
    }

    @objc func cleanAlliOSAllAndroid(_ sender: NSMenuItem) {
        trashFolders(.cleanAlliOSAllAndroid)
    }

    @objc func cleanNodeModules(_ sender: NSMenuItem) {
        trashFolders(.cleanNodeModules)
    }

    private func trashFolders(_ target: ProjectInfo.CleanupTarget) {
        guard let projectInfo = currentProject else { return }
        perform(.clean(target), on: projectInfo)
    }

    @objc func npmStart(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        perform(.terminalCommand(.npmStart), on: projectInfo)
    }

    @objc func npmInstall(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        perform(.terminalCommand(.npmInstall), on: projectInfo)
    }

    @objc func npmStartResetCache(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        perform(.terminalCommand(.npmStartResetCache), on: projectInfo)
    }

    @objc func npmRestart(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        perform(.terminalCommand(.npmRestart), on: projectInfo)
    }

    @objc func npmStop(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        perform(.terminalCommand(.npmStop), on: projectInfo)
    }

    @objc func npmCacheClean(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        perform(.terminalCommand(.npmCacheClean), on: projectInfo)
    }

    @objc func npmCacheVerify(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        perform(.terminalCommand(.npmCacheVerify), on: projectInfo)
    }

    @objc func watchmanWatchDelAll(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        perform(.terminalCommand(.watchmanWatchDelAll), on: projectInfo)
    }

    @objc func watchmanShutdownServer(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        perform(.terminalCommand(.watchmanShutdownServer), on: projectInfo)
    }

    @objc func watchmanWatch(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        perform(.terminalCommand(.watchmanWatch), on: projectInfo)
    }

    @objc func metroReload(_ sender: NSMenuItem) {
        requestMetroEndpoint("http://localhost:8081/reload", label: "metroReload")
    }

    @objc func metroLaunchDevtools(_ sender: NSMenuItem) {
        requestMetroEndpoint("http://localhost:8081/launch-js-devtools", label: "metroLaunchDevtools")
    }

    @objc func metroDebug(_ sender: NSMenuItem) {
        requestMetroEndpoint("http://localhost:8081/debug", label: "metroDebug")
    }

    @objc func metroViewiOSSource(_ sender: NSMenuItem) {
        if let url = URL(string: "http://localhost:8081/index.bundle?platform=ios&dev=true") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc func metroViewAndroidSource(_ sender: NSMenuItem) {
        if let url = URL(string: "http://localhost:8081/index.bundle?platform=android&dev=true") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc func podInstall(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        perform(.terminalCommand(.podInstall), on: projectInfo)
    }

    @objc func podUpdate(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        perform(.terminalCommand(.podUpdate), on: projectInfo)
    }

    @objc func podOutdated(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        perform(.terminalCommand(.podOutdated), on: projectInfo)
    }

    @objc func podDeintegrate(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        perform(.terminalCommand(.podDeintegrate), on: projectInfo)
    }

    @objc func podEnv(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        perform(.terminalCommand(.podEnv), on: projectInfo)
    }

    @objc func podCacheList(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        perform(.terminalCommand(.podCacheList), on: projectInfo)
    }

    @objc func podCacheCleanAll(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        perform(.terminalCommand(.podCacheCleanAll), on: projectInfo)
    }

    @objc func runCustomActionScript(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        guard FileManager.default.fileExists(atPath: projectInfo.path) else { return }

        let selectedScript: ProjectInfo.CustomMenuScript
        if let customScript = sender.representedObject as? ProjectInfo.CustomMenuScript {
            selectedScript = customScript
        } else if let found = projectInfo.customMenuScripts?.first(where: { $0.name == sender.title }) {
            selectedScript = found
        } else {
            return
        }

        perform(.runCustomScript(selectedScript), on: projectInfo)
    }

    @objc func customActionsEdit(_ sender: NSMenuItem) {
        guard let projectInfo = currentProject else { return }
        guard FileManager.default.fileExists(atPath: projectInfo.path) else { return }
        if let onOpenProject = onOpenProject {
            onOpenProject(projectInfo, 12)
        } else {
            ToolsOutlineWC.show(project: projectInfo, selectingTab: 12)
        }
    }
}
