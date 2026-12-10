import SwiftUI

struct WalletsView: View {
    @EnvironmentObject private var feedbackCenter: KosFlowFeedbackCenter
    @State private var viewModel = WalletsViewModel()
    @AppStorage("isBalanceHidden") private var isBalanceHidden = false

    @State private var selectedWalletId: String?
    @State private var showAddSheet = false
    @State private var editingWallet: WalletDTO?
    @State private var showTransferSheet = false
    @State private var walletToArchive: WalletDTO?
    @State private var selectedPersonalTx: TransactionDTO?
    @State private var selectedGroupSplitTx: TransactionDTO?
    @State private var transactionToDelete: TransactionDTO?

    private var activeWallets: [WalletDTO] {
        viewModel.activeWallets
    }

    private var selectedWallet: WalletDTO? {
        if let selectedWalletId, let match = activeWallets.first(where: { $0.id == selectedWalletId }) {
            return match
        }
        return activeWallets.first(where: { $0.isDefault }) ?? activeWallets.first
    }

    private var groupedTransactions: [TransactionDateGroup] {
        TransactionDateGroup.group(viewModel.selectedWalletTransactions)
    }

    var body: some View {
        NavigationStack {
            List {
                headerBar
                    .listRowInsets(EdgeInsets(top: 12, leading: 0, bottom: 10, trailing: 0))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)

                if viewModel.isOfflineMode {
                    KosFlowOfflineBanner()
                        .listRowInsets(EdgeInsets(top: 4, leading: KosFlowMetrics.screenPadding, bottom: 8, trailing: KosFlowMetrics.screenPadding))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }

                if let errorMessage = viewModel.errorMessage {
                    KosFlowErrorBanner(message: errorMessage) {
                        Task { await viewModel.load(selectedWalletId: selectedWalletId) }
                    }
                    .listRowInsets(EdgeInsets(top: 4, leading: KosFlowMetrics.screenPadding, bottom: 10, trailing: KosFlowMetrics.screenPadding))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }

                if viewModel.isLoading && activeWallets.isEmpty {
                    KosFlowSkeletonCard(height: 212)
                        .listRowInsets(EdgeInsets(top: 6, leading: KosFlowMetrics.screenPadding, bottom: 10, trailing: KosFlowMetrics.screenPadding))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)

                    KosFlowSkeletonCard(height: 76)
                        .listRowInsets(EdgeInsets(top: 6, leading: KosFlowMetrics.screenPadding, bottom: 10, trailing: KosFlowMetrics.screenPadding))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                } else if activeWallets.isEmpty {
                    KosFlowEmptyStateCard(
                        icon: "wallet.bifold",
                        title: "Belum Ada Dompet",
                        message: "Tambahkan dompet Tunai, Bank, atau E-Wallet untuk mencatat saldo Anda.",
                        actionTitle: "Tambah Dompet Pertama"
                    ) {
                        showAddSheet = true
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: KosFlowMetrics.screenPadding, bottom: 12, trailing: KosFlowMetrics.screenPadding))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                } else {
                    walletCarouselSection
                        .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 12, trailing: 0))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)

                    walletQuickActionRow
                        .listRowInsets(EdgeInsets(top: 4, leading: KosFlowMetrics.screenPadding, bottom: 12, trailing: KosFlowMetrics.screenPadding))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)

                    goalsEntryCard
                        .listRowInsets(EdgeInsets(top: 2, leading: KosFlowMetrics.screenPadding, bottom: 14, trailing: KosFlowMetrics.screenPadding))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)

                    walletTransactionsHeaderRow
                        .listRowInsets(EdgeInsets(top: 4, leading: KosFlowMetrics.screenPadding, bottom: 8, trailing: KosFlowMetrics.screenPadding))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)

                    if viewModel.isLoadingTransactions && viewModel.selectedWalletTransactions.isEmpty {
                        KosFlowSkeletonCard(height: 150)
                            .listRowInsets(EdgeInsets(top: 4, leading: KosFlowMetrics.screenPadding, bottom: 12, trailing: KosFlowMetrics.screenPadding))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    } else if viewModel.selectedWalletTransactions.isEmpty {
                        KosFlowEmptyStateCard(
                            icon: "arrow.left.arrow.right.circle",
                            title: "Belum Ada Mutasi",
                            message: "Transaksi yang memakai dompet \(selectedWallet?.name ?? "ini") akan muncul di sini."
                        )
                        .listRowInsets(EdgeInsets(top: 4, leading: KosFlowMetrics.screenPadding, bottom: 12, trailing: KosFlowMetrics.screenPadding))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    } else {
                        ForEach(groupedTransactions) { dateGroup in
                            GroupedTransactionSectionHeader(title: dateGroup.title)
                                .listRowInsets(EdgeInsets(top: 10, leading: KosFlowMetrics.screenPadding + 4, bottom: 4, trailing: KosFlowMetrics.screenPadding))
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)

                            ForEach(Array(dateGroup.items.enumerated()), id: \.element.id) { index, tx in
                                let isFirst = index == 0
                                let isLast = index == dateGroup.items.count - 1
                                walletTransactionRowCard(
                                    tx: tx,
                                    isFirst: isFirst,
                                    isLast: isLast
                                )
                                .listRowInsets(EdgeInsets(top: 0, leading: KosFlowMetrics.screenPadding, bottom: isLast ? 8 : 0, trailing: KosFlowMetrics.screenPadding))
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) {
                                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                        transactionToDelete = tx
                                    } label: {
                                        Label("Hapus", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .safeAreaInset(edge: .bottom) {
                Color.clear.frame(height: KosFlowMetrics.dockBottomClearance - 16)
            }
            .background(KosFlowColors.bgCanvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .refreshable {
                await viewModel.load(selectedWalletId: selectedWalletId)
            }
            .task {
                await viewModel.load(selectedWalletId: selectedWalletId)
                syncSelectionIfNeeded()
            }
            .onReceive(NotificationCenter.default.publisher(for: .kosFlowTransactionsDidChange)) { _ in
                Task { await viewModel.load(selectedWalletId: selectedWalletId) }
            }
            .onChange(of: selectedWalletId) { _, newId in
                guard let newId else { return }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                Task { await viewModel.loadTransactions(for: newId) }
            }
            .navigationDestination(item: $selectedGroupSplitTx) { tx in
                SplitTransactionDetailView(
                    transactionId: tx.id,
                    currentUserId: nil,
                    onSettlementSubmitted: {
                        Task { await viewModel.load(selectedWalletId: selectedWalletId) }
                    }
                )
            }
            .sheet(item: $selectedPersonalTx) { tx in
                TransactionDetailSheet(
                    transaction: tx,
                    walletName: selectedWallet?.name
                ) {
                    Task { await viewModel.load(selectedWalletId: selectedWalletId) }
                }
            }
            .sheet(isPresented: $showAddSheet) {
                WalletFormSheet(viewModel: viewModel)
            }
            .sheet(item: $editingWallet) { wallet in
                WalletFormSheet(viewModel: viewModel, editingWallet: wallet)
            }
            .sheet(isPresented: $showTransferSheet) {
                WalletTransferSheet(
                    viewModel: viewModel,
                    initialSourceWalletId: selectedWallet?.id ?? ""
                )
            }
            .alert(
                "Arsipkan Dompet?",
                isPresented: Binding(
                    get: { walletToArchive != nil },
                    set: { if !$0 { walletToArchive = nil } }
                ),
                presenting: walletToArchive
            ) { wallet in
                Button("Batal", role: .cancel) {
                    walletToArchive = nil
                }
                Button("Arsipkan", role: .destructive) {
                    Task {
                        let ok = await viewModel.archiveWallet(wallet)
                        if ok {
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                            syncSelectionIfNeeded()
                        }
                        walletToArchive = nil
                    }
                }
            } message: { wallet in
                Text("Dompet \"\(wallet.name)\" akan disembunyikan dari daftar dompet aktif. Riwayat transaksi sebelumnya tetap tersimpan.")
            }
            .alert(
                "Hapus Catatan Transaksi?",
                isPresented: Binding(
                    get: { transactionToDelete != nil },
                    set: { if !$0 { transactionToDelete = nil } }
                ),
                presenting: transactionToDelete
            ) { tx in
                Button("Batal", role: .cancel) {
                    transactionToDelete = nil
                }
                Button("Hapus & Kembalikan Saldo", role: .destructive) {
                    Task {
                        let walletId = selectedWallet?.id
                        let ok = await viewModel.deleteTransaction(
                            id: tx.id,
                            selectedWalletId: walletId
                        )
                        if ok {
                            feedbackCenter.showSuccess(
                                title: "Transaksi Dihapus",
                                message: "Mutasi dihapus dan saldo dompet \(selectedWallet?.name ?? "terkait") telah dikembalikan."
                            )
                        } else {
                            let msg = viewModel.errorMessage ?? "Gagal menghapus transaksi."
                            feedbackCenter.showError(
                                title: "Gagal Menghapus",
                                message: msg
                            ) {
                                Task { _ = await viewModel.deleteTransaction(id: tx.id, selectedWalletId: walletId) }
                            }
                        }
                        transactionToDelete = nil
                    }
                }
            } message: { tx in
                Text(
                    TransactionDeletionHelper.confirmationMessage(
                        for: tx,
                        walletName: selectedWallet?.name
                    )
                )
            }
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Dompet Saya")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(KosFlowColors.textPrimary)
                Text("\(activeWallets.count) dompet aktif")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)
            }

            Spacer()

            KosFlowCircleIconButton(
                systemImage: "plus",
                accessibilityLabel: "Tambah dompet baru"
            ) {
                showAddSheet = true
            }
        }
        .padding(.horizontal, KosFlowMetrics.screenPadding)
    }

    // MARK: - Horizontal Wallet Carousel

    private var walletCarouselSection: some View {
        VStack(spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(activeWallets) { wallet in
                        WalletPocketCard(
                            wallet: wallet,
                            isBalanceHidden: $isBalanceHidden,
                            onSetDefault: wallet.isDefault ? nil : {
                                Task {
                                    await viewModel.setDefaultWallet(wallet)
                                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                                }
                            }
                        )
                        .containerRelativeFrame(.horizontal)
                        .id(wallet.id)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, KosFlowMetrics.screenPadding, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $selectedWalletId)

            if activeWallets.count > 1 {
                HStack(spacing: 6) {
                    ForEach(activeWallets) { wallet in
                        let isCurrent = wallet.id == selectedWallet?.id
                        Capsule()
                            .fill(isCurrent ? KosFlowColors.accentPrimary : KosFlowColors.textTertiary.opacity(0.35))
                            .frame(width: isCurrent ? 18 : 6, height: 6)
                            .animation(.spring(response: 0.28, dampingFraction: 0.8), value: selectedWallet?.id)
                    }
                }
            }
        }
    }

    // MARK: - 3-Column Quick Action Row

    private var walletQuickActionRow: some View {
        HStack(spacing: 12) {
            KosFlowQuickActionButton(
                title: "+ Dompet",
                systemImage: "plus.circle.fill"
            ) {
                showAddSheet = true
            }

            KosFlowQuickActionButton(
                title: "Transfer",
                systemImage: "arrow.left.arrow.right",
                isDisabled: activeWallets.count < 2
            ) {
                showTransferSheet = true
            }

            KosFlowQuickActionButton(
                title: "Arsipkan",
                systemImage: "archivebox.fill",
                isDisabled: selectedWallet == nil
            ) {
                walletToArchive = selectedWallet
            }
        }
    }

    // MARK: - Tabungan & Target Quick Access

    private var goalsEntryCard: some View {
        NavigationLink {
            GoalsTrackerView()
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(KosFlowColors.accentPrimary.opacity(0.12))
                        .frame(width: 42, height: 42)
                    Image(systemName: "target")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(KosFlowColors.accentPrimary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Tabungan & Target")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textPrimary)
                    Text("Pantau akumulasi pos tabungan & target finansial")
                        .font(.system(size: 12))
                        .foregroundStyle(KosFlowColors.textSecondary)
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textTertiary)
            }
            .kosFlowCard(radius: 20, padding: 16)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Selected Wallet Mutasi

    private var walletTransactionsHeaderRow: some View {
        HStack {
            Text("Mutasi \(selectedWallet?.name ?? "Dompet")")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(KosFlowColors.textPrimary)
                .lineLimit(1)
            Spacer()
            if let wallet = selectedWallet {
                HStack(spacing: 12) {
                    Button("Edit") {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        editingWallet = wallet
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textSecondary)

                    if !wallet.isDefault {
                        Button("Set Default") {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            Task {
                                await viewModel.setDefaultWallet(wallet)
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                            }
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(KosFlowColors.accentPrimary)
                    }
                }
            }
        }
    }

    private func walletTransactionRowCard(
        tx: TransactionDTO,
        isFirst: Bool,
        isLast: Bool
    ) -> some View {
        let topRadius: CGFloat = isFirst ? 20 : 0
        let bottomRadius: CGFloat = isLast ? 20 : 0
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: topRadius,
            bottomLeadingRadius: bottomRadius,
            bottomTrailingRadius: bottomRadius,
            topTrailingRadius: topRadius,
            style: .continuous
        )

        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            if tx.type == .groupSplit {
                selectedGroupSplitTx = tx
            } else {
                selectedPersonalTx = tx
            }
        } label: {
            VStack(spacing: 0) {
                KosFlowTransactionRow(
                    transaction: tx,
                    isBalanceHidden: isBalanceHidden
                )
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                if !isLast {
                    Rectangle()
                        .fill(KosFlowColors.borderSubtle)
                        .frame(height: 1)
                        .padding(.leading, 68)
                }
            }
            .background(
                shape
                    .fill(KosFlowColors.bgCard)
                    .overlay(
                        shape
                            .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                    )
            )
            .clipShape(shape)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func syncSelectionIfNeeded() {
        if let selectedWalletId, activeWallets.contains(where: { $0.id == selectedWalletId }) {
            return
        }
        selectedWalletId = activeWallets.first(where: { $0.isDefault })?.id ?? activeWallets.first?.id
    }
}

struct WalletFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: WalletsViewModel
    var editingWallet: WalletDTO? = nil

    @State private var name: String = ""
    @State private var type: WalletType = .bank
    @State private var initialBalanceText: String = "0"
    @State private var isDefault: Bool = false
    @State private var isSaving: Bool = false

    private var isEditing: Bool { editingWallet != nil }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: isEditing ? "Edit Dompet" : "Tambah Dompet",
            onClose: { dismiss() },
            errorMessage: viewModel.errorMessage,
            primaryTitle: isEditing ? "Simpan Perubahan" : "Simpan Dompet",
            primaryStyle: .dark,
            isPrimaryLoading: isSaving,
            isPrimaryDisabled: trimmedName.isEmpty,
            onPrimaryTap: { Task { await save() } }
        ) {
            if !isEditing {
                KosFlowHeroAmountCard(
                    label: "Saldo Awal Dompet",
                    amountText: $initialBalanceText
                )
            }

            // Nama & Tipe Dompet card
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Nama Dompet")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)

                    TextField("Mis. BCA, GoPay, Tunai Kos", text: $name)
                        .font(.system(size: 15, weight: .medium))
                        .padding(12)
                        .background(KosFlowColors.bgInset)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                        )
                }

                KosFlowFieldDivider()

                VStack(alignment: .leading, spacing: 10) {
                    Text("Jenis Dompet")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)

                    HStack(spacing: 10) {
                        ForEach(WalletType.allCases) { walletType in
                            let isSelected = type == walletType
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                    type = walletType
                                }
                            } label: {
                                VStack(spacing: 6) {
                                    Image(systemName: walletType.systemImage)
                                        .font(.system(size: 18, weight: .semibold))
                                        .foregroundStyle(isSelected ? Color.white : KosFlowColors.textPrimary)
                                    Text(walletType.displayName)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(isSelected ? Color.white : KosFlowColors.textSecondary)
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 68)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(isSelected ? KosFlowColors.accentPrimary : KosFlowColors.bgInset)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                .stroke(isSelected ? KosFlowColors.accentPrimary : KosFlowColors.borderSubtle, lineWidth: 1)
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .kosFlowCard(radius: 20, padding: 16)

            // Default toggle card
            VStack(alignment: .leading, spacing: 8) {
                Toggle(isOn: $isDefault) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Jadikan Dompet Default")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(KosFlowColors.textPrimary)
                        Text("Digunakan otomatis saat mencatat transaksi lewat Apple Shortcuts.")
                            .font(.system(size: 12, weight: .regular))
                            .foregroundStyle(KosFlowColors.textSecondary)
                    }
                }
                .tint(KosFlowColors.accentPrimary)
                .onChange(of: isDefault) { _, _ in
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
            }
            .kosFlowCard(radius: 20, padding: 16)
        }
        .onAppear {
            if let editingWallet {
                name = editingWallet.name
                type = editingWallet.type
                isDefault = editingWallet.isDefault
            }
        }
    }

    private func save() async {
        guard !trimmedName.isEmpty else { return }
        isSaving = true
        let ok: Bool
        if let editingWallet {
            ok = await viewModel.updateWallet(
                id: editingWallet.id,
                name: trimmedName,
                type: type,
                isDefault: isDefault
            )
        } else {
            let initialBalance = Int64(initialBalanceText) ?? 0
            ok = await viewModel.createWallet(
                name: trimmedName,
                type: type,
                initialBalanceIdr: initialBalance,
                isDefault: isDefault
            )
        }
        isSaving = false
        if ok {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
        }
    }
}

