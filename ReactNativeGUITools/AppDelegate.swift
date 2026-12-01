//
//  AppDelegate.swift
//  ReactNativeGUITools
//
//  Created by Tejas on 14/03/24.
//

import Cocoa

final class AppDelegate: NSObject, NSApplicationDelegate {
    var projectListContexMenu: ProjectListStatusBarMenuController!

    func applicationDidFinishLaunching(_ aNotification: Notification) {
        let projectInfos = ProjectInfoManager.shared.get(type: .menu)
        let menuController = ProjectListStatusBarMenuController(projectInfos: projectInfos)
        menuController.onShowMainWindow = {
            Task { @MainActor in
                AppWindowRouter.shared.showLibraryWindow()
            }
        }
        menuController.onOpenSettings = {
            Task { @MainActor in
                AppWindowRouter.shared.showSettings()
            }
        }
        projectListContexMenu = menuController
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        Task { @MainActor in
            AppWindowRouter.shared.showLibraryWindow()
        }
        return true
    }

    @IBAction func openSettings(_ sender: Any) {
        Task { @MainActor in
            AppWindowRouter.shared.showSettings()
        }
    }
}
