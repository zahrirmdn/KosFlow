import SwiftUI

struct WalletsView: View {
    @EnvironmentObject private var feedbackCenter: KosFlowFeedbackCenter
    @State private var viewModel = WalletsViewModel()
    @AppStorage("isBalanceHidden") private var isBalanceHidden = false

    @State private var selectedWalletId: String?
    @State private var showAddSheet = false
    @State private var editingWallet: WalletDTO?
    @State private var showTransferSheet = false
    @State private var showAllCardsSheet = false
    @State private var showArchivedSheet = false
    @State private var showGoalsTracker = false
    @State private var walletToArchive: WalletDTO?
    @State private var selectedPersonalTx: TransactionDTO?
    @State private var selectedGroupSplitTx: TransactionDTO?
    @State private var transactionToDelete: TransactionDTO?

    private var activeWallets: [WalletDTO] {
        viewModel.activeWallets
    }

    private var archivedWallets: [WalletDTO] {
        viewModel.archivedWallets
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
                        title: archivedWallets.isEmpty ? "Belum Ada Dompet" : "Tidak Ada Dompet Aktif",
                        message: archivedWallets.isEmpty
                            ? "Tambahkan dompet Tunai, Bank, atau E-Wallet untuk mencatat saldo Anda."
                            : "Semua dompet Anda sedang berada di arsip. Tambah dompet baru atau pulihkan dari arsip.",
                        actionTitle: "Tambah Dompet Baru"
                    ) {
                        showAddSheet = true
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: KosFlowMetrics.screenPadding, bottom: 10, trailing: KosFlowMetrics.screenPadding))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)

                    if !archivedWallets.isEmpty {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            showArchivedSheet = true
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "archivebox.fill")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(KosFlowColors.accentPrimary)
                                Text("Lihat Dompet Diarsipkan (\(archivedWallets.count))")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(KosFlowColors.textPrimary)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(KosFlowColors.textTertiary)
                            }
                            .kosFlowCard(radius: 18, padding: 14)
                        }
                        .buttonStyle(.plain)
                        .listRowInsets(EdgeInsets(top: 0, leading: KosFlowMetrics.screenPadding, bottom: 12, trailing: KosFlowMetrics.screenPadding))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }
                } else {
                    StackedWalletPocketView(
                        wallets: activeWallets,
                        selectedWalletId: $selectedWalletId,
                        isBalanceHidden: $isBalanceHidden,
                        onSetDefault: { wallet in
                            Task {
                                await viewModel.setDefaultWallet(wallet)
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                            }
                        },
                        onSelectFromAllSheet: {
                            showAllCardsSheet = true
                        }
                    )
                    .listRowInsets(EdgeInsets(top: 6, leading: KosFlowMetrics.screenPadding, bottom: 12, trailing: KosFlowMetrics.screenPadding))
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
                                KosFlowTransactionCardRow(
                                    transaction: tx,
                                    isFirst: isFirst,
                                    isLast: isLast
                                ) {
                                    if tx.type == .groupSplit {
                                        selectedGroupSplitTx = tx
                                    } else {
                                        selectedPersonalTx = tx
                                    }
                                }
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

                    Color.clear
                        .frame(height: KosFlowMetrics.dockBottomClearance)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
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
            .sheet(isPresented: $showAllCardsSheet) {
                AllWalletCardsSheet(
                    wallets: activeWallets,
                    archivedCount: archivedWallets.count,
                    selectedWalletId: $selectedWalletId,
                    isBalanceHidden: isBalanceHidden,
                    onOpenArchived: {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) {
                            showArchivedSheet = true
                        }
                    }
                )
            }
            .sheet(isPresented: $showArchivedSheet) {
                ArchivedWalletsSheet(
                    viewModel: viewModel,
                    selectedWalletId: $selectedWalletId,
                    isBalanceHidden: isBalanceHidden
                ) { restored in
                    feedbackCenter.showSuccess(
                        title: "Dompet Dipulihkan",
                        message: "\"\(restored.name)\" kembali aktif dan saldonya sudah dihitung kembali ke Total Saldo."
                    )
                }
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
                            syncSelectionIfNeeded()
                            feedbackCenter.showSuccess(
                                title: "Dompet Diarsipkan",
                                message: "\"\(wallet.name)\" disembunyikan dari daftar aktif. Saldo dan riwayat transaksi tetap aman dan bisa dipulihkan kapan saja."
                            )
                        } else {
                            feedbackCenter.showError(
                                title: "Gagal Mengarsipkan",
                                message: viewModel.errorMessage ?? "Tidak dapat mengarsipkan dompet ini."
                            )
                        }
                        walletToArchive = nil
                    }
                }
            } message: { wallet in
                if wallet.balanceIdr != 0 {
                    Text(
                        "Dompet \"\(wallet.name)\" masih memiliki saldo \(RupiahFormatter.string(from: wallet.balanceIdr, hidden: isBalanceHidden)). Jika diarsipkan, saldonya tidak ikut dihitung ke Total Saldo aktif, namun riwayat transaksi tetap aman dan dapat dipulihkan kapan saja."
                    )
                } else {
                    Text(
                        "Dompet \"\(wallet.name)\" akan disembunyikan dari daftar dompet aktif. Riwayat transaksi tetap tersimpan dan dapat dipulihkan kapan saja."
                    )
                }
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
            .navigationDestination(isPresented: $showGoalsTracker) {
                GoalsTrackerView()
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

            HStack(spacing: 10) {
                if !archivedWallets.isEmpty {
                    KosFlowCircleIconButton(
                        systemImage: "archivebox",
                        accessibilityLabel: "Lihat dompet diarsipkan"
                    ) {
                        showArchivedSheet = true
                    }
                }

                KosFlowCircleIconButton(
                    systemImage: "plus",
                    accessibilityLabel: "Tambah dompet baru"
                ) {
                    showAddSheet = true
                }
            }
        }
        .padding(.horizontal, KosFlowMetrics.screenPadding)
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

            if activeWallets.count >= 2 {
                KosFlowQuickActionButton(
                    title: "Transfer",
                    systemImage: "arrow.left.arrow.right"
                ) {
                    showTransferSheet = true
                }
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
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            showGoalsTracker = true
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
                    Text("Pantau akumulasi tabungan & target")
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

    private func syncSelectionIfNeeded() {
        if let selectedWalletId, activeWallets.contains(where: { $0.id == selectedWalletId }) {
            return
        }
        selectedWalletId = activeWallets.first(where: { $0.isDefault })?.id ?? activeWallets.first?.id
    }
}

struct WalletFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var feedbackCenter: KosFlowFeedbackCenter
    let viewModel: WalletsViewModel
    var editingWallet: WalletDTO? = nil

    @State private var type: WalletType = .bank
    @State private var selectedBrand: WalletBrand = WalletBrandCatalog.indonesianBanks[0]
    @State private var customName: String = ""
    @State private var cardNumberFormatted: String = ""
    @State private var initialBalanceText: String = "0"
    @State private var isDefault: Bool = false
    @State private var showAllBrandsSheet: Bool = false
    @State private var isSaving: Bool = false

    private var isEditing: Bool { editingWallet != nil }

    private var requiresCustomNameInput: Bool {
        type == .cash || selectedBrand.isCustomFallback
    }

    private var resolvedWalletName: String {
        if requiresCustomNameInput {
            return customName.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return selectedBrand.displayName
    }

    private var resolvedInstitutionCode: String {
        selectedBrand.code
    }

    private var resolvedCardDigits: String {
        guard type != .cash else { return "" }
        return WalletCardNumberFormatter.digitsOnly(from: cardNumberFormatted)
    }

    private var isCardNumberValid: Bool {
        let digits = resolvedCardDigits
        return digits.isEmpty || (digits.count >= 4 && digits.count <= 19)
    }

    private var isFormValid: Bool {
        !resolvedWalletName.isEmpty && isCardNumberValid
    }

    private var quickBrandsForType: [WalletBrand] {
        switch type {
        case .bank:
            // Top 6 popular Indonesian banks shown inline + button for full 16-bank directory
            return Array(WalletBrandCatalog.indonesianBanks.prefix(6))
        case .ewallet:
            return WalletBrandCatalog.brands(for: .ewallet)
        case .cash:
            return [WalletBrandCatalog.cashBrand]
        }
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: isEditing ? "Edit Dompet" : "Tambah Dompet",
            onClose: { dismiss() },
            errorMessage: viewModel.errorMessage,
            primaryTitle: isEditing ? "Simpan Perubahan" : "Simpan Dompet",
            primaryStyle: .dark,
            isPrimaryLoading: isSaving,
            isPrimaryDisabled: !isFormValid,
            onPrimaryTap: { Task { await save() } }
        ) {
            if !isEditing {
                KosFlowHeroAmountCard(
                    label: "Saldo Awal Dompet",
                    amountText: $initialBalanceText
                )
            }

            // Jenis Dompet + Pilihan Institusi (Bank / E-Wallet) + Nomor Kartu
            VStack(alignment: .leading, spacing: 16) {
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
                                    applyWalletTypeChange(walletType)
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
                                .frame(height: 66)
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

                if type != .cash {
                    KosFlowFieldDivider()

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(type == .bank ? "Pilih Bank" : "Pilih E-Wallet")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(KosFlowColors.textSecondary)

                            Spacer()

                            if type == .bank {
                                Button("Lihat Semua (\(WalletBrandCatalog.indonesianBanks.count))") {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    showAllBrandsSheet = true
                                }
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(KosFlowColors.accentPrimary)
                            }
                        }

                        // Selected bank card highlight when user picked one from full directory outside top 6
                        if type == .bank && !quickBrandsForType.contains(where: { $0.code == selectedBrand.code }) {
                            HStack(spacing: 10) {
                                WalletBrandLogoView(brand: selectedBrand, size: 32)
                                Text(selectedBrand.displayName)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(KosFlowColors.textPrimary)
                                Spacer()
                                Text("Dipilih")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(KosFlowColors.accentPrimary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(KosFlowColors.accentPrimary.opacity(0.12)))
                            }
                            .padding(10)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(KosFlowColors.bgInset)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .stroke(KosFlowColors.accentPrimary.opacity(0.45), lineWidth: 1)
                                    )
                            )
                        }

                        LazyVGrid(
                            columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())],
                            spacing: 10
                        ) {
                            ForEach(quickBrandsForType) { brand in
                                let isSelected = selectedBrand.code == brand.code
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                        selectedBrand = brand
                                        if !brand.isCustomFallback {
                                            customName = brand.displayName
                                        } else {
                                            customName = ""
                                        }
                                    }
                                } label: {
                                    VStack(spacing: 7) {
                                        WalletBrandLogoView(brand: brand, size: 34)
                                        Text(brand.displayName)
                                            .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                                            .foregroundStyle(isSelected ? KosFlowColors.accentPrimary : KosFlowColors.textPrimary)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.8)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .padding(.horizontal, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .fill(isSelected ? KosFlowColors.accentPrimary.opacity(0.10) : KosFlowColors.bgInset)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                    .stroke(
                                                        isSelected ? KosFlowColors.accentPrimary : KosFlowColors.borderSubtle,
                                                        lineWidth: isSelected ? 1.5 : 1
                                                    )
                                            )
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                if requiresCustomNameInput {
                    KosFlowFieldDivider()

                    VStack(alignment: .leading, spacing: 6) {
                        Text(type == .cash ? "Nama Dompet Tunai" : (type == .bank ? "Nama Bank" : "Nama E-Wallet"))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(KosFlowColors.textSecondary)

                        TextField(
                            type == .cash ? "Mis. Tunai Dompet, Kas Kos" : (type == .bank ? "Mis. Bank Syariah Daerah" : "Mis. Sakuku, AstraPay"),
                            text: $customName
                        )
                        .font(.system(size: 15, weight: .medium))
                        .padding(12)
                        .background(KosFlowColors.bgInset)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                        )
                    }
                }

                if type != .cash {
                    KosFlowFieldDivider()

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Nomor Kartu (Opsional)")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(KosFlowColors.textSecondary)
                            Spacer()
                            if !resolvedCardDigits.isEmpty && !isCardNumberValid {
                                Text("Min. 4 angka")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(KosFlowColors.semanticDanger)
                            }
                        }

                        HStack(spacing: 10) {
                            Image(systemName: "creditcard.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(KosFlowColors.textSecondary)

                            TextField("3745 6987 4096 3960", text: $cardNumberFormatted)
                                .keyboardType(.numberPad)
                                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                                .monospacedDigit()
                                .onChange(of: cardNumberFormatted) { _, newValue in
                                    let formatted = WalletCardNumberFormatter.formatted(newValue) ?? ""
                                    if formatted != newValue {
                                        cardNumberFormatted = formatted
                                    }
                                }

                            if !cardNumberFormatted.isEmpty {
                                Button {
                                    cardNumberFormatted = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 15))
                                        .foregroundStyle(KosFlowColors.textTertiary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(12)
                        .background(KosFlowColors.bgInset)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                        )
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
                        Text("Digunakan sebagai dompet utama saat mencatat transaksi.")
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
        .sheet(isPresented: $showAllBrandsSheet) {
            InstitutionBrandPickerSheet(
                walletType: type,
                selectedBrandCode: selectedBrand.code
            ) { chosenBrand in
                selectedBrand = chosenBrand
                if !chosenBrand.isCustomFallback {
                    customName = chosenBrand.displayName
                } else {
                    customName = ""
                }
            }
        }
        .onAppear {
            if let editingWallet {
                type = editingWallet.type
                selectedBrand = WalletBrandCatalog.resolve(for: editingWallet)
                customName = editingWallet.name
                cardNumberFormatted = WalletCardNumberFormatter.formatted(editingWallet.cardNumber) ?? ""
                isDefault = editingWallet.isDefault
            } else {
                type = .bank
                selectedBrand = WalletBrandCatalog.indonesianBanks[0]
                customName = selectedBrand.displayName
            }
        }
    }

    private func applyWalletTypeChange(_ newType: WalletType) {
        type = newType
        switch newType {
        case .bank:
            selectedBrand = WalletBrandCatalog.indonesianBanks[0]
            customName = selectedBrand.displayName
        case .ewallet:
            selectedBrand = WalletBrandCatalog.indonesianEWallets[0]
            customName = selectedBrand.displayName
        case .cash:
            selectedBrand = WalletBrandCatalog.cashBrand
            if customName.isEmpty || WalletBrandCatalog.allKnownBrands.contains(where: { $0.displayName == customName }) {
                customName = "Tunai"
            }
        }
    }

    private func save() async {
        guard isFormValid else { return }
        isSaving = true
        let ok: Bool
        let cardNumberPayload: String? = (type == .cash || resolvedCardDigits.isEmpty) ? nil : resolvedCardDigits
        if let editingWallet {
            ok = await viewModel.updateWallet(
                id: editingWallet.id,
                name: resolvedWalletName,
                type: type,
                institutionCode: resolvedInstitutionCode,
                cardNumber: cardNumberPayload ?? "",
                isDefault: isDefault
            )
        } else {
            let initialBalance = Int64(initialBalanceText) ?? 0
            ok = await viewModel.createWallet(
                name: resolvedWalletName,
                type: type,
                institutionCode: resolvedInstitutionCode,
                cardNumber: cardNumberPayload,
                initialBalanceIdr: initialBalance,
                isDefault: isDefault
            )
        }
        isSaving = false
        if ok {
            feedbackCenter.showSuccess(
                title: isEditing ? "Dompet Diperbarui" : "Dompet Ditambahkan",
                message: "Dompet \(resolvedWalletName) berhasil disimpan."
            )
            dismiss()
        }
    }
}

