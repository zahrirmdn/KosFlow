import PhotosUI
import SwiftUI

struct DashboardView: View {
    let session: SessionViewModel
    @Binding var selectedTab: KosFlowTab

    @State private var viewModel = DashboardViewModel()
    @State private var txViewModel = TransactionsViewModel()

    @AppStorage("isBalanceHidden") private var isBalanceHidden = false
    @AppStorage("monthlyBudgetLimitIdr") private var monthlyBudgetLimitIdr: Int = 2_000_000

    @State private var showCreateTxSheet = false
    @State private var showQuickSplitSheet = false
    @State private var showShareWASheet = false
    @State private var showBudgetLimitSheet = false
    @State private var showPendingSheet = false
    @State private var showQuickVerifySheet = false
    @State private var showActiveDebtsSheet = false
    @State private var billToPay: RecurringBillDTO?
    @State private var selectedPersonalTx: TransactionDTO?

    private var firstName: String {
        session.userName.split(separator: " ").first.map(String.init) ?? session.userName
    }

    private static let monthHeaderFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "id_ID")
        formatter.timeZone = TimeZone(identifier: "Asia/Jakarta") ?? .current
        formatter.dateFormat = "MMMM yyyy"
        return formatter
    }()

    private var formattedPeriodSubtitle: String {
        Self.monthHeaderFormatter.string(from: Date())
    }

    private var monthlyActualExpense: Int64 {
        if let budgets = viewModel.budgetsSummary, budgets.totalExpectedExpenseIdr > 0 {
            return budgets.totalActualExpenseIdr
        }
        return viewModel.summary?.monthlyExpenseIdr ?? 0
    }

    private var monthlyBudgetTarget: Int64 {
        if let budgets = viewModel.budgetsSummary, budgets.totalExpectedExpenseIdr > 0 {
            return budgets.totalExpectedExpenseIdr
        }
        return Int64(max(monthlyBudgetLimitIdr, 1))
    }

    private var isBudgetOver: Bool {
        if let budgets = viewModel.budgetsSummary, budgets.totalExpectedExpenseIdr > 0 {
            return budgets.status == .overBudget
        }
        return monthlyActualExpense > Int64(monthlyBudgetLimitIdr)
    }

    private var budgetProgress: Double {
        let limit = max(monthlyBudgetTarget, 1)
        return Double(monthlyActualExpense) / Double(limit)
    }

    private var groupedTransactions: [TransactionDateGroup] {
        TransactionDateGroup.group(Array(viewModel.recentTransactions.prefix(12)))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: KosFlowMetrics.sectionSpacing) {
                    topBar

                    if viewModel.isOfflineMode {
                        KosFlowOfflineBanner()
                    }

                    if let errorMessage = viewModel.errorMessage {
                        KosFlowErrorBanner(message: errorMessage) {
                            Task { await viewModel.load() }
                        }
                    }

                    if viewModel.isLoading && viewModel.summary == nil {
                        KosFlowSkeletonCard(height: 184)
                        KosFlowSkeletonCard(height: 124)
                        KosFlowSkeletonCard(height: 160)
                    } else {
                        balanceSummaryCard
                        quickActionRow
                        monthlyBudgetCard
                        upcomingBillsStrip
                        recentTransactionsSection
                    }
                }
                .padding(.horizontal, KosFlowMetrics.screenPadding)
                .padding(.top, 12)
                .padding(.bottom, KosFlowMetrics.dockBottomClearance)
            }
            .background(KosFlowColors.bgCanvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .refreshable {
                await viewModel.load()
            }
            .task {
                await viewModel.load()
            }
            .onChange(of: session.paydayDay) { _, _ in
                Task { await viewModel.load() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .kosFlowTransactionsDidChange)) { _ in
                Task { await viewModel.load() }
            }
            .sheet(item: $selectedPersonalTx) { tx in
                TransactionDetailSheet(
                    transaction: tx,
                    walletName: viewModel.walletName(for: tx.walletId)
                ) {
                    Task { await viewModel.load() }
                }
            }
            .sheet(isPresented: $showCreateTxSheet, onDismiss: {
                Task { await viewModel.load() }
            }) {
                CreateTransactionSheet(viewModel: txViewModel)
            }
            .sheet(isPresented: $showQuickSplitSheet, onDismiss: {
                Task { await viewModel.load() }
            }) {
                DashboardQuickSplitSheet(
                    groups: viewModel.groups,
                    wallets: viewModel.wallets,
                    currentUserId: session.userId,
                    onOpenGroupsTab: {
                        showQuickSplitSheet = false
                        selectedTab = .groups
                    },
                    onOpenWalletsTab: {
                        showQuickSplitSheet = false
                        selectedTab = .wallets
                    }
                )
            }
            .sheet(isPresented: $showShareWASheet) {
                DashboardShareWASheet(
                    groups: viewModel.groups,
                    onOpenGroupsTab: {
                        showShareWASheet = false
                        selectedTab = .groups
                    }
                )
            }
            .sheet(isPresented: $showBudgetLimitSheet) {
                MonthlyBudgetLimitSheet(monthlyBudgetLimitIdr: $monthlyBudgetLimitIdr)
            }
            .sheet(isPresented: $showPendingSheet, onDismiss: {
                Task { await viewModel.load() }
            }) {
                PendingNotificationsSheet(viewModel: viewModel)
            }
            .sheet(isPresented: $showQuickVerifySheet, onDismiss: {
                Task { await viewModel.load() }
            }) {
                QuickVerifyOCRSheet(wallets: viewModel.wallets)
            }
            .sheet(isPresented: $showActiveDebtsSheet, onDismiss: {
                Task { await viewModel.load() }
            }) {
                ActiveDebtsSheet(
                    groups: viewModel.groups,
                    currentUserId: session.userId,
                    onPaid: {
                        Task { await viewModel.load() }
                    }
                )
            }
            .sheet(item: $billToPay) { bill in
                PayBillSheet(
                    bill: bill,
                    monthKey: viewModel.billsMonthKey,
                    wallets: viewModel.wallets
                ) { walletId, amountIdr, note in
                    await viewModel.payBill(
                        billId: bill.id,
                        walletId: walletId,
                        amountIdr: amountIdr,
                        note: note
                    )
                }
            }
        }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack(spacing: 12) {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                    selectedTab = .profile
                }
            } label: {
                HStack(spacing: 10) {
                    KosFlowAvatarBadge(
                        name: session.userName,
                        avatarUrl: session.userAvatarUrl,
                        size: 40
                    )
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Halo, \(firstName)")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(KosFlowColors.textPrimary)
                            .lineLimit(1)
                        Text(formattedPeriodSubtitle)
                            .font(.system(size: 12, weight: .regular))
                            .foregroundStyle(KosFlowColors.textSecondary)
                            .lineLimit(1)
                    }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Buka profil \(session.userName)")

            Spacer(minLength: 8)

            HStack(spacing: 10) {
                KosFlowCircleIconButton(
                    systemImage: "qrcode.viewfinder",
                    accessibilityLabel: "Verifikasi cepat bukti transfer"
                ) {
                    showQuickVerifySheet = true
                }

                KosFlowCircleIconButton(
                    systemImage: "bell.fill",
                    accessibilityLabel: "Notifikasi pelunasan pending",
                    badgeCount: viewModel.totalPendingCount
                ) {
                    showPendingSheet = true
                }
            }
        }
    }

    // MARK: - Balance Summary Card

    private var balanceSummaryCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Total Saldo Dompet")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(KosFlowColors.textSecondary)

                HStack(alignment: .center, spacing: 12) {
                    Text(
                        RupiahFormatter.string(
                            from: viewModel.summary?.totalWalletBalanceIdr ?? 0,
                            hidden: isBalanceHidden
                        )
                    )
                    .font(.system(size: 32, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(KosFlowColors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                    Spacer(minLength: 8)

                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.easeInOut(duration: 0.18)) {
                            isBalanceHidden.toggle()
                        }
                    } label: {
                        Image(systemName: isBalanceHidden ? "eye.slash" : "eye")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(KosFlowColors.textSecondary)
                            .frame(width: 36, height: 36)
                            .background(KosFlowColors.bgInset)
                            .clipShape(Circle())
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isBalanceHidden ? "Tampilkan saldo" : "Sembunyikan saldo")
                }
            }

            HStack(spacing: 12) {
                insetStatTile(
                    title: "Piutang Talangan",
                    amountIdr: viewModel.summary?.totalReceivableIdr ?? 0,
                    amountColor: (viewModel.summary?.totalReceivableIdr ?? 0) > 0
                        ? KosFlowColors.semanticSuccess
                        : KosFlowColors.textPrimary
                )

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showActiveDebtsSheet = true
                } label: {
                    insetStatTile(
                        title: "Utang Aktif",
                        amountIdr: viewModel.summary?.totalPayableIdr ?? 0,
                        amountColor: (viewModel.summary?.totalPayableIdr ?? 0) > 0
                            ? KosFlowColors.semanticDanger
                            : KosFlowColors.textPrimary,
                        showChevron: (viewModel.summary?.totalPayableIdr ?? 0) > 0
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .kosFlowCard(radius: 26, padding: 20)
    }

    private func insetStatTile(
        title: String,
        amountIdr: Int64,
        amountColor: Color,
        showChevron: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(KosFlowColors.textSecondary)
                    .lineLimit(1)

                if showChevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(KosFlowColors.semanticDanger)
                }
            }

            Text(RupiahFormatter.string(from: amountIdr, hidden: isBalanceHidden))
                .font(.system(size: 18, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(amountColor)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: KosFlowMetrics.insetRadius, style: .continuous)
                .fill(KosFlowColors.bgInset)
        )
    }

    // MARK: - 3-Column Quick Action Row

    private var quickActionRow: some View {
        HStack(spacing: 12) {
            KosFlowQuickActionButton(
                title: "Catat",
                systemImage: "plus.circle.fill"
            ) {
                txViewModel.wallets = viewModel.wallets
                if let cats = viewModel.budgetsSummary?.categories {
                    txViewModel.categories = cats
                }
                showCreateTxSheet = true
            }

            KosFlowQuickActionButton(
                title: "Patungan",
                systemImage: "person.2.fill"
            ) {
                showQuickSplitSheet = true
            }

            KosFlowQuickActionButton(
                title: "Tagih WA",
                systemImage: "square.and.arrow.up"
            ) {
                showShareWASheet = true
            }
        }
    }

    // MARK: - Striped Progress Card (Beban Pribadi Bulan Ini -> BudgetAnalyticsView)

    private var monthlyBudgetCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            NavigationLink {
                BudgetAnalyticsView(initialMonth: viewModel.summary?.periodMonth)
            } label: {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("Beban Pribadi Bulan Ini")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(KosFlowColors.textPrimary)
                        Spacer()
                        Text(isBudgetOver ? "Melebihi Batas" : "Sesuai Rencana")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(isBudgetOver ? KosFlowColors.semanticDanger : KosFlowColors.accentPrimary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(
                                (isBudgetOver ? KosFlowColors.semanticDanger : KosFlowColors.accentPrimary)
                                    .opacity(0.12)
                            )
                            .clipShape(Capsule())
                    }

                    StripedProgressBar(progress: budgetProgress)

                    HStack {
                        Text("Terpakai")
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(KosFlowColors.textSecondary)

                        Spacer()

                        Text(
                            "\(RupiahFormatter.string(from: monthlyActualExpense, hidden: isBalanceHidden)) / \(RupiahFormatter.string(from: monthlyBudgetTarget, hidden: isBalanceHidden))"
                        )
                        .font(.system(size: 13, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(KosFlowColors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    }

                    HStack {
                        Text("Buka Perencanaan & Analitik 5-Bucket")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(KosFlowColors.accentPrimary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(KosFlowColors.accentPrimary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Rectangle()
                .fill(KosFlowColors.borderSubtle)
                .frame(height: 1)

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showBudgetLimitSheet = true
            } label: {
                HStack {
                    Text("Atur batas bulanan")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(KosFlowColors.textPrimary)
                    Spacer()
                    Image(systemName: "arrow.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(KosFlowColors.accentPrimary)
                }
                .frame(minHeight: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .kosFlowCard(radius: KosFlowMetrics.cardRadius, padding: 18)
    }

    // MARK: - Tagihan Terdekat Strip (Maks 3 Tagihan Belum Lunas)

    private var upcomingBillsStrip: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Tagihan Terdekat")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)

                Spacer()

                NavigationLink {
                    BillsTrackerView()
                } label: {
                    Text("Kelola Semua")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(KosFlowColors.accentPrimary)
                        .frame(minHeight: 36)
                }
            }

            if viewModel.upcomingBills.isEmpty {
                NavigationLink {
                    BillsTrackerView()
                } label: {
                    HStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(KosFlowColors.accentPrimary.opacity(0.12))
                                .frame(width: 38, height: 38)
                            Image(systemName: viewModel.allBillsCount == 0 ? "calendar.badge.plus" : "checkmark.circle.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(KosFlowColors.accentPrimary)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(viewModel.allBillsCount == 0 ? "Atur Tagihan & Cicilan Rutin" : "Semua Tagihan Bulan Ini Lunas")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(KosFlowColors.textPrimary)
                            Text(viewModel.allBillsCount == 0 ? "Dapatkan pengingat otomatis H-1 jatuh tempo" : "Ketuk untuk kelola tagihan dan cicilan rutin")
                                .font(.system(size: 12))
                                .foregroundStyle(KosFlowColors.textSecondary)
                        }

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(KosFlowColors.textTertiary)
                    }
                    .kosFlowCard(radius: 20, padding: 14)
                }
                .buttonStyle(.plain)
            } else {
                VStack(spacing: 0) {
                    let topBills = Array(viewModel.upcomingBills.prefix(3))
                    ForEach(Array(topBills.enumerated()), id: \.element.id) { index, bill in
                        let isOverdue = bill.monthStatus == .overdue
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill((isOverdue ? KosFlowColors.semanticDanger : KosFlowColors.semanticWarning).opacity(0.14))
                                    .frame(width: 38, height: 38)
                                Image(systemName: bill.billType == .bill ? "bolt.fill" : "creditcard.fill")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(isOverdue ? KosFlowColors.semanticDanger : KosFlowColors.semanticWarning)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(bill.title)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(KosFlowColors.textPrimary)
                                    .lineLimit(1)

                                HStack(spacing: 6) {
                                    Text("Tgl \(bill.dueDay)")
                                        .foregroundStyle(KosFlowColors.textSecondary)
                                    if isOverdue {
                                        Text("• Terlambat")
                                            .foregroundStyle(KosFlowColors.semanticDanger)
                                    }
                                }
                                .font(.system(size: 12, weight: .medium))
                            }

                            Spacer(minLength: 8)

                            Text(RupiahFormatter.string(from: bill.amountIdr, hidden: isBalanceHidden))
                                .font(.system(size: 14, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(KosFlowColors.textPrimary)
                                .lineLimit(1)

                            Button("Bayar") {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                billToPay = bill
                            }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 12)
                            .frame(height: 32)
                            .background(KosFlowColors.accentPrimary)
                            .clipShape(Capsule())
                        }
                        .padding(.vertical, 8)

                        if index < topBills.count - 1 {
                            KosFlowFieldDivider()
                                .padding(.leading, 50)
                        }
                    }
                }
                .kosFlowCard(radius: 20, padding: 14)
            }
        }
    }

    // MARK: - Transaksi Terbaru

    private var recentTransactionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Transaksi Terbaru")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)

                Spacer()

                NavigationLink {
                    TransactionsView()
                } label: {
                    Text("Lihat Semua")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(KosFlowColors.accentPrimary)
                        .frame(minHeight: 36)
                }
            }

            if viewModel.recentTransactions.isEmpty {
                KosFlowEmptyStateCard(
                    icon: "tray",
                    title: "Belum Ada Transaksi",
                    message: "Catat pemasukan, pengeluaran, atau patungan kos pertama Anda.",
                    actionTitle: viewModel.wallets.isEmpty ? "Buat Dompet Dulu" : "Catat Transaksi"
                ) {
                    if viewModel.wallets.isEmpty {
                        selectedTab = .wallets
                    } else {
                        txViewModel.wallets = viewModel.wallets
                        showCreateTxSheet = true
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(groupedTransactions) { dateGroup in
                        VStack(alignment: .leading, spacing: 8) {
                            GroupedTransactionSectionHeader(title: dateGroup.title)

                            ForEach(Array(dateGroup.items.enumerated()), id: \.element.id) { index, tx in
                                if tx.type == .groupSplit {
                                    NavigationLink {
                                        SplitTransactionDetailView(
                                            transactionId: tx.id,
                                            currentUserId: session.userId,
                                            onSettlementSubmitted: {
                                                Task { await viewModel.load() }
                                            }
                                        )
                                    } label: {
                                        KosFlowTransactionRow(
                                            transaction: tx,
                                            isBalanceHidden: isBalanceHidden,
                                            walletName: viewModel.walletName(for: tx.walletId)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        selectedPersonalTx = tx
                                    } label: {
                                        KosFlowTransactionRow(
                                            transaction: tx,
                                            isBalanceHidden: isBalanceHidden,
                                            walletName: viewModel.walletName(for: tx.walletId)
                                        )
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }

                                if index < dateGroup.items.count - 1 {
                                    Rectangle()
                                        .fill(KosFlowColors.borderSubtle)
                                        .frame(height: 1)
                                        .padding(.leading, 52)
                                }
                            }
                        }
                    }
                }
                .kosFlowCard(radius: KosFlowMetrics.cardRadius, padding: 18)
            }
        }
    }
}

// MARK: - Supporting Sheets for Dashboard

struct MonthlyBudgetLimitSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var monthlyBudgetLimitIdr: Int

    @State private var limitText: String = ""

    private let presets: [Int64] = [1_500_000, 2_000_000, 3_000_000, 5_000_000]

    private var parsedLimit: Int {
        Int(limitText) ?? 0
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: "Atur Batas Bulanan",
            onClose: { dismiss() },
            primaryTitle: "Simpan Batas Bulanan",
            primaryStyle: .dark,
            isPrimaryDisabled: parsedLimit <= 0,
            onPrimaryTap: {
                if parsedLimit > 0 {
                    monthlyBudgetLimitIdr = parsedLimit
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    dismiss()
                }
            }
        ) {
            KosFlowHeroAmountCard(
                label: "Batas Beban Pribadi Bulanan",
                amountText: $limitText
            )

            VStack(alignment: .leading, spacing: 12) {
                Text("Pilih Nominal Cepat")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(KosFlowColors.textSecondary)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(presets, id: \.self) { preset in
                        let isSelected = Int64(parsedLimit) == preset
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            limitText = String(preset)
                        } label: {
                            Text(RupiahFormatter.string(from: preset))
                                .font(.system(size: 13, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(isSelected ? Color.white : KosFlowColors.textPrimary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(isSelected ? KosFlowColors.accentPrimary : KosFlowColors.bgInset)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                KosFlowFieldDivider()

                Text("Hanya menghitung porsi pribadi Anda, tanpa terdistorsi oleh nominal talangan anggota kos.")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)
            }
            .kosFlowCard(radius: 20, padding: 16)
        }
        .onAppear {
            limitText = String(monthlyBudgetLimitIdr)
        }
    }
}

struct PendingNotificationsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var feedbackCenter: KosFlowFeedbackCenter
    let viewModel: DashboardViewModel

    @AppStorage("isBalanceHidden") private var isBalanceHidden = false
    @State private var itemToReject: DashboardViewModel.PendingNotificationItem?
    @State private var isWorking = false

    private var defaultWalletId: String? {
        viewModel.wallets.first(where: { $0.isDefault })?.id ?? viewModel.wallets.first?.id
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: "Pelunasan Pending",
            onClose: { dismiss() },
            errorMessage: viewModel.errorMessage
        ) {
            if viewModel.pendingSettlements.isEmpty {
                KosFlowEmptyStateCard(
                    icon: "bell.badge",
                    title: "Tidak Ada Pelunasan Pending",
                    message: "Semua pengajuan transfer dari grup kos Anda sudah selesai diproses."
                )
            } else {
                ForEach(viewModel.pendingSettlements) { entry in
                    let item = entry.item
                    KosFlowRichStatusCard(
                        icon: "checkmark.shield.fill",
                        iconTint: KosFlowColors.semanticWarning,
                        iconBackground: KosFlowColors.semanticWarning.opacity(0.14),
                        title: "\(item.fromDisplayName) ke \(item.toDisplayName)",
                        subtitle: item.settlement.note ?? "Pengajuan pelunasan",
                        amountText: RupiahFormatter.string(
                            from: item.settlement.amountIdr,
                            hidden: isBalanceHidden
                        ),
                        dateText: KosFlowDateHelper.shortDate(from: item.settlement.createdAt),
                        footerLeftText: entry.groupName
                    ) {
                        if item.viewerRole == .creditor {
                            HStack(spacing: 8) {
                                Button("Tolak") {
                                    itemToReject = entry
                                }
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(KosFlowColors.semanticDanger)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(KosFlowColors.semanticDanger.opacity(0.12))
                                .clipShape(Capsule())
                                .disabled(isWorking)

                                Button("Konfirmasi") {
                                    Task {
                                        isWorking = true
                                        let ok = await viewModel.confirmSettlement(
                                            settlementId: item.settlement.id,
                                            toWalletId: defaultWalletId
                                        )
                                        isWorking = false
                                        if ok {
                                            feedbackCenter.showSuccess(
                                                title: "Pelunasan Dikonfirmasi",
                                                message: "Transfer dari \(item.fromDisplayName) sebesar \(RupiahFormatter.string(from: item.settlement.amountIdr)) telah dikonfirmasi."
                                            )
                                        } else {
                                            feedbackCenter.showError(
                                                title: "Gagal Mengonfirmasi",
                                                message: viewModel.errorMessage ?? "Gagal mengonfirmasi pelunasan."
                                            )
                                        }
                                    }
                                }
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(KosFlowColors.accentPrimary)
                                .clipShape(Capsule())
                                .disabled(isWorking)
                            }
                        } else {
                            Text("Menunggu Konfirmasi")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(KosFlowColors.semanticWarning)
                        }
                    }
                }
            }
        }
        .sheet(item: $itemToReject) { entry in
            RejectSettlementSheet(
                fromDisplayName: entry.item.fromDisplayName,
                amountIdr: entry.item.settlement.amountIdr
            ) { reason in
                let ok = await viewModel.rejectSettlement(
                    settlementId: entry.item.settlement.id,
                    reason: reason
                )
                if ok {
                    feedbackCenter.showSuccess(
                        title: "Pelunasan Ditolak",
                        message: "Pengajuan transfer dari \(entry.item.fromDisplayName) telah ditolak."
                    )
                }
                return ok
            }
        }
    }
}

struct QuickVerifyOCRSheet: View {
    @Environment(\.dismiss) private var dismiss
    let wallets: [WalletDTO]

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var ocrExtractedAmountIdr: Int64?
    @State private var ocrRawSnippet: String?
    @State private var matches: [MatchCandidateItemDTO] = []
    @State private var selectedWalletId: String = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var successMessage: String?

    var body: some View {
        KosFlowSheetScaffold(
            title: "Quick Verify",
            onClose: { dismiss() },
            errorMessage: errorMessage
        ) {
            if let successMessage {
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
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("Verifikasi Bukti Transfer")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)
                Text("Pilih screenshot mutasi/transfer untuk mencocokkan pelunasan pending secara otomatis.")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)

                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Label("Pilih Screenshot Bukti Transfer", systemImage: "doc.text.viewfinder")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(KosFlowColors.accentPrimary)
                        .clipShape(Capsule())
                }

                if let ocrExtractedAmountIdr {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Nominal Terdeteksi: \(RupiahFormatter.string(from: ocrExtractedAmountIdr))")
                            .font(.system(size: 14, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(KosFlowColors.accentPrimary)
                        if let ocrRawSnippet {
                            Text(ocrRawSnippet)
                                .font(.system(size: 12, weight: .regular))
                                .foregroundStyle(KosFlowColors.textSecondary)
                                .lineLimit(2)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(KosFlowColors.bgInset)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .kosFlowCard(radius: 20, padding: 18)

            if isLoading {
                ProgressView("Memindai dan mencocokkan nominal...")
                    .frame(maxWidth: .infinity)
                    .padding()
            } else if ocrExtractedAmountIdr != nil && matches.isEmpty {
                KosFlowEmptyStateCard(
                    icon: "magnifyingglass",
                    title: "Belum Ada Tagihan Cocok",
                    message: "Tidak ditemukan pelunasan pending yang cocok dengan nominal tersebut."
                )
            } else {
                ForEach(matches) { candidate in
                    KosFlowRichStatusCard(
                        icon: "checkmark.seal.fill",
                        iconTint: candidate.exactMatch ? KosFlowColors.accentPrimary : KosFlowColors.semanticWarning,
                        iconBackground: (candidate.exactMatch ? KosFlowColors.accentPrimary : KosFlowColors.semanticWarning).opacity(0.14),
                        title: "\(candidate.fromDisplayName) ke \(candidate.toDisplayName)",
                        subtitle: candidate.exactMatch ? "Nominal cocok persis" : "Selisih \(RupiahFormatter.string(from: candidate.amountDiffIdr))",
                        amountText: RupiahFormatter.string(from: candidate.settlement.amountIdr),
                        dateText: KosFlowDateHelper.shortDate(from: candidate.settlement.createdAt),
                        footerLeftText: candidate.groupName
                    ) {
                        if candidate.viewerRole == .creditor {
                            Button("Konfirmasi") {
                                Task { await confirmCandidate(candidate.settlement.id) }
                            }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(KosFlowColors.accentPrimary)
                            .clipShape(Capsule())
                        } else {
                            Text("Menunggu Konfirmasi")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(KosFlowColors.semanticWarning)
                        }
                    }
                }
            }
        }
        .onAppear {
            selectedWalletId = wallets.first(where: { $0.isDefault })?.id ?? wallets.first?.id ?? ""
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task { await scanPhoto(newItem) }
        }
    }

    private func scanPhoto(_ item: PhotosPickerItem) async {
        errorMessage = nil
        successMessage = nil
        isLoading = true
        defer { isLoading = false }

        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                errorMessage = "Gagal memuat gambar bukti transfer."
                return
            }
            let parsed = try await TransferOCRParser.parse(imageData: data)
            ocrExtractedAmountIdr = parsed.extractedAmountIdr
            ocrRawSnippet = parsed.rawSnippet

            if let uiImage = UIImage(data: data) {
                Task {
                    _ = await ImageUploadService.shared.uploadReceiptImage(uiImage)
                }
            }

            let response = try await APIClient.shared.matchSettlementCandidates(
                amountIdr: parsed.extractedAmountIdr
            )
            matches = response.exactMatches + response.nearMatches
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func confirmCandidate(_ settlementId: String) async {
        errorMessage = nil
        isLoading = true
        defer { isLoading = false }

        do {
            _ = try await APIClient.shared.confirmSettlement(
                settlementId: settlementId,
                toWalletId: selectedWalletId.isEmpty ? nil : selectedWalletId
            )
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            matches.removeAll { $0.settlement.id == settlementId }
            successMessage = "Pelunasan berhasil dikonfirmasi."
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct DashboardQuickSplitSheet: View {
    @Environment(\.dismiss) private var dismiss
    let groups: [GroupDTO]
    let wallets: [WalletDTO]
    let currentUserId: String?
    let onOpenGroupsTab: () -> Void
    let onOpenWalletsTab: () -> Void

    @State private var selectedGroupId: String = ""
    @State private var detailViewModel: GroupDetailViewModel?
    @State private var isLoadingMembers = false

    var body: some View {
        Group {
            if groups.isEmpty {
                KosFlowSheetScaffold(title: "Catat Patungan", onClose: { dismiss() }) {
                    KosFlowEmptyStateCard(
                        icon: "person.3",
                        title: "Belum Ada Grup Kos",
                        message: "Buat atau gabung grup kos terlebih dahulu untuk mencatat patungan.",
                        actionTitle: "Buka Grup Kos",
                        action: onOpenGroupsTab
                    )
                }
            } else if wallets.isEmpty {
                KosFlowSheetScaffold(title: "Catat Patungan", onClose: { dismiss() }) {
                    KosFlowEmptyStateCard(
                        icon: "wallet.bifold",
                        title: "Belum Ada Dompet",
                        message: "Tambahkan minimal satu dompet terlebih dahulu untuk menalangi patungan.",
                        actionTitle: "Buka Dompet",
                        action: onOpenWalletsTab
                    )
                }
            } else if let detailVM = detailViewModel, !isLoadingMembers {
                GroupSplitExpenseSheet(
                    viewModel: detailVM,
                    currentUserId: currentUserId,
                    availableGroups: groups,
                    selectedGroupId: $selectedGroupId,
                    onSelectGroup: { newGroup in
                        Task { await loadGroup(newGroup) }
                    }
                )
            } else {
                KosFlowSheetScaffold(title: "Catat Patungan", onClose: { dismiss() }) {
                    KosFlowSkeletonCard(height: 150)
                    KosFlowSkeletonCard(height: 180)
                }
            }
        }
        .task {
            if selectedGroupId.isEmpty, let first = groups.first {
                selectedGroupId = first.id
                await loadGroup(first)
            }
        }
    }

    private func loadGroup(_ group: GroupDTO) async {
        isLoadingMembers = true
        let vm = GroupDetailViewModel(group: group)
        await vm.load()
        detailViewModel = vm
        isLoadingMembers = false
    }
}

struct DashboardShareWASheet: View {
    @Environment(\.dismiss) private var dismiss
    let groups: [GroupDTO]
    let onOpenGroupsTab: () -> Void

    @AppStorage("kosflow_payment_account_info") private var paymentAccountInfo: String = ""
    @State private var selectedGroupId: String = ""
    @State private var detailViewModel: GroupDetailViewModel?
    @State private var isLoading = false

    var body: some View {
        KosFlowSheetScaffold(
            title: "Tagih via WhatsApp",
            onClose: { dismiss() }
        ) {
            if groups.isEmpty {
                KosFlowEmptyStateCard(
                    icon: "person.3",
                    title: "Belum Ada Grup Kos",
                    message: "Buat atau gabung grup kos untuk membagikan ringkasan tagihan ke WhatsApp.",
                    actionTitle: "Buka Grup Kos",
                    action: onOpenGroupsTab
                )
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Pilih Grup Kos")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(groups) { group in
                                let isSelected = group.id == selectedGroupId
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    selectedGroupId = group.id
                                    Task { await loadGroup(group) }
                                } label: {
                                    Text(group.name)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(isSelected ? Color.white : KosFlowColors.textPrimary)
                                        .padding(.horizontal, 14)
                                        .frame(height: 38)
                                        .background(
                                            Capsule()
                                                .fill(isSelected ? KosFlowColors.accentPrimary : KosFlowColors.bgInset)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    KosFlowFieldDivider()

                    Text("Rekening / E-Wallet Anda")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)

                    TextField("Mis. BCA 1234567890", text: $paymentAccountInfo)
                        .font(.system(size: 14))
                        .padding(12)
                        .background(KosFlowColors.bgInset)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .kosFlowCard(radius: 20, padding: 16)

                if isLoading {
                    KosFlowSkeletonCard(height: 160)
                } else if let vm = detailViewModel {
                    let summaryText = vm.buildShareSummaryText(paymentAccountInfo: paymentAccountInfo)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Pratinjau Pesan")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(KosFlowColors.textSecondary)

                        Text(summaryText)
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(KosFlowColors.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .background(KosFlowColors.bgInset)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .kosFlowCard(radius: 20, padding: 16)

                    ShareLink(
                        item: summaryText,
                        subject: Text("Tagihan Patungan \(vm.group.name)")
                    ) {
                        Label("Kirim via WhatsApp / Share", systemImage: "square.and.arrow.up")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .background(
                                Capsule()
                                    .fill(
                                        LinearGradient(
                                            colors: [KosFlowColors.surfaceDarkStart, KosFlowColors.surfaceDarkEnd],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                            )
                    }
                }
            }
        }
        .task {
            if selectedGroupId.isEmpty, let first = groups.first {
                selectedGroupId = first.id
                await loadGroup(first)
            }
        }
    }

    private func loadGroup(_ group: GroupDTO) async {
        isLoading = true
        let vm = GroupDetailViewModel(group: group)
        await vm.load()
        detailViewModel = vm
        isLoading = false
    }
}