struct WalletTransferSheet: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: WalletsViewModel
    let initialSourceWalletId: String

    @State private var fromWalletId: String = ""
    @State private var toWalletId: String = ""
    @State private var amountText: String = ""
    @State private var note: String = ""
    @State private var isSaving: Bool = false

    private var activeWallets: [WalletDTO] {
        viewModel.activeWallets
    }

    private var isValid: Bool {
        (Int64(amountText) ?? 0) > 0 &&
        !fromWalletId.isEmpty &&
        !toWalletId.isEmpty &&
        fromWalletId != toWalletId
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: "Transfer Dompet",
            onClose: { dismiss() },
            errorMessage: viewModel.errorMessage,
            primaryTitle: "Kirim Transfer",
            primaryStyle: .dark,
            isPrimaryLoading: isSaving,
            isPrimaryDisabled: !isValid,
            onPrimaryTap: { Task { await submit() } }
        ) {
            KosFlowHeroAmountCard(
                label: "Nominal Transfer",
                amountText: $amountText
            )

            VStack(alignment: .leading, spacing: 14) {
                KosFlowWalletChipSelector(
                    title: "Dari Dompet",
                    wallets: activeWallets,
                    selectedWalletId: $fromWalletId
                )

                KosFlowFieldDivider()

                KosFlowWalletChipSelector(
                    title: "Ke Dompet",
                    wallets: activeWallets.filter { $0.id != fromWalletId },
                    selectedWalletId: $toWalletId
                )

                KosFlowFieldDivider()

                VStack(alignment: .leading, spacing: 6) {
                    Text("Catatan")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)

                    TextField("Catatan transfer (opsional)", text: $note)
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
        }
        .onAppear {
            fromWalletId = initialSourceWalletId.isEmpty
                ? (activeWallets.first?.id ?? "")
                : initialSourceWalletId
            toWalletId = activeWallets.first(where: { $0.id != fromWalletId })?.id ?? ""
        }
        .onChange(of: fromWalletId) { _, newId in
            if toWalletId == newId {
                toWalletId = activeWallets.first(where: { $0.id != newId })?.id ?? ""
            }
        }
    }

    private func submit() async {
        guard let amountIdr = Int64(amountText), amountIdr > 0 else { return }
        isSaving = true
        let ok = await viewModel.transferBetweenWallets(
            fromWalletId: fromWalletId,
            toWalletId: toWalletId,
            amountIdr: amountIdr,
            note: note
        )
        isSaving = false
        if ok {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
        }
    }
}
