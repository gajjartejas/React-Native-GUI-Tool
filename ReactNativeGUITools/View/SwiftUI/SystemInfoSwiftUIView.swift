//
//  SystemInfoSwiftUIView.swift
//  ReactNativeGUITools
//

import SwiftUI

struct SystemInfoSwiftUIView: View {
    @ObservedObject var controller: SystemDiagnosticsController

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.s + DesignTokens.Spacing.xs) {
            headerSection
            actionsRow
            reportArea
            statusBar
        }
        .padding(DesignTokens.Spacing.m)
        .background(DesignTokens.Colors.windowBackground)
        .tint(DesignTokens.Colors.accent)
        .frame(minWidth: 420, minHeight: 380)
    }

    private var headerSection: some View {
        HStack(alignment: .top, spacing: DesignTokens.Spacing.s) {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                Text("System Info")
                    .font(DesignTokens.Typography.windowTitle)
                    .foregroundStyle(DesignTokens.Colors.textPrimary)
                Text("Inspect your React Native development environment. Missing tools include setup guidance.")
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            }
            Spacer()
            if !controller.results.isEmpty {
                attentionPill
            }
        }
    }

    private var attentionPill: some View {
        let count = controller.attentionCount
        return HStack(spacing: DesignTokens.Spacing.xs) {
            Image(systemName: count == 0 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(count == 0 ? DesignTokens.Colors.success : DesignTokens.Colors.warning)
            Text(count == 0 ? "All Checks Ready" : "\(count) Need Attention")
                .font(DesignTokens.Typography.captionMedium)
                .foregroundStyle(DesignTokens.Colors.textPrimary)
        }
        .padding(.horizontal, DesignTokens.Spacing.s)
        .padding(.vertical, DesignTokens.Spacing.xs)
        .background(DesignTokens.Colors.surfaceMuted)
        .clipShape(Capsule())
    }

    private var actionsRow: some View {
        HStack(spacing: DesignTokens.Spacing.s) {
            Button("Refresh / Run Diagnostics") {
                controller.refreshDiagnostics()
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut("r", modifiers: .command)
            .disabled(controller.isScanning)
            .accessibilityIdentifier("systemInfo.refreshButton")

            Button("Copy Diagnostics Report") {
                controller.copyDiagnostics()
            }
            .buttonStyle(.bordered)
            .disabled(!controller.canCopy)
            .accessibilityIdentifier("systemInfo.copyButton")

            if controller.isScanning {
                ProgressView()
                    .controlSize(.small)
                Button("Cancel") {
                    controller.cancelActiveScan()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityIdentifier("systemInfo.cancelButton")
            }

            Spacer()
        }
    }

    private var reportArea: some View {
        ScrollView {
            Text(controller.reportText)
                .font(DesignTokens.Typography.bodyMono)
                .foregroundStyle(DesignTokens.Colors.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
                .padding(DesignTokens.Spacing.s + DesignTokens.Spacing.xs)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DesignTokens.Colors.consoleBackground)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.s))
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.s)
                .stroke(DesignTokens.Colors.border.opacity(0.6), lineWidth: 1)
        )
        .accessibilityLabel("Environment diagnostics report")
        .accessibilityIdentifier("systemInfo.reportText")
    }

    private var statusBar: some View {
        Text(controller.statusText)
            .font(DesignTokens.Typography.caption)
            .foregroundStyle(DesignTokens.Colors.textSecondary)
            .lineLimit(2)
            .accessibilityIdentifier("systemInfo.status")
    }
}
