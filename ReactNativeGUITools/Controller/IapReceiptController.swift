import AppKit
import Foundation
import UniformTypeIdentifiers

@MainActor
final class IapReceiptController: ObservableObject {
    @Published private(set) var inputLabel: String = "Drop a .receipt, .p7s, or .jws file, or paste a token."
    @Published private(set) var report: IapInspectionReport?
    @Published private(set) var errorMessage: String?
    @Published private(set) var copiedFieldLabel: String?

    private let verifier: IapArtifactVerifying
    private var readClipboard: () -> String?

    init(
        verifier: IapArtifactVerifying = LocalUnverifiedIapVerifier(),
        readClipboard: @escaping () -> String? = { NSPasteboard.general.string(forType: .string) }
    ) {
        self.verifier = verifier
        self.readClipboard = readClipboard
    }

    var footerSummary: String {
        guard let report = report else {
            return errorMessage == nil ? "Local offline inspection" : "Unable to inspect artifact"
        }
        let count = report.transactions.count
        return "\(count) \(count == 1 ? "transaction" : "transactions")"
    }

    var subtitleMetadata: String? {
        guard let report = report else { return nil }
        var parts: [String] = [report.format.rawValue]
        if let env = report.environment, !env.isEmpty {
            parts.append(normalizedEnvironment(env))
        }
        if let bundleId = report.bundleId, !bundleId.isEmpty {
            parts.append(bundleId)
        }
        return parts.joined(separator: "  •  ")
    }

    func inspectPastedString() {
        copiedFieldLabel = nil
        guard let pasted = readClipboard() else {
            clearResult()
            errorMessage = "Clipboard does not contain text."
            return
        }
        inspectText(pasted, label: "Pasted artifact")
    }

    func inspectText(_ text: String, label: String = "Pasted artifact", expectedBundleId: String? = nil) {
        copiedFieldLabel = nil
        clearResult()
        inputLabel = label
        switch IapReceiptInspector.inspect(text: text, expectedBundleId: expectedBundleId, verifier: verifier) {
        case .success(let report):
            self.report = report
            self.errorMessage = nil
        case .failure(let error):
            self.report = nil
            self.errorMessage = error.message
        }
    }

    func loadFile(at url: URL, expectedBundleId: String? = nil) {
        copiedFieldLabel = nil
        clearResult()
        inputLabel = url.lastPathComponent

        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let fileSize = attributes[.size] as? NSNumber else {
            errorMessage = "Unable to read the selected file."
            return
        }

        if fileSize.intValue > IapReceiptInspector.maxInputBytes {
            errorMessage = IapInspectorError.oversized(maxBytes: IapReceiptInspector.maxInputBytes).message
            return
        }

        guard let data = try? Data(contentsOf: url, options: [.mappedIfSafe]) else {
            errorMessage = "Unable to read the selected file."
            return
        }

        inspectData(data, label: url.lastPathComponent, expectedBundleId: expectedBundleId)
    }

    func inspectData(_ data: Data, label: String, expectedBundleId: String? = nil) {
        copiedFieldLabel = nil
        clearResult()
        inputLabel = label
        switch IapReceiptInspector.inspect(data: data, expectedBundleId: expectedBundleId, verifier: verifier) {
        case .success(let report):
            self.report = report
            self.errorMessage = nil
        case .failure(let error):
            self.report = nil
            self.errorMessage = error.message
        }
    }

    func openFilePanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        var types: [UTType] = [.plainText, .data]
        for ext in ["receipt", "p7s", "jws", "jwt"] {
            if let type = UTType(filenameExtension: ext) {
                types.append(type)
            }
        }
        panel.allowedContentTypes = types
        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor [weak self] in
                self?.loadFile(at: url)
            }
        }
    }

    func receiveDroppedFile(_ providers: [NSItemProvider]) -> Bool {
        guard providers.count == 1,
              let provider = providers.first,
              provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) else {
            return false
        }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { [weak self] item, _ in
            let url = (item as? URL) ?? (item as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) }
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                guard let url = url, url.isFileURL else {
                    self.clearResult()
                    self.errorMessage = "Drop a local receipt or JWS file."
                    return
                }
                self.loadFile(at: url)
            }
        }
        return true
    }

    func copyFieldValue(_ value: String, label: String) {
        guard !value.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        copiedFieldLabel = label
    }

    func reset() {
        copiedFieldLabel = nil
        clearResult()
        inputLabel = "Drop a .receipt, .p7s, or .jws file, or paste a token."
        errorMessage = nil
    }

    private func clearResult() {
        report = nil
        errorMessage = nil
    }

    private func normalizedEnvironment(_ raw: String) -> String {
        if raw == "ProductionSandbox" { return "Sandbox" }
        return raw
    }
}
