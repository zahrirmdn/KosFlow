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
    @State private var showInviteQRSheet = false
    @State private var showManageMembersSheet = false
    @State private var showLeaveAlert = false
    @State private var showDeleteGroupAlert = false
    @State private var showDeleteGroupFinalConfirm = false
    @State private var isDeletingGroup = false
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

    private var myMemberBalance: MemberBalanceDTO? {
        activeMembers.first(where: { $0.userId == session.userId })
    }

    private var myMemberId: String? {
        myMemberBalance?.memberId
    }

    private var isCurrentUserAdmin: Bool {
        guard let uid = session.userId else { return false }
        if uid == group.createdByUserId { return true }
        return viewModel.managedMembers.first(where: { $0.userId == uid && $0.isActive })?.role == .admin
    }

    private var totalGroupSplitIdr: Int64 {
        viewModel.groupTransactions.reduce(0) { $0 + $1.totalAmountIdr }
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
                groupHeaderBlock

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
                    KosFlowSkeletonCard(height: 170)
                    KosFlowSkeletonCard(height: 96)
                    KosFlowSkeletonCard(height: 150)
                } else {
                    myPositionHeroCard
                    quickActionsRow
                    debtSimplificationCard
                    richStatusHistorySection
                    memberBalancesCard
                    whatsappCompactShareRow
                }
            }
            .padding(.horizontal, KosFlowMetrics.screenPadding)
            .padding(.top, 8)
            .padding(.bottom, KosFlowMetrics.dockBottomClearance)
        }
        .background(KosFlowColors.bgCanvas.ignoresSafeArea())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(KosFlowColors.bgCanvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    ShareLink(
                        item: viewModel.buildShareSummaryText(paymentAccountInfo: paymentAccountInfo),
                        subject: Text("Tagihan Patungan \(group.name)")
                    ) {
                        Label("Bagikan Tagihan ke WhatsApp", systemImage: "square.and.arrow.up")
                    }

                    Button {
                        copyInviteCode()
                    } label: {
                        Label("Salin Kode Undangan", systemImage: "doc.on.doc")
                    }

                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        showInviteQRSheet = true
                    } label: {
                        Label("Tampilkan QR Undangan", systemImage: "qrcode")
                    }

                    if isCurrentUserAdmin {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            showManageMembersSheet = true
                        } label: {
                            Label("Kelola Anggota", systemImage: "person.2.badge.gearshape")
                        }
                    }

                    Divider()

                    Button(role: .destructive) {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        showLeaveAlert = true
                    } label: {
                        Label("Keluar dari Grup", systemImage: "rectangle.portrait.and.arrow.right")
                    }

                    if isCurrentUserAdmin {
                        Button(role: .destructive) {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            showDeleteGroupAlert = true
                        } label: {
                            Label("Hapus Grup", systemImage: "trash")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textPrimary)
                }
                .accessibilityLabel("Menu grup")
            }
        }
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
        .sheet(isPresented: $showInviteQRSheet) {
            GroupInviteQRSheet(group: group)
        }
        .sheet(isPresented: $showManageMembersSheet) {
            ManageGroupMembersSheet(
                viewModel: viewModel,
                currentUserId: session.userId,
                createdByUserId: group.createdByUserId,
                isBalanceHidden: isBalanceHidden
            )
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
        .alert("Hapus Grup?", isPresented: $showDeleteGroupAlert) {
            Button("Batal", role: .cancel) {}
            Button("Lanjutkan", role: .destructive) {
                showDeleteGroupFinalConfirm = true
            }
        } message: {
            Text("Hapus grup \(group.name)? Grup akan dihapus permanen untuk semua anggota. Hanya tersedia jika semua saldo sudah Rp0.")
        }
        .alert("Konfirmasi Akhir Hapus Grup", isPresented: $showDeleteGroupFinalConfirm) {
            Button("Batal", role: .cancel) {}
            Button("Ya, Hapus Grup", role: .destructive) {
                Task {
                    isDeletingGroup = true
                    let deleted = await viewModel.deleteGroup()
                    isDeletingGroup = false
                    if deleted {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        onGroupLeft()
                        feedbackCenter.showSuccess(
                            title: "Grup Dihapus",
                            message: "Grup \(group.name) berhasil dihapus untuk semua anggota."
                        )
                        dismiss()
                    } else {
                        UINotificationFeedbackGenerator().notificationOccurred(.error)
                        feedbackCenter.showError(
                            title: "Tidak Dapat Menghapus Grup",
                            message: viewModel.errorMessage ?? "Pastikan seluruh saldo anggota sudah Rp0."
                        )
                    }
                }
            }
        } message: {
            Text("Tindakan ini tidak dapat dibatalkan. Catatan transaksi pribadi pada dompet tiap anggota tetap aman tersimpan.")
        }
    }

    // MARK: - Editorial Header & Invite Pill

    private var groupHeaderBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(group.name)
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(KosFlowColors.textPrimary)
                .lineLimit(2)

            if let desc = group.description, !desc.isEmpty {
                Text(desc)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)
                    .lineLimit(2)
            }

            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textSecondary)
                    Text("\(activeMembers.count) anggota aktif")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)
                }

                Button {
                    copyInviteCode()
                } label: {
                    HStack(spacing: 5) {
                        Text(copiedInvite ? "Tersalin" : "Kode: \(group.inviteCode)")
                            .font(.system(size: 12, weight: .semibold, design: copiedInvite ? .default : .monospaced))
                        Image(systemName: copiedInvite ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(copiedInvite ? KosFlowColors.semanticSuccess : KosFlowColors.accentPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        Capsule()
                            .fill((copiedInvite ? KosFlowColors.semanticSuccess : KosFlowColors.accentPrimary).opacity(0.12))
                    )
                }
                .buttonStyle(.plain)

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showInviteQRSheet = true
                } label: {
                    Image(systemName: "qrcode")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textPrimary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            Capsule()
                                .fill(KosFlowColors.bgCard)
                                .overlay(Capsule().stroke(KosFlowColors.borderSubtle, lineWidth: 1))
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Tampilkan QR undangan")
            }
        }
    }

    private func copyInviteCode() {
        UIPasteboard.general.string = group.inviteCode
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.easeInOut(duration: 0.2)) {
            copiedInvite = true
        }
        Task {
            try? await Task.sleep(for: .seconds(2))
            copiedInvite = false
        }
    }

    // MARK: - My Position Hero Card

    private var myPositionHeroCard: some View {
        let netBalance = myMemberBalance?.netBalanceIdr ?? 0
        let statusTitle: String
        let statusTint: Color
        let amountText: String
        let amountTint: Color

        if netBalance > 0 {
            statusTitle = "Piutang"
            statusTint = KosFlowColors.accentPrimary
            amountText = RupiahFormatter.signedString(from: netBalance, isPositive: true, hidden: isBalanceHidden)
            amountTint = KosFlowColors.accentPrimary
        } else if netBalance < 0 {
            statusTitle = "Punya Utang"
            statusTint = KosFlowColors.semanticWarning
            amountText = RupiahFormatter.signedString(from: -netBalance, isPositive: false, hidden: isBalanceHidden)
            amountTint = KosFlowColors.semanticDanger
        } else {
            statusTitle = "Semua Lunas"
            statusTint = KosFlowColors.semanticSuccess
            amountText = RupiahFormatter.string(from: 0, hidden: isBalanceHidden)
            amountTint = KosFlowColors.textPrimary
        }

        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 8) {
                Text("Posisi Kamu di Grup")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(KosFlowColors.textSecondary)

                Spacer()

                Text(statusTitle)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(statusTint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(statusTint.opacity(0.12)))
            }

            Text(amountText)
                .font(.system(size: 28, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(amountTint)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Total Patungan Grup")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)
                        .lineLimit(1)
                    Text(RupiahFormatter.string(from: totalGroupSplitIdr))
                        .font(.system(size: 15, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(KosFlowColors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(KosFlowColors.bgInset)
                )

                VStack(alignment: .leading, spacing: 3) {
                    Text("Anggota Aktif")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)
                        .lineLimit(1)
                    Text("\(activeMembers.count) anggota")
                        .font(.system(size: 15, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(KosFlowColors.textPrimary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(KosFlowColors.bgInset)
                )
            }
        }
        .kosFlowCard(radius: 26, padding: 20)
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

    @ViewBuilder
    private var debtSimplificationCard: some View {
        let debts = viewModel.balances?.simplifiedDebts ?? []

        if debts.isEmpty {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(KosFlowColors.accentPrimary)
                Text("Semua saldo anggota sudah lunas")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)
                Spacer()
            }
            .kosFlowCard(radius: 20, padding: 14)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ringkasan Transfer")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textPrimary)
                    Text("Saran transfer paling ringkas antar anggota")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(KosFlowColors.textSecondary)
                }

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
                                Text(RupiahFormatter.string(from: debt.amountIdr))
                                    .font(.system(size: 15, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(KosFlowColors.semanticWarning)

                                if debt.fromMemberId == myMemberId {
                                    Button("Bayar") {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        prefilledSettlementDebt = debt
                                    }
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(Color.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(KosFlowColors.accentPrimary))
                                }
                            }
                        }
                        .padding(12)
                        .background(KosFlowColors.bgInset)
                        .clipShape(RoundedRectangle(cornerRadius: KosFlowMetrics.insetRadius, style: .continuous))
                    }
                }
            }
            .kosFlowCard(radius: KosFlowMetrics.cardRadius, padding: 18)
        }
    }

    // MARK: - Rich Status Cards (Patungan & Pelunasan)

    private func splitSubtitle(for tx: TransactionDTO) -> String {
        let detail = viewModel.transactionDetailsById[tx.id]
        let payerName = detail?.payer.displayName
            ?? activeMembers.first(where: { $0.userId == tx.userId })?.displayName
            ?? "Anggota"
        let participantCount = detail?.splits.count ?? max(1, activeMembers.count)
        return "Ditalangi \(payerName) • \(participantCount) peserta"
    }

    private func splitKindLabel(for tx: TransactionDTO) -> String {
        guard let detail = viewModel.transactionDetailsById[tx.id] else {
            return "Bagi Rata"
        }
        if detail.items.contains(where: { $0.assignedMemberId != nil }) {
            return "Item Khusus"
        }
        let amounts = detail.splits.map(\.owedAmountIdr)
        if let minVal = amounts.min(), let maxVal = amounts.max(), maxVal - minVal <= 2 {
            return "Bagi Rata"
        }
        return "Nominal Kustom"
    }

    private func myShareAmount(for tx: TransactionDTO) -> Int64 {
        if let detail = viewModel.transactionDetailsById[tx.id],
           let myId = myMemberId,
           let mySplit = detail.splits.first(where: { $0.debtorMemberId == myId }) {
            return mySplit.owedAmountIdr
        }
        return tx.userId == session.userId ? tx.personalShareIdr : 0
    }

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
                    ForEach(pendingSettlements) { item in
                        settlementRichCard(item)
                    }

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
                                subtitle: splitSubtitle(for: tx),
                                amountText: RupiahFormatter.string(from: tx.totalAmountIdr),
                                dateText: KosFlowDateHelper.shortDate(from: tx.occurredAt),
                                footerLeftText: splitKindLabel(for: tx)
                            ) {
                                Text("Porsi Kamu: \(RupiahFormatter.string(from: myShareAmount(for: tx)))")
                                    .font(.system(size: 11, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(KosFlowColors.accentPrimary)
                            }
                        }
                        .buttonStyle(.plain)
                    }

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
            amountText: RupiahFormatter.string(from: item.settlement.amountIdr),
            dateText: KosFlowDateHelper.shortDate(from: item.settlement.createdAt),
            footerLeftText: "Pelunasan"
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

    // MARK: - Member Balances Card

    private var memberBalancesCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Saldo Anggota (\(activeMembers.count))")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)

                Spacer()

                if isCurrentUserAdmin {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        showManageMembersSheet = true
                    } label: {
                        Text("Kelola")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(KosFlowColors.accentPrimary)
                    }
                    .buttonStyle(.plain)
                }
            }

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
                                size: 38
                            )

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(member.displayName)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(KosFlowColors.textPrimary)
                                        .lineLimit(1)

                                    if member.userId == group.createdByUserId {
                                        Text("Admin")
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(KosFlowColors.accentPrimary)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(KosFlowColors.accentPrimary.opacity(0.12))
                                            .clipShape(Capsule())
                                    } else if member.isGuest {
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

                            Text(formattedSignedBalance(member.netBalanceIdr))
                                .font(.system(size: 14, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(balanceColor(member.netBalanceIdr))
                        }

                        if index < activeMembers.count - 1 {
                            Rectangle()
                                .fill(KosFlowColors.borderSubtle)
                                .frame(height: 1)
                                .padding(.leading, 50)
                        }
                    }
                }
            }
        }
        .kosFlowCard(radius: KosFlowMetrics.cardRadius, padding: 18)
    }

    // MARK: - Compact 1-Row WhatsApp Share Card

    private var whatsappCompactShareRow: some View {
        ShareLink(
            item: viewModel.buildShareSummaryText(paymentAccountInfo: paymentAccountInfo),
            subject: Text("Tagihan Patungan \(group.name)")
        ) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(KosFlowColors.accentPrimary.opacity(0.12))
                        .frame(width: 38, height: 38)
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(KosFlowColors.accentPrimary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Bagikan Tagihan ke WhatsApp")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textPrimary)
                        .lineLimit(1)
                    Text("Kirim ringkasan saldo & transfer grup")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(KosFlowColors.textSecondary)
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textTertiary)
            }
            .kosFlowCard(radius: 18, padding: 14)
        }
        .buttonStyle(.plain)
    }

    private func balanceLabel(_ amount: Int64) -> String {
        if amount > 0 { return "Piutang" }
        if amount < 0 { return "Utang" }
        return "Lunas"
    }

    private func formattedSignedBalance(_ amount: Int64) -> String {
        if amount > 0 {
            return RupiahFormatter.signedString(from: amount, isPositive: true)
        }
        if amount < 0 {
            return RupiahFormatter.signedString(from: -amount, isPositive: false)
        }
        return RupiahFormatter.string(from: 0)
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
    var editingDetail: TransactionDetailResponse? = nil
    var onUpdated: (() -> Void)? = nil

    @State private var selectedWalletId: String = ""
    @State private var totalAmountText: String = ""
    @State private var note: String = ""
    @State private var occurredAt: Date = Date()
    @State private var splitMethod: SplitMethod = .equal
    @State private var selectedMemberIds: Set<String> = []
    @State private var exactAmountTexts: [String: String] = [:]
    @State private var selectedReceiptPhoto: PhotosPickerItem?
    @State private var receiptUIImage: UIImage?
    @State private var existingReceiptUrl: String?
    @State private var isScanningReceipt = false
    @State private var receiptScanStatus: String?
    @State private var draftItems: [ScannedReceiptItem] = []
    @State private var isSaving = false
    @State private var didApplyInitialState = false

    private var isEditing: Bool { editingDetail != nil }

    init(
        viewModel: GroupDetailViewModel,
        currentUserId: String? = nil,
        availableGroups: [GroupDTO] = [],
        selectedGroupId: Binding<String> = .constant(""),
        onSelectGroup: ((GroupDTO) -> Void)? = nil,
        editingDetail: TransactionDetailResponse? = nil,
        onUpdated: (() -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.currentUserId = currentUserId
        self.availableGroups = availableGroups
        self._selectedGroupId = selectedGroupId
        self.onSelectGroup = onSelectGroup
        self.editingDetail = editingDetail
        self.onUpdated = onUpdated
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

    private var itemsSubtotalIdr: Int64 {
        draftItems.reduce(Int64(0)) { $0 + max(0, $1.subtotalIdr) }
    }

    private var itemizedSharesByMember: [String: Int64] {
        guard splitMethod == .equal, totalAmountIdr > 0, !selectedMemberIds.isEmpty else {
            return [:]
        }

        let orderedSelected = activeMembers.map(\.memberId).filter { selectedMemberIds.contains($0) }
        guard !orderedSelected.isEmpty else { return [:] }

        let receiverId = (payerMemberId.flatMap { selectedMemberIds.contains($0) ? $0 : nil })
            ?? orderedSelected.first!

        let validItems = draftItems.filter { $0.subtotalIdr > 0 }
        let hasAssignedItem = validItems.contains { $0.assignedMemberId != nil }

        if validItems.isEmpty || !hasAssignedItem {
            let count = Int64(orderedSelected.count)
            let base = totalAmountIdr / count
            let rem = totalAmountIdr - base * count
            var map: [String: Int64] = [:]
            for memberId in orderedSelected {
                map[memberId] = (memberId == receiverId ? base + rem : base)
            }
            return map
        }

        var grossMap: [String: Int64] = [:]
        for memberId in orderedSelected {
            grossMap[memberId] = 0
        }

        var sharedGrossPool: Int64 = 0
        for item in validItems {
            if let assignee = item.assignedMemberId {
                grossMap[assignee, default: 0] += item.subtotalIdr
            } else {
                sharedGrossPool += item.subtotalIdr
            }
        }

        if sharedGrossPool > 0 {
            let count = Int64(orderedSelected.count)
            let base = sharedGrossPool / count
            let rem = sharedGrossPool - base * count
            for memberId in orderedSelected {
                grossMap[memberId, default: 0] += (memberId == receiverId ? base + rem : base)
            }
        }

        let grossTotal = grossMap.values.reduce(Int64(0), +)
        guard grossTotal > 0 else { return [:] }

        if grossTotal == totalAmountIdr {
            return grossMap
        }

        var finalMap: [String: Int64] = [:]
        var allocatedSum: Int64 = 0
        for (memberId, grossShare) in grossMap {
            let scaled = grossShare > 0
                ? scaledIntegerShare(gross: grossShare, total: totalAmountIdr, grossTotal: grossTotal)
                : 0
            finalMap[memberId] = scaled
            allocatedSum += scaled
        }

        let roundingRemainder = totalAmountIdr - allocatedSum
        if roundingRemainder != 0 {
            let remReceiver = (payerMemberId.flatMap { finalMap[$0] != nil ? $0 : nil }) ?? receiverId
            finalMap[remReceiver, default: 0] += roundingRemainder
        }
        return finalMap
    }

    private func scaledIntegerShare(gross: Int64, total: Int64, grossTotal: Int64) -> Int64 {
        let (high, low) = gross.multipliedFullWidth(by: total)
        if high == 0 {
            return Int64(low / UInt64(grossTotal))
        }
        let d = (Decimal(gross) * Decimal(total)) / Decimal(grossTotal)
        var rounded = Decimal()
        var mutable = d
        NSDecimalRound(&rounded, &mutable, 0, .down)
        return NSDecimalNumber(decimal: rounded).int64Value
    }

    private var equalBaseShareIdr: Int64 {
        let count = Int64(selectedMemberIds.count)
        guard count > 0, totalAmountIdr > 0 else { return 0 }
        return totalAmountIdr / count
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
            return (totalAmountIdr / count) + (totalAmountIdr % count)
        case .exact:
            guard let payerMemberId else { return 0 }
            return max(0, Int64(exactAmountTexts[payerMemberId] ?? "") ?? 0)
        }
    }

    private var previewReceivableIdr: Int64 {
        max(0, totalAmountIdr - previewPersonalShareIdr)
    }

    private var isFormValid: Bool {
        guard totalAmountIdr > 0, !selectedWalletId.isEmpty else { return false }
        if splitMethod == .equal {
            return !selectedMemberIds.isEmpty
        }
        return exactAllocationsSumIdr > 0
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: isEditing ? "Edit Patungan" : "Catat Patungan",
            onClose: { dismiss() },
            errorMessage: viewModel.errorMessage,
            primaryTitle: isEditing ? "Simpan Perubahan" : "Simpan Patungan",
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

                HStack(spacing: 12) {
                    Text("Tanggal Transaksi")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)

                    Spacer()

                    DatePicker(
                        "Tanggal Transaksi",
                        selection: $occurredAt,
                        displayedComponents: [.date]
                    )
                    .labelsHidden()
                    .environment(\.locale, Locale(identifier: "id_ID"))
                }

                KosFlowFieldDivider()

                VStack(alignment: .leading, spacing: 6) {
                    Text("Keterangan")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)

                    TextField("Tambahkan catatan (opsional)", text: $note)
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
                } else if splitMethod == .equal && draftItems.contains(where: { $0.assignedMemberId != nil }) {
                    Text(
                        itemsSubtotalIdr != totalAmountIdr && totalAmountIdr > 0
                            ? "Item khusus dibebankan ke peserta terkait dan disesuaikan proporsional ke total bayar."
                            : "Item khusus dihitung langsung ke peserta terkait • Sisa pool dibagi rata."
                    )
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(KosFlowColors.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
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
            applyInitialStateIfNeeded()
        }
        .onChange(of: viewModel.group.id) { _, _ in
            guard !isEditing else { return }
            selectedMemberIds = Set(activeMembers.map(\.memberId))
            exactAmountTexts = [:]
            for idx in draftItems.indices {
                draftItems[idx].assignedMemberId = nil
            }
        }
        .onChange(of: selectedReceiptPhoto) { _, newPhoto in
            guard let newPhoto else { return }
            BiometricLockManager.shared.suppressNextBackgroundLock()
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

            if let receiptScanStatus, draftItems.isEmpty || isScanningReceipt {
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

                KosFlowReceiptSummaryBlock(
                    itemsSubtotalIdr: itemsSubtotalIdr,
                    finalTotalIdr: totalAmountIdr
                )
                .padding(.top, 4)
            }
        }
        .kosFlowCard(radius: 20, padding: 16)
    }

    private func itemDraftRow(item: Binding<ScannedReceiptItem>) -> some View {
        let assignedName = item.wrappedValue.assignedMemberId.flatMap { memberId in
            activeMembers.first(where: { $0.memberId == memberId })?.displayName
        }

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                TextField("Nama item", text: item.name)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    draftItems.removeAll { $0.id == item.wrappedValue.id }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(KosFlowColors.textSecondary)
                        .frame(width: 26, height: 26)
                        .background(
                            Circle()
                                .fill(KosFlowColors.bgCard)
                                .overlay(Circle().stroke(KosFlowColors.borderSubtle, lineWidth: 1))
                        )
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Hapus barang")
            }

            HStack(spacing: 8) {
                HStack(spacing: 2) {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        let nextQty = max(1, item.wrappedValue.quantity - 1)
                        item.wrappedValue.quantity = nextQty
                        item.wrappedValue.unitPriceIdr = item.wrappedValue.subtotalIdr / Int64(nextQty)
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(
                                item.wrappedValue.quantity > 1 ? KosFlowColors.textPrimary : KosFlowColors.textTertiary
                            )
                            .frame(width: 24, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(item.wrappedValue.quantity <= 1)

                    Text("\(item.wrappedValue.quantity)x")
                        .font(.system(size: 13, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(KosFlowColors.textPrimary)
                        .frame(minWidth: 24)

                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        let nextQty = min(99, item.wrappedValue.quantity + 1)
                        item.wrappedValue.quantity = nextQty
                        item.wrappedValue.unitPriceIdr = item.wrappedValue.subtotalIdr / Int64(nextQty)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(KosFlowColors.textPrimary)
                            .frame(width: 24, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 4)
                .frame(height: 34)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(KosFlowColors.bgCard)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                        )
                )

                HStack(spacing: 4) {
                    Text("Rp")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textSecondary)
                    TextField(
                        "0",
                        text: Binding(
                            get: {
                                item.wrappedValue.subtotalIdr > 0
                                    ? RupiahFormatter.decimalString(from: item.wrappedValue.subtotalIdr)
                                    : ""
                            },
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
                    .foregroundStyle(KosFlowColors.textPrimary)
                    .frame(minWidth: 66, maxWidth: 88)
                    .multilineTextAlignment(.trailing)
                }
                .padding(.horizontal, 10)
                .frame(height: 34)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(KosFlowColors.bgCard)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                        )
                )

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
                    HStack(spacing: 5) {
                        Image(systemName: assignedName != nil ? "person.fill" : "person.2.fill")
                            .font(.system(size: 10, weight: .semibold))
                        Text(assignedName.map { "Khusus: \($0)" } ?? "Patungan")
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(assignedName != nil ? KosFlowColors.semanticWarning : KosFlowColors.accentPrimary)
                    .padding(.horizontal, 10)
                    .frame(height: 32)
                    .background(
                        Capsule()
                            .fill((assignedName != nil ? KosFlowColors.semanticWarning : KosFlowColors.accentPrimary).opacity(0.14))
                    )
                }
            }
        }
        .padding(.horizontal, 12)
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

    private func handlePickedReceipt(_ photoItem: PhotosPickerItem) async {
        isScanningReceipt = true
        receiptScanStatus = "Memindai rincian struk..."
        defer { isScanningReceipt = false }

        do {
            guard let data = try await photoItem.loadTransferable(type: Data.self),
                  let image = UIImage(data: data)
            else {
                receiptScanStatus = "Gagal memuat gambar struk."
                return
            }
            receiptUIImage = image
            if !isEditing {
                note = ""
            }

            let scanResult = try await ReceiptScanService.shared.scanReceiptItems(
                image: image,
                rawData: data
            )
            if let detectedDate = scanResult.detectedDate {
                occurredAt = detectedDate
            }

            if scanResult.detectedTotalIdr > 0 {
                totalAmountText = String(scanResult.detectedTotalIdr)
            }

            if !scanResult.items.isEmpty {
                draftItems = scanResult.items
                receiptScanStatus = nil
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } else {
                draftItems = []
                receiptScanStatus = scanResult.detectedTotalIdr > 0
                    ? "Total akhir \(RupiahFormatter.string(from: scanResult.detectedTotalIdr)) terdeteksi. Tambah item manual jika perlu."
                    : "Baris item tidak terbaca otomatis. Anda dapat menambah item secara manual."
            }
        } catch {
            receiptScanStatus = error.localizedDescription
        }
    }

    private func applyInitialStateIfNeeded() {
        guard !didApplyInitialState else { return }
        didApplyInitialState = true

        if let detail = editingDetail {
            let tx = detail.transaction
            totalAmountText = String(tx.totalAmountIdr)
            selectedWalletId = tx.walletId
            note = tx.note ?? ""
            existingReceiptUrl = tx.receiptUrl
            if let parsedDate = parseISODate(tx.occurredAt) {
                occurredAt = parsedDate
            }

            draftItems = detail.items.map { item in
                ScannedReceiptItem(
                    name: item.name,
                    quantity: item.quantity,
                    unitPriceIdr: item.unitPriceIdr,
                    subtotalIdr: item.subtotalIdr,
                    assignedMemberId: item.assignedMemberId
                )
            }

            var participantSet = Set(detail.splits.map(\.debtorMemberId))
            if tx.personalShareIdr > 0, let payerId = detail.payer.memberId {
                participantSet.insert(payerId)
            }
            for item in detail.items {
                if let assignee = item.assignedMemberId {
                    participantSet.insert(assignee)
                }
            }
            if participantSet.isEmpty {
                participantSet = Set(activeMembers.map(\.memberId))
            }
            selectedMemberIds = participantSet

            var amountsByMember: [String: Int64] = [:]
            for split in detail.splits {
                amountsByMember[split.debtorMemberId] = split.owedAmountIdr
            }
            if let payerId = detail.payer.memberId, tx.personalShareIdr > 0 {
                amountsByMember[payerId] = tx.personalShareIdr
            }
            for (memberId, amt) in amountsByMember {
                exactAmountTexts[memberId] = String(amt)
            }

            // Detect whether original shares match equal/itemized mode; if not, open directly in .exact mode
            let hasItems = !detail.items.isEmpty
            let sharesMatchEqual: Bool
            if hasItems {
                let assignedSum = detail.items.compactMap { $0.assignedMemberId != nil ? $0.subtotalIdr : nil }.reduce(0, +)
                let sharedPool = max(0, tx.totalAmountIdr - assignedSum)
                let count = Int64(max(1, participantSet.count))
                let base = sharedPool / count
                let rem = sharedPool - base * count
                sharesMatchEqual = participantSet.allSatisfy { mId in
                    let assigned = detail.items.filter { $0.assignedMemberId == mId }.reduce(0) { $0 + $1.subtotalIdr }
                    let expected = assigned + base + (mId == detail.payer.memberId ? rem : 0)
                    let actual = amountsByMember[mId] ?? 0
                    return abs(expected - actual) <= 1
                }
            } else {
                let count = Int64(max(1, participantSet.count))
                let base = tx.totalAmountIdr / count
                let rem = tx.totalAmountIdr - base * count
                sharesMatchEqual = participantSet.allSatisfy { mId in
                    let expected = base + (mId == detail.payer.memberId ? rem : 0)
                    let actual = amountsByMember[mId] ?? 0
                    return abs(expected - actual) <= 1
                }
            }
            splitMethod = sharesMatchEqual ? .equal : .exact
            return
        }

        if selectedWalletId.isEmpty {
            selectedWalletId = viewModel.wallets.first(where: { $0.isDefault })?.id
                ?? viewModel.wallets.first?.id
                ?? ""
        }
        if selectedMemberIds.isEmpty {
            selectedMemberIds = Set(activeMembers.map(\.memberId))
        }
    }

    private func parseISODate(_ raw: String) -> Date? {
        let withFrac = ISO8601DateFormatter()
        withFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = withFrac.date(from: raw) { return d }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: raw)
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
        var uploadedReceiptURL: String? = existingReceiptUrl
        if let receiptUIImage {
            if case .uploaded(_, let publicUrl) = await ImageUploadService.shared.uploadReceiptImage(receiptUIImage) {
                uploadedReceiptURL = publicUrl
            }
        }

        let ok: Bool
        if let editing = editingDetail {
            ok = await viewModel.updateGroupSplitExpense(
                transactionId: editing.transaction.id,
                walletId: selectedWalletId,
                totalAmountIdr: totalAmountIdr,
                note: note,
                receiptUrl: uploadedReceiptURL,
                occurredAt: occurredAt,
                splitMethod: splitMethod,
                participantMemberIds: Array(selectedMemberIds),
                exactAllocations: allocations,
                items: validItems
            )
        } else {
            ok = await viewModel.createGroupSplitExpense(
                walletId: selectedWalletId,
                totalAmountIdr: totalAmountIdr,
                note: note,
                receiptUrl: uploadedReceiptURL,
                occurredAt: occurredAt,
                splitMethod: splitMethod,
                participantMemberIds: Array(selectedMemberIds),
                exactAllocations: allocations,
                items: validItems.isEmpty ? nil : validItems
            )
        }
        isSaving = false
        if ok {
            if isEditing {
                onUpdated?()
            } else {
                feedbackCenter.showSuccess(
                    title: "Patungan Tercatat",
                    message: "Tagihan patungan sebesar \(RupiahFormatter.string(from: totalAmountIdr)) telah dibagikan ke \(selectedMemberIds.count) peserta."
                )
            }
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

// MARK: - Manage Group Members Sheet (Admin Only)

struct ManageGroupMembersSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var feedbackCenter: KosFlowFeedbackCenter
    let viewModel: GroupDetailViewModel
    let currentUserId: String?
    let createdByUserId: String
    let isBalanceHidden: Bool

    @State private var isLoadingMembers = true
    @State private var sheetError: String?
    @State private var memberToRemove: GroupMemberManagementDTO?
    @State private var removingMemberId: String?

    private var pendingMembers: [GroupMemberManagementDTO] {
        viewModel.managedMembers.filter { $0.status == .pending }
    }

    private var activeMembers: [GroupMemberManagementDTO] {
        viewModel.managedMembers.filter { $0.status == .active }
    }

    private var inactiveMembers: [GroupMemberManagementDTO] {
        viewModel.managedMembers.filter { $0.status == .inactive }
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: "Kelola Anggota",
            onClose: { dismiss() },
            errorMessage: sheetError
        ) {
            if isLoadingMembers && viewModel.managedMembers.isEmpty {
                KosFlowSkeletonCard(height: 110)
                KosFlowSkeletonCard(height: 140)
            } else {
                if !pendingMembers.isEmpty {
                    memberSection(
                        title: "Menunggu Persetujuan (\(pendingMembers.count))",
                        members: pendingMembers,
                        emptyText: nil
                    )
                }

                memberSection(
                    title: "Anggota Aktif (\(activeMembers.count))",
                    members: activeMembers,
                    emptyText: "Belum ada anggota aktif."
                )

                if !inactiveMembers.isEmpty {
                    memberSection(
                        title: "Tidak Aktif / Keluar (\(inactiveMembers.count))",
                        members: inactiveMembers,
                        emptyText: nil
                    )
                }
            }
        }
        .task {
            isLoadingMembers = true
            sheetError = await viewModel.loadManagedMembers()
            isLoadingMembers = false
        }
        .alert(
            "Hapus \(memberToRemove?.displayName ?? "Anggota")?",
            isPresented: Binding(
                get: { memberToRemove != nil },
                set: { if !$0 { memberToRemove = nil } }
            )
        ) {
            Button("Batal", role: .cancel) {
                memberToRemove = nil
            }
            Button("Hapus", role: .destructive) {
                guard let target = memberToRemove else { return }
                memberToRemove = nil
                Task {
                    await performRemove(target)
                }
            }
        } message: {
            Text("Anggota hanya dapat dihapus jika saldo bersihnya tepat Rp0 dan tidak memiliki pelunasan pending.")
        }
    }

    @ViewBuilder
    private func memberSection(
        title: String,
        members: [GroupMemberManagementDTO],
        emptyText: String?
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(KosFlowColors.textSecondary)

            if members.isEmpty, let emptyText {
                Text(emptyText)
                    .font(.system(size: 13))
                    .foregroundStyle(KosFlowColors.textSecondary)
                    .padding(.vertical, 4)
            } else {
                VStack(spacing: 12) {
                    ForEach(Array(members.enumerated()), id: \.element.id) { index, member in
                        memberRow(member)

                        if index < members.count - 1 {
                            KosFlowFieldDivider()
                                .padding(.leading, 50)
                        }
                    }
                }
            }
        }
        .kosFlowCard(radius: 20, padding: 16)
    }

    private func memberRow(_ member: GroupMemberManagementDTO) -> some View {
        let isSelf = member.userId != nil && member.userId == currentUserId
        let isAdmin = member.role == .admin || member.userId == createdByUserId
        let isRemoving = removingMemberId == member.memberId

        return HStack(spacing: 12) {
            KosFlowAvatarBadge(
                name: member.displayName,
                avatarUrl: member.avatarUrl,
                size: 38
            )

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(member.displayName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textPrimary)
                        .lineLimit(1)

                    if isAdmin {
                        rolePill("Admin", tint: KosFlowColors.accentPrimary)
                    } else if member.isGuest {
                        rolePill("Guest", tint: KosFlowColors.textSecondary)
                    } else if member.status == .inactive {
                        rolePill("Nonaktif", tint: KosFlowColors.textSecondary)
                    } else if member.status == .pending {
                        rolePill("Pending", tint: KosFlowColors.semanticWarning)
                    }
                }

                Text(formattedBalance(member.netBalanceIdr))
                    .font(.system(size: 12, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(balanceTint(member.netBalanceIdr))
            }

            Spacer()

            if !isSelf {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    sheetError = nil
                    memberToRemove = member
                } label: {
                    Group {
                        if isRemoving {
                            ProgressView()
                                .tint(KosFlowColors.semanticDanger)
                        } else {
                            Image(systemName: "trash")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(KosFlowColors.semanticDanger)
                        }
                    }
                    .frame(width: 34, height: 34)
                    .background(KosFlowColors.semanticDanger.opacity(0.10))
                    .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(isRemoving)
                .accessibilityLabel("Hapus \(member.displayName)")
            }
        }
    }

    private func rolePill(_ title: String, tint: Color) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(tint.opacity(0.12))
            .clipShape(Capsule())
    }

    private func formattedBalance(_ netBalance: Int64) -> String {
        if netBalance > 0 {
            return "Piutang " + RupiahFormatter.signedString(from: netBalance, isPositive: true, hidden: isBalanceHidden)
        } else if netBalance < 0 {
            return "Utang " + RupiahFormatter.signedString(from: -netBalance, isPositive: false, hidden: isBalanceHidden)
        }
        return "Saldo " + RupiahFormatter.string(from: 0, hidden: isBalanceHidden)
    }

    private func balanceTint(_ netBalance: Int64) -> Color {
        if netBalance > 0 { return KosFlowColors.accentPrimary }
        if netBalance < 0 { return KosFlowColors.semanticDanger }
        return KosFlowColors.textSecondary
    }

    private func performRemove(_ member: GroupMemberManagementDTO) async {
        removingMemberId = member.memberId
        sheetError = nil
        let result = await viewModel.removeMember(memberId: member.memberId)
        removingMemberId = nil

        if result.removed {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            feedbackCenter.showSuccess(
                title: "Anggota Diperbarui",
                message: "\(member.displayName) berhasil dihapus dari grup."
            )
        } else {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            sheetError = result.errorMessage ?? "Tidak dapat menghapus anggota saat ini."
        }
    }
}
