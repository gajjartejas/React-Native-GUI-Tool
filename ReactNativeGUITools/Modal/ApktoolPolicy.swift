import Foundation

enum ApktoolPolicy {
    static func operations() -> [ToolOperation] {
        [
            .init(id: "decode", title: "Decode", fields: [
                .init(id: "apk", label: "APK file", kind: .openFile, fileExtensions: ["apk"]),
                .init(id: "outputFolder", label: "New output folder", kind: .saveFile),
                .init(id: "sources", label: "Decode sources", kind: .toggle, initial: "true"),
                .init(id: "resources", label: "Decode resources", kind: .toggle, initial: "true"),
            ]),
            .init(id: "rebuild", title: "Rebuild", fields: [
                .init(id: "decodedFolder", label: "Decoded folder", kind: .openDirectory),
                .init(id: "outputAPK", label: "New unsigned APK", kind: .saveFile, fileExtensions: ["apk"]),
                .init(id: "useAapt2", label: "Use AAPT2 (--use-aapt2)", kind: .toggle, initial: "false"),
            ]),
            .init(id: "version", title: "Check Apktool"),
        ]
    }

    private static func requiredPath(_ value: String?, name: String) throws -> String {
        let trimmed = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("\0") else {
            throw ToolInputError(message: "Choose a \(name).")
        }
        return trimmed
    }

    static func plan(operation: String, values: [String: String]) throws -> ToolPlan {
        let files = FileManager.default
        let destination: String
        var arguments: [String]
        switch operation {
        case "version":
            return ToolPlan(commands: [.init(executable: "apktool", arguments: ["--version"], directory: NSHomeDirectory())])
        case "decode":
            let input = try ToolInput.file(values, "apk", extensions: ["apk"])
            guard URL(fileURLWithPath: input).isReadableRegularFile else {
                throw ToolInputError(message: "Choose a readable APK file.")
            }
            destination = try requiredPath(values["outputFolder"], name: "output folder")
            arguments = ["d", input, "-o", destination]
            if values["sources"] == "false" { arguments.append("--no-src") }
            if values["resources"] == "false" { arguments.append("--no-res") }
        case "rebuild":
            let folder = try requiredPath(values["decodedFolder"], name: "decoded folder")
            guard folder.hasPrefix("/"),
                  URL(fileURLWithPath: folder).appendingPathComponent("apktool.yml").isReadableRegularFile else {
                throw ToolInputError(message: "Choose a decoded folder containing apktool.yml.")
            }
            destination = try ToolInput.file(values, "outputAPK", extensions: ["apk"])
            arguments = ["b", folder, "-o", destination]
            if values["useAapt2"] == "true" { arguments.append("--use-aapt2") }
        default:
            throw ToolInputError(message: "Choose an APK Tool operation.")
        }
        let output = URL(fileURLWithPath: destination)
        var isDirectory = ObjCBool(false)
        guard destination.hasPrefix("/"), !destination.hasSuffix("/"),
              ![".", ".."].contains((destination as NSString).lastPathComponent),
              files.fileExists(atPath: output.deletingLastPathComponent().path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            throw ToolInputError(message: "Choose a new output path inside an existing folder.")
        }
        guard !files.fileExists(atPath: destination),
              (try? files.destinationOfSymbolicLink(atPath: destination)) == nil else {
            throw ToolInputError(message: "The output path already exists. Choose a new destination.")
        }
        return ToolPlan(commands: [
            .init(executable: "apktool", arguments: arguments, directory: NSHomeDirectory(), newFiles: [destination])
        ], resultPath: destination)
    }
}

private extension URL {
    var isReadableRegularFile: Bool {
        let resolved = resolvingSymlinksInPath()
        return (try? resolved.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
            && FileManager.default.isReadableFile(atPath: resolved.path)
    }
}
