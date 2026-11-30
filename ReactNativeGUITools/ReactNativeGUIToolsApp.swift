//
//  ReactNativeGUIToolsApp.swift
//  ReactNativeGUITools
//

import SwiftUI

@main
struct ReactNativeGUIToolsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.openWindow) private var openWindow

    private let router = AppWindowRouter.shared

    var body: some Scene {
        Window("RnGuiTools", id: "library") {
            ProjectLibraryView(controller: router.libraryController)
                .background(
                    LibraryWindowAccessor { window in
                        router.attachLibraryWindow(window)
                        router.registerOpenLibraryAction {
                            openWindow(id: "library")
                        }
                    }
                )
        }
        .defaultSize(width: 480, height: 560)
        .commands {
            SidebarCommands()

            CommandGroup(replacing: .appSettings) {
                Button("Settings…") {
                    router.showSettings()
                }
                .keyboardShortcut(",", modifiers: .command)
            }

            CommandGroup(after: .newItem) {
                Button("Add Project Folder…") {
                    router.libraryController.browseAndImportProjects()
                }
                .keyboardShortcut("o", modifiers: .command)
            }
        }

        Settings {
            SettingsView(controller: router.settingsController)
        }
    }
}
