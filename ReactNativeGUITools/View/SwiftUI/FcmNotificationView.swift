import SwiftUI

struct FcmNotificationView: View {
    @ObservedObject var controller: FcmNotificationController
    @State private var isAdvancedExpanded = false
    @State private var isHistoryExpanded = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.m) {
                    headerSection
                    connectionAndRecipientCard
                    messageCard
                    advancedOptionsSection
                    if !controller.sessionHistory.isEmpty {
                        historySection
                    }
                }
                .padding(DesignTokens.Spacing.m)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()
            footerBar
                .padding(.horizontal, DesignTokens.Spacing.m)
                .padding(.vertical, DesignTokens.Spacing.s + 2)
                .background(DesignTokens.Colors.windowBackground)
        }
        .background(DesignTokens.Colors.windowBackground)
        .tint(DesignTokens.Colors.accent)
        .frame(minWidth: 440, minHeight: 400)
        .alert("Send Test Notification?", isPresented: $controller.isShowingSendConfirmation) {
            Button("Send Test", role: .destructive) {
                controller.confirmSendTest()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(confirmationMessage)
        }
    }

    private var confirmationMessage: String {
        let project = FcmNotificationPolicy.trimmed(controller.draft.projectId)
        switch controller.draft.recipientKind {
        case .deviceToken:
            return "Send a live FCM notification via project \"\(project)\" to the specified device token?"
        case .topic:
            return "Send a live FCM notification via project \"\(project)\" to a Topic? Warning: topic messages can reach many subscribed devices at once."
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
            Text("FCM Notification")
                .font(DesignTokens.Typography.windowTitle)
                .foregroundStyle(DesignTokens.Colors.textPrimary)
            Text("Validate a payload or send a notification to a test recipient.")
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
        }
    }

    private var connectionAndRecipientCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text("Connection and recipient")
                .font(DesignTokens.Typography.captionMedium)
                .foregroundStyle(DesignTokens.Colors.textSecondary)

            VStack(alignment: .leading, spacing: DesignTokens.Spacing.s + 2) {
                labeledRow("Firebase project", error: displayedError(controller.validation.projectId)) {
                    TextField("my-firebase-project", text: $controller.draft.projectId)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("Firebase project ID")
                        .accessibilityIdentifier("fcm.projectId")
                }

                labeledRow("Credential", error: displayedError(controller.validation.credential)) {
                    HStack(spacing: DesignTokens.Spacing.s) {
                        SecureField("Short-lived OAuth bearer token", text: $controller.draft.credential)
                            .textFieldStyle(.roundedBorder)
                            .accessibilityLabel("Short-lived OAuth credential")
                            .accessibilityIdentifier("fcm.credential")

                        Button {
                            controller.loadAdcToken()
                        } label: {
                            if controller.isLoadingAdc {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Text("Use ADC")
                            }
                        }
                        .buttonStyle(.bordered)
                        .disabled(controller.isSending || controller.isLoadingAdc)
                        .help("Read a short-lived token from local Application Default Credentials without storing private keys")
                        .accessibilityIdentifier("fcm.useAdc")
                    }
                }

                HStack(alignment: .center, spacing: DesignTokens.Spacing.s) {
                    Text("Send to")
                        .font(DesignTokens.Typography.captionMedium)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)
                        .frame(width: 140, alignment: .leading)

                    Picker("Send to", selection: $controller.draft.recipientKind) {
                        ForEach(FcmRecipientKind.allCases) { kind in
                            Text(kind.rawValue).tag(kind)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: 260, alignment: .leading)
                    .accessibilityLabel("Send to recipient type")
                    .accessibilityIdentifier("fcm.recipientKind")

                    Spacer()
                }

                if controller.draft.recipientKind == .deviceToken {
                    labeledRow("Device token", error: displayedError(controller.validation.recipient)) {
                        SecureField("FCM registration token", text: $controller.draft.deviceToken)
                            .textFieldStyle(.roundedBorder)
                            .accessibilityLabel("Device token")
                            .accessibilityIdentifier("fcm.deviceToken")
                    }
                } else {
                    labeledRow("Topic", error: displayedError(controller.validation.recipient)) {
                        TextField("e.g. qa-smoke-test", text: $controller.draft.topic)
                            .textFieldStyle(.roundedBorder)
                            .accessibilityLabel("Topic name")
                            .accessibilityIdentifier("fcm.topic")
                    }
                }
            }
            .padding(DesignTokens.Spacing.m)
            .background(DesignTokens.Colors.surface)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.m))
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.m)
                    .stroke(DesignTokens.Colors.border.opacity(0.6), lineWidth: 1)
            )
            .disabled(controller.isSending)
        }
    }

    private var messageCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text("Message")
                .font(DesignTokens.Typography.captionMedium)
                .foregroundStyle(DesignTokens.Colors.textSecondary)

            VStack(alignment: .leading, spacing: DesignTokens.Spacing.s + 2) {
                labeledRow("Title") {
                    TextField("Notification title", text: $controller.draft.title)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("Notification title")
                        .accessibilityIdentifier("fcm.title")
                }

                labeledRow("Body") {
                    TextField("Notification body text", text: $controller.draft.body)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("Notification body")
                        .accessibilityIdentifier("fcm.body")
                }

                labeledRow("Image URL", error: displayedError(controller.validation.imageUrl)) {
                    TextField("Optional HTTPS URL", text: $controller.draft.imageUrl)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("Image HTTPS URL")
                        .accessibilityIdentifier("fcm.imageUrl")
                }

                if let contentError = displayedError(controller.validation.messageContent) {
                    Text(contentError)
                        .font(DesignTokens.Typography.caption)
                        .foregroundStyle(DesignTokens.Colors.error)
                        .padding(.leading, 148)
                }
            }
            .padding(DesignTokens.Spacing.m)
            .background(DesignTokens.Colors.surface)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.m))
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.m)
                    .stroke(DesignTokens.Colors.border.opacity(0.6), lineWidth: 1)
            )
            .disabled(controller.isSending)
        }
    }

    private var advancedOptionsSection: some View {
        DisclosureGroup("Data and platform options", isExpanded: $isAdvancedExpanded) {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.m) {
                VStack(alignment: .leading, spacing: DesignTokens.Spacing.s) {
                    HStack {
                        Text("Custom Data (Key / Value)")
                            .font(DesignTokens.Typography.captionMedium)
                            .foregroundStyle(DesignTokens.Colors.textSecondary)
                        Spacer()
                        Button {
                            controller.addDataEntry()
                        } label: {
                            Label("Add Pair", systemImage: "plus")
                                .font(DesignTokens.Typography.captionMedium)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .accessibilityIdentifier("fcm.addData")
                    }

                    ForEach($controller.draft.dataEntries) { $entry in
                        HStack(spacing: DesignTokens.Spacing.s) {
                            TextField("Key", text: $entry.key)
                                .textFieldStyle(.roundedBorder)
                                .font(DesignTokens.Typography.bodyMono)
                                .accessibilityLabel("Data key")
                            TextField("Value", text: $entry.value)
                                .textFieldStyle(.roundedBorder)
                                .font(DesignTokens.Typography.bodyMono)
                                .accessibilityLabel("Data value")
                            Button {
                                controller.removeDataEntry(id: entry.id)
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove data entry")
                        }
                    }

                    if let dataError = controller.validation.dataKeys {
                        Text(dataError)
                            .font(DesignTokens.Typography.caption)
                            .foregroundStyle(DesignTokens.Colors.error)
                    }
                }

                Divider()

                VStack(alignment: .leading, spacing: DesignTokens.Spacing.s) {
                    Text("Android & APNs Options")
                        .font(DesignTokens.Typography.captionMedium)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)

                    labeledRow("Android channel ID") {
                        TextField("Optional channel_id", text: $controller.draft.androidChannelId)
                            .textFieldStyle(.roundedBorder)
                            .accessibilityLabel("Android channel ID")
                    }

                    labeledRow("Android priority") {
                        Picker("Android priority", selection: $controller.draft.androidPriority) {
                            ForEach(FcmAndroidPriority.allCases) { priority in
                                Text(priority.rawValue).tag(priority)
                            }
                        }
                        .labelsHidden()
                        .frame(maxWidth: 160, alignment: .leading)
                        .accessibilityLabel("Android priority")
                    }

                    labeledRow("APNs sound") {
                        TextField("e.g. default", text: $controller.draft.apnsSound)
                            .textFieldStyle(.roundedBorder)
                            .accessibilityLabel("APNs sound")
                    }

                    labeledRow("APNs badge", error: displayedError(controller.validation.apnsBadge)) {
                        TextField("Optional integer", text: $controller.draft.apnsBadge)
                            .textFieldStyle(.roundedBorder)
                            .accessibilityLabel("APNs badge count")
                    }
                }

                Divider()

                VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                    Text("Payload Preview (Recipient Masked)")
                        .font(DesignTokens.Typography.captionMedium)
                        .foregroundStyle(DesignTokens.Colors.textSecondary)

                    ScrollView(.vertical) {
                        Text(controller.previewJSON)
                            .font(DesignTokens.Typography.captionMono)
                            .foregroundStyle(DesignTokens.Colors.textPrimary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(DesignTokens.Spacing.s)
                    }
                    .frame(minHeight: 72, maxHeight: 130)
                    .background(DesignTokens.Colors.consoleBackground)
                    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.s))
                    .overlay(
                        RoundedRectangle(cornerRadius: DesignTokens.Radius.s)
                            .stroke(DesignTokens.Colors.border.opacity(0.6), lineWidth: 1)
                    )
                    .accessibilityIdentifier("fcm.preview")
                }
            }
            .padding(DesignTokens.Spacing.m)
            .background(DesignTokens.Colors.surface)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.m))
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.m)
                    .stroke(DesignTokens.Colors.border.opacity(0.6), lineWidth: 1)
            )
            .disabled(controller.isSending)
        }
        .font(DesignTokens.Typography.itemTitle)
        .foregroundStyle(DesignTokens.Colors.textPrimary)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("fcm.advancedDisclosure")
    }

    private var historySection: some View {
        DisclosureGroup("Recent drafts (this session only)", isExpanded: $isHistoryExpanded) {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
                ForEach(controller.sessionHistory) { item in
                    HStack(spacing: DesignTokens.Spacing.s) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.summaryTitle)
                                .font(DesignTokens.Typography.captionMedium)
                                .foregroundStyle(DesignTokens.Colors.textPrimary)
                                .lineLimit(1)
                            Text("\(item.projectId) • \(item.recipientKind.rawValue) • \(item.wasValidationOnly ? "Validated" : "Accepted")")
                                .font(DesignTokens.Typography.caption)
                                .foregroundStyle(DesignTokens.Colors.textSecondary)
                        }
                        Spacer()
                        Button("Restore Message") {
                            controller.restoreMessage(from: item)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    .padding(.vertical, DesignTokens.Spacing.xs)
                    if item.id != controller.sessionHistory.last?.id {
                        Divider()
                    }
                }
            }
            .padding(DesignTokens.Spacing.m)
            .background(DesignTokens.Colors.surface)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.m))
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.m)
                    .stroke(DesignTokens.Colors.border.opacity(0.6), lineWidth: 1)
            )
        }
        .font(DesignTokens.Typography.itemTitle)
        .foregroundStyle(DesignTokens.Colors.textPrimary)
    }

    private var footerBar: some View {
        HStack(spacing: DesignTokens.Spacing.s) {
            statusIndicator
            Spacer(minLength: DesignTokens.Spacing.s)

            if controller.isSending {
                Button("Cancel") {
                    controller.cancelActiveRequest()
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("fcm.cancel")
            }

            Button("Validate") {
                controller.validate()
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
            .disabled(controller.isSending)
            .accessibilityIdentifier("fcm.validate")

            Button("Send Test…") {
                controller.requestSendTest()
            }
            .buttonStyle(.bordered)
            .disabled(controller.isSending)
            .accessibilityIdentifier("fcm.sendTest")
        }
    }

    @ViewBuilder
    private var statusIndicator: some View {
        HStack(spacing: DesignTokens.Spacing.xs + 2) {
            switch controller.status {
            case .idle:
                Image(systemName: "info.circle")
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
            case .validating, .sending:
                ProgressView()
                    .controlSize(.small)
            case .validated:
                Image(systemName: "checkmark.circle")
                    .foregroundStyle(DesignTokens.Colors.success)
            case .sent:
                Image(systemName: "paperplane.circle.fill")
                    .foregroundStyle(DesignTokens.Colors.success)
            case .failed:
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(DesignTokens.Colors.error)
            }
            Text(controller.status.message)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(controller.status.isError ? DesignTokens.Colors.error : DesignTokens.Colors.textSecondary)
                .lineLimit(2)
                .textSelection(.enabled)
        }
        .accessibilityIdentifier("fcm.status")
    }

    private func displayedError(_ error: String?) -> String? {
        controller.hasAttemptedSubmit ? error : nil
    }

    private func labeledRow<Content: View>(
        _ label: String,
        error: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .center, spacing: DesignTokens.Spacing.s) {
                Text(label)
                    .font(DesignTokens.Typography.captionMedium)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                    .frame(width: 140, alignment: .leading)
                    .lineLimit(2)
                content()
            }
            if let error = error {
                Text(error)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.error)
                    .padding(.leading, 148)
            }
        }
    }
}