// MARK: - Full Bank / E-Wallet Brand Picker Sheet

private struct InstitutionBrandPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let walletType: WalletType
    let selectedBrandCode: String
    let onSelect: (WalletBrand) -> Void

    @State private var searchText: String = ""

    private var filteredBrands: [WalletBrand] {
        let all = WalletBrandCatalog.brands(for: walletType)
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return all }
        return all.filter { $0.displayName.lowercased().contains(q) || $0.code.lowercased().contains(q) }
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: walletType == .bank ? "Pilih Bank Indonesia" : "Pilih E-Wallet",
            onClose: { dismiss() }
        ) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textSecondary)

                TextField("Cari nama bank...", text: $searchText)
                    .font(.system(size: 14))
                    .textInputAutocapitalization(.never)

                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(KosFlowColors.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .background(KosFlowColors.bgCard)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
            )

            VStack(spacing: 0) {
                ForEach(Array(filteredBrands.enumerated()), id: \.element.id) { index, brand in
                    let isSelected = brand.code == selectedBrandCode
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        onSelect(brand)
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            WalletBrandLogoView(brand: brand, size: 38)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(brand.displayName)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(KosFlowColors.textPrimary)
                                if brand.isCustomFallback {
                                    Text("Masukkan nama secara manual")
                                        .font(.system(size: 12))
                                        .foregroundStyle(KosFlowColors.textSecondary)
                                }
                            }

                            Spacer()

                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 18))
                                    .foregroundStyle(KosFlowColors.accentPrimary)
                            }
                        }
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < filteredBrands.count - 1 {
                        KosFlowFieldDivider()
                            .padding(.leading, 68)
                    }
                }
            }
            .kosFlowCard(radius: 20, padding: 16)
        }
    }
}

