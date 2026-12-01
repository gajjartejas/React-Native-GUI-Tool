<p align="center">
  <img src="Images/banner.png" alt="RnGuiTools Banner with App Icon" width="100%" />
</p>

<div align="center">

[![Latest Release](https://img.shields.io/github/v/release/gajjartejas/React-Native-GUI-Tool?style=flat-square&color=5B4BDB)](https://github.com/gajjartejas/React-Native-GUI-Tool/releases/latest)
[![Platform](https://img.shields.io/badge/macOS-13.0%2B-1E1B4B?style=flat-square&logo=apple&logoColor=white)](#requirements)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-AppKit-F05138?style=flat-square&logo=swift&logoColor=white)](#building-from-source)
[![License](https://img.shields.io/badge/License-GPLv3-3B82F6?style=flat-square)](LICENSE)

**A native macOS SwiftUI workspace for managing multiple React Native projects, package scripts, mobile build tools, and push/receipt utilities.**

[Download Latest Release](https://github.com/gajjartejas/React-Native-GUI-Tool/releases/latest) · [Screenshots](#screenshots) · [Features](#features) · [Building from Source](#building-from-source)

</div>

---

## Screenshots

### Project Library & Workspace

| Project Library (`ShopCraftMobile`, `FinPulseWallet`, `AeroTravelApp`, `FitTrackPro`) | Project Info & Native Identifiers |
| :---: | :---: |
| <img src="Images/library.png" alt="Project Library showing example React Native projects" width="380" /> | <img src="Images/workspace-info.png" alt="Project Info workspace showing bundle IDs and dependencies" width="540" /> |

### Script Runner & Developer Utilities

| NPM Package Runner (Live Streaming Output) | FCM HTTP v1 Notification Composer |
| :---: | :---: |
| <img src="Images/workspace-npm.png" alt="NPM runner executing install in ShopCraftMobile workspace" width="500" /> | <img src="Images/fcm-tool.png" alt="FCM Notification composer standalone tool" width="380" /> |

---

## Features

### Project Library
- **Multi-project library** with drag-and-drop folder import, search across project names and React Native versions, manual reordering, sorting, and inline renaming.
- **Quick launch actions** to open any project in **Finder**, **Terminal**, your configured **Code Editor**, **Xcode**, or **Android Studio**.
- **Menu bar status item** (`status-bar-icon`) and context menu for fast access to project scripts and custom actions, plus an optional **Always on Top** window pin.

### Per-Project Workspace
- **Multi-window workflow**: Open multiple React Native projects side by side in dedicated workspace windows.
- **Project Info**: Inspects `package.json` (version, React/React Native versions, searchable dependencies table), iOS `PRODUCT_BUNDLE_IDENTIFIER`, and Android `applicationId` / `namespace`.
- **NPM & Yarn Runners**: Run package installs, audits, outdated checks, and `package.json` scripts with streaming output, exit status badges, copy/clear controls, and process cancellation.
- **Generate Build**: Build Android APK and App Bundle (`aab`) targets directly from the workspace.
- **Custom Actions**: Save reusable per-project shell commands or executable script files with custom ordering.

### Standalone Mobile & Diagnostics Tools
- **ADB & Scrcpy**: Device discovery, APK installation, commands, and Android screen mirroring.
- **Bundletool & APK Tool**: Build/extract `.apks` archives from Android App Bundles, install APKS, and decode/rebuild APKs.
- **Keytool**: Inspect Java keystores and certificate fingerprints with masked password fields.
- **System Info**: Scans installed toolchain versions (Node, NPM, Yarn, Watchman, CocoaPods, Java, ADB, Xcode, Android Studio, APK Tool, Bundletool, Scrcpy).
- **FCM Notification**: Compose, validate, and test Firebase Cloud Messaging HTTP v1 notifications using Application Default Credentials or OAuth bearer tokens.
- **IAP Receipt Inspector**: Inspect and validate StoreKit 2 JWS transactions and legacy PKCS#7 App Store receipts.

### Native macOS Design
- Layered `AppIcon.icon` supporting Light, Dark, Tinted, and Clear Liquid Glass appearances alongside macOS 13+ `.icns` and asset catalog fallbacks.
- Native SF Symbols throughout toolbars, sidebars, and controls.
- Dedicated **Settings** (`Cmd + ,`) for **Launch at Login** and auto-detected developer application paths.

---

## Requirements

- **macOS 13.0** or later (`MACOSX_DEPLOYMENT_TARGET = 13.0`)
- Standard mobile tooling (Node.js, npm/yarn, Xcode, Android Studio / `adb`, etc.) as needed by the tools you run.

## Binaries

Download the latest signed/precompiled release from [React-Native-GUI-Tool Releases](https://github.com/gajjartejas/React-Native-GUI-Tool/releases/latest).

## Building from Source

```bash
git clone https://github.com/gajjartejas/React-Native-GUI-Tool.git
cd React-Native-GUI-Tool

# Build the macOS app
xcodebuild -project ReactNativeGUITools.xcodeproj \
  -scheme ReactNativeGUITools \
  -configuration Debug \
  -destination 'platform=macOS' \
  build

# Run MVC boundary & regression checks
python3 scripts/test_mvc.py

# Run XCUITest suite
xcodebuild -project ReactNativeGUITools.xcodeproj \
  -scheme ReactNativeGUITools \
  -destination 'platform=macOS' \
  test
```

## License

_GNU GENERAL PUBLIC LICENSE version 3_ by [Free Software Foundation, Inc.](https://www.fsf.org/) — see [LICENSE](LICENSE) for full terms.
