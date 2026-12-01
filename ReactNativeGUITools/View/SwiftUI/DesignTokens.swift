//
//  DesignTokens.swift
//  ReactNativeGUITools
//

import AppKit
import SwiftUI

enum DesignTokens {
    enum Colors {
        // Brand accent: warm terracotta coral (replaces generic system blue).
        static let accent = Color(light: "D95B38", dark: "E87352")
        static let accentHover = Color(light: "BF4B2B", dark: "F0896B")
        static let accentSubtle = Color(light: "D95B38", lightAlpha: 0.12, dark: "E87352", darkAlpha: 0.18)

        // Adaptive macOS semantic surfaces.
        static let windowBackground = Color(nsColor: .windowBackgroundColor)
        static let surface = Color(nsColor: .controlBackgroundColor)
        static let surfaceElevated = Color(nsColor: .textBackgroundColor)
        static let surfaceMuted = Color(light: "F3F1ED", dark: "242427")
        static let consoleBackground = Color(light: "FAF9F7", dark: "1B1B1E")

        // Adaptive typography & borders.
        static let textPrimary = Color(nsColor: .labelColor)
        static let textSecondary = Color(nsColor: .secondaryLabelColor)
        static let textTertiary = Color(nsColor: .tertiaryLabelColor)
        static let border = Color(nsColor: .separatorColor)

        // Semantic status colors.
        static let success = Color(light: "238636", dark: "3FB950")
        static let warning = Color(light: "B56A00", dark: "E39B2D")
        static let error = Color(light: "C9352B", dark: "F06459")
        static let info = Color(light: "1B70B8", dark: "58A6FF")

        private static let monogramPalette: [Color] = [
            Color(light: "C75133", dark: "D96A4D"),
            Color(light: "2B6F73", dark: "459196"),
            Color(light: "4F628E", dark: "6E83B3"),
            Color(light: "8A5D3B", dark: "AF7B54"),
            Color(light: "4A7553", dark: "649970"),
            Color(light: "7C5477", dark: "A3739D"),
            Color(light: "9A6A28", dark: "C28C40"),
            Color(light: "556B7A", dark: "758F9E"),
        ]

        static func monogramColor(for name: String) -> Color {
            let scalarSum = name.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
            let index = abs(scalarSum) % monogramPalette.count
            return monogramPalette[index]
        }
    }

    enum Typography {
        static let windowTitle = Font.system(size: 18, weight: .semibold, design: .default)
        static let sectionTitle = Font.system(size: 15, weight: .semibold, design: .default)
        static let itemTitle = Font.system(size: 13, weight: .medium, design: .default)
        static let body = Font.system(size: 13, weight: .regular, design: .default)
        static let bodyMono = Font.system(size: 12, weight: .regular, design: .monospaced)
        static let caption = Font.system(size: 11.5, weight: .regular, design: .default)
        static let captionMedium = Font.system(size: 11.5, weight: .medium, design: .default)
        static let captionMono = Font.system(size: 11, weight: .regular, design: .monospaced)
    }

    enum Spacing {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 16
        static let l: CGFloat = 24
        static let xl: CGFloat = 32
        static let xxl: CGFloat = 48
    }

    enum Radius {
        static let s: CGFloat = 6
        static let m: CGFloat = 10
        static let l: CGFloat = 14
    }
}

extension Color {
    init(hex: String, alpha: Double = 1.0) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = (int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 3:
            (r, g, b) = ((int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        default:
            (r, g, b) = (0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: alpha
        )
    }

    init(light lightHex: String, lightAlpha: Double = 1.0, dark darkHex: String, darkAlpha: Double = 1.0) {
        let dynamic = NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [.darkAqua, .aqua])
            let isDark = match == .darkAqua
            let hex = isDark ? darkHex : lightHex
            let alpha = isDark ? darkAlpha : lightAlpha
            return NSColor(Color(hex: hex, alpha: alpha))
        }
        self.init(nsColor: dynamic)
    }
}