// MARK: - All Wallet Cards Switcher Sheet

private struct AllWalletCardsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let wallets: [WalletDTO]
    let archivedCount: Int
    @Binding var selectedWalletId: String?
    let isBalanceHidden: Bool
    let onOpenArchived: () -> Void

    var body: some View {
        KosFlowSheetScaffold(
            title: "Semua Kartu & Dompet",
            onClose: { dismiss() }
        ) {
            VStack(spacing: 12) {
                ForEach(wallets) { wallet in
                    let brand = WalletBrandCatalog.resolve(for: wallet)
                    let isSelected = wallet.id == (selectedWalletId ?? wallets.first(where: { $0.isDefault })?.id ?? wallets.first?.id)
                    let cardText = WalletCardNumberFormatter.displayText(
                        cardNumber: wallet.cardNumber,
                        isHidden: isBalanceHidden
                    )

                    Button {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) {
                            selectedWalletId = wallet.id
                        }
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            WalletBrandLogoView(brand: brand, size: 42)

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(wallet.name)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(KosFlowColors.textPrimary)
                                        .lineLimit(1)

                                    if wallet.isDefault {
                                        Text("Default")
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(Color.white)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(KosFlowColors.accentPrimary)
                                            .clipShape(Capsule())
                                    }
                                }

                                if let cardText {
                                    Text(cardText)
                                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                                        .monospacedDigit()
                                        .foregroundStyle(KosFlowColors.textSecondary)
                                } else {
                                    Text(wallet.type.displayName)
                                        .font(.system(size: 12))
                                        .foregroundStyle(KosFlowColors.textSecondary)
                                }
                            }

                            Spacer(minLength: 8)

                            VStack(alignment: .trailing, spacing: 3) {
                                Text(RupiahFormatter.string(from: wallet.balanceIdr, hidden: isBalanceHidden))
                                    .font(.system(size: 14, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(KosFlowColors.textPrimary)
                                if isSelected {
                                    Text("Aktif")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(KosFlowColors.accentPrimary)
                                }
                            }
                        }
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(KosFlowColors.bgCard)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .stroke(
                                            isSelected ? KosFlowColors.accentPrimary : KosFlowColors.borderSubtle,
                                            lineWidth: isSelected ? 1.5 : 1
                                        )
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }

                if archivedCount > 0 {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        dismiss()
                        onOpenArchived()
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "archivebox.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(KosFlowColors.textSecondary)
                            Text("Dompet Diarsipkan (\(archivedCount))")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(KosFlowColors.textPrimary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(KosFlowColors.textTertiary)
                        }
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(KosFlowColors.bgInset)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                }
            }
        }
    }
}

