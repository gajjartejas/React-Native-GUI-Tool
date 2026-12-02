//
//  ProjectLibraryView.swift
//  ReactNativeGUITools
//

import SwiftUI
import UniformTypeIdentifiers

struct MainWindowView: View {
    let library: ProjectLibraryController
    @ObservedObject var tools: MainToolsController

    var body: some View {
        if let tool = tools.selectedTool {
            VStack(spacing: 0) {
                HStack {
                    Button {
                        tools.select(nil)
                    } label: {
                        Label("Projects", systemImage: "chevron.left")
                    }
                    .accessibilityIdentifier("mainTools.projectsButton")

                    Spacer()

                    Picker("Tool", selection: Binding(
                        get: { tool },
                        set: { tools.select($0) }
                    )) {
                        ForEach(MainTool.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    .fixedSize()
                    .accessibilityIdentifier("mainTools.toolPicker")
                }
                .padding(.horizontal, DesignTokens.Spacing.m)
                .padding(.vertical, DesignTokens.Spacing.s)

                Divider()
                toolDetail(tool)
                    .id(tool)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(DesignTokens.Colors.windowBackground)
            .tint(DesignTokens.Colors.accent)
            .frame(minWidth: 480, minHeight: 500)
        } else {
            ProjectLibraryView(controller: library, onSelectTool: { tools.select($0) })
        }
    }

    @ViewBuilder
    private func toolDetail(_ tool: MainTool) -> some View {
        if let session = tools.session(for: tool) {
            ToolConsoleSwiftUIView(controller: session, usesSegmentedOperations: tool == .apktool)
        } else {
            switch tool {
            case .systemInfo:
                SystemInfoSwiftUIView(controller: tools.diagnostics)
            case .fcmNotification:
                FcmNotificationView(controller: tools.fcmNotification)
            case .iapReceipt:
                IapReceiptInspectorView(controller: tools.iapReceipt)
            case .adb, .scrcpy, .bundletool, .keytool, .apktool:
                EmptyView()
            }
        }
    }
}

struct ProjectLibraryView: View {
    @ObservedObject var controller: ProjectLibraryController
    var onSelectTool: ((MainTool) -> Void)? = nil
    @State private var isDropTargeted = false
    @State private var reorder = RowReorderState()
    @State private var pendingRemovalItem: ProjectLibraryItem?
    @FocusState private var isSearchFocused: Bool
    @FocusState private var isProjectListFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()
            searchBar
            Divider()
            contentArea
            if let message = controller.statusMessage {
                statusBanner(message)
            }
            Divider()
            footerBar
        }
        .background(DesignTokens.Colors.windowBackground)
        .tint(DesignTokens.Colors.accent)
        .frame(minWidth: 380, minHeight: 420)
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            controller.handleDrop(providers: providers, at: nil)
        }
        .overlay(dropHighlightOverlay)
        .confirmationDialog(
            "Remove \"\(pendingRemovalItem?.name ?? "Project")\" from RnGuiTools?",
            isPresented: Binding(
                get: { pendingRemovalItem != nil },
                set: { if !$0 { pendingRemovalItem = nil } }
            ),
            presenting: pendingRemovalItem
        ) { item in
            Button("Remove", role: .destructive) {
                controller.removeProject(id: item.id)
                pendingRemovalItem = nil
            }
            Button("Cancel", role: .cancel) {
                pendingRemovalItem = nil
            }
        } message: { _ in
            Text("The project folder on disk will not be deleted.")
        }
    }

