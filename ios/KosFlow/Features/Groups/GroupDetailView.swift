import PhotosUI
import SwiftUI

struct GroupDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var feedbackCenter: KosFlowFeedbackCenter
    let group: GroupDTO
    let session: SessionViewModel
    let onGroupLeft: () -> Void

    @State private var viewModel: GroupDetailViewModel
    @AppStorage("isBalanceHidden") private var isBalanceHidden = false
    @AppStorage("kosflow_payment_account_info") private var paymentAccountInfo: String = ""

    @State private var showSplitSheet = false
    @State private var showSettlementSheet = false
    @State private var prefilledSettlementDebt: SimplifiedDebtDTO?
    @State private var showGuestSheet = false
    @State private var showLeaveAlert = false
    @State private var settlementToReject: GroupSettlementItemDTO?
    @State private var copiedInvite = false
    @State private var isConfirmingId: String?

    init(group: GroupDTO, session: SessionViewModel, onGroupLeft: @escaping () -> Void) {
        self.group = group
        self.session = session
        self.onGroupLeft = onGroupLeft
        self._viewModel = State(initialValue: GroupDetailViewModel(group: group))
    }

    private var activeMembers: [MemberBalanceDTO] {
        (viewModel.balances?.memberBalances ?? []).filter(\.isActive)
    }

    private var myMemberId: String? {
        activeMembers.first(where: { $0.userId == session.userId })?.memberId
    }

    private var pendingSettlements: [GroupSettlementItemDTO] {
        viewModel.settlements.filter { $0.settlement.status == .pending }
    }

    private var processedSettlements: [GroupSettlementItemDTO] {
        viewModel.settlements.filter { $0.settlement.status != .pending }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: KosFlowMetrics.sectionSpacing) {
                if let errorMessage = viewModel.errorMessage {
                    KosFlowErrorBanner(message: errorMessage) {
                        Task { await viewModel.load() }
                    }
                }

                if let successMessage = viewModel.successMessage {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(KosFlowColors.semanticSuccess)
                        Text(successMessage)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(KosFlowColors.textPrimary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(KosFlowColors.semanticSuccess.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: KosFlowMetrics.insetRadius, style: .continuous))
                }

                if viewModel.isLoading && viewModel.balances == nil {
                    KosFlowSkeletonCard(height: 120)
                    KosFlowSkeletonCard(height: 150)
                    KosFlowSkeletonCard(height: 140)
                } else {
                    groupOverviewCard
                    quickActionsRow
                    debtSimplificationCard
                    richStatusHistorySection
                    whatsappShareCard
                    memberBalancesCard
                    leaveGroupButton
                }
            }
            .padding(.horizontal, KosFlowMetrics.screenPadding)
            .padding(.top, 12)
            .padding(.bottom, KosFlowMetrics.dockBottomClearance)
        }
        .background(KosFlowColors.bgCanvas.ignoresSafeArea())
        .navigationTitle(group.name)
        .navigationBarTitleDisplayMode(.large)
        .refreshable {
            await viewModel.load()
        }
        .task {
            await viewModel.load()
        }
        .onReceive(NotificationCenter.default.publisher(for: .kosFlowTransactionsDidChange)) { _ in
            Task { await viewModel.load() }
        }
        .sheet(isPresented: $showSplitSheet) {
            GroupSplitExpenseSheet(
                viewModel: viewModel,
                currentUserId: session.userId
            )
        }
        .sheet(isPresented: $showSettlementSheet) {
            SettlementSheetView(viewModel: viewModel, currentUserId: session.userId)
        }
        .sheet(item: $prefilledSettlementDebt) { debt in
            let creditorAccount = activeMembers
                .first(where: { $0.memberId == debt.toMemberId })?
                .paymentAccountInfo
            SettlementSheetView(
                viewModel: viewModel,
                currentUserId: session.userId,
                prefilledFromMemberId: debt.fromMemberId,
                prefilledToMemberId: debt.toMemberId,
                prefilledAmountIdr: debt.amountIdr,
                prefilledCreditorAccountInfo: creditorAccount
            )
        }
        .sheet(isPresented: $showGuestSheet) {
            AddGuestMemberSheet(viewModel: viewModel)
        }
        .sheet(item: $settlementToReject) { item in
            RejectSettlementSheet(
                fromDisplayName: item.fromDisplayName,
                amountIdr: item.settlement.amountIdr
            ) { reason in
                let rejected = await viewModel.rejectSettlement(
                    settlementId: item.settlement.id,
                    reason: reason
                )
                if rejected {
                    feedbackCenter.showSuccess(
                        title: "Pelunasan Ditolak",
                        message: "Pengajuan transfer dari \(item.fromDisplayName) telah ditolak."
                    )
                }
                return rejected
            }
        }
        .alert("Keluar dari Grup?", isPresented: $showLeaveAlert) {
            Button("Batal", role: .cancel) {}
            Button("Keluar", role: .destructive) {
                Task {
                    let left = await viewModel.leaveGroup()
                    if left {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        onGroupLeft()
                        dismiss()
                    }
                }
            }
        } message: {
            Text("Anda hanya dapat keluar dari grup jika saldo bersih Anda tepat Rp0.")
        }
    }

    // MARK: - Group Info & Invite Card

    private var groupOverviewCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let desc = group.description, !desc.isEmpty {
                Text(desc)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Kode Undangan")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(KosFlowColors.textSecondary)
                    Text(group.inviteCode)
                        .font(.system(size: 20, weight: .bold, design: .monospaced))
                        .foregroundStyle(KosFlowColors.textPrimary)
                }

                Spacer()

                Button {
                    UIPasteboard.general.string = group.inviteCode
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.easeInOut(duration: 0.2)) {
                        copiedInvite = true
                    }
                    Task {
                        try? await Task.sleep(for: .seconds(2))
                        copiedInvite = false
                    }
                } label: {
                    Label(copiedInvite ? "Tersalin" : "Salin", systemImage: copiedInvite ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(copiedInvite ? KosFlowColors.semanticSuccess : KosFlowColors.accentPrimary)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 40)
                        .background(
                            (copiedInvite ? KosFlowColors.semanticSuccess : KosFlowColors.accentPrimary)
                                .opacity(0.12)
                        )
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: KosFlowMetrics.insetRadius, style: .continuous)
                    .fill(KosFlowColors.bgInset)
            )
        }
        .kosFlowCard(radius: KosFlowMetrics.cardRadius, padding: 18)
    }

    // MARK: - 3-Column Actions

    private var quickActionsRow: some View {
        HStack(spacing: 12) {
            KosFlowQuickActionButton(
                title: "Patungan",
                systemImage: "plus.circle.fill",
                isDisabled: viewModel.wallets.isEmpty
            ) {
                showSplitSheet = true
            }

            KosFlowQuickActionButton(
                title: "Pelunasan",
                systemImage: "checkmark.shield.fill"
            ) {
                showSettlementSheet = true
            }

            KosFlowQuickActionButton(
                title: "+ Guest",
                systemImage: "person.badge.plus"
            ) {
                showGuestSheet = true
            }
        }
    }

    // MARK: - Debt Simplification Card

    private var debtSimplificationCard: some View {
        let debts = viewModel.balances?.simplifiedDebts ?? []

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Ringkasan Transfer")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)
                Text("Saran transfer paling ringkas antar anggota")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)
            }

            if debts.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(KosFlowColors.accentPrimary)
                    Text("Semua saldo anggota sudah lunas.")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(KosFlowColors.textPrimary)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(KosFlowColors.bgInset)
                .clipShape(RoundedRectangle(cornerRadius: KosFlowMetrics.insetRadius, style: .continuous))
            } else {
                VStack(spacing: 10) {
                    ForEach(debts) { debt in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 5) {
                                    Text(debt.fromDisplayName)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(KosFlowColors.textPrimary)
                                    Image(systemName: "arrow.right")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(KosFlowColors.textTertiary)
                                    Text(debt.toDisplayName)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(KosFlowColors.textPrimary)
                                }
                                .lineLimit(1)

                                Text("Transfer pelunasan")
                                    .font(.system(size: 12, weight: .regular))
                                    .foregroundStyle(KosFlowColors.textSecondary)
                            }

                            Spacer(minLength: 8)

                            VStack(alignment: .trailing, spacing: 4) {
                                Text(RupiahFormatter.string(from: debt.amountIdr, hidden: isBalanceHidden))
                                    .font(.system(size: 15, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(KosFlowColors.semanticWarning)

                                if debt.fromMemberId == myMemberId {
                                    Button("Bayar") {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        prefilledSettlementDebt = debt
                                    }
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(KosFlowColors.accentPrimary)
                                }
                            }
                        }
                        .padding(12)
                        .background(KosFlowColors.bgInset)
                        .clipShape(RoundedRectangle(cornerRadius: KosFlowMetrics.insetRadius, style: .continuous))
                    }
                }
            }
        }
        .kosFlowCard(radius: KosFlowMetrics.cardRadius, padding: 18)
    }

    // MARK: - Rich Status Cards (Patungan & Pelunasan)

    private var richStatusHistorySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Riwayat Patungan & Pelunasan")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(KosFlowColors.textPrimary)

            if pendingSettlements.isEmpty && viewModel.groupTransactions.isEmpty && processedSettlements.isEmpty {
                KosFlowEmptyStateCard(
                    icon: "doc.text",
                    title: "Belum Ada Aktivitas Grup",
                    message: "Catat pengeluaran patungan atau ajukan pelunasan untuk mulai melacak tagihan grup."
                )
            } else {
                LazyVStack(spacing: 12) {
                    // Pending settlements first
                    ForEach(pendingSettlements) { item in
                        settlementRichCard(item)
                    }

                    // Group split expenses
                    ForEach(viewModel.groupTransactions.prefix(10)) { tx in
                        NavigationLink {
                            SplitTransactionDetailView(
                                transactionId: tx.id,
                                currentUserId: session.userId,
                                onSettlementSubmitted: {
                                    Task { await viewModel.load() }
                                }
                            )
                        } label: {
                            KosFlowRichStatusCard(
                                icon: "person.2.fill",
                                iconTint: KosFlowColors.accentPrimary,
                                iconBackground: KosFlowColors.accentPrimary.opacity(0.12),
                                title: tx.note?.isEmpty == false ? tx.note! : "Patungan Grup",
                                subtitle: "Total tagihan grup • Ketuk untuk rincian",
                                amountText: RupiahFormatter.string(from: tx.totalAmountIdr, hidden: isBalanceHidden),
                                dateText: KosFlowDateHelper.shortDate(from: tx.occurredAt),
                                footerLeftText: "\(group.name) • Bagi Patungan"
                            ) {
                                Text("Porsi: \(RupiahFormatter.string(from: tx.personalShareIdr, hidden: isBalanceHidden))")
                                    .font(.system(size: 11, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(KosFlowColors.accentPrimary)
                            }
                        }
                        .buttonStyle(.plain)
                    }

                    // Processed settlements
                    ForEach(processedSettlements.prefix(8)) { item in
                        settlementRichCard(item)
                    }
                }
            }
        }
    }

    private func settlementRichCard(_ item: GroupSettlementItemDTO) -> some View {
        let status = item.settlement.status
        let iconTint: Color = switch status {
        case .confirmed: KosFlowColors.accentPrimary
        case .pending: KosFlowColors.semanticWarning
        case .rejected: KosFlowColors.semanticDanger
        }

        let subtitle: String = {
            if status == .rejected, let reason = item.settlement.rejectionReason, !reason.isEmpty {
                return "Alasan: \(reason)"
            }
            if let note = item.settlement.note, !note.isEmpty {
                return note
            }
            return status == .pending ? "Pengajuan pelunasan" : "Pelunasan grup"
        }()

        return KosFlowRichStatusCard(
            icon: status == .confirmed ? "checkmark.circle.fill" : (status == .pending ? "clock.fill" : "xmark.circle.fill"),
            iconTint: iconTint,
            iconBackground: iconTint.opacity(0.14),
            title: "\(item.fromDisplayName) ke \(item.toDisplayName)",
            subtitle: subtitle,
            amountText: RupiahFormatter.string(from: item.settlement.amountIdr, hidden: isBalanceHidden),
            dateText: KosFlowDateHelper.shortDate(from: item.settlement.createdAt),
            footerLeftText: "\(group.name) • Pelunasan"
        ) {
            switch status {
            case .confirmed:
                Text("Lunas")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(KosFlowColors.accentPrimary)

            case .rejected:
                Text("Ditolak")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(KosFlowColors.semanticDanger)

            case .pending:
                if item.viewerRole == .creditor {
                    HStack(spacing: 8) {
                        Button("Tolak") {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            settlementToReject = item
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(KosFlowColors.semanticDanger)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(KosFlowColors.semanticDanger.opacity(0.12))
                        .clipShape(Capsule())
                        .disabled(isConfirmingId == item.settlement.id)

                        Button("Konfirmasi") {
                            let defaultWalletId = viewModel.wallets.first(where: { $0.isDefault })?.id
                            Task {
                                isConfirmingId = item.settlement.id
                                let ok = await viewModel.confirmSettlement(
                                    settlementId: item.settlement.id,
                                    toWalletId: defaultWalletId
                                )
                                isConfirmingId = nil
                                if ok {
                                    feedbackCenter.showSuccess(
                                        title: "Pelunasan Dikonfirmasi",
                                        message: "Transfer \(RupiahFormatter.string(from: item.settlement.amountIdr)) dari \(item.fromDisplayName) telah dicatat lunas."
                                    )
                                } else {
                                    let msg = viewModel.errorMessage ?? "Gagal mengonfirmasi pelunasan."
                                    feedbackCenter.showError(
                                        title: "Gagal Mengonfirmasi",
                                        message: msg
                                    ) {
                                        Task {
                                            _ = await viewModel.confirmSettlement(
                                                settlementId: item.settlement.id,
                                                toWalletId: defaultWalletId
                                            )
                                        }
                                    }
                                }
                            }
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(KosFlowColors.accentPrimary)
                        .clipShape(Capsule())
                        .disabled(isConfirmingId == item.settlement.id)
                    }
                } else {
                    Text("Menunggu Konfirmasi")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(KosFlowColors.semanticWarning)
                }
            }
        }
    }

    // MARK: - WhatsApp Share Card

    private var whatsappShareCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Bagikan Tagihan ke WhatsApp")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(KosFlowColors.textPrimary)

            TextField("Rekening / E-Wallet Anda (mis. BCA 1234567890)", text: $paymentAccountInfo)
                .font(.system(size: 14))
                .padding(12)
                .background(KosFlowColors.bgInset)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            ShareLink(
                item: viewModel.buildShareSummaryText(paymentAccountInfo: paymentAccountInfo),
                subject: Text("Tagihan Patungan \(group.name)")
            ) {
                Label("Kirim Ringkasan Tagihan", systemImage: "square.and.arrow.up")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(KosFlowColors.accentPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .kosFlowCard(radius: KosFlowMetrics.cardRadius, padding: 18)
    }

    // MARK: - Member Balances Card

    private var memberBalancesCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Saldo Anggota (\(activeMembers.count))")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(KosFlowColors.textPrimary)

            if activeMembers.isEmpty {
                Text("Belum ada data anggota.")
                    .font(.system(size: 13))
                    .foregroundStyle(KosFlowColors.textSecondary)
            } else {
                VStack(spacing: 10) {
                    ForEach(Array(activeMembers.enumerated()), id: \.element.id) { index, member in
                        HStack(spacing: 12) {
                            KosFlowAvatarBadge(
                                name: member.displayName,
                                avatarUrl: member.avatarUrl,
                                size: 36
                            )

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(member.displayName)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(KosFlowColors.textPrimary)
                                        .lineLimit(1)

                                    if member.isGuest {
                                        Text("Guest")
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(KosFlowColors.textSecondary)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(KosFlowColors.bgInset)
                                            .clipShape(Capsule())
                                    }
                                }

                                Text(balanceLabel(member.netBalanceIdr))
                                    .font(.system(size: 12))
                                    .foregroundStyle(KosFlowColors.textSecondary)
                            }

                            Spacer()

                            Text(RupiahFormatter.string(from: member.netBalanceIdr, hidden: isBalanceHidden))
                                .font(.system(size: 14, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(balanceColor(member.netBalanceIdr))
                        }

                        if index < activeMembers.count - 1 {
                            Rectangle()
                                .fill(KosFlowColors.borderSubtle)
                                .frame(height: 1)
                                .padding(.leading, 48)
                        }
                    }
                }
            }
        }
        .kosFlowCard(radius: KosFlowMetrics.cardRadius, padding: 18)
    }

    // MARK: - Soft Leave Button

    private var leaveGroupButton: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            showLeaveAlert = true
        } label: {
            Label("Keluar dari Grup (Soft-Leave)", systemImage: "rectangle.portrait.and.arrow.right")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(KosFlowColors.semanticDanger)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(KosFlowColors.bgCard)
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(KosFlowColors.semanticDanger.opacity(0.24), lineWidth: 1)
                        )
                )
        }
        .buttonStyle(.plain)
    }

    private func balanceLabel(_ amount: Int64) -> String {
        if amount > 0 { return "Piutang (harus menerima)" }
        if amount < 0 { return "Utang (harus membayar)" }
        return "Lunas"
    }

    private func balanceColor(_ amount: Int64) -> Color {
        if amount > 0 { return KosFlowColors.semanticSuccess }
        if amount < 0 { return KosFlowColors.semanticDanger }
        return KosFlowColors.textSecondary
    }
}

