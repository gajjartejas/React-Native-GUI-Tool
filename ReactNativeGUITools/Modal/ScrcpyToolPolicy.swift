import Foundation

struct ScrcpyPreset: Identifiable, Codable, Equatable {
    let id: String
    let name: String
    let maxSize: Int
    let maxFps: Int
    let bitrate: String
    let videoCodec: String
    let stayAwake: Bool
    let turnScreenOff: Bool
    let showTouches: Bool
    let alwaysOnTop: Bool

    var summary: String {
        let sizeText = maxSize == 0 ? "Native" : "\(maxSize)p"
        return "\(sizeText)·\(maxFps)fps·\(bitrate)·\(videoCodec.uppercased())"
    }

    static let defaultID = "balanced"

    static let defaults: [ScrcpyPreset] = [
        ScrcpyPreset(
            id: "balanced",
            name: "Balanced",
            maxSize: 1920,
            maxFps: 60,
            bitrate: "8M",
            videoCodec: "h264",
            stayAwake: true,
            turnScreenOff: false,
            showTouches: false,
            alwaysOnTop: false
        ),
        ScrcpyPreset(
            id: "high-quality",
            name: "High Quality",
            maxSize: 0,
            maxFps: 60,
            bitrate: "16M",
            videoCodec: "h265",
            stayAwake: true,
            turnScreenOff: false,
            showTouches: false,
            alwaysOnTop: false
        ),
        ScrcpyPreset(
            id: "low-latency",
            name: "Low Latency",
            maxSize: 1080,
            maxFps: 60,
            bitrate: "4M",
            videoCodec: "h264",
            stayAwake: true,
            turnScreenOff: false,
            showTouches: false,
            alwaysOnTop: false
        ),
        ScrcpyPreset(
            id: "presentation",
            name: "Presentation",
            maxSize: 1920,
            maxFps: 60,
            bitrate: "12M",
            videoCodec: "h264",
            stayAwake: true,
            turnScreenOff: false,
            showTouches: true,
            alwaysOnTop: true
        ),
        ScrcpyPreset(
            id: "battery-saver",
            name: "Battery Saver",
            maxSize: 1080,
            maxFps: 30,
            bitrate: "4M",
            videoCodec: "h264",
            stayAwake: true,
            turnScreenOff: true,
            showTouches: false,
            alwaysOnTop: false
        )
    ]

    static func resolve(id: String?) -> ScrcpyPreset {
        if let id = id, let match = defaults.first(where: { $0.id == id }) {
            return match
        }
        return defaults[0]
    }
}

enum ScrcpyToolPolicy {
    static let supportedCodecs = ["h264", "h265", "av1"]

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
                .init(id: "size", label: "Max resolution (0 = unlimited)", initial: "1920"),
                .init(id: "fps", label: "Max frame rate (0 = unlimited)", initial: "60"),
                .init(id: "bitrate", label: "Video bit rate", initial: "8M"),
                .init(id: "codec", label: "Video codec", kind: .choice(supportedCodecs)),
                .init(id: "record", label: "Record to file (optional)", kind: .saveFile)
            ])
        ]
    }

    static func mirrorPlan(device: AdbDevice, preset: ScrcpyPreset, workingDirectory: String = NSHomeDirectory()) throws -> ToolPlan {
        guard device.isOnline else {
            throw ToolInputError(message: "Device \(device.displayName) is \(device.state). Authorize or reconnect it before mirroring.")
        }
        let values: [String: String] = [
            "device": device.label,
            "size": String(preset.maxSize),
            "fps": String(preset.maxFps),
            "bitrate": preset.bitrate,
            "codec": preset.videoCodec,
            "awake": preset.stayAwake ? "true" : "false",
            "screen-off": preset.turnScreenOff ? "true" : "false",
            "touches": preset.showTouches ? "true" : "false",
            "top": preset.alwaysOnTop ? "true" : "false"
        ]
        return try plan(operation: "start", values: values, workingDirectory: workingDirectory, devices: [device])
    }

    static func plan(operation: String, values: [String: String], workingDirectory: String = NSHomeDirectory(), devices: [AdbDevice]) throws -> ToolPlan {
        if operation == "devices" { return try AdbToolPolicy.plan(operation: "devices", values: values, workingDirectory: workingDirectory, devices: devices) }
        if operation == "version" { return .init(commands: [.init(executable: "scrcpy", arguments: ["--version"], directory: workingDirectory)]) }
        guard operation == "start" else { throw ToolInputError(message: "Select a scrcpy operation.") }
        let device = try AdbToolPolicy.selected(values, devices: devices)
        let size = try ToolInput.required(values, "size")
        guard let number = Int(size), (0...16384).contains(number) else { throw ToolInputError(message: "Resolution must be between 0 and 16384.") }
        let bitrate = try ToolInput.required(values, "bitrate")
        guard bitrate.range(of: #"^[1-9][0-9]*[KMGkmg]?$"#, options: .regularExpression) != nil else { throw ToolInputError(message: "Enter a bit rate such as 8M or 8000000.") }
        var args = ["--serial", device.serial, "--max-size", String(number), "--video-bit-rate", bitrate]
        if let fpsRaw = values["fps"]?.trimmingCharacters(in: .whitespacesAndNewlines), !fpsRaw.isEmpty {
            guard let fps = Int(fpsRaw), (0...240).contains(fps) else { throw ToolInputError(message: "Frame rate must be between 0 and 240.") }
            if fps > 0 { args += ["--max-fps", String(fps)] }
        }
        if let codec = values["codec"]?.trimmingCharacters(in: .whitespacesAndNewlines), !codec.isEmpty {
            guard supportedCodecs.contains(codec) else { throw ToolInputError(message: "Select a supported video codec (h264, h265, av1).") }
            args += ["--video-codec", codec]
        }
        for (key, flag) in [("awake", "--stay-awake"), ("screen-off", "--turn-screen-off"), ("touches", "--show-touches"), ("top", "--always-on-top")] where values[key] == "true" { args.append(flag) }
        if !(values["record"] ?? "").isEmpty { args += ["--record", try ToolInput.file(values, "record", extensions: ["mp4", "mkv"])] }
        return .init(commands: [.init(executable: "scrcpy", arguments: args, directory: workingDirectory)])
    }
}