    private var headerBar: some View {
        HStack(spacing: DesignTokens.Spacing.s) {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                HStack(spacing: DesignTokens.Spacing.s) {
                    Text("Projects")
                        .font(DesignTokens.Typography.windowTitle)
                        .foregroundStyle(DesignTokens.Colors.textPrimary)
                    if controller.totalProjectCount > 0 {
                        Text(controller.isSearching ? "\(controller.items.count)/\(controller.totalProjectCount)" : "\(controller.totalProjectCount)")
                            .font(DesignTokens.Typography.captionMono)
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                            .padding(.horizontal, DesignTokens.Spacing.s)
                            .padding(.vertical, DesignTokens.Spacing.xxs)
                            .background(DesignTokens.Colors.surfaceMuted)
                            .clipShape(Capsule())
                    }
                }
            }

            Spacer()

            Button {
                controller.browseAndImportProjects()
            } label: {
                Label("Add", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)
            .help("Import React Native project folders")
            .accessibilityIdentifier("library.addProjectButton")

            Menu {
                Button("Sort by Name") { controller.sort(by: .name) }
                Button("Sort by Path") { controller.sort(by: .path) }
                Button("Sort by Version") { controller.sort(by: .versionString) }
            } label: {
                Label("Sort", systemImage: "arrow.up.arrow.down")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Sort saved projects")
            .accessibilityIdentifier("library.sortMenuButton")

            if let onSelectTool = onSelectTool {
                Menu("Tools") {
                    ForEach(MainTool.allCases) { tool in
                        Button(tool.title) { onSelectTool(tool) }
                    }
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .accessibilityIdentifier("library.toolsMenu")
            }

            Menu {
                Button {
                    controller.toggleAlwaysOnTop()
                } label: {
                    if controller.isAlwaysOnTop {
                        Label("Always on Top", systemImage: "checkmark")
                    } else {
                        Text("Always on Top")
                    }
                }
                Divider()
                Button("Settings…") { controller.openSettings() }
                Button("GitHub Repository") { controller.openGitHub() }
                Button("Sponsor") { controller.openSponsor() }
                Divider()
                Button("Quit RnGuiTools") { controller.quitApp() }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 15, weight: .medium))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("More options")
            .accessibilityLabel("More options")
            .accessibilityIdentifier("library.moreMenuButton")
        }
        .padding(.horizontal, DesignTokens.Spacing.m)
        .padding(.vertical, DesignTokens.Spacing.s + DesignTokens.Spacing.xs)
    }

    private var searchBar: some View {
        HStack(spacing: DesignTokens.Spacing.s) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .font(.system(size: 13))

            TextField("Search projects or React Native version", text: $controller.searchQuery)
                .textFieldStyle(.plain)
                .font(DesignTokens.Typography.body)
                .focused($isSearchFocused)
                .accessibilityIdentifier("library.searchField")

            if controller.isSearching {
                Button {
                    controller.clearSearch()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
                .accessibilityIdentifier("library.clearSearchButton")
            }
        }
        .padding(.horizontal, DesignTokens.Spacing.s + DesignTokens.Spacing.xs)
        .padding(.vertical, DesignTokens.Spacing.s)
        .background(DesignTokens.Colors.surfaceElevated)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.s))
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.s)
                .stroke(DesignTokens.Colors.border.opacity(0.6), lineWidth: 1)
        )
        .padding(.horizontal, DesignTokens.Spacing.m)
        .padding(.vertical, DesignTokens.Spacing.s)
        .background(
            Button("") { isSearchFocused = true }
                .keyboardShortcut("f", modifiers: .command)
                .hidden()
        )
    }

    @ViewBuilder
    private var contentArea: some View {
        if controller.totalProjectCount == 0 && !controller.isSearching {
            ProjectDropZoneView(
                isDropTargeted: isDropTargeted,
                onBrowse: { controller.browseAndImportProjects() }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if controller.items.isEmpty && controller.isSearching {
            VStack(spacing: DesignTokens.Spacing.s) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
                Text("No Matching Projects")
                    .font(DesignTokens.Typography.sectionTitle)
                    .foregroundStyle(DesignTokens.Colors.textPrimary)
                Text("No saved project matches \"\(controller.searchQuery)\".")
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                Button("Clear Search") {
                    controller.clearSearch()
                }
                .buttonStyle(.bordered)
                .padding(.top, DesignTokens.Spacing.xs)
            }
            .padding(DesignTokens.Spacing.l)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityIdentifier("library.emptySearchView")
        } else {
            List(selection: $controller.selectedProjectID) {
                ForEach(controller.items) { item in
                    ProjectRowView(
                        item: item,
                        isSelected: controller.selectedProjectID == item.id,
                        isRenaming: controller.renamingProjectID == item.id,
                        onSelect: {
                            controller.selectedProjectID = item.id
                            isProjectListFocused = true
                        },
                        onOpen: { controller.openProject(id: item.id) },
                        onReveal: { controller.performAction(.showInFinder, for: item.id) },
                        onCommitRename: { newName in controller.commitRename(id: item.id, newName: newName) },
                        onCancelRename: { controller.cancelRename() }
                    )
                    .modifier(ReorderableRow(id: item.id, isEnabled: controller.canReorderProjects, state: $reorder) { target, after in
                        controller.moveProject(id: item.id, relativeTo: target, after: after)
                    })
                    .tag(item.id)
                    .listRowInsets(EdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8))
                    .contextMenu {
                        ProjectContextMenu(
                            item: item,
                            onOpen: { controller.openProject(id: item.id) },
                            onRename: { controller.beginRename(id: item.id) },
                            onRemove: { pendingRemovalItem = item },
                            onEditCustomActions: { controller.openProject(id: item.id, selectingTab: 12) },
                            onAction: { action in controller.performAction(action, for: item.id) }
                        )
                    }
                }
                .onInsert(of: [.fileURL]) { index, providers in
                    _ = controller.handleDrop(providers: providers, at: index)
                }
            }
            .listStyle(.inset)
            .focused($isProjectListFocused)
            .onDeleteCommand {
                if let id = controller.selectedProjectID,
                   let selected = controller.items.first(where: { $0.id == id }) {
                    pendingRemovalItem = selected
                }
            }
            .background(
                Button("") { controller.openSelectedProject() }
                    .keyboardShortcut(.return, modifiers: [])
                    .hidden()
            )
            .accessibilityIdentifier("library.projectList")
        }
    }

    private func statusBanner(_ message: String) -> some View {
        HStack(spacing: DesignTokens.Spacing.s) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(DesignTokens.Colors.warning)
            Text(message)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textPrimary)
                .lineLimit(2)
            Spacer()
            Button {
                controller.statusMessage = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss message")
        }
        .padding(.horizontal, DesignTokens.Spacing.m)
        .padding(.vertical, DesignTokens.Spacing.s)
        .background(DesignTokens.Colors.surfaceMuted)
    }

    private var footerBar: some View {
        HStack(spacing: DesignTokens.Spacing.m) {
            Button {
                controller.openGitHub()
            } label: {
                Label("GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                    .font(DesignTokens.Typography.caption)
            }
            .buttonStyle(.plain)
            .foregroundStyle(DesignTokens.Colors.textSecondary)

            Button {
                controller.openSponsor()
            } label: {
                Label("Sponsor", systemImage: "heart")
                    .font(DesignTokens.Typography.caption)
            }
            .buttonStyle(.plain)
            .foregroundStyle(DesignTokens.Colors.textSecondary)

            Spacer()

            if controller.totalProjectCount > 1 {
                HStack(spacing: DesignTokens.Spacing.xs) {
                    Button {
                        controller.moveSelectedProject(after: false)
                    } label: {
                        Image(systemName: "chevron.up")
                    }
                    .disabled(!controller.canMoveSelectedProjectUp)
                    .help("Move selected project up")
                    .accessibilityLabel("Move selected project up")
                    .accessibilityIdentifier("library.moveUpButton")

                    Button {
                        controller.moveSelectedProject(after: true)
                    } label: {
                        Image(systemName: "chevron.down")
                    }
                    .disabled(!controller.canMoveSelectedProjectDown)
                    .help("Move selected project down")
                    .accessibilityLabel("Move selected project down")
                    .accessibilityIdentifier("library.moveDownButton")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            if controller.totalProjectCount > 0 {
                Button("Open") {
                    controller.openSelectedProject()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(controller.selectedProjectID == nil)
                .accessibilityLabel("Open selected project workspace")
                .accessibilityIdentifier("library.openSelectedButton")
            }
        }
        .padding(.horizontal, DesignTokens.Spacing.m)
        .padding(.vertical, DesignTokens.Spacing.s)
    }

    @ViewBuilder
    private var dropHighlightOverlay: some View {
        if isDropTargeted {
            RoundedRectangle(cornerRadius: DesignTokens.Radius.m)
                .strokeBorder(DesignTokens.Colors.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                .padding(DesignTokens.Spacing.s)
                .allowsHitTesting(false)
        }
    }
}

private struct ProjectDropZoneView: View {
    let isDropTargeted: Bool
    let onBrowse: () -> Void

    var body: some View {
        VStack(spacing: DesignTokens.Spacing.m) {
            Image(systemName: "folder.badge.plus")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(isDropTargeted ? DesignTokens.Colors.accent : DesignTokens.Colors.textSecondary)

            VStack(spacing: DesignTokens.Spacing.xs) {
                Text("Drop React Native Project Folders")
                    .font(DesignTokens.Typography.sectionTitle)
                    .foregroundStyle(DesignTokens.Colors.textPrimary)
                Text("Drag one or more project folders here, or choose them from Finder.")
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                    .multilineTextAlignment(.center)
            }

            Button("Browse Project Folders…", action: onBrowse)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier("library.emptyBrowseButton")
        }
        .padding(DesignTokens.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.m)
                .fill(isDropTargeted ? DesignTokens.Colors.accentSubtle : DesignTokens.Colors.surfaceMuted.opacity(0.6))
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.m)
                .strokeBorder(
                    isDropTargeted ? DesignTokens.Colors.accent : DesignTokens.Colors.border,
                    style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])
                )
        )
        .padding(DesignTokens.Spacing.m)
        .contentShape(Rectangle())
        .onTapGesture(perform: onBrowse)
        .accessibilityIdentifier("library.dropZone")
    }
}

