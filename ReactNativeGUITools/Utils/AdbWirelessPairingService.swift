//
//  AdbWirelessPairingService.swift
//  ReactNativeGUITools
//

import AppKit
import CoreImage.CIFilterBuiltins
import Darwin
import Foundation

enum QrCodeImageRenderer {
    static func makeImage(from payload: String, size: CGFloat = 160) -> NSImage? {
        guard let data = payload.data(using: .utf8) else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = data
        filter.correctionLevel = "M"

        guard let outputImage = filter.outputImage else { return nil }
        let extent = outputImage.extent.integral
        guard extent.width > 0, extent.height > 0 else { return nil }

        let scale = max(1, floor(size / max(extent.width, extent.height)))
        let scaledImage = outputImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let context = CIContext(options: nil)
        guard let cgImage = context.createCGImage(scaledImage, from: scaledImage.extent) else { return nil }

        let targetSize = NSSize(width: scaledImage.extent.width, height: scaledImage.extent.height)
        let nsImage = NSImage(size: targetSize)
        nsImage.lockFocus()
        if let graphicsContext = NSGraphicsContext.current {
            graphicsContext.imageInterpolation = .none
        }
        NSGraphicsContext.current?.cgContext.draw(cgImage, in: NSRect(origin: .zero, size: targetSize))
        nsImage.unlockFocus()
        return nsImage
    }
}

protocol AdbWirelessPairingServing: AnyObject {
    var onDiscoveredEndpoint: ((String, Int) -> Void)? { get set }
    var onError: ((String) -> Void)? { get set }
    func startBrowsing(serviceName: String)
    func stop()
}

/// Discovers Android 11+ `_adb-tls-pairing._tcp.` Bonjour services matching
/// the active QR pairing session name and resolves their host and port.
final class AdbWirelessPairingService: NSObject, AdbWirelessPairingServing, NetServiceBrowserDelegate, NetServiceDelegate {
    var onDiscoveredEndpoint: ((String, Int) -> Void)?
    var onError: ((String) -> Void)?

    private var browser: NetServiceBrowser?
    private var resolvingServices: [NetService] = []
    private var targetServiceName: String?

    deinit {
        stop()
    }

    func startBrowsing(serviceName: String) {
        stop()
        targetServiceName = serviceName
        print("[ADB-QR] Starting Bonjour browse for _adb-tls-pairing._tcp. target=\(serviceName)")
        let browser = NetServiceBrowser()
        browser.delegate = self
        self.browser = browser
        browser.searchForServices(ofType: "_adb-tls-pairing._tcp.", inDomain: "local.")
    }

    func stop() {
        browser?.stop()
        browser?.delegate = nil
        browser = nil
        for service in resolvingServices {
            service.stop()
            service.delegate = nil
        }
        resolvingServices.removeAll()
        targetServiceName = nil
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        print("[ADB-QR] Found Bonjour service name=\(service.name) type=\(service.type) domain=\(service.domain) moreComing=\(moreComing)")
        guard let target = targetServiceName,
              service.name == target || service.name.hasPrefix(target) else {
            print("[ADB-QR] Ignoring service \(service.name) (expected \(targetServiceName ?? "nil"))")
            return
        }
        resolvingServices.append(service)
        service.delegate = self
        service.resolve(withTimeout: 5.0)
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String: NSNumber]) {
        let code = errorDict[NetService.errorCode]?.intValue ?? -1
        print("[ADB-QR] Bonjour search failed errorDict=\(errorDict)")
        DispatchQueue.main.async { [weak self] in
            self?.onError?("Bonjour search failed (error \(code)).")
        }
    }

    func netServiceDidResolveAddress(_ sender: NetService) {
        let allAddresses = Self.allNumericAddresses(from: sender.addresses ?? [])
        print("[ADB-QR] Resolved service=\(sender.name) hostName=\(sender.hostName ?? "nil") port=\(sender.port) addresses=\(allAddresses)")
        guard sender.port > 0 else { return }
        let host = Self.ipv4Address(from: sender.addresses ?? [])
            ?? sender.hostName?.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard let host = host, !host.isEmpty else {
            print("[ADB-QR] No usable host in resolved addresses")
            return
        }
        let port = sender.port
        stop()
        // Allow Android's adbd TLS pairing listener a brief window to finish binding after mDNS publish.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            print("[ADB-QR] Dispatching pairing endpoint \(host):\(port)")
            self?.onDiscoveredEndpoint?(host, port)
        }
    }

    func netService(_ sender: NetService, didNotResolve errorDict: [String: NSNumber]) {
        print("[ADB-QR] Failed to resolve service=\(sender.name) errorDict=\(errorDict)")
        resolvingServices.removeAll { $0 === sender }
    }

    private static func allNumericAddresses(from addresses: [Data]) -> [String] {
        addresses.compactMap { data in
            var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let result = data.withUnsafeBytes { rawBuffer -> Int32 in
                guard let sockaddr = rawBuffer.baseAddress?.assumingMemoryBound(to: sockaddr.self) else { return -1 }
                return getnameinfo(sockaddr, socklen_t(data.count), &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST)
            }
            return result == 0 ? String(cString: hostname) : nil
        }
    }

    private static func ipv4Address(from addresses: [Data]) -> String? {
        for data in addresses {
            var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let result = data.withUnsafeBytes { rawBuffer -> Int32 in
                guard let sockaddr = rawBuffer.baseAddress?.assumingMemoryBound(to: sockaddr.self) else {
                    return -1
                }
                guard sockaddr.pointee.sa_family == UInt8(AF_INET) else { return -1 }
                return getnameinfo(
                    sockaddr,
                    socklen_t(data.count),
                    &hostname,
                    socklen_t(hostname.count),
                    nil,
                    0,
                    NI_NUMERICHOST
                )
            }
            if result == 0 {
                let ip = String(cString: hostname)
                if !ip.isEmpty && !ip.hasPrefix("127.") && !ip.hasPrefix("169.254.") {
                    return ip
                }
            }
        }
        return nil
    }
}
