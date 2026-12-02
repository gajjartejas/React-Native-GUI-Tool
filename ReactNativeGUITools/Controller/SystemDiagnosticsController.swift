//
//  SystemDiagnosticsController.swift
//  ReactNativeGUITools
//

import AppKit
import Combine
import Foundation

@MainActor
final class SystemDiagnosticsController: ObservableObject {
    @Published private(set) var reportText: String = "Run diagnostics to inspect installed tools."
    @Published private(set) var statusText: String = "Ready"
    @Published private(set) var isScanning: Bool = false
    @Published private(set) var canCopy: Bool = false
    @Published private(set) var attentionCount: Int = 0
    @Published private(set) var results: [DiagnosticResult] = []

    var makeScanner: () -> SystemDiagnosticsScanning = { SystemDiagnosticsScanner() }
    var writeReportToPasteboard: (String) -> Void = { report in
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
    }

    private var scanner: SystemDiagnosticsScanning?
    private var report: SystemDiagnosticsReport?

    func scanIfNeeded() {
        if report == nil && scanner == nil {
            refreshDiagnostics()
        }
    }

    func refreshDiagnostics() {
        scanner?.cancel()
        let current = makeScanner()
        scanner = current
        isScanning = true
        canCopy = report != nil
        reportText = report?.text ?? "Scanning development tools…"
        statusText = "Scanning… Commands have an 8-second timeout."

        current.scan { [weak self, weak current] report in
            guard let self = self, let current = current, self.scanner === current else { return }
            self.report = report
            self.results = report.results
            self.attentionCount = report.attentionCount
            self.scanner = nil
            self.reportText = report.text
            let count = report.attentionCount
            let noun = count == 1 ? "check needs" : "checks need"
            self.statusText = "Scan complete. \(count) \(noun) attention. Copy the report to share diagnostics."
            self.isScanning = false
            self.canCopy = true
        }
    }

    func cancelActiveScan() {
        guard let scanner = scanner else { return }
        scanner.cancel()
        self.scanner = nil
        isScanning = false
        canCopy = report != nil
        reportText = report?.text ?? "Run diagnostics to inspect installed tools."
        statusText = "Scan cancelled. Refresh to run diagnostics."
    }

    func copyDiagnostics() {
        guard let report = report else { return }
        writeReportToPasteboard(report.text)
        statusText = "Diagnostics report copied to Clipboard."
    }

    deinit {
        scanner?.cancel()
    }
}
