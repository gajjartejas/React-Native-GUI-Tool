import Foundation

enum AdbTransport: String, Equatable {
    case usb
    case emulator
    case wifi
    case unknown

    var displayName: String {
        switch self {
        case .usb: return "USB"
        case .emulator: return "Emulator"
        case .wifi: return "Wi-Fi"
        case .unknown: return "Device"
        }
    }
}

struct AdbDevice: Identifiable, Equatable {
    var id: String { serial }
    let serial: String
    let model: String
    let state: String
    let transport: AdbTransport

    init(serial: String, model: String, state: String, transport: AdbTransport = .unknown) {
        self.serial = serial
        self.model = model
        self.state = state
        self.transport = transport
    }

    var isOnline: Bool { state == "device" }
    var displayName: String {
        model.isEmpty || model == "Unknown model" ? serial : model
    }
    var label: String { "\(serial) — \(model) [\(state)]" }
}

struct AdbDeviceChangeSet: Equatable {
    let connected: [AdbDevice]
    let disconnected: [AdbDevice]
    let stateChanged: [AdbDevice]

    var hasChanges: Bool {
        !connected.isEmpty || !disconnected.isEmpty || !stateChanged.isEmpty
    }
}

enum AdbQuickAction: String {
    case reload = "reload"
    case devMenu = "dev-menu"
    case reverseMetro = "reverse"
    case tcpip = "tcpip"
    case disconnect = "disconnect"
}

struct AdbQrPairingSession: Equatable {
    let serviceName: String
    let password: String

    var qrPayload: String {
        "WIFI:T:ADB;S:\(serviceName);P:\(password);;"
    }

    static func generate() -> AdbQrPairingSession {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        let suffix = String((0..<8).map { _ in alphabet.randomElement()! })
        let password = String((0..<12).map { _ in alphabet.randomElement()! })
        return AdbQrPairingSession(serviceName: "studio-\(suffix)", password: password)
    }
}

enum AdbToolPolicy {
    static func devices(_ output: String) -> [AdbDevice] {
        output.components(separatedBy: .newlines).compactMap { line in
            let parts = line.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            guard parts.count >= 2, !line.hasPrefix("*"), !line.hasPrefix("List of devices"), !parts[0].contains("://") else { return nil }
            let states = ["device", "offline", "unauthorized", "recovery", "sideload", "bootloader", "no"]
            guard states.contains(parts[1]) else { return nil }
            let serial = parts[0]
            let model = parts.first { $0.hasPrefix("model:") }
                .map { String($0.dropFirst(6)).replacingOccurrences(of: "_", with: " ") } ?? "Unknown model"
            let transport = detectTransport(serial: serial, tokens: parts)
            return AdbDevice(serial: serial, model: model, state: parts[1], transport: transport)
        }
    }

    static func detectTransport(serial: String, tokens: [String]) -> AdbTransport {
        if serial.hasPrefix("emulator-") {
            return .emulator
        }
        if serial.contains("._adb-tls-connect._tcp") || serial.contains("._adb-tls-pairing._tcp") || serial.contains(":") {
            return .wifi
        }
        if tokens.contains(where: { $0.hasPrefix("usb:") }) {
            return .usb
        }
        return .usb
    }

    static func diff(previous: [AdbDevice], current: [AdbDevice]) -> AdbDeviceChangeSet {
        let prevBySerial = Dictionary(uniqueKeysWithValues: previous.map { ($0.serial, $0) })
        let currBySerial = Dictionary(uniqueKeysWithValues: current.map { ($0.serial, $0) })

        let connected = current.filter { prevBySerial[$0.serial] == nil }
        let disconnected = previous.filter { currBySerial[$0.serial] == nil }
        let stateChanged = current.compactMap { device -> AdbDevice? in
            guard let prior = prevBySerial[device.serial], prior.state != device.state else { return nil }
            return device
        }
        return AdbDeviceChangeSet(connected: connected, disconnected: disconnected, stateChanged: stateChanged)
    }

    static func quickPlan(action: AdbQuickAction, device: AdbDevice, workingDirectory: String = NSHomeDirectory()) throws -> ToolPlan {
        if action == .disconnect {
            guard device.transport == .wifi else {
                throw ToolInputError(message: "Only wireless ADB devices can be disconnected.")
            }
            return .init(commands: [.init(executable: "adb", arguments: ["disconnect", device.serial], directory: workingDirectory)])
        }
        var values: [String: String] = ["device": device.label]
        if action == .reverseMetro { values["port"] = "8081" }
        if action == .tcpip { values["port"] = "5555" }
        return try plan(operation: action.rawValue, values: values, workingDirectory: workingDirectory, devices: [device])
    }

