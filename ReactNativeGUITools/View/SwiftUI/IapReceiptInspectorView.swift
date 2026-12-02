import SwiftUI
import UniformTypeIdentifiers

struct IapReceiptInspectorView: View {
    @ObservedObject var controller: IapReceiptController
    @State private var selectedTransactionID: UUID?

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.m) {
            headerSection
            inputBar
            contentArea
            Divider()
            footerBar
        }
        .padding(DesignTokens.Spacing.m)
        .background(DesignTokens.Colors.windowBackground)
        .tint(DesignTokens.Colors.accent)
        .frame(minWidth: 440, minHeight: 400)
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            controller.receiveDroppedFile(providers)
        }
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xxs) {
            Text("IAP Receipt Inspector")
                .font(DesignTokens.Typography.windowTitle)
                .foregroundStyle(DesignTokens.Colors.textPrimary)
            Text("Inspect a legacy receipt or StoreKit signed transaction on this Mac.")
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
        }
    }

    private var inputBar: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            Text("Input")
                .font(DesignTokens.Typography.captionMedium)
                .foregroundStyle(DesignTokens.Colors.textSecondary)

            HStack(spacing: DesignTokens.Spacing.s) {
                Image(systemName: "doc.text")
                    .foregroundStyle(DesignTokens.Colors.textSecondary)

                Text(controller.inputLabel)
                    .font(DesignTokens.Typography.bodyMono)
                    .foregroundStyle(controller.report != nil ? DesignTokens.Colors.textPrimary : DesignTokens.Colors.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel("Selected receipt artifact: \(controller.inputLabel)")

                Button("Paste") {
                    controller.inspectPastedString()
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("iap.paste")

                Button("Open File…") {
                    controller.openFilePanel()
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("iap.openFile")
            }
            .padding(.horizontal, DesignTokens.Spacing.m - 2)
            .padding(.vertical, DesignTokens.Spacing.s + 2)
            .background(DesignTokens.Colors.surface)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.m))
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.m)
                    .stroke(DesignTokens.Colors.border.opacity(0.6), lineWidth: 1)
            )
        }
    }

    @ViewBuilder
    private var contentArea: some View {
        if let report = controller.report {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.s + 2) {
                trustSummarySection(report)
                transactionsTable(report)
                selectedDetailsSection(report)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else if let error = controller.errorMessage {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.s) {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(DesignTokens.Typography.body)
                    .foregroundStyle(DesignTokens.Colors.error)
                Spacer()
            }
            .padding(DesignTokens.Spacing.m)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(DesignTokens.Colors.surface)
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.m))
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.m)
                    .stroke(DesignTokens.Colors.border.opacity(0.6), lineWidth: 1)
            )
            .accessibilityIdentifier("iap.error")
        } else {
            VStack(spacing: DesignTokens.Spacing.s) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 28))
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
                Text("Open a local `.receipt` / `.p7s` / `.jws` file or click Paste.")
                    .font(DesignTokens.Typography.body)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                Text("All inspection happens offline on this Mac with zero network calls or saved history.")
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textTertiary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DesignTokens.Colors.surface.opacity(0.5))
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.m))
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.m)
                    .stroke(DesignTokens.Colors.border.opacity(0.5), lineWidth: 1)
            )
        }
    }

    private func trustSummarySection(_ report: IapInspectionReport) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
            HStack(spacing: DesignTokens.Spacing.xs + 2) {
                Image(systemName: trustIconName(report.trustStatus))
                    .foregroundStyle(trustColor(report.trustStatus))
                Text(report.trustStatus.title)
                    .font(DesignTokens.Typography.itemTitle)
                    .foregroundStyle(trustColor(report.trustStatus))
            }
            .accessibilityIdentifier("iap.trustStatus")

            Text(report.trustStatus.explanation)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textSecondary)

            if let meta = controller.subtitleMetadata {
                Text(meta)
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                    .textSelection(.enabled)
            }
        }
    }

    private func transactionsTable(_ report: IapInspectionReport) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: DesignTokens.Spacing.s) {
                Text("Product")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("Purchase date")
                    .frame(width: 130, alignment: .leading)
                Text("Expiration")
                    .frame(width: 130, alignment: .leading)
            }
            .font(DesignTokens.Typography.captionMedium)
            .foregroundStyle(DesignTokens.Colors.textSecondary)
            .padding(.horizontal, DesignTokens.Spacing.m - 2)
            .padding(.vertical, DesignTokens.Spacing.s)
            .background(DesignTokens.Colors.surfaceMuted)

            Divider()

            if report.transactions.isEmpty {
                Text("No in-app purchase transactions recorded in this artifact.")
                    .font(DesignTokens.Typography.caption)
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                    .padding(DesignTokens.Spacing.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(report.transactions) { tx in
                            let isSelected = selectedTransaction(in: report)?.id == tx.id
                            Button {
                                selectedTransactionID = tx.id
                            } label: {
                                HStack(spacing: DesignTokens.Spacing.s) {
                                    Text(tx.productId ?? "Unavailable")
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    Text(formattedDate(tx.purchaseDate))
                                        .lineLimit(1)
                                        .frame(width: 130, alignment: .leading)
                                    Text(formattedDate(tx.expiresDate))
                                        .lineLimit(1)
                                        .frame(width: 130, alignment: .leading)
                                }
                                .font(DesignTokens.Typography.body)
                                .foregroundStyle(DesignTokens.Colors.textPrimary)
                                .padding(.horizontal, DesignTokens.Spacing.m - 2)
                                .padding(.vertical, DesignTokens.Spacing.s)
                                .background(isSelected ? DesignTokens.Colors.accentSubtle : Color.clear)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                            Divider()
                        }
                    }
                }
            }
        }
        .frame(minHeight: 110, maxHeight: .infinity, alignment: .top)
        .background(DesignTokens.Colors.surface)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.m))
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.m)
                .stroke(DesignTokens.Colors.border.opacity(0.6), lineWidth: 1)
        )
        .accessibilityIdentifier("iap.transactionsTable")
    }

    @ViewBuilder
    private func selectedDetailsSection(_ report: IapInspectionReport) -> some View {
        let tx = selectedTransaction(in: report)
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs + 2) {
                detailRow("Bundle ID", value: report.bundleId)
                detailRow("Environment", value: report.environment ?? tx?.environment)
                detailRow("App version", value: report.appVersion)
                detailRow("Transaction ID", value: tx?.transactionId)
                detailRow("Original transaction ID", value: tx?.originalTransactionId)
                detailRow("Quantity", value: tx?.quantity.map(String.init))
                detailRow("Type", value: tx?.type)
                detailRow("Offer / trial", value: tx?.offerSummary)
                detailRow("Original purchase", value: tx?.originalPurchaseDate.map { Self.dateFormatter.string(from: $0) })
                detailRow("Expiration date", value: (tx?.expiresDate ?? report.expirationDate).map { Self.dateFormatter.string(from: $0) })
                detailRow("Revocation date", value: tx?.revocationDate.map { Self.dateFormatter.string(from: $0) })
            }
            .padding(DesignTokens.Spacing.s + 2)
        }
        .frame(maxHeight: 120)
        .background(DesignTokens.Colors.surface)
        .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.m))
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.m)
                .stroke(DesignTokens.Colors.border.opacity(0.6), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func detailRow(_ label: String, value: String?) -> some View {
        let display = value ?? "Unavailable"
        HStack(spacing: DesignTokens.Spacing.s) {
            Text(label)
                .font(DesignTokens.Typography.captionMedium)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
                .frame(width: 150, alignment: .leading)
            Text(display)
                .font(value == nil ? DesignTokens.Typography.caption : DesignTokens.Typography.captionMono)
                .foregroundStyle(value == nil ? DesignTokens.Colors.textTertiary : DesignTokens.Colors.textPrimary)
                .textSelection(.enabled)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let value = value, !value.isEmpty {
                Button {
                    controller.copyFieldValue(value, label: label)
                } label: {
                    Image(systemName: controller.copiedFieldLabel == label ? "checkmark" : "doc.on.doc")
                        .font(DesignTokens.Typography.caption)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Copy \(label)")
            }
        }
    }

    private var footerBar: some View {
        HStack {
            Text(controller.footerSummary)
                .font(DesignTokens.Typography.caption)
                .foregroundStyle(DesignTokens.Colors.textSecondary)
            Spacer()
            Button("Reset") {
                controller.reset()
            }
            .buttonStyle(.bordered)
            .disabled(controller.report == nil && controller.errorMessage == nil)
            .accessibilityIdentifier("iap.reset")
        }
    }

    private func selectedTransaction(in report: IapInspectionReport) -> IapTransactionRecord? {
        if let id = selectedTransactionID, let match = report.transactions.first(where: { $0.id == id }) {
            return match
        }
        return report.transactions.first
    }

    private func formattedDate(_ date: Date?) -> String {
        guard let date = date else { return "Unavailable" }
        return Self.dateFormatter.string(from: date)
    }

    private func trustIconName(_ status: IapTrustStatus) -> String {
        switch status {
        case .notVerified: return "info.circle"
        case .failed: return "exclamationmark.triangle.fill"
        case .verified: return "checkmark.seal.fill"
        }
    }

    private func trustColor(_ status: IapTrustStatus) -> Color {
        switch status {
        case .notVerified: return DesignTokens.Colors.textPrimary
        case .failed: return DesignTokens.Colors.error
        case .verified: return DesignTokens.Colors.success
        }
    }
}
