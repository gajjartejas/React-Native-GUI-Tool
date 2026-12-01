# Project map

Paths below are relative to `ReactNativeGUITools/`. Use this map to narrow searches;
read only the relevant files and their direct collaborators. Verify current source
before editing; update affected entries when moving ownership or files.

| Feature | Start here | Direct collaborators |
| --- | --- | --- |
| App entry & window routing | `ReactNativeGUIToolsApp.swift`, `Controller/AppWindowRouter.swift` | `AppDelegate.swift`, `Utils/LibraryWindowAdapter.swift`, `Controller/ToolsOutlineWC.swift` |
| Project list/search/drop | `Controller/ProjectLibraryController.swift`, `View/SwiftUI/ProjectLibraryView.swift` | `Modal/ProjectInfo/ProjectInfoManager.swift`, `Controller/ProjectListMenuController/` |
| Context menus/actions | `Controller/ProjectListMenuController/` | `View/SwiftUI/ProjectLibraryView.swift`, `View/ProjectListContexMenu/ProjectListMenu/ProjectListMenu.swift`, `Modal/ProjectInfo/ProjectInfo+Commands.swift`, `Utils/AppUtils.swift` |
| Status menu | `Controller/ProjectListStatusBarMenuController/` | `AppDelegate.swift`, `Controller/AppWindowRouter.swift`, context-menu controller, project manager |
| Custom actions | `Controller/CustomActionsController.swift`, `View/SwiftUI/CustomActionsView.swift` | `Modal/ProjectInfo/CustomMenuScript.swift`, `ProjectInfo+CustomActions.swift` in the same model folder |
| Project metadata/order | `Modal/ProjectInfo/` | `PackageManifestReader.swift`, `ProjectOrdering.swift`, `ProjectInfo.swift`, project manager |
| Settings/tool discovery | `Controller/SettingsController.swift`, `View/SwiftUI/SettingsView.swift` | `Modal/MainSettings/`, `Utils/LoginItemService.swift` |
| Project windows/navigation | `Controller/ToolsOutlineWC.swift`, `Controller/ProjectWorkspaceController.swift` | `View/SwiftUI/ProjectWorkspaceView.swift` |
| System diagnostics | `Controller/SystemDiagnosticsController.swift`, `View/SwiftUI/SystemInfoSwiftUIView.swift` | `Modal/SystemDiagnostics.swift`, `Utils/SystemDiagnosticsScanner.swift` |
| Project inspector | `Controller/ProjectInfoController.swift`, `View/SwiftUI/ProjectInfoSwiftUIView.swift` | `Modal/ProjectMetadata.swift` |
| Main window standalone tools | `Controller/AppWindowRouter.swift` | `View/SwiftUI/ProjectLibraryView.swift` (Tools menu and tool view) |
| Command tools (NPM/Yarn/Build/ADB/Scrcpy/Keytool/Bundletool/APK Tool) | `Controller/ToolSessionController.swift`, `Controller/ToolSessionFactory.swift` | `View/SwiftUI/ToolConsoleSwiftUIView.swift`, `Modal/*ToolPolicy.swift`, `Modal/ApktoolPolicy.swift`, `Modal/KeytoolPolicy.swift`, `Modal/BundletoolPolicy.swift`, `Utils/StreamingToolRunner.swift` |
| FCM notification composer | `Controller/FcmNotificationController.swift`, `View/SwiftUI/FcmNotificationView.swift` | `Modal/FcmNotificationPolicy.swift`, `Utils/FcmNotificationService.swift` |
| IAP receipt inspector | `Controller/IapReceiptController.swift`, `View/SwiftUI/IapReceiptInspectorView.swift` | `Modal/IapReceiptInspector.swift`, `Utils/IapSignatureVerifier.swift` |
| Design tokens | `View/SwiftUI/DesignTokens.swift` | `Assets.xcassets/` |
| Shared placeholders | `View/SwiftUI/ProjectWorkspaceView.swift` (`ToolPlaceholderView`) | Reusable empty/placeholder state view |
| Persistence | `Extensions/PlistStorable.swift` | `Modal/ProjectInfo/`, `Modal/MainSettings/`; preserve existing coding keys and `RNGUI_SUPPORT_DIR` override |

Root-level tooling:

- `ReactNativeGUITools.xcodeproj/project.pbxproj`: file membership/build settings for `ReactNativeGUITools` and `ReactNativeGUIToolsUITests`.
- `ReactNativeGUITools.xcodeproj/xcshareddata/xcschemes/ReactNativeGUITools.xcscheme`: shared build/test scheme.
- `scripts/test_mvc.py`: dependency checks and standalone Swift regression runner.
- `Tests/MVCRegressionTests.swift`, `Tests/UIVerification.swift`, `Tests/FeatureUIVerification.swift`: model, persistence, menu, and SwiftUI controller checks.
- `ReactNativeGUIToolsUITests/ReactNativeGUIToolsUITests.swift`: macOS XCUITest end-to-end journeys.
- [Validation commands](validation.md) and [issue workflow](github.md): load only for the corresponding work.
