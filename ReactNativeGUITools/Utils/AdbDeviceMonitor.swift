//
//  AdbDeviceMonitor.swift
//  ReactNativeGUITools
//

import Foundation
import IOKit
import IOKit.usb

struct AdbMonitorSnapshot: Equatable {
    let devices: [AdbDevice]
    let adbAvailable: Bool
    let errorMessage: String?
}

protocol AdbDeviceMonitoring: AnyObject {
    var onSnapshot: ((AdbMonitorSnapshot) -> Void)? { get set }
    func start()
    func stop()
    func refreshNow()
}

/// Watches macOS USB attach/detach events via IOKit and periodically syncs
/// `adb devices -l` so USB, emulator, and wireless ADB devices stay current.
final class AdbDeviceMonitor: AdbDeviceMonitoring {
    var onSnapshot: ((AdbMonitorSnapshot) -> Void)?

    private let runnerFactory: () -> ToolRunning
    private let pollInterval: TimeInterval
    private let debounceInterval: TimeInterval

    private let stateQueue = DispatchQueue(label: "com.rnguitools.adb.monitor")
    private var notificationPort: IONotificationPortRef?
    private var addedIterator: io_iterator_t = 0
    private var removedIterator: io_iterator_t = 0
    private var debounceWorkItem: DispatchWorkItem?
    private var pollTimer: DispatchSourceTimer?
    private var isRunning = false
    private var isFetching = false
    private var pendingRefresh = false

    init(
        runnerFactory: @escaping () -> ToolRunning = { StreamingToolRunner() },
        pollInterval: TimeInterval = 5.0,
        debounceInterval: TimeInterval = 0.45
    ) {
        self.runnerFactory = runnerFactory
        self.pollInterval = pollInterval
        self.debounceInterval = debounceInterval
    }

    deinit {
        teardownIOKit()
        pollTimer?.cancel()
    }

    func start() {
        stateQueue.async { [weak self] in
            guard let self = self, !self.isRunning else { return }
            self.isRunning = true
            self.setupIOKit()
            self.startPollTimer()
            self.performRefresh()
        }
    }

    func stop() {
        stateQueue.async { [weak self] in
            guard let self = self, self.isRunning else { return }
            self.isRunning = false
            self.debounceWorkItem?.cancel()
            self.debounceWorkItem = nil
            self.pollTimer?.cancel()
            self.pollTimer = nil
            self.teardownIOKit()
        }
    }

    func refreshNow() {
        stateQueue.async { [weak self] in
            guard let self = self else { return }
            self.debounceWorkItem?.cancel()
            self.performRefresh()
        }
    }

    private func scheduleDebouncedRefresh() {
        debounceWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.performRefresh()
        }
        debounceWorkItem = work
        stateQueue.asyncAfter(deadline: .now() + debounceInterval, execute: work)
    }

    private func startPollTimer() {
        pollTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: stateQueue)
        timer.schedule(deadline: .now() + pollInterval, repeating: pollInterval)
        timer.setEventHandler { [weak self] in
            self?.performRefresh()
        }
        timer.resume()
        pollTimer = timer
    }

    private func performRefresh() {
        guard isRunning else { return }
        if isFetching {
            pendingRefresh = true
            return
        }
        isFetching = true
        pendingRefresh = false

        let runner = runnerFactory()
        let plan: ToolPlan
        do {
            plan = try AdbToolPolicy.plan(operation: "devices", values: [:], devices: [])
        } catch {
            isFetching = false
            let snapshot = AdbMonitorSnapshot(devices: [], adbAvailable: false, errorMessage: error.localizedDescription)
            DispatchQueue.main.async { [weak self] in self?.onSnapshot?(snapshot) }
            return
        }

        runner.run(plan, onOutput: { _ in }) { [weak self] result in
            guard let self = self else { return }
            self.stateQueue.async {
                self.isFetching = false
                let snapshot = Self.parseSnapshot(result: result)
                DispatchQueue.main.async { [weak self] in
                    self?.onSnapshot?(snapshot)
                }
                if self.pendingRefresh && self.isRunning {
                    self.performRefresh()
                }
            }
        }
    }

    private static func parseSnapshot(result: ToolRunResult) -> AdbMonitorSnapshot {
        if result.exitCode == 0 && !result.cancelled {
            return AdbMonitorSnapshot(
                devices: AdbToolPolicy.devices(result.output),
                adbAvailable: true,
                errorMessage: nil
            )
        }
        let trimmed = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        let isMissing = trimmed.localizedCaseInsensitiveContains("adb not found")
        return AdbMonitorSnapshot(
            devices: [],
            adbAvailable: !isMissing,
            errorMessage: trimmed.isEmpty ? "Unable to query ADB devices." : trimmed
        )
    }

    private func setupIOKit() {
        guard notificationPort == nil else { return }
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        notificationPort = port
        IONotificationPortSetDispatchQueue(port, stateQueue)

        let refCon = Unmanaged.passUnretained(self).toOpaque()
        let callback: IOServiceMatchingCallback = { refCon, iterator in
            AdbDeviceMonitor.drainIterator(iterator)
            guard let refCon = refCon else { return }
            let monitor = Unmanaged<AdbDeviceMonitor>.fromOpaque(refCon).takeUnretainedValue()
            monitor.scheduleDebouncedRefresh()
        }

        if let matchAdded = IOServiceMatching("IOUSBHostDevice") {
            let status = IOServiceAddMatchingNotification(
                port,
                kIOFirstMatchNotification,
                matchAdded,
                callback,
                refCon,
                &addedIterator
            )
            if status == KERN_SUCCESS {
                Self.drainIterator(addedIterator)
            }
        }

        if let matchRemoved = IOServiceMatching("IOUSBHostDevice") {
            let status = IOServiceAddMatchingNotification(
                port,
                kIOTerminatedNotification,
                matchRemoved,
                callback,
                refCon,
                &removedIterator
            )
            if status == KERN_SUCCESS {
                Self.drainIterator(removedIterator)
            }
        }
    }

    private func teardownIOKit() {
        if addedIterator != 0 {
            IOObjectRelease(addedIterator)
            addedIterator = 0
        }
        if removedIterator != 0 {
            IOObjectRelease(removedIterator)
            removedIterator = 0
        }
        if let port = notificationPort {
            IONotificationPortDestroy(port)
            notificationPort = nil
        }
    }

    private static func drainIterator(_ iterator: io_iterator_t) {
        while case let service = IOIteratorNext(iterator), service != 0 {
            IOObjectRelease(service)
        }
    }
}