    static func pairPlan(host: String, port: Int, password: String, workingDirectory: String = NSHomeDirectory()) throws -> ToolPlan {
        let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedHost.isEmpty,
              !trimmedHost.hasPrefix("-"),
              trimmedHost.range(of: #"^[A-Za-z0-9.\[\]:_-]+$"#, options: .regularExpression) != nil else {
            throw ToolInputError(message: "Invalid wireless pairing host.")
        }
        guard (1...65535).contains(port) else {
            throw ToolInputError(message: "Invalid wireless pairing port.")
        }
        let trimmedPassword = password.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPassword.isEmpty,
              trimmedPassword.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else {
            throw ToolInputError(message: "Invalid wireless pairing password.")
        }
        return .init(commands: [
            .init(executable: "adb", arguments: ["start-server"], directory: workingDirectory),
            .init(executable: "adb", arguments: ["pair", "\(trimmedHost):\(port)", trimmedPassword], directory: workingDirectory)
        ])
    }
    static func operations(devices: [AdbDevice]) -> [ToolOperation] {
        let device = ToolField(id: "device", label: "Online device", kind: .choice(devices.filter { $0.state == "device" }.map(\.label)))
        return [
            .init(id: "devices", title: "Refresh devices / emulators"),
            .init(id: "reverse", title: "Reverse TCP port", fields: [device, .init(id: "port", label: "TCP port", initial: "8081")]),
            .init(id: "dev-menu", title: "Open React Native dev menu", fields: [device]),
            .init(id: "reload", title: "Reload app (RR)", fields: [device]),
            .init(id: "install", title: "Install APK", fields: [device, .init(id: "apk", label: "APK file", kind: .openFile)]),
            .init(id: "uninstall", title: "Uninstall package", fields: [device, .init(id: "package", label: "Application ID")]),
            .init(id: "restart", title: "Restart ADB server"),
            .init(id: "tcpip", title: "Enable device TCP/IP", fields: [device, .init(id: "port", label: "TCP port", initial: "5555")]),
            .init(id: "connect", title: "Connect over Wi-Fi", fields: [.init(id: "host", label: "Host / IP:port")]),
            .init(id: "logcat", title: "Stream filtered Logcat", fields: [device, .init(id: "tag", label: "Tag (optional)"), .init(id: "package", label: "App ID (optional)"), .init(id: "level", label: "Minimum log level", kind: .choice(["V", "D", "I", "W", "E", "F"]))])
        ]
    }
    static func selected(_ values: [String: String], devices: [AdbDevice]) throws -> AdbDevice {
        guard let device = devices.first(where: { $0.label == values["device"] && $0.state == "device" }) else { throw ToolInputError(message: "Refresh devices and select an authorized online device.") }
        return device
    }
    static func port(_ values: [String: String]) throws -> String {
        let value = try ToolInput.required(values, "port")
        guard let number = Int(value), (1...65535).contains(number) else { throw ToolInputError(message: "Port must be between 1 and 65535.") }
        return String(number)
    }
    static func applicationID(_ value: String) throws -> String {
        guard value.range(of: #"^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)+$"#, options: .regularExpression) != nil else { throw ToolInputError(message: "Enter a valid Android application ID.") }
        return value
    }
    static func plan(operation: String, values: [String: String], workingDirectory: String = NSHomeDirectory(), devices: [AdbDevice]) throws -> ToolPlan {
        func command(_ args: [String]) -> ToolCommand { .init(executable: "adb", arguments: args, directory: workingDirectory) }
        if operation == "devices" { return .init(commands: [command(["devices", "-l"])]) }
        if operation == "restart" { return .init(commands: [command(["kill-server"]), command(["start-server"])]) }
        if operation == "connect" {
            let host = try ToolInput.required(values, "host")
            guard host.range(of: #"^[A-Za-z0-9.\[\]:_-]+$"#, options: .regularExpression) != nil, !host.hasPrefix("-") else { throw ToolInputError(message: "Enter a host or IP address, optionally followed by :port.") }
            return .init(commands: [command(["connect", host])])
        }
        let device = try selected(values, devices: devices)
        let prefix = ["-s", device.serial]
        let args: [String]
        switch operation {
        case "reverse": let port = try port(values); args = ["reverse", "tcp:" + port, "tcp:" + port]
        case "dev-menu": args = ["shell", "input", "keyevent", "82"]
        case "reload": args = ["shell", "input", "text", "RR"]
        case "install": args = ["install", "-r", try ToolInput.file(values, "apk", extensions: ["apk"])]
        case "uninstall": args = ["uninstall", try applicationID(ToolInput.required(values, "package"))]
        case "tcpip": args = ["tcpip", try port(values)]
        case "logcat":
            let tag = (values["tag"] ?? "").trimmingCharacters(in: .whitespaces)
            guard tag.isEmpty || !tag.hasPrefix("-") && tag.range(of: #"^[A-Za-z0-9_.*$-]+$"#, options: .regularExpression) != nil else { throw ToolInputError(message: "Enter a tag without spaces or option flags.") }
            let level = values["level"] ?? "V"
            guard ["V", "D", "I", "W", "E", "F"].contains(level) else { throw ToolInputError(message: "Select a valid log level.") }
            let filters = tag.isEmpty ? ["*:" + level] : [tag + ":" + level, "*:S"]
            let base = prefix + ["logcat", "-v", "threadtime"]
            let package = (values["package"] ?? "").trimmingCharacters(in: .whitespaces)
            if !package.isEmpty {
                let package = try applicationID(package)
                return .init(commands: [command(prefix + ["shell", "pidof", package])], next: { output in
                    let numericLine = output.components(separatedBy: .newlines).last { line in
                        let tokens = line.split(whereSeparator: { $0.isWhitespace })
                        return !tokens.isEmpty && tokens.allSatisfy { (Int($0) ?? 0) > 0 }
                    }
                    guard let pid = numericLine?.split(whereSeparator: { $0.isWhitespace }).first else { throw ToolInputError(message: "App process not found. Open the app on the selected device, then retry.") }
                    return .init(commands: [command(base + ["--pid", String(pid)] + filters)])
                })
            }
            args = ["logcat", "-v", "threadtime"] + filters
        default: throw ToolInputError(message: "Select an ADB operation.")
        }
        return .init(commands: [command(prefix + args)])
    }
}