struct ListRowActivation: ViewModifier {
    var isEnabled = true
    let select: () -> Void
    let activate: () -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled {
            content.gesture(
                TapGesture(count: 2)
                    .onEnded {
                        select()
                        activate()
                    }
                    .exclusively(before: TapGesture().onEnded { select() })
            )
        } else {
            content
        }
    }
}

struct RowReorderState {
    struct Target {
        let id: String
        let after: Bool
    }

    var frames: [String: CGRect] = [:]
    var target: Target?

    func target(at point: CGPoint, excluding source: String) -> Target? {
        guard let (id, frame) = frames.first(where: { $0.key != source && $0.value.contains(point) }) else { return nil }
        return Target(id: id, after: point.y >= frame.midY)
    }
}

/// Internal reordering uses pointer locations instead of a system pasteboard drop.
struct ReorderableRow: ViewModifier {
    let id: String
    let isEnabled: Bool
    @Binding var state: RowReorderState
    let onMove: (String, Bool) -> Void

    @GestureState private var isDragging = false

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled {
            content
                .background {
                    GeometryReader { geometry in
                        let frame = geometry.frame(in: .global)
                        Color.clear
                            .onAppear { state.frames[id] = frame }
                            .modifier(ValueChangeObserver(value: frame) { state.frames[id] = $0 })
                            .onDisappear { state.frames[id] = nil }
                    }
                }
                .overlay(alignment: state.target?.after == true ? .bottom : .top) {
                    if state.target?.id == id {
                        Capsule()
                            .fill(DesignTokens.Colors.accent)
                            .frame(height: 2)
                            .allowsHitTesting(false)
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 6, coordinateSpace: .global)
                        .updating($isDragging) { _, dragging, _ in dragging = true }
                        .onChanged { state.target = state.target(at: $0.location, excluding: id) }
                        .onEnded { value in
                            if let target = state.target(at: value.location, excluding: id) {
                                onMove(target.id, target.after)
                            }
                            state.target = nil
                        }
                )
                .modifier(ValueChangeObserver(value: isDragging) { if !$0 { state.target = nil } })
        } else {
            content
        }
    }
}

