//
//  ToolsOutlineWC.swift
//  ReactNativeGUITools
//
//  Created by Tejas on 02/05/24.
//

import Cocoa
import SwiftUI

class ToolsOutlineWC: NSWindowController {
    private(set) var workspaceController: ProjectWorkspaceController?

    var projectInfo: ProjectInfo? {
        didSet {
            window?.title = projectInfo?.name ?? "-"
            if let projectInfo = projectInfo {
                workspaceController?.projectInfo = projectInfo
            }
        }
    }

    convenience init(project: ProjectInfo) {
        let workspace = ProjectWorkspaceController(projectInfo: project)
        let host = NSHostingController(rootView: ProjectWorkspaceView(controller: workspace))
        let window = NSWindow(contentViewController: host)
        window.title = project.name ?? "-"
        window.setContentSize(NSSize(width: 980, height: 680))
        window.minSize = NSSize(width: 720, height: 500)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        self.init(window: window)
        self.workspaceController = workspace
        self.projectInfo = project
        window.delegate = self
        track()
    }

    /// A row is a transient projection; a window belongs to a stable project ID.
    @discardableResult
    static func show(project: ProjectInfo, selectingTab tab: Int? = nil) -> ToolsOutlineWC? {
        let controllers = NSWindowController.getAllControllers()
        let controller: ToolsOutlineWC
        if let existing = controllers.compactMap({ $0 as? ToolsOutlineWC }).first(where: { $0.projectInfo?.id == project.id }) {
            controller = existing
        } else {
            let created = ToolsOutlineWC(project: project)
            if let frame = controllers.first?.window?.frame {
                created.location = frame
            }
            controller = created
        }
        controller.projectInfo = project
        controller.window?.makeKeyAndOrderFront(nil)
        if let tab = tab {
            controller.selectTab(at: tab)
        }
        NSApp.activate(ignoringOtherApps: true)
        return controller
    }

    var location: NSRect? {
        didSet {
            if let location = location {
                self.centerWindow(relativeTo: location)
            }
        }
    }

    override func windowDidLoad() {
        super.windowDidLoad()
        window?.delegate = self
        track()
    }

    func selectTab(at index: Int) {
        workspaceController?.selectTab(index: index)
    }

    deinit {
        self.remove()
    }
}

extension ToolsOutlineWC: NSWindowDelegate {
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        workspaceController?.cancelAllWork()
        return true
    }

    func windowWillClose(_ notification: Notification) {
        workspaceController?.cancelAllWork()
    }
}
