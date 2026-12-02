//
//  ToolConsoleSwiftUIView.swift
//  ReactNativeGUITools
//

import SwiftUI
import UniformTypeIdentifiers

struct ToolConsoleSwiftUIView: View {
    @ObservedObject var controller: ToolSessionController
    var usesSegmentedOperations = false
    @State private var autoScroll = true
    @State private var copiedOutput = false

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.s + DesignTokens.Spacing.xs) {
            headerSection
            operationBar
            if !controller.resultRows.isEmpty {
                resultsTable
            }
            if !controller.activeFields.isEmpty {
                parametersForm
            }
            consoleSection
            statusFooter
        }
        .padding(DesignTokens.Spacing.m)
        .background(DesignTokens.Colors.windowBackground)
        .tint(DesignTokens.Colors.accent)
        .frame(minWidth: 440, minHeight: 400)
    }

    private var headerSection: some View {
        HStack(alignment: .top, spacing: DesignTokens.Spacing.s) {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
                Text(controller.title)
                    .font(DesignTokens.Typography.windowTitle)
                    .foregroundStyle(DesignTokens.Colors.textPrimary)
                HStack(spacing: DesignTokens.Spacing.s) {
                    Text(controller.subtitle)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                    if let projectName = controller.projectInfo?.name {
                        Text("• \(projectName)")
                            .font(DesignTokens.Typography.captionMedium)
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                    }
                }
            }

            Spacer()

            runPhasePill
        }
    }

    @ViewBuilder
    private var runPhasePill: some View {
        switch controller.runPhase {
        case .idle:
            EmptyView()
        case .running:
            HStack(spacing: DesignTokens.Spacing.xs) {
                ProgressView()
                    .controlSize(.small)
                Text("Running")
                    .font(DesignTokens.Typography.captionMedium)
            }
            .padding(.horizontal, DesignTokens.Spacing.s)
            .padding(.vertical, DesignTokens.Spacing.xs)
            .background(DesignTokens.Colors.accentSubtle)
            .foregroundStyle(DesignTokens.Colors.accent)
            .clipShape(Capsule())
        case .succeeded:
            Label("Succeeded", systemImage: "checkmark.circle.fill")
                .font(DesignTokens.Typography.captionMedium)
                .padding(.horizontal, DesignTokens.Spacing.s)
                .padding(.vertical, DesignTokens.Spacing.xs)
                .background(DesignTokens.Colors.success.opacity(0.14))
                .foregroundStyle(DesignTokens.Colors.success)
                .clipShape(Capsule())
        case .failed(let code):
            Label("Exit \(code)", systemImage: "xmark.circle.fill")
                .font(DesignTokens.Typography.captionMedium)
                .padding(.horizontal, DesignTokens.Spacing.s)
                .padding(.vertical, DesignTokens.Spacing.xs)
                .background(DesignTokens.Colors.error.opacity(0.14))
                .foregroundStyle(DesignTokens.Colors.error)
                .clipShape(Capsule())
        case .cancelled:
            Label("Cancelled", systemImage: "stop.circle.fill")
                .font(DesignTokens.Typography.captionMedium)
                .padding(.horizontal, DesignTokens.Spacing.s)
                .padding(.vertical, DesignTokens.Spacing.xs)
                .background(DesignTokens.Colors.warning.opacity(0.14))
                .foregroundStyle(DesignTokens.Colors.warning)
                .clipShape(Capsule())
        }
    }

    private var operationBar: some View {
        HStack(spacing: DesignTokens.Spacing.s) {
            if usesSegmentedOperations {
                operationPicker.pickerStyle(.segmented)
            } else {
                operationPicker
            }

            Button(controller.runButtonTitle) {
                controller.runOperation()
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(!controller.canRun)
            .accessibilityIdentifier("tool.runButton")

            Button(controller.cancelButtonTitle) {
                controller.cancel()
            }
            .buttonStyle(.bordered)
            .keyboardShortcut(.escape, modifiers: [])
            .disabled(!controller.isRunning)
            .accessibilityIdentifier("tool.cancelButton")
        }
    }

    private var operationPicker: some View {
        Picker(
            "Operation",
            selection: Binding(
                get: { controller.selectedOperationID ?? "" },
                set: { controller.selectOperation($0) }
            )
        ) {
            ForEach(controller.operations, id: \.id) { op in
                Text(op.title).tag(op.id)
            }
        }
        .labelsHidden()
        .disabled(controller.isRunning || controller.operations.isEmpty)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("tool.operationPicker")
    }

    private var resultsTable: some View {
        VStack(spacing: 0) {
            HStack {
                ForEach(Array(controller.resultHeaders.enumerated()), id: \.offset) { _, header in
                    Text(header)
                        .font(DesignTokens.Typography.captionMedium)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, DesignTokens.Spacing.s + DesignTokens.Spacing.xs)
            .padding(.vertical, DesignTokens.Spacing.s)
            .background(DesignTokens.Colors.surfaceMuted)

            Divider()

            if controller.resultRows.count <= 4 {
                resultRowsStack
            } else {
                ScrollView {
                    resultRowsStack
                }
                .frame(height: 116)
            }
        }
        .background(DesignTokens.Colors.surface)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.s))
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.s)
                .stroke(DesignTokens.Colors.border.opacity(0.6), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tool.resultTable")
    }

    private var resultRowsStack: some View {
        VStack(spacing: 0) {
            ForEach(Array(controller.resultRows.enumerated()), id: \.offset) { idx, row in
                HStack {
                    ForEach(Array(row.enumerated()), id: \.offset) { colIdx, cell in
                        Text(cell)
                            .font(colIdx == 0 ? DesignTokens.Typography.captionMono : DesignTokens.Typography.caption)
                            .foregroundStyle(DesignTokens.Colors.textPrimary)
                            .lineLimit(1)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.horizontal, DesignTokens.Spacing.s + DesignTokens.Spacing.xs)
                .padding(.vertical, 6)
                .background(idx.isMultiple(of: 2) ? Color.clear : DesignTokens.Colors.surfaceMuted.opacity(0.45))
            }
        }
    }

    @ViewBuilder
    private var parametersForm: some View {
        Group {
            if controller.activeFields.count <= 5 {
                parametersFieldsStack
            } else {
                ScrollView {
                    parametersFieldsStack
                }
                .frame(minHeight: 160, maxHeight: 260)
            }
        }
        .background(DesignTokens.Colors.surface)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.s))
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.s)
                .stroke(DesignTokens.Colors.border.opacity(0.6), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tool.parametersForm")
    }

    private var parametersFieldsStack: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.s) {
            ForEach(controller.activeFields, id: \.id) { field in
                ToolParameterRow(
                    field: field,
                    value: Binding(
                        get: { controller.fieldValues[field.id] ?? field.initial },
                        set: { controller.setValue($0, for: field.id) }
                    ),
                    isDisabled: controller.isRunning,
                    onBrowse: { save in
                        controller.browseFile(for: field.id, save: save)
                    },
                    onDrop: { controller.receiveFile($0, for: field.id) }
                )
            }
        }
        .padding(DesignTokens.Spacing.s + DesignTokens.Spacing.xs)
    }

    private var consoleSection: some View {
        VStack(spacing: 0) {
            HStack(spacing: DesignTokens.Spacing.s + DesignTokens.Spacing.xs) {
                Text("Output")
                    .font(DesignTokens.Typography.captionMedium)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                Spacer()
                Button {
                    autoScroll.toggle()
                } label: {
                    Label("Auto-scroll", systemImage: autoScroll ? "arrow.down.to.line.circle.fill" : "pause.circle")
                        .font(DesignTokens.Typography.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(autoScroll ? DesignTokens.Colors.accent : DesignTokens.Colors.textSecondary)
                .help("Toggle automatic scrolling to the bottom during streaming output")
                .accessibilityIdentifier("tool.autoScrollButton")

                Button {
                    controller.copyConsoleOutput()
                    copiedOutput = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        copiedOutput = false
                    }
                } label: {
                    Label(copiedOutput ? "Copied" : "Copy", systemImage: copiedOutput ? "checkmark" : "doc.on.doc")
                        .font(DesignTokens.Typography.caption)
                }
                .buttonStyle(.plain)
                .disabled(controller.consoleText.isEmpty)
                .foregroundStyle(copiedOutput ? DesignTokens.Colors.success : DesignTokens.Colors.textSecondary)
                .accessibilityIdentifier("tool.copyOutputButton")

                Button {
                    controller.clearConsole()
                } label: {
                    Label("Clear", systemImage: "trash")
                        .font(DesignTokens.Typography.caption)
                }
                .buttonStyle(.plain)
                .disabled(controller.consoleText.isEmpty || controller.isRunning)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .accessibilityIdentifier("tool.clearOutputButton")
            }
            .padding(.horizontal, DesignTokens.Spacing.s + DesignTokens.Spacing.xs)
            .padding(.vertical, 6)
            .background(DesignTokens.Colors.surfaceMuted)

            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(controller.consoleText.isEmpty ? "Run an operation to view output here." : controller.consoleText)
                            .font(DesignTokens.Typography.bodyMono)
                            .foregroundStyle(controller.consoleText.isEmpty ? DesignTokens.Colors.textTertiary : DesignTokens.Colors.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                            .padding(DesignTokens.Spacing.s + DesignTokens.Spacing.xs)
                        Color.clear
                            .frame(height: 1)
                            .id("consoleBottom")
                    }
                }
                .onReceive(controller.$consoleText) { _ in
                    guard autoScroll else { return }
                    proxy.scrollTo("consoleBottom", anchor: .bottom)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DesignTokens.Colors.consoleBackground)
            .accessibilityIdentifier("tool.consoleOutput")
        }
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.s))
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.s)
                .stroke(DesignTokens.Colors.border.opacity(0.6), lineWidth: 1)
        )
    }

    private var statusFooter: some View {
        HStack {
            Text(controller.statusText)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .lineLimit(3)
                .textSelection(.enabled)
                .accessibilityIdentifier("tool.statusText")
            if controller.resultPath != nil {
                Spacer()
                Button("Show in Finder") { controller.revealResult() }
                    .accessibilityIdentifier("tool.revealResult")
            }
        }
    }
}