private struct ValueChangeObserver<Value: Equatable>: ViewModifier {
    let value: Value
    let action: (Value) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(macOS 14.0, *) {
            content.onChange(of: value) { _, newValue in
                action(newValue)
            }
        } else {
            content.onChange(of: value, perform: action)
        }
    }
}

private struct ProjectRowView: View {
    let item: ProjectLibraryItem
    let isSelected: Bool
    let isRenaming: Bool
    let onSelect: () -> Void
    let onOpen: () -> Void
    let onReveal: () -> Void
    let onCommitRename: (String) -> Void
    let onCancelRename: () -> Void

    @State private var draftName: String = ""
    @FocusState private var isRenameFocused: Bool

    var body: some View {
        HStack(spacing: DesignTokens.Spacing.s + DesignTokens.Spacing.xs) {
            ZStack {
                RoundedRectangle(cornerRadius: DesignTokens.Radius.s)
                    .fill(item.isAvailable ? DesignTokens.Colors.monogramColor(for: item.name) : DesignTokens.Colors.error)
                    .frame(width: 34, height: 34)
                Text(item.monogram)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.white)
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                if isRenaming {
                    TextField("Project name", text: $draftName)
                        .textFieldStyle(.roundedBorder)
                        .font(DesignTokens.Typography.itemTitle)
                        .focused($isRenameFocused)
                        .onAppear {
                            draftName = item.name
                            isRenameFocused = true
                        }
                        .onSubmit {
                            onCommitRename(draftName)
                        }
                        .onExitCommand {
                            onCancelRename()
                        }
                        .accessibilityIdentifier("library.renameField.\(item.id)")
                } else {
                    HStack(spacing: DesignTokens.Spacing.xs) {
                        Text(item.name)
                            .font(DesignTokens.Typography.itemTitle)
                            .foregroundStyle(item.isAvailable ? DesignTokens.Colors.textPrimary : DesignTokens.Colors.error)
                            .lineLimit(1)
                        if !item.isAvailable {
                            Text("Missing")
                                .font(DesignTokens.Typography.captionMedium)
                                .foregroundStyle(DesignTokens.Colors.error)
                                .padding(.horizontal, DesignTokens.Spacing.xs + 2)
                                .padding(.vertical, 1)
                                .background(DesignTokens.Colors.error.opacity(0.12))
                                .clipShape(Capsule())
                        }
                    }
                }

                Text(item.displayPath)
                    .font(DesignTokens.Typography.captionMono)
                    .foregroundStyle(item.isAvailable ? DesignTokens.Colors.textSecondary : DesignTokens.Colors.error.opacity(0.85))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(item.path)
            }

            Spacer(minLength: DesignTokens.Spacing.s)

            Text(item.versionString)
                .font(DesignTokens.Typography.captionMono)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .padding(.horizontal, DesignTokens.Spacing.s)
                .padding(.vertical, 3)
                .background(DesignTokens.Colors.surfaceMuted)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.s))

            Button(action: onReveal) {
                Image(systemName: "folder")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.borderless)
            .foregroundStyle(DesignTokens.Colors.textSecondary)
            .help("Show in Finder")
            .accessibilityLabel("Reveal \(item.name) in Finder")
            .accessibilityIdentifier("library.revealButton.\(item.id)")
        }
        .padding(.vertical, DesignTokens.Spacing.xs)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .modifier(ListRowActivation(isEnabled: !isRenaming, select: onSelect, activate: onOpen))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("library.row.\(item.id)")
    }
}

