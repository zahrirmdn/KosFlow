import SwiftUI

// MARK: - Shared Deletion Confirmation Copy Helper

enum TransactionDeletionHelper {
    static func displayTitle(for tx: TransactionDTO) -> String {
        if let note = tx.note?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
            return note
        }
        return tx.type.displayName
    }

    static func confirmationMessage(for tx: TransactionDTO, walletName: String?) -> String {
        let title = displayTitle(for: tx)
        let walletLabel = (walletName?.isEmpty == false) ? walletName! : "terkait"
        let amount = RupiahFormatter.string(from: tx.totalAmountIdr)

        switch tx.type {
        case .expense:
            return "Catatan '\(title)' akan dihapus dan saldo dompet \(walletLabel) akan dikembalikan sebesar \(amount)."
        case .groupSplit:
            return "Catatan patungan '\(title)' akan dihapus, tagihan grup belum lunas dibersihkan, dan saldo dompet \(walletLabel) akan dikembalikan sebesar \(amount)."
        case .income:
            return "Catatan pemasukan '\(title)' akan dihapus dan saldo dompet \(walletLabel) akan dikurangi sebesar \(amount)."
        case .transfer:
            return "Catatan transfer '\(title)' akan dihapus dan saldo dompet \(walletLabel) akan dikembalikan sebesar \(amount) serta dipotong dari dompet tujuan."
        }
    }
}

// MARK: - Personal Transaction Detail Sheet (with Delete CTA)

struct TransactionDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var feedbackCenter: KosFlowFeedbackCenter
    let transaction: TransactionDTO
    var walletName: String?
    var onDeleted: (() -> Void)? = nil

    @AppStorage("isBalanceHidden") private var isBalanceHidden = false
    @State private var detail: TransactionDetailResponse?
    @State private var isLoadingDetail = true
    @State private var isDeleting = false
    @State private var showDeleteConfirm = false
    @State private var errorMessage: String?

    private var activeTransaction: TransactionDTO {
        detail?.transaction ?? transaction
    }

    private var resolvedWalletName: String {
        if let name = detail?.wallet?.name, !name.isEmpty {
            return name
        }
        return walletName ?? "Dompet"
    }

    private var resolvedCategoryName: String {
        if let name = detail?.category?.name, !name.isEmpty {
            return name
        }
        return activeTransaction.type == .transfer ? "Transfer Antar Dompet" : activeTransaction.type.displayName
    }

    private var amountPrefix: String {
        switch activeTransaction.type {
        case .income: return "+"
        case .expense, .groupSplit: return "-"
        case .transfer: return ""
        }
    }

    private var amountColor: Color {
        switch activeTransaction.type {
        case .income: return KosFlowColors.semanticSuccess
        case .expense, .groupSplit: return KosFlowColors.textPrimary
        case .transfer: return KosFlowColors.accentPrimary
        }
    }

    private var typeTint: Color {
        switch activeTransaction.type {
        case .income: return KosFlowColors.semanticSuccess
        case .expense: return KosFlowColors.semanticDanger
        case .transfer, .groupSplit: return KosFlowColors.accentPrimary
        }
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: "Detail Transaksi",
            onClose: { dismiss() },
            errorMessage: errorMessage,
            primaryTitle: "Hapus Transaksi",
            primaryStyle: .danger,
            isPrimaryLoading: isDeleting,
            isPrimaryDisabled: isDeleting,
            onPrimaryTap: {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                showDeleteConfirm = true
            }
        ) {
            // Hero Amount & Type Summary Card
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center) {
                    Text(activeTransaction.type.displayName)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(typeTint)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(typeTint.opacity(0.12)))

                    Spacer()

                    if isLoadingDetail {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Text(KosFlowDateHelper.shortDate(from: activeTransaction.occurredAt))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(KosFlowColors.textSecondary)
                    }
                }

                Text(
                    isBalanceHidden
                        ? "Rp••••••"
                        : "\(amountPrefix)\(RupiahFormatter.string(from: activeTransaction.totalAmountIdr))"
                )
                .font(.system(size: 32, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(amountColor)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

                Text(TransactionDeletionHelper.displayTitle(for: activeTransaction))
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(KosFlowColors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .kosFlowCard(radius: 24, padding: 18)

            // Metadata Card
            VStack(spacing: 12) {
                detailRow(icon: "tag.fill", label: "Kategori", value: resolvedCategoryName)
                KosFlowFieldDivider()
                detailRow(icon: "wallet.bifold.fill", label: "Dompet", value: resolvedWalletName)
                KosFlowFieldDivider()
                detailRow(
                    icon: "calendar",
                    label: "Waktu",
                    value: "\(KosFlowDateHelper.shortDate(from: activeTransaction.occurredAt)), \(KosFlowDateHelper.timeString(from: activeTransaction.occurredAt))"
                )
                KosFlowFieldDivider()
                detailRow(
                    icon: activeTransaction.source == .shortcut ? "sparkles" : "iphone",
                    label: "Sumber",
                    value: activeTransaction.source == .shortcut ? "Apple Shortcuts" : "Aplikasi KosFlow"
                )

                if let note = activeTransaction.note?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !note.isEmpty {
                    KosFlowFieldDivider()
                    detailRow(icon: "note.text", label: "Catatan", value: note)
                }
            }
            .kosFlowCard(radius: 20, padding: 16)
        }
        .task {
            await loadDetail()
        }
        .alert("Hapus Catatan Transaksi?", isPresented: $showDeleteConfirm) {
            Button("Batal", role: .cancel) {}
            Button("Hapus & Kembalikan Saldo", role: .destructive) {
                Task { await performDelete() }
            }
        } message: {
            Text(
                TransactionDeletionHelper.confirmationMessage(
                    for: activeTransaction,
                    walletName: resolvedWalletName
                )
            )
        }
    }

    private func detailRow(icon: String, label: String, value: String) -> some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                Circle()
                    .fill(KosFlowColors.bgInset)
                    .frame(width: 32, height: 32)
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textSecondary)
            }

            Text(label)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(KosFlowColors.textSecondary)

            Spacer(minLength: 10)

            Text(value)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(KosFlowColors.textPrimary)
                .multilineTextAlignment(.trailing)
        }
    }

    private func loadDetail() async {
        isLoadingDetail = true
        defer { isLoadingDetail = false }
        if let fetched = try? await APIClient.shared.fetchTransactionDetail(id: transaction.id) {
            detail = fetched
        }
    }

    private func performDelete() async {
        errorMessage = nil
        isDeleting = true
        defer { isDeleting = false }

        do {
            _ = try await APIClient.shared.deleteTransaction(id: activeTransaction.id)
            feedbackCenter.showSuccess(
                title: "Transaksi Dihapus",
                message: "Catatan '\(TransactionDeletionHelper.displayTitle(for: activeTransaction))' dihapus dan saldo dompet \(resolvedWalletName) telah dikembalikan."
            )
            NotificationCenter.default.post(name: .kosFlowTransactionsDidChange, object: nil)
            onDeleted?()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
