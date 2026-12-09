import SwiftUI

struct ActiveDebtsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let groups: [GroupDTO]
    let currentUserId: String?
    let onPaid: () -> Void

    @AppStorage("isBalanceHidden") private var isBalanceHidden = false
    @State private var items: [ActiveDebtEntry] = []
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var selectedPayTarget: ActiveDebtEntry?

    struct ActiveDebtEntry: Identifiable {
        var id: String { "\(group.id)-\(debt.fromMemberId)-\(debt.toMemberId)" }
        let group: GroupDTO
        let debt: SimplifiedDebtDTO
        let creditorAccountInfo: String?
        let detailViewModel: GroupDetailViewModel
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: "Utang Aktif Saya",
            onClose: { dismiss() },
            errorMessage: errorMessage
        ) {
            if isLoading {
                KosFlowSkeletonCard(height: 110)
                KosFlowSkeletonCard(height: 110)
            } else if items.isEmpty {
                KosFlowEmptyStateCard(
                    icon: "checkmark.seal.fill",
                    title: "Semua Utang Lunas",
                    message: "Anda tidak memiliki utang aktif di grup kos mana pun saat ini."
                )
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(items.count) tagihan perlu dilunasi")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textSecondary)
                        .padding(.horizontal, 4)

                    ForEach(items) { entry in
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(KosFlowColors.semanticWarning.opacity(0.14))
                                    .frame(width: 40, height: 40)
                                Image(systemName: "arrow.up.right.circle.fill")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(KosFlowColors.semanticWarning)
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                Text("Bayar ke \(entry.debt.toDisplayName)")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(KosFlowColors.textPrimary)
                                    .lineLimit(1)

                                Text(entry.group.name)
                                    .font(.system(size: 12, weight: .regular))
                                    .foregroundStyle(KosFlowColors.textSecondary)
                                    .lineLimit(1)

                                Text(RupiahFormatter.string(from: entry.debt.amountIdr, hidden: isBalanceHidden))
                                    .font(.system(size: 15, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(KosFlowColors.semanticDanger)
                            }

                            Spacer(minLength: 8)

                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                selectedPayTarget = entry
                            } label: {
                                Text("Bayar")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Color.white)
                                    .padding(.horizontal, 16)
                                    .frame(minHeight: 38)
                                    .background(Capsule().fill(KosFlowColors.accentPrimary))
                            }
                            .buttonStyle(.plain)
                        }
                        .kosFlowCard(radius: 20, padding: 16)
                    }
                }
            }
        }
        .task {
            await loadAllDebts()
        }
        .sheet(item: $selectedPayTarget) { entry in
            SettlementSheetView(
                viewModel: entry.detailViewModel,
                currentUserId: currentUserId,
                prefilledFromMemberId: entry.debt.fromMemberId,
                prefilledToMemberId: entry.debt.toMemberId,
                prefilledAmountIdr: entry.debt.amountIdr,
                prefilledCreditorAccountInfo: entry.creditorAccountInfo,
                onSubmitted: {
                    onPaid()
                    Task { await loadAllDebts() }
                }
            )
        }
    }

    private func loadAllDebts() async {
        guard let currentUserId else {
            isLoading = false
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            var collected: [ActiveDebtEntry] = []
            for group in groups {
                let vm = GroupDetailViewModel(group: group)
                await vm.load()
                guard let balances = vm.balances else { continue }
                guard let myMember = balances.memberBalances.first(where: { $0.userId == currentUserId && $0.isActive }) else {
                    continue
                }
                let myDebts = balances.simplifiedDebts.filter { $0.fromMemberId == myMember.memberId }
                for debt in myDebts {
                    let creditorAccount = balances.memberBalances
                        .first(where: { $0.memberId == debt.toMemberId })?
                        .paymentAccountInfo
                    collected.append(
                        ActiveDebtEntry(
                            group: group,
                            debt: debt,
                            creditorAccountInfo: creditorAccount,
                            detailViewModel: vm
                        )
                    )
                }
            }
            items = collected
        }
    }
}