struct GroupSplitExpenseSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var feedbackCenter: KosFlowFeedbackCenter
    let viewModel: GroupDetailViewModel
    var currentUserId: String? = nil
    var availableGroups: [GroupDTO] = []
    @Binding var selectedGroupId: String
    var onSelectGroup: ((GroupDTO) -> Void)? = nil

    @State private var selectedWalletId: String = ""
    @State private var totalAmountText: String = ""
    @State private var note: String = ""
    @State private var splitMethod: SplitMethod = .equal
    @State private var selectedMemberIds: Set<String> = []
    @State private var exactAmountTexts: [String: String] = [:]
    @State private var selectedReceiptPhoto: PhotosPickerItem?
    @State private var receiptUIImage: UIImage?
    @State private var isScanningReceipt = false
    @State private var receiptScanStatus: String?
    @State private var draftItems: [ScannedReceiptItem] = []
    @State private var isSaving = false

    init(
        viewModel: GroupDetailViewModel,
        currentUserId: String? = nil,
        availableGroups: [GroupDTO] = [],
        selectedGroupId: Binding<String> = .constant(""),
        onSelectGroup: ((GroupDTO) -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.currentUserId = currentUserId
        self.availableGroups = availableGroups
        self._selectedGroupId = selectedGroupId
        self.onSelectGroup = onSelectGroup
    }

    private var activeMembers: [MemberBalanceDTO] {
        (viewModel.balances?.memberBalances ?? []).filter(\.isActive)
    }

    private var totalAmountIdr: Int64 {
        Int64(totalAmountText) ?? 0
    }

    private var payerMemberId: String? {
        guard let currentUserId else { return nil }
        return activeMembers.first(where: { $0.userId == currentUserId })?.memberId
    }

    private var assignedItemsSumIdr: Int64 {
        draftItems
            .filter { $0.assignedMemberId != nil && $0.subtotalIdr > 0 }
            .reduce(Int64(0)) { $0 + $1.subtotalIdr }
    }

    private var itemizedSharesByMember: [String: Int64] {
        guard splitMethod == .equal, totalAmountIdr > 0, !selectedMemberIds.isEmpty else {
            return [:]
        }

        var map: [String: Int64] = [:]
        var assignedSum: Int64 = 0
        for item in draftItems where item.subtotalIdr > 0 {
            if let assignee = item.assignedMemberId {
                map[assignee, default: 0] += item.subtotalIdr
                assignedSum += item.subtotalIdr
            }
        }

        let sharedPool = max(Int64(0), totalAmountIdr - assignedSum)
        let orderedSelected = activeMembers.map(\.memberId).filter { selectedMemberIds.contains($0) }
        if sharedPool > 0, !orderedSelected.isEmpty {
            let count = Int64(orderedSelected.count)
            let base = sharedPool / count
            let remainder = sharedPool - base * count
            let receiverId = (payerMemberId.flatMap { selectedMemberIds.contains($0) ? $0 : nil })
                ?? orderedSelected.first!
            for memberId in orderedSelected {
                map[memberId, default: 0] += (memberId == receiverId ? base + remainder : base)
            }
        }
        return map
    }

    private var equalBaseShareIdr: Int64 {
        let count = Int64(selectedMemberIds.count)
        let sharedPool = max(Int64(0), totalAmountIdr - assignedItemsSumIdr)
        guard count > 0, sharedPool > 0 else { return 0 }
        return sharedPool / count
    }

    private var exactAllocationsSumIdr: Int64 {
        activeMembers.reduce(Int64(0)) { partial, member in
            let val = Int64(exactAmountTexts[member.memberId] ?? "") ?? 0
            return partial + max(0, val)
        }
    }

    private var previewPersonalShareIdr: Int64 {
        guard totalAmountIdr > 0 else { return 0 }
        switch splitMethod {
        case .equal:
            if let payerMemberId {
                return itemizedSharesByMember[payerMemberId] ?? 0
            }
            let count = Int64(selectedMemberIds.count)
            guard count > 0 else { return 0 }
            let sharedPool = max(Int64(0), totalAmountIdr - assignedItemsSumIdr)
            return (sharedPool / count) + (sharedPool % count)
        case .exact:
            guard let payerMemberId else { return 0 }
            return max(0, Int64(exactAmountTexts[payerMemberId] ?? "") ?? 0)
        }
    }

    private var previewReceivableIdr: Int64 {
        max(0, totalAmountIdr - previewPersonalShareIdr)
    }

    private var hasAssignedExceedingTotal: Bool {
        splitMethod == .equal && totalAmountIdr > 0 && assignedItemsSumIdr > totalAmountIdr
    }

    private var isFormValid: Bool {
        guard totalAmountIdr > 0, !selectedWalletId.isEmpty else { return false }
        if splitMethod == .equal {
            return !selectedMemberIds.isEmpty && !hasAssignedExceedingTotal
        }
        return exactAllocationsSumIdr > 0
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: "Catat Patungan",
            onClose: { dismiss() },
            errorMessage: viewModel.errorMessage,
            primaryTitle: "Simpan Patungan",
            primaryStyle: .dark,
            isPrimaryLoading: isSaving,
            isPrimaryDisabled: !isFormValid,
            onPrimaryTap: { Task { await save() } }
        ) {
            KosFlowHeroAmountCard(
                label: "Total Tagihan Patungan",
                amountText: $totalAmountText
            )

            KosFlowPillSwitcher(
                options: SplitMethod.allCases,
                selection: $splitMethod,
                label: { $0.displayName }
            )

            // Grup, Dompet & Keterangan card
            VStack(alignment: .leading, spacing: 14) {
                if availableGroups.count > 1 {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Grup Kos")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(KosFlowColors.textSecondary)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(availableGroups) { grp in
                                    let isCurrent = grp.id == selectedGroupId
                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        selectedGroupId = grp.id
                                        onSelectGroup?(grp)
                                    } label: {
                                        Text(grp.name)
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(isCurrent ? Color.white : KosFlowColors.textPrimary)
                                            .padding(.horizontal, 14)
                                            .frame(height: 38)
                                            .background(
                                                Capsule()
                                                    .fill(isCurrent ? KosFlowColors.accentPrimary : KosFlowColors.bgInset)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    KosFlowFieldDivider()
                }

                KosFlowWalletChipSelector(
                    title: "Dompet Pentalang",
                    wallets: viewModel.wallets,
                    selectedWalletId: $selectedWalletId
                )

                KosFlowFieldDivider()

                VStack(alignment: .leading, spacing: 6) {
                    Text("Keterangan")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)

                    TextField("Mis. Listrik, Galon, WiFi Kos", text: $note)
                        .font(.system(size: 14))
                        .padding(12)
                        .background(KosFlowColors.bgInset)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                        )
                }
            }
            .kosFlowCard(radius: 20, padding: 16)

            // Foto Struk & Rincian Barang (Apple Vision On-Device OCR)
            receiptScannerAndItemsCard

            // Peserta Patungan card
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Peserta Patungan")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textPrimary)
                    Spacer()
                    if splitMethod == .equal {
                        Text("\(selectedMemberIds.count)/\(activeMembers.count) dipilih")
                            .font(.system(size: 12, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(KosFlowColors.textSecondary)
                    }
                }

                if activeMembers.isEmpty {
                    Text("Belum ada anggota aktif di grup ini.")
                        .font(.system(size: 13))
                        .foregroundStyle(KosFlowColors.textSecondary)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(activeMembers.enumerated()), id: \.element.id) { index, member in
                            if splitMethod == .equal {
                                let isSelected = selectedMemberIds.contains(member.memberId)
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    toggleMember(member.memberId)
                                } label: {
                                    HStack(spacing: 12) {
                                        KosFlowAvatarBadge(
                                            name: member.displayName,
                                            avatarUrl: member.avatarUrl,
                                            size: 34
                                        )

                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(member.displayName)
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundStyle(KosFlowColors.textPrimary)
                                            if isSelected || (itemizedSharesByMember[member.memberId] ?? 0) > 0 {
                                                let memberShare = itemizedSharesByMember[member.memberId] ?? equalBaseShareIdr
                                                if memberShare > 0 {
                                                    Text(RupiahFormatter.string(from: memberShare))
                                                        .font(.system(size: 12, weight: .medium))
                                                        .monospacedDigit()
                                                        .foregroundStyle(KosFlowColors.textSecondary)
                                                }
                                            }
                                        }

                                        Spacer()

                                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 22))
                                            .foregroundStyle(isSelected ? KosFlowColors.accentPrimary : KosFlowColors.textTertiary)
                                    }
                                    .padding(.vertical, 10)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            } else {
                                HStack(spacing: 12) {
                                    KosFlowAvatarBadge(
                                        name: member.displayName,
                                        avatarUrl: member.avatarUrl,
                                        size: 34
                                    )

                                    Text(member.displayName)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(KosFlowColors.textPrimary)
                                        .lineLimit(1)

                                    Spacer()

                                    HStack(spacing: 4) {
                                        Text("Rp")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(KosFlowColors.textSecondary)
                                        TextField(
                                            "0",
                                            text: Binding(
                                                get: { exactAmountTexts[member.memberId] ?? "" },
                                                set: { exactAmountTexts[member.memberId] = $0.filter(\.isNumber) }
                                            )
                                        )
                                        .keyboardType(.numberPad)
                                        .font(.system(size: 14, weight: .semibold))
                                        .monospacedDigit()
                                        .multilineTextAlignment(.trailing)
                                        .frame(width: 96)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(KosFlowColors.bgInset)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                                .padding(.vertical, 8)
                            }

                            if index < activeMembers.count - 1 {
                                KosFlowFieldDivider()
                            }
                        }
                    }
                }
            }
            .kosFlowCard(radius: 20, padding: 16)
        } footerAccessory: {
            VStack(spacing: 4) {
                HStack(spacing: 6) {
                    Text("Beban Pribadi: \(RupiahFormatter.string(from: previewPersonalShareIdr))")
                        .foregroundStyle(KosFlowColors.textPrimary)
                    Text("•")
                        .foregroundStyle(KosFlowColors.textTertiary)
                    Text("Piutang: \(RupiahFormatter.string(from: previewReceivableIdr))")
                        .foregroundStyle(KosFlowColors.semanticSuccess)
                }
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)

                if splitMethod == .exact && totalAmountIdr > 0 && exactAllocationsSumIdr != totalAmountIdr {
                    Text("Total alokasi: \(RupiahFormatter.string(from: exactAllocationsSumIdr)) / \(RupiahFormatter.string(from: totalAmountIdr))")
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(KosFlowColors.semanticWarning)
                } else if hasAssignedExceedingTotal {
                    Text("Total item khusus (\(RupiahFormatter.string(from: assignedItemsSumIdr))) melebihi total tagihan.")
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(KosFlowColors.semanticDanger)
                } else if splitMethod == .equal && draftItems.contains(where: { $0.assignedMemberId != nil }) {
                    Text("Item khusus dihitung langsung ke peserta terkait • Sisa pool dibagi rata.")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(KosFlowColors.bgInset)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                    )
            )
        }
        .onAppear {
            if selectedWalletId.isEmpty {
                selectedWalletId = viewModel.wallets.first(where: { $0.isDefault })?.id
                    ?? viewModel.wallets.first?.id
                    ?? ""
            }
            if selectedMemberIds.isEmpty {
                selectedMemberIds = Set(activeMembers.map(\.memberId))
            }
        }
        .onChange(of: viewModel.group.id) { _, _ in
            selectedMemberIds = Set(activeMembers.map(\.memberId))
            exactAmountTexts = [:]
            for idx in draftItems.indices {
                draftItems[idx].assignedMemberId = nil
            }
        }
        .onChange(of: selectedReceiptPhoto) { _, newPhoto in
            guard let newPhoto else { return }
            Task { await handlePickedReceipt(newPhoto) }
        }
    }

    // MARK: - Foto Struk & Rincian Barang

    private var receiptScannerAndItemsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Foto Struk & Rincian Barang")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textPrimary)
                    Text("Scan struk otomatis atau tandai item khusus per peserta.")
                        .font(.system(size: 12))
                        .foregroundStyle(KosFlowColors.textSecondary)
                }
                Spacer()
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    draftItems.append(
                        ScannedReceiptItem(name: "", quantity: 1, unitPriceIdr: 0, subtotalIdr: 0)
                    )
                } label: {
                    Text("+ Item")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(KosFlowColors.accentPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(KosFlowColors.accentPrimary.opacity(0.12)))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 10) {
                PhotosPicker(selection: $selectedReceiptPhoto, matching: .images) {
                    HStack(spacing: 8) {
                        if isScanningReceipt {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "doc.text.viewfinder")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        Text(receiptUIImage == nil ? "Foto / Pilih Struk" : "Ganti Foto Struk")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(KosFlowColors.accentPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(KosFlowColors.accentPrimary.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                if let uiImage = receiptUIImage {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 44, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                        )
                }
            }

            if let receiptScanStatus {
                Text(receiptScanStatus)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(KosFlowColors.textSecondary)
            }

            if !draftItems.isEmpty {
                VStack(spacing: 10) {
                    ForEach($draftItems) { $item in
                        itemDraftRow(item: $item)
                    }
                }
                .padding(.top, 2)
            }
        }
        .kosFlowCard(radius: 20, padding: 16)
    }

    private func itemDraftRow(item: Binding<ScannedReceiptItem>) -> some View {
        let assignedName = item.wrappedValue.assignedMemberId.flatMap { memberId in
            activeMembers.first(where: { $0.memberId == memberId })?.displayName
        }

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TextField("Nama item", text: item.name)
                    .font(.system(size: 14, weight: .medium))

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    draftItems.removeAll { $0.id == item.wrappedValue.id }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(KosFlowColors.textTertiary)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Text("Qty")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)
                    TextField(
                        "1",
                        text: Binding(
                            get: { String(item.wrappedValue.quantity) },
                            set: { newVal in
                                let q = max(1, Int(newVal.filter(\.isNumber)) ?? 1)
                                item.wrappedValue.quantity = q
                            }
                        )
                    )
                    .keyboardType(.numberPad)
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .frame(width: 28)
                    .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(KosFlowColors.bgCard))

                HStack(spacing: 4) {
                    Text("Rp")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textSecondary)
                    TextField(
                        "0",
                        text: Binding(
                            get: { item.wrappedValue.subtotalIdr > 0 ? String(item.wrappedValue.subtotalIdr) : "" },
                            set: { newVal in
                                let val = Int64(newVal.filter(\.isNumber)) ?? 0
                                item.wrappedValue.subtotalIdr = val
                                let qty = max(1, item.wrappedValue.quantity)
                                item.wrappedValue.unitPriceIdr = val / Int64(qty)
                            }
                        )
                    )
                    .keyboardType(.numberPad)
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .frame(width: 82)
                    .multilineTextAlignment(.trailing)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(KosFlowColors.bgCard))

                Spacer(minLength: 4)

                Menu {
                    Button {
                        item.wrappedValue.assignedMemberId = nil
                    } label: {
                        Label(
                            "Patungan Bersama",
                            systemImage: item.wrappedValue.assignedMemberId == nil ? "checkmark" : "person.2"
                        )
                    }

                    Divider()

                    ForEach(activeMembers) { member in
                        Button {
                            item.wrappedValue.assignedMemberId = member.memberId
                        } label: {
                            Label(
                                "Khusus: \(member.displayName)",
                                systemImage: item.wrappedValue.assignedMemberId == member.memberId ? "checkmark" : "person"
                            )
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(assignedName.map { "Khusus: \($0)" } ?? "Patungan")
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(assignedName != nil ? KosFlowColors.semanticWarning : KosFlowColors.accentPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        Capsule()
                            .fill((assignedName != nil ? KosFlowColors.semanticWarning : KosFlowColors.accentPrimary).opacity(0.14))
                    )
                }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(KosFlowColors.bgInset))
    }

    private func handlePickedReceipt(_ photoItem: PhotosPickerItem) async {
        isScanningReceipt = true
        receiptScanStatus = "Memindai rincian struk di perangkat..."
        defer { isScanningReceipt = false }

        do {
            guard let data = try await photoItem.loadTransferable(type: Data.self) else {
                receiptScanStatus = "Gagal memuat gambar struk."
                return
            }
            if let image = UIImage(data: data) {
                receiptUIImage = image
            }
            let scanResult = try await ReceiptItemScanner.scan(imageData: data)
            if !scanResult.items.isEmpty {
                draftItems = scanResult.items
                if (Int64(totalAmountText) ?? 0) == 0, scanResult.detectedTotalIdr > 0 {
                    totalAmountText = String(scanResult.detectedTotalIdr)
                }
                receiptScanStatus = "Terdeteksi \(scanResult.items.count) item. Tap 'Patungan' untuk menandai item khusus."
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } else {
                if (Int64(totalAmountText) ?? 0) == 0, scanResult.detectedTotalIdr > 0 {
                    totalAmountText = String(scanResult.detectedTotalIdr)
                }
                receiptScanStatus = "Baris item tidak terbaca otomatis. Anda dapat menambah item secara manual."
            }
        } catch {
            receiptScanStatus = error.localizedDescription
        }
    }

    private func toggleMember(_ memberId: String) {
        if selectedMemberIds.contains(memberId) {
            selectedMemberIds.remove(memberId)
        } else {
            selectedMemberIds.insert(memberId)
        }
    }

    private func save() async {
        guard let totalAmountIdr = Int64(totalAmountText), totalAmountIdr > 0 else { return }

        let allocations: [ExactAllocationRequest] = activeMembers.compactMap { member in
            guard let text = exactAmountTexts[member.memberId],
                  let value = Int64(text),
                  value > 0
            else { return nil }
            return ExactAllocationRequest(memberId: member.memberId, amountIdr: value)
        }

        let validItems: [TransactionItemInputRequest] = draftItems.compactMap { item in
            let cleanName = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanName.isEmpty, item.subtotalIdr > 0 else { return nil }
            let qty = max(1, item.quantity)
            let unitPrice = item.unitPriceIdr > 0 ? item.unitPriceIdr : (item.subtotalIdr / Int64(qty))
            return TransactionItemInputRequest(
                name: cleanName,
                quantity: qty,
                unitPriceIdr: unitPrice,
                subtotalIdr: item.subtotalIdr,
                assignedMemberId: item.assignedMemberId
            )
        }

        isSaving = true
        var uploadedReceiptURL: String? = nil
        if let receiptUIImage {
            if case .uploaded(_, let publicUrl) = await ImageUploadService.shared.uploadReceiptImage(receiptUIImage) {
                uploadedReceiptURL = publicUrl
            }
        }

        let ok = await viewModel.createGroupSplitExpense(
            walletId: selectedWalletId,
            totalAmountIdr: totalAmountIdr,
            note: note,
            receiptUrl: uploadedReceiptURL,
            splitMethod: splitMethod,
            participantMemberIds: Array(selectedMemberIds),
            exactAllocations: allocations,
            items: validItems.isEmpty ? nil : validItems
        )
        isSaving = false
        if ok {
            feedbackCenter.showSuccess(
                title: "Patungan Tercatat",
                message: "Tagihan patungan sebesar \(RupiahFormatter.string(from: totalAmountIdr)) telah dibagikan ke \(selectedMemberIds.count) peserta."
            )
            dismiss()
        }
    }
}

struct AddGuestMemberSheet: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: GroupDetailViewModel
    @State private var displayName = ""
    @State private var isSaving = false

    private var trimmedName: String {
        displayName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: "Tambah Guest",
            onClose: { dismiss() },
            errorMessage: viewModel.errorMessage,
            primaryTitle: "Tambah Anggota",
            primaryStyle: .dark,
            isPrimaryLoading: isSaving,
            isPrimaryDisabled: trimmedName.isEmpty,
            onPrimaryTap: {
                Task {
                    isSaving = true
                    let ok = await viewModel.addGuestMember(displayName: trimmedName)
                    isSaving = false
                    if ok {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        dismiss()
                    }
                }
            }
        ) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Nama Anggota Guest")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(KosFlowColors.textSecondary)

                TextField("Mis. Budi Kamar 4", text: $displayName)
                    .font(.system(size: 15))
                    .padding(14)
                    .background(KosFlowColors.bgInset)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                    )

                Text("Anggota guest ikut terhitung di pembagian tagihan tanpa perlu membuat akun terlebih dahulu.")
                    .font(.system(size: 12))
                    .foregroundStyle(KosFlowColors.textSecondary)
            }
            .kosFlowCard(radius: 20, padding: 18)
        }
    }
}