private struct ToolParameterRow: View {
    let field: ToolField
    @Binding var value: String
    let isDisabled: Bool
    let onBrowse: (Bool) -> Void
    let onDrop: ([NSItemProvider]) -> Bool
    @State private var isDropTargeted = false

    var body: some View {
        HStack(alignment: .center, spacing: DesignTokens.Spacing.s) {
            Text(field.label)
                .font(DesignTokens.Typography.captionMedium)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .frame(width: 150, alignment: .leading)
                .lineLimit(2)

            controlView
                .disabled(isDisabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var controlView: some View {
        switch field.kind {
        case .toggle:
            Toggle(
                "",
                isOn: Binding(
                    get: { value == "true" },
                    set: { value = $0 ? "true" : "false" }
                )
            )
            .labelsHidden()
            .accessibilityLabel(field.label)
            .accessibilityIdentifier("tool.field.\(field.id)")
            Spacer()
        case .password:
            SecureField(field.label, text: $value)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(field.label)
                .accessibilityIdentifier("tool.field.\(field.id)")
        case .choice(let choices):
            if choices.isEmpty {
                Label("No options available — refresh first", systemImage: "exclamationmark.circle")
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.warning)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Picker(field.label, selection: $value) {
                    ForEach(choices, id: \.self) { choice in
                        Text(choice).tag(choice)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel(field.label)
                .accessibilityIdentifier("tool.field.\(field.id)")
            }
        case .openFile:
            if field.fileExtensions.isEmpty {
                pathField(save: false)
            } else {
                pathField(save: false)
                    .overlay(dropBorderOverlay)
                    .onDrop(of: [.fileURL], isTargeted: $isDropTargeted, perform: onDrop)
            }
        case .openDirectory:
            pathField(save: false)
                .overlay(dropBorderOverlay)
                .onDrop(of: [.fileURL], isTargeted: $isDropTargeted, perform: onDrop)
        case .saveFile:
            pathField(save: true)
        case .text:
            TextField(field.label, text: $value)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(field.label)
                .accessibilityIdentifier("tool.field.\(field.id)")
        }
    }

    @ViewBuilder
    private var dropBorderOverlay: some View {
        if isDropTargeted {
            RoundedRectangle(cornerRadius: DesignTokens.Radius.s)
                .stroke(DesignTokens.Colors.accent, lineWidth: 1.5)
        }
    }

    private func pathField(save: Bool) -> some View {
        HStack(spacing: DesignTokens.Spacing.s) {
            TextField(field.label, text: $value)
                .textFieldStyle(.roundedBorder)
                .font(DesignTokens.Typography.bodyMono)
                .accessibilityLabel(field.label)
                .accessibilityIdentifier("tool.field.\(field.id)")
            Button(save ? "Choose…" : "Browse…") { onBrowse(save) }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("tool.browse.\(field.id)")
        }
    }
}