private struct ProjectContextMenu: View {
    let item: ProjectLibraryItem
    let onOpen: () -> Void
    let onRename: () -> Void
    let onRemove: () -> Void
    let onEditCustomActions: () -> Void
    let onAction: (ProjectAction) -> Void

    var body: some View {
        Button("Open", action: onOpen)
        Button("Show in Finder") { onAction(.showInFinder) }
        Button("Open in Terminal") { onAction(.openInTerminal) }
        Button("Open in Code Editor") { onAction(.openInCodeEditor) }
        Button("Open in Android Studio") { onAction(.openInAndroidStudio) }
        Button("Open in Xcode") { onAction(.openInXcode) }

        Divider()

        Button("Copy Path") { onAction(.copyPath) }
        Button("Rename", action: onRename)
        Button("Remove", role: .destructive, action: onRemove)

        Divider()

        Menu("Script") {
            if item.packageScripts.isEmpty {
                Text("No scripts in package.json")
            } else {
                ForEach(item.packageScripts, id: \.name) { script in
                    Button(script.name) {
                        onAction(.runPackageScript(script.name))
                    }
                }
            }
        }

        Menu("Clean") {
            Menu("Clean iOS") {
                Button("All") { onAction(.clean(.cleaniOSAllFolders)) }
                Button("build") { onAction(.clean(.cleaniOSBuildFolder)) }
                Button("Pods") { onAction(.clean(.cleaniOSPodsFolder)) }
            }
            Menu("Clean Android") {
                Button("All") { onAction(.clean(.cleanAndroidAllFolders)) }
                Button("build") { onAction(.clean(.cleanAndroidBuildFolder)) }
                Button("app/build") { onAction(.clean(.cleanAndroidAppBuildFolder)) }
                Button("app/release") { onAction(.clean(.cleanAndroidAppReleaseFolder)) }
            }
            Button("Clean iOS & Android") { onAction(.clean(.cleanAlliOSAllAndroid)) }
            Button("Clean node_modules") { onAction(.clean(.cleanNodeModules)) }
        }

        Menu("NPM") {
            Button("start") { onAction(.terminalCommand(.npmStart)) }
            Button("start -- --reset-cache") { onAction(.terminalCommand(.npmStartResetCache)) }
            Button("restart") { onAction(.terminalCommand(.npmRestart)) }
            Button("stop") { onAction(.terminalCommand(.npmStop)) }
            Button("clean cache") { onAction(.terminalCommand(.npmCacheClean)) }
            Button("cache verify") { onAction(.terminalCommand(.npmCacheVerify)) }
            Button("install") { onAction(.terminalCommand(.npmInstall)) }
        }

        Menu("Watchman") {
            Button("watch-del-all") { onAction(.terminalCommand(.watchmanWatchDelAll)) }
            Button("shutdown-server") { onAction(.terminalCommand(.watchmanShutdownServer)) }
            Button("watch") { onAction(.terminalCommand(.watchmanWatch)) }
        }

        Menu("Metro") {
            Button("Reload") { onAction(.metroReload) }
            Button("Launch Devtools") { onAction(.metroLaunchDevtools) }
            Button("Debug") { onAction(.metroDebug) }
            Divider()
            Button("View iOS Source") { onAction(.metroViewiOSSource) }
            Button("View Android Source") { onAction(.metroViewAndroidSource) }
        }

        Menu("CocoaPods") {
            Button("install") { onAction(.terminalCommand(.podInstall)) }
            Button("update") { onAction(.terminalCommand(.podUpdate)) }
            Button("outdated") { onAction(.terminalCommand(.podOutdated)) }
            Button("deintegrate") { onAction(.terminalCommand(.podDeintegrate)) }
            Button("env") { onAction(.terminalCommand(.podEnv)) }
            Button("cache list") { onAction(.terminalCommand(.podCacheList)) }
            Button("cache clean --all") { onAction(.terminalCommand(.podCacheCleanAll)) }
        }

        Menu("Custom Actions") {
            if !item.customScripts.isEmpty {
                ForEach(item.customScripts, id: \.id) { script in
                    Button(script.name) {
                        onAction(.runCustomScript(script))
                    }
                }
                Divider()
            }
            Button("Edit…", action: onEditCustomActions)
        }
    }
}
