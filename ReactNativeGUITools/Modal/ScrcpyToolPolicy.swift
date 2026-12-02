import Foundation

enum ScrcpyToolPolicy {
    static func operations(devices: [AdbDevice]) -> [ToolOperation] {
        [
            .init(id: "version", title: "Check scrcpy installation / version"),
            .init(id: "devices", title: "Refresh connected devices"),
            .init(id: "start", title: "Start Mirroring", fields: [
                .init(id: "device", label: "Online device", kind: .choice(devices.filter { $0.state == "device" }.map(\.label))),
                .init(id: "awake", label: "Stay awake", kind: .toggle),
                .init(id: "screen-off", label: "Turn device screen off", kind: .toggle),
                .init(id: "touches", label: "Show physical touches", kind: .toggle),
                .init(id: "top", label: "Always on top", kind: .toggle),
                .init(id: "no-audio", label: "Disable audio (--no-audio)", kind: .toggle),
                .init(id: "size", label: "Max resolution (0 = unlimited)", initial: "1920"),
                .init(id: "fps", label: "Max FPS (0 = unlimited)", initial: "0"),
                .init(id: "bitrate", label: "Video bit rate", initial: "8M"),
                .init(id: "record", label: "Record to file (optional)", kind: .saveFile, fileExtensions: ["mp4", "mkv"])
            ])
        ]
    }
    static func plan(operation: String, values: [String: String], workingDirectory: String = NSHomeDirectory(), devices: [AdbDevice]) throws -> ToolPlan {
        if operation == "devices" { return try AdbToolPolicy.plan(operation: "devices", values: values, workingDirectory: workingDirectory, devices: devices) }
        if operation == "version" { return .init(commands: [.init(executable: "scrcpy", arguments: ["--version"], directory: workingDirectory)]) }
        guard operation == "start" else { throw ToolInputError(message: "Select a scrcpy operation.") }
        let device = try AdbToolPolicy.selected(values, devices: devices)
        let size = try ToolInput.required(values, "size")
        guard let number = Int(size), (0...16384).contains(number) else { throw ToolInputError(message: "Resolution must be between 0 and 16384.") }
        let fpsString = (values["fps"] ?? "0").trimmingCharacters(in: .whitespacesAndNewlines)
        guard let fps = Int(fpsString.isEmpty ? "0" : fpsString), (0...240).contains(fps) else {
            throw ToolInputError(message: "Max FPS must be between 0 and 240.")
        }
        let bitrate = try ToolInput.required(values, "bitrate")
        guard bitrate.range(of: #"^[1-9][0-9]*[KMGkmg]?$"#, options: .regularExpression) != nil else { throw ToolInputError(message: "Enter a bit rate such as 8M or 8000000.") }
        var args = ["--serial", device.serial]
        if number > 0 { args += ["--max-size", String(number)] }
        if fps > 0 { args += ["--max-fps", String(fps)] }
        args += ["--video-bit-rate", bitrate]
        for (key, flag) in [("awake", "--stay-awake"), ("screen-off", "--turn-screen-off"), ("touches", "--show-touches"), ("top", "--always-on-top"), ("no-audio", "--no-audio")] where values[key] == "true" { args.append(flag) }
        var newFiles: [String] = []
        var resultPath: String?
        if !(values["record"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let recordFile = try ToolInput.file(values, "record", extensions: ["mp4", "mkv"])
            args += ["--record", recordFile]
            newFiles = [recordFile]
            resultPath = recordFile
        }
        return .init(commands: [.init(executable: "scrcpy", arguments: args, directory: workingDirectory, newFiles: newFiles)], resultPath: resultPath)
    }
}
