import SwiftUI

struct SplitTransactionDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var feedbackCenter: KosFlowFeedbackCenter
    let transactionId: String
    let currentUserId: String?
    var onSettlementSubmitted: (() -> Void)? = nil

    @State private var detail: TransactionDetailResponse?
    @State private var isLoading = true
    @State private var isDeleting = false
    @State private var showDeleteConfirm = false
    @State private var errorMessage: String?
    @State private var showFullscreenReceipt = false
    @State private var copiedAccount = false
    @State private var settlementGroupVM: GroupDetailViewModel?
    @State private var payPrefillTarget: DebtPayPrefill?
    @State private var editGroupVM: GroupDetailViewModel?
    @State private var showEditSheet = false
    @State private var isPreparingEdit = false

    struct DebtPayPrefill: Identifiable {
        let id = UUID()
        let fromMemberId: String
        let toMemberId: String
        let amountIdr: Int64
        let creditorAccountInfo: String?
    }

    private var myPendingSplit: TransactionSplitDetailDTO? {
        guard let detail, let viewerMemberId = detail.viewerMemberId else { return nil }
        return detail.splits.first {
            $0.debtorMemberId == viewerMemberId &&
            $0.creditorMemberId != viewerMemberId &&
            $0.status != .settled &&
            $0.owedAmountIdr > $0.paidAmountIdr
        }
    }

    private var remainingMyOwedIdr: Int64 {
        guard let split = myPendingSplit else { return 0 }
        return max(0, split.owedAmountIdr - split.paidAmountIdr)
    }

    private var hasOtherMemberSettlement: Bool {
        guard let detail else { return false }
        return detail.splits.contains { split in
            split.debtorMemberId != split.creditorMemberId &&
            (split.paidAmountIdr > 0 || split.status != .unpaid)
        }
    }

    private var canDeleteTransaction: Bool {
        guard let detail else { return false }
        if detail.canDelete == true {
            return true
        }
        let isOwner = currentUserId.map { detail.transaction.userId.caseInsensitiveCompare($0) == .orderedSame } ?? false
        return isOwner && !hasOtherMemberSettlement
    }

    private var canEditTransaction: Bool {
        guard let detail else { return false }
        if detail.canEdit == true {
            return true
        }
        return canDeleteTransaction
    }

    private var canManageTransaction: Bool {
        canEditTransaction || canDeleteTransaction
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: KosFlowMetrics.sectionSpacing) {
                if let errorMessage {
                    KosFlowErrorBanner(message: errorMessage) {
                        Task { await loadDetail() }
                    }
                }

                if isLoading && detail == nil {
                    KosFlowSkeletonCard(height: 168)
                    KosFlowSkeletonCard(height: 190)
                    KosFlowSkeletonCard(height: 140)
                } else if let detail {
                    heroSummaryCard(detail)

                    if let receiptUrl = detail.transaction.receiptUrl, !receiptUrl.isEmpty {
                        receiptPhotoCard(receiptUrl)
                    }

                    if !detail.items.isEmpty {
                        itemizedBreakdownCard(
                            detail.items,
                            totalAmountIdr: detail.transaction.totalAmountIdr
                        )
                    }

                    if !detail.splits.isEmpty {
                        memberSplitsCard(detail)
                    }

                    if detail.payerPaymentAccount.rawText != nil || detail.payerPaymentAccount.accountNumber != nil {
                        payerPaymentAccountCard(detail.payerPaymentAccount, payerName: detail.payer.displayName)
                    }

                    if remainingMyOwedIdr > 0, myPendingSplit != nil {
                        KosFlowPrimaryCapsuleButton(
                            title: "Bayar Bagian Saya (\(RupiahFormatter.string(from: remainingMyOwedIdr)))",
                            style: .accent
                        ) {
                            Task { await prepareAndOpenPaySheet(detail: detail) }
                        }
                        .padding(.top, 4)
                    }
                }
            }
            .padding(.horizontal, KosFlowMetrics.screenPadding)
            .padding(.top, 12)
            .padding(.bottom, max(KosFlowMetrics.dockBottomClearance, 110))
        }
        .background(KosFlowColors.bgCanvas.ignoresSafeArea())
        .navigationTitle("Detail Patungan")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let detail, canManageTransaction {
                    Menu {
                        if canEditTransaction {
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                Task { await prepareAndOpenEditSheet(detail: detail) }
                            } label: {
                                Label("Edit Patungan", systemImage: "pencil")
                            }
                        }

                        if canDeleteTransaction {
                            Button(role: .destructive) {
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                showDeleteConfirm = true
                            } label: {
                                Label("Hapus Patungan", systemImage: "trash")
                            }
                        }
                    } label: {
                        if isPreparingEdit || isDeleting {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(KosFlowColors.textPrimary)
                        }
                    }
                    .disabled(isPreparingEdit || isDeleting)
                    .accessibilityLabel("Kelola patungan")
                }
            }
        }
        .refreshable {
            await loadDetail()
        }
        .task {
            await loadDetail()
        }
        .fullScreenCover(isPresented: $showFullscreenReceipt) {
            if let receiptUrl = detail?.transaction.receiptUrl {
                FullscreenReceiptZoomView(imageURLString: receiptUrl)
            }
        }
        .alert("Hapus Transaksi Patungan?", isPresented: $showDeleteConfirm) {
            Button("Batal", role: .cancel) {}
            Button("Hapus & Kembalikan Saldo", role: .destructive) {
                Task { await performDeleteTransaction() }
            }
        } message: {
            if let detail {
                Text(
                    TransactionDeletionHelper.confirmationMessage(
                        for: detail.transaction,
                        walletName: detail.wallet?.name
                    )
                )
            }
        }
        .sheet(item: $payPrefillTarget) { target in
            if let vm = settlementGroupVM {
                SettlementSheetView(
                    viewModel: vm,
                    currentUserId: currentUserId,
                    prefilledFromMemberId: target.fromMemberId,
                    prefilledToMemberId: target.toMemberId,
                    prefilledAmountIdr: target.amountIdr,
                    prefilledCreditorAccountInfo: target.creditorAccountInfo,
                    onSubmitted: {
                        Task {
                            await loadDetail()
                            onSettlementSubmitted?()
                        }
                    }
                )
            }
        }
        .sheet(isPresented: $showEditSheet) {
            if let detail, let vm = editGroupVM {
                GroupSplitExpenseSheet(
                    viewModel: vm,
                    currentUserId: detail.transaction.userId,
                    editingDetail: detail,
                    onUpdated: {
                        Task {
                            await loadDetail()
                            onSettlementSubmitted?()
                        }
                        feedbackCenter.showSuccess(
                            title: "Patungan Diperbarui",
                            message: "Perubahan patungan telah disimpan dan porsi anggota dihitung ulang."
                        )
                    }
                )
            }
        }
    }

    // MARK: - Hero Card

    private func heroSummaryCard(_ detail: TransactionDetailResponse) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(detail.transaction.note?.isEmpty == false ? detail.transaction.note! : "Patungan Grup")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(KosFlowColors.textPrimary)

                    HStack(spacing: 6) {
                        if let groupName = detail.group?.name {
                            Text(groupName)
                        }
                        Text("•")
                        Text(KosFlowDateHelper.shortDate(from: detail.transaction.occurredAt))
                    }
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)
                }

                Spacer()

                Text("Patungan")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(KosFlowColors.accentPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(KosFlowColors.accentPrimary.opacity(0.12)))
            }

            Text(RupiahFormatter.string(from: detail.transaction.totalAmountIdr))
                .font(.system(size: 32, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(KosFlowColors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Ditalangi oleh")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)
                    Text(detail.payer.displayName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textPrimary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(KosFlowColors.bgInset))

                VStack(alignment: .leading, spacing: 3) {
                    Text("Porsi Pentalang")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)
                    Text(RupiahFormatter.string(from: detail.transaction.personalShareIdr))
                        .font(.system(size: 14, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(KosFlowColors.accentPrimary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(KosFlowColors.bgInset))
            }
        }
        .kosFlowCard(radius: 26, padding: 20)
    }

    // MARK: - Foto Struk Thumbnail

    private func receiptPhotoCard(_ urlString: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Foto Struk")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)
                Spacer()
                Label("Ketuk untuk perbesar", systemImage: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(KosFlowColors.accentPrimary)
            }

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showFullscreenReceipt = true
            } label: {
                AsyncImage(url: URL(string: urlString)) { phase in
                    switch phase {
                    case .empty:
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(KosFlowColors.bgInset)
                            .frame(height: 180)
                            .overlay(ProgressView())
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                            .frame(maxWidth: .infinity)
                            .frame(height: 180)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    case .failure:
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(KosFlowColors.bgInset)
                            .frame(height: 120)
                            .overlay(
                                Label("Foto struk tidak dapat dimuat", systemImage: "photo")
                                    .font(.system(size: 13))
                                    .foregroundStyle(KosFlowColors.textSecondary)
                            )
                    @unknown default:
                        EmptyView()
                    }
                }
            }
            .buttonStyle(.plain)
        }
        .kosFlowCard(radius: 22, padding: 18)
    }

    // MARK: - Rincian Barang

    private func itemizedBreakdownCard(_ items: [TransactionItemDTO], totalAmountIdr: Int64) -> some View {
        let itemsSubtotalIdr = items.reduce(Int64(0)) { $0 + max(0, $1.subtotalIdr) }

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Rincian Barang")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)
                Spacer()
                Text("\(items.count) item")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(KosFlowColors.textSecondary)
            }

            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.name)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(KosFlowColors.textPrimary)

                            HStack(spacing: 6) {
                                Text("\(item.quantity)x \(RupiahFormatter.string(from: item.unitPriceIdr))")
                                    .font(.system(size: 12, weight: .regular))
                                    .monospacedDigit()
                                    .foregroundStyle(KosFlowColors.textSecondary)

                                if let assignee = item.assignedMemberName {
                                    Text("Khusus: \(assignee)")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(KosFlowColors.semanticWarning)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(KosFlowColors.semanticWarning.opacity(0.14)))
                                } else {
                                    Text("Patungan")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(KosFlowColors.accentPrimary)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(KosFlowColors.accentPrimary.opacity(0.12)))
                                }
                            }
                        }

                        Spacer(minLength: 8)

                        Text(RupiahFormatter.string(from: item.subtotalIdr))
                            .font(.system(size: 14, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(KosFlowColors.textPrimary)
                    }
                    .padding(.vertical, 10)

                    if index < items.count - 1 {
                        KosFlowFieldDivider()
                    }
                }
            }

            KosFlowReceiptSummaryBlock(
                itemsSubtotalIdr: itemsSubtotalIdr,
                finalTotalIdr: totalAmountIdr
            )
            .padding(.top, 2)
        }
        .kosFlowCard(radius: 22, padding: 18)
    }

    // MARK: - Pembagian Porsi Anggota

    private func memberSplitsCard(_ detail: TransactionDetailResponse) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Pembagian Porsi Anggota")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(KosFlowColors.textPrimary)

            VStack(spacing: 0) {
                ForEach(Array(detail.splits.enumerated()), id: \.element.id) { index, split in
                    let isPayer = split.debtorMemberId == split.creditorMemberId
                    HStack(spacing: 12) {
                        KosFlowAvatarBadge(name: split.debtorName, size: 34)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(split.debtorName)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(KosFlowColors.textPrimary)
                                if isPayer {
                                    Text("Pentalang")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(KosFlowColors.textSecondary)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(KosFlowColors.bgInset))
                                }
                            }

                            Text(statusLabel(split.status, isPayer: isPayer))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(statusColor(split.status, isPayer: isPayer))
                        }

                        Spacer(minLength: 8)

                        Text(RupiahFormatter.string(from: split.owedAmountIdr))
                            .font(.system(size: 14, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(KosFlowColors.textPrimary)
                    }
                    .padding(.vertical, 10)

                    if index < detail.splits.count - 1 {
                        KosFlowFieldDivider()
                    }
                }
            }
        }
        .kosFlowCard(radius: 22, padding: 18)
    }

    // MARK: - Rekening Tujuan Pentalang

    private func payerPaymentAccountCard(_ account: PaymentAccountDetailsDTO, payerName: String) -> some View {
        let copyText = account.accountNumber ?? account.rawText ?? ""
        return VStack(alignment: .leading, spacing: 10) {
            Text("Rekening Tujuan \(payerName)")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(KosFlowColors.textPrimary)

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    if let bank = account.bankName {
                        Text(bank)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(KosFlowColors.accentPrimary)
                    }
                    Text(account.rawText ?? copyText)
                        .font(.system(size: 14, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(KosFlowColors.textPrimary)
                }

                Spacer(minLength: 8)

                if !copyText.isEmpty {
                    Button {
                        UIPasteboard.general.string = copyText
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        copiedAccount = true
                        Task {
                            try? await Task.sleep(for: .seconds(2))
                            copiedAccount = false
                        }
                    } label: {
                        Label(copiedAccount ? "Tersalin" : "Salin", systemImage: copiedAccount ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(copiedAccount ? KosFlowColors.semanticSuccess : KosFlowColors.accentPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                Capsule()
                                    .fill((copiedAccount ? KosFlowColors.semanticSuccess : KosFlowColors.accentPrimary).opacity(0.12))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(KosFlowColors.bgInset))
        }
        .kosFlowCard(radius: 22, padding: 18)
    }

    // MARK: - Helpers

    private func statusLabel(_ status: SplitStatus, isPayer: Bool) -> String {
        if isPayer { return "Sudah ditalangi" }
        switch status {
        case .settled: return "Lunas"
        case .partial: return "Dibayar sebagian"
        case .unpaid: return "Belum dibayar"
        }
    }

    private func statusColor(_ status: SplitStatus, isPayer: Bool) -> Color {
        if isPayer || status == .settled { return KosFlowColors.semanticSuccess }
        return status == .partial ? KosFlowColors.accentPrimary : KosFlowColors.semanticWarning
    }

    private func loadDetail() async {
        isLoading = detail == nil
        errorMessage = nil
        defer { isLoading = false }

        do {
            detail = try await APIClient.shared.fetchTransactionDetail(id: transactionId)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func prepareAndOpenPaySheet(detail: TransactionDetailResponse) async {
        guard let groupInfo = detail.group,
              let split = myPendingSplit
        else { return }

        let groupStub = GroupDTO(
            id: groupInfo.id,
            name: groupInfo.name,
            description: nil,
            inviteCode: "",
            createdByUserId: "",
            isArchived: false,
            createdAt: detail.transaction.createdAt
        )
        let vm = GroupDetailViewModel(group: groupStub)
        await vm.load()
        settlementGroupVM = vm
        payPrefillTarget = DebtPayPrefill(
            fromMemberId: split.debtorMemberId,
            toMemberId: split.creditorMemberId,
            amountIdr: remainingMyOwedIdr,
            creditorAccountInfo: detail.payerPaymentAccount.rawText
        )
    }

    private func prepareAndOpenEditSheet(detail: TransactionDetailResponse) async {
        guard let groupInfo = detail.group else { return }
        isPreparingEdit = true
        defer { isPreparingEdit = false }

        let groupStub = GroupDTO(
            id: groupInfo.id,
            name: groupInfo.name,
            description: nil,
            inviteCode: "",
            createdByUserId: "",
            isArchived: false,
            createdAt: detail.transaction.createdAt
        )
        let vm = GroupDetailViewModel(group: groupStub)
        await vm.load()
        if let err = vm.errorMessage {
            errorMessage = err
            return
        }
        editGroupVM = vm
        showEditSheet = true
    }

    private func performDeleteTransaction() async {
        errorMessage = nil
        isDeleting = true
        defer { isDeleting = false }

        do {
            _ = try await APIClient.shared.deleteTransaction(id: transactionId)
            feedbackCenter.showSuccess(
                title: "Patungan Dihapus",
                message: "Catatan patungan dihapus dan saldo dompet telah dikembalikan."
            )
            NotificationCenter.default.post(name: .kosFlowTransactionsDidChange, object: nil)
            onSettlementSubmitted?()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
            feedbackCenter.showError(
                title: "Tidak Dapat Menghapus",
                message: error.localizedDescription
            )
        }
    }
}

struct FullscreenReceiptZoomView: View {
    @Environment(\.dismiss) private var dismiss
    let imageURLString: String

    @State private var scale: CGFloat = 1.0

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()

            ScrollView([.horizontal, .vertical], showsIndicators: false) {
                AsyncImage(url: URL(string: imageURLString)) { phase in
                    if case .success(let image) = phase {
                        image
                            .resizable()
                            .scaledToFit()
                            .scaleEffect(scale)
                            .frame(maxWidth: UIScreen.main.bounds.width, maxHeight: UIScreen.main.bounds.height * 0.85)
                            .gesture(
                                MagnifyGesture()
                                    .onChanged { value in
                                        scale = min(max(1.0, value.magnification), 4.0)
                                    }
                            )
                    } else {
                        ProgressView()
                            .tint(Color.white)
                    }
                }
                .padding()
            }

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.white.opacity(0.2)))
            }
            .padding(20)
        }
    }
}
