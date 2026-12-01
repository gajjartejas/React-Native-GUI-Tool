import Cocoa

protocol ProjectListMenuDelegate: AnyObject {
    func projectListMenuNeedsUpdate(_ menu: NSMenu)
    func projectListMenu(didSelectOpenMenuItem menuItem: NSMenuItem, at row: Int)
    func projectListMenu(didSelectRenameMenuItem menuItem: NSMenuItem, at row: Int)
    func projectListMenu(didSelectRemoveMenuItem menuItem: NSMenuItem, at row: Int)
}

enum ProjectAction {
    case showInFinder
    case openInTerminal
    case openInCodeEditor
    case openInAndroidStudio
    case openInXcode
    case copyPath
    case runPackageScript(String)
    case clean(ProjectInfo.CleanupTarget)
    case terminalCommand(ProjectInfo.TerminalCommand)
    case metroReload
    case metroLaunchDevtools
    case metroDebug
    case metroViewiOSSource
    case metroViewAndroidSource
    case runCustomScript(ProjectInfo.CustomMenuScript)
}

final class ProjectListMenuController: NSObject {
    var clickedRow: Int?
    private(set) var projectInfos: [ProjectInfo] = []
    weak var delegate: ProjectListMenuDelegate?
    let runTerminal: (String, String) -> Void
    let trashFolder: (String) -> Void
    var onOpenProject: ((ProjectInfo, Int?) -> Void)?

    init(trashFolder: @escaping (String) -> Void = moveFolderToTrash,
         runTerminal: @escaping (String, String) -> Void = openInTerminal) {
        self.runTerminal = runTerminal
        self.trashFolder = trashFolder
        super.init()
    }

    private let menuView = ProjectListMenu()

    var currentProject: ProjectInfo? {
        guard let row = clickedRow, projectInfos.indices.contains(row) else { return nil }
        return projectInfos[row]
    }

    func setClickedRow(_ row: Int?) {
        clickedRow = row
    }

    func createMenuFrom(projectInfos: [ProjectInfo], row: Int?) -> NSMenu {
        self.projectInfos = projectInfos
        clickedRow = row
        return menuView.createMenuFrom(projectInfos: projectInfos, row: row, target: self)
    }

    func refreshMenu(_ menu: NSMenu) {
        guard let project = currentProject else { return }
        menuView.refreshMenu(menu, project: project, target: self)
    }
}