// MARK: - Archived Wallets Restore Sheet

private struct ArchivedWalletsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: WalletsViewModel
    @Binding var selectedWalletId: String?
    let isBalanceHidden: Bool
    let onRestored: (WalletDTO) -> Void

    @State private var restoringWalletId: String?
    @State private var localError: String?

    private var archivedWallets: [WalletDTO] {
        viewModel.archivedWallets
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: "Dompet Diarsipkan",
            onClose: { dismiss() },
            errorMessage: localError
        ) {
            if archivedWallets.isEmpty {
                KosFlowEmptyStateCard(
                    icon: "archivebox",
                    title: "Tidak Ada Dompet Diarsipkan",
                    message: "Dompet yang Anda arsipkan akan tersimpan rapi di sini dan dapat dipulihkan kapan saja."
                )
            } else {
                VStack(spacing: 12) {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "info.circle.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(KosFlowColors.accentPrimary)
                            .padding(.top, 1)

                        Text("Saldo dompet di arsip tidak dihitung ke Total Saldo aktif. Ketuk Pulihkan untuk mengaktifkan kembali.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(KosFlowColors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(KosFlowColors.bgInset)
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                            )
                    )

                    ForEach(archivedWallets) { wallet in
                        let brand = WalletBrandCatalog.resolve(for: wallet)
                        let cardText = WalletCardNumberFormatter.displayText(
                            cardNumber: wallet.cardNumber,
                            isHidden: isBalanceHidden
                        )
                        let isRestoringThis = restoringWalletId == wallet.id

                        HStack(spacing: 12) {
                            WalletBrandLogoView(brand: brand, size: 42)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(wallet.name)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(KosFlowColors.textPrimary)
                                    .lineLimit(1)

                                Text(cardText ?? wallet.type.displayName)
                                    .font(
                                        cardText != nil
                                            ? .system(size: 12, weight: .medium, design: .monospaced)
                                            : .system(size: 12)
                                    )
                                    .monospacedDigit()
                                    .foregroundStyle(KosFlowColors.textSecondary)

                                Text(RupiahFormatter.string(from: wallet.balanceIdr, hidden: isBalanceHidden))
                                    .font(.system(size: 13, weight: .bold))
                                    .monospacedDigit()
                                    .foregroundStyle(KosFlowColors.textPrimary)
                                    .padding(.top, 1)
                            }

                            Spacer(minLength: 8)

                            Button {
                                Task { await restore(wallet) }
                            } label: {
                                Group {
                                    if isRestoringThis {
                                        ProgressView()
                                            .tint(KosFlowColors.accentPrimary)
                                    } else {
                                        Text("Pulihkan")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(KosFlowColors.accentPrimary)
                                    }
                                }
                                .padding(.horizontal, 14)
                                .frame(height: 34)
                                .background(Capsule().fill(KosFlowColors.accentPrimary.opacity(0.12)))
                            }
                            .buttonStyle(.plain)
                            .disabled(restoringWalletId != nil)
                        }
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(KosFlowColors.bgCard)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                                )
                        )
                    }
                }
            }
        }
    }

    private func restore(_ wallet: WalletDTO) async {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        localError = nil
        restoringWalletId = wallet.id
        let ok = await viewModel.restoreWallet(wallet)
        restoringWalletId = nil

        if ok {
            selectedWalletId = wallet.id
            dismiss()
            onRestored(wallet)
        } else {
            localError = viewModel.errorMessage ?? "Gagal memulihkan dompet."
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
