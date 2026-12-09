import SwiftUI

struct BudgetAnalyticsView: View {
    @State private var viewModel: BudgetAnalyticsViewModel
    @AppStorage("isBalanceHidden") private var isBalanceHidden = false

    @State private var showEditBudgetSheet = false
    @State private var preselectedCategoryId: String? = nil

    init(initialMonth: String? = nil) {
        self._viewModel = State(initialValue: BudgetAnalyticsViewModel(initialMonth: initialMonth))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: KosFlowMetrics.sectionSpacing) {
                monthSelectorCard

                if viewModel.isOfflineMode {
                    KosFlowOfflineBanner()
                }

                if let errorMessage = viewModel.errorMessage {
                    KosFlowErrorBanner(message: errorMessage) {
                        Task { await viewModel.load() }
                    }
                }

                if viewModel.isLoading && viewModel.budgetsSummary == nil {
                    KosFlowSkeletonCard(height: 180)
                    KosFlowSkeletonCard(height: 220)
                    KosFlowSkeletonCard(height: 160)
                } else {
                    if let summary = viewModel.budgetsSummary {
                        fiveBucketOverviewCard(summary)
                        categoryBreakdownSection(summary)
                    }

                    if let analytics = viewModel.analytics {
                        topSpendingSection(analytics)
                    }
                }
            }
            .padding(.horizontal, KosFlowMetrics.screenPadding)
            .padding(.top, 12)
            .padding(.bottom, KosFlowMetrics.dockBottomClearance)
        }
        .background(KosFlowColors.bgCanvas.ignoresSafeArea())
        .navigationTitle("Perencanaan & Analitik")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    preselectedCategoryId = nil
                    showEditBudgetSheet = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .fontWeight(.semibold)
                }
                .disabled((viewModel.budgetsSummary?.categories ?? []).isEmpty)
            }
        }
        .refreshable {
            await viewModel.load()
        }
        .task {
            await viewModel.load()
        }
        .sheet(isPresented: $showEditBudgetSheet) {
            if let summary = viewModel.budgetsSummary {
                EditCategoryBudgetSheet(
                    viewModel: viewModel,
                    categories: summary.categories,
                    initialCategoryId: preselectedCategoryId
                )
            }
        }
    }

    // MARK: - Month Selector

    private var monthSelectorCard: some View {
        HStack {
            KosFlowCircleIconButton(
                systemImage: "chevron.left",
                accessibilityLabel: "Bulan sebelumnya"
            ) {
                Task { await viewModel.shiftMonth(by: -1) }
            }

            Spacer()

            VStack(spacing: 2) {
                Text("Periode Anggaran")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(KosFlowColors.textSecondary)
                Text(formattedMonthTitle(viewModel.selectedMonth))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)
            }

            Spacer()

            KosFlowCircleIconButton(
                systemImage: "chevron.right",
                accessibilityLabel: "Bulan berikutnya"
            ) {
                Task { await viewModel.shiftMonth(by: 1) }
            }
        }
        .kosFlowCard(radius: 20, padding: 12)
    }

    // MARK: - 5-Bucket Cashflow Summary Card

    private func fiveBucketOverviewCard(_ summary: BudgetsSummaryResponse) -> some View {
        let isOver = summary.status == .overBudget

        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Ringkasan 5-Bucket")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textPrimary)
                    Text("Realisasi pengeluaran berbasis porsi pribadi")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(KosFlowColors.textSecondary)
                }

                Spacer()

                Text(summary.status.displayName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isOver ? KosFlowColors.semanticDanger : KosFlowColors.accentPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        (isOver ? KosFlowColors.semanticDanger : KosFlowColors.accentPrimary)
                            .opacity(0.12)
                    )
                    .clipShape(Capsule())
            }

            // Rollover + Total Pengeluaran inset tiles
            HStack(spacing: 10) {
                insetMetricTile(
                    title: "Rollover Saldo Awal",
                    value: RupiahFormatter.string(from: summary.rolloverBalanceIdr, hidden: isBalanceHidden),
                    tint: KosFlowColors.textPrimary
                )

                insetMetricTile(
                    title: "Sisa Target Keluar",
                    value: RupiahFormatter.string(from: summary.totalRemainingExpenseIdr, hidden: isBalanceHidden),
                    tint: summary.totalRemainingExpenseIdr < 0
                        ? KosFlowColors.semanticDanger
                        : KosFlowColors.semanticSuccess
                )
            }

            KosFlowFieldDivider()

            VStack(spacing: 14) {
                ForEach(summary.buckets) { bucketItem in
                    bucketProgressRow(bucketItem)
                }
            }

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                preselectedCategoryId = nil
                showEditBudgetSheet = true
            } label: {
                HStack {
                    Text("Atur Target Anggaran")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(KosFlowColors.accentPrimary)
                    Spacer()
                    Image(systemName: "arrow.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(KosFlowColors.accentPrimary)
                }
                .padding(.top, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            KosFlowFieldDivider()

            NavigationLink {
                GoalsTrackerView()
            } label: {
                HStack {
                    Label("Tabungan & Target (Pos Tabungan)", systemImage: "target")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .kosFlowCard(radius: 24, padding: 18)
    }

    private func insetMetricTile(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(KosFlowColors.textSecondary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 16, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: KosFlowMetrics.insetRadius, style: .continuous)
                .fill(KosFlowColors.bgInset)
        )
    }

    private func bucketProgressRow(_ item: BucketSummaryDTO) -> some View {
        let progress: Double = item.expectedIdr > 0
            ? Double(item.actualIdr) / Double(item.expectedIdr)
            : (item.actualIdr > 0 ? 1.0 : 0.0)
        let isOver = item.status == .overBudget

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: item.bucket.systemImage)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isOver ? KosFlowColors.semanticDanger : KosFlowColors.accentPrimary)

                Text(item.bucket.displayName)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)

                Spacer()

                Text(
                    "\(RupiahFormatter.string(from: item.actualIdr, hidden: isBalanceHidden)) / \(RupiahFormatter.string(from: item.expectedIdr, hidden: isBalanceHidden))"
                )
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(isOver ? KosFlowColors.semanticDanger : KosFlowColors.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
            }

            StripedProgressBar(progress: progress)
        }
    }

    // MARK: - Category Breakdown (Tap to Edit)

    private func categoryBreakdownSection(_ summary: BudgetsSummaryResponse) -> some View {
        let activeRows = summary.categories.filter { $0.expectedIdr > 0 || $0.actualIdr > 0 }

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Anggaran per Kategori")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)
                Spacer()
                Button("Ubah Target") {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    preselectedCategoryId = activeRows.first?.categoryId
                    showEditBudgetSheet = true
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(KosFlowColors.accentPrimary)
            }

            if activeRows.isEmpty {
                KosFlowEmptyStateCard(
                    icon: "chart.bar.doc.horizontal",
                    title: "Target Kategori Belum Diatur",
                    message: "Tetapkan anggaran bulanan per kategori untuk memantau 5 bucket secara otomatis.",
                    actionTitle: "Atur Target Sekarang"
                ) {
                    preselectedCategoryId = nil
                    showEditBudgetSheet = true
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(activeRows.enumerated()), id: \.element.id) { index, cat in
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            preselectedCategoryId = cat.categoryId
                            showEditBudgetSheet = true
                        } label: {
                            HStack(spacing: 12) {
                                ZStack {
                                    Circle()
                                        .fill(KosFlowColors.bgInset)
                                        .frame(width: 38, height: 38)
                                    Image(systemName: cat.icon)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(
                                            cat.status == .overBudget
                                                ? KosFlowColors.semanticDanger
                                                : KosFlowColors.accentPrimary
                                        )
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(cat.categoryName)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(KosFlowColors.textPrimary)
                                        .lineLimit(1)
                                    Text(cat.bucket.displayName)
                                        .font(.system(size: 12))
                                        .foregroundStyle(KosFlowColors.textSecondary)
                                }

                                Spacer()

                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(RupiahFormatter.string(from: cat.actualIdr, hidden: isBalanceHidden))
                                        .font(.system(size: 14, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(
                                            cat.status == .overBudget
                                                ? KosFlowColors.semanticDanger
                                                : KosFlowColors.textPrimary
                                        )
                                    Text("Target \(RupiahFormatter.string(from: cat.expectedIdr, hidden: isBalanceHidden))")
                                        .font(.system(size: 11))
                                        .monospacedDigit()
                                        .foregroundStyle(KosFlowColors.textTertiary)
                                }
                            }
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if index < activeRows.count - 1 {
                            KosFlowFieldDivider()
                                .padding(.leading, 50)
                        }
                    }
                }
                .kosFlowCard(radius: 24, padding: 16)
            }
        }
    }

    // MARK: - Top Spending Analytics

    private func topSpendingSection(_ analytics: MonthlyAnalyticsResponse) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Pengeluaran Terbesar")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)
                Spacer()
                Text(RupiahFormatter.string(from: analytics.totalSpendingIdr, hidden: isBalanceHidden))
                    .font(.system(size: 14, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(KosFlowColors.textSecondary)
            }

            if analytics.categories.isEmpty {
                KosFlowEmptyStateCard(
                    icon: "chart.pie",
                    title: "Belum Ada Pengeluaran",
                    message: "Pengeluaran pribadi dan porsi patungan bulan ini akan diranking di sini."
                )
            } else {
                VStack(spacing: 14) {
                    ForEach(analytics.categories) { item in
                        let progress = Double(item.percentageBps) / 10_000.0
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 10) {
                                ZStack {
                                    Circle()
                                        .fill(KosFlowColors.bgInset)
                                        .frame(width: 36, height: 36)
                                    Image(systemName: item.icon)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(KosFlowColors.textPrimary)
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.categoryName)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(KosFlowColors.textPrimary)
                                        .lineLimit(1)
                                    Text(item.bucket.displayName)
                                        .font(.system(size: 11))
                                        .foregroundStyle(KosFlowColors.textSecondary)
                                }

                                Spacer()

                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(RupiahFormatter.string(from: item.totalIdr, hidden: isBalanceHidden))
                                        .font(.system(size: 14, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(KosFlowColors.textPrimary)
                                    Text(formatPercentage(bps: item.percentageBps))
                                        .font(.system(size: 11, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(KosFlowColors.accentPrimary)
                                }
                            }

                            GeometryReader { geo in
                                let fillWidth = max(12, geo.size.width * min(max(progress, 0), 1))
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(KosFlowColors.bgInset)
                                    Capsule()
                                        .fill(KosFlowColors.accentPrimary)
                                        .frame(width: fillWidth)
                                }
                            }
                            .frame(height: 8)
                        }
                    }
                }
                .kosFlowCard(radius: 24, padding: 18)
            }
        }
    }

    private func formatPercentage(bps: Int) -> String {
        let whole = bps / 100
        let tenths = (bps % 100) / 10
        return "\(whole),\(tenths)%"
    }

    private func formattedMonthTitle(_ monthKey: String) -> String {
        let inputFormatter = DateFormatter()
        inputFormatter.dateFormat = "yyyy-MM"
        inputFormatter.locale = Locale(identifier: "en_US_POSIX")
        guard let date = inputFormatter.date(from: monthKey) else { return monthKey }

        let outputFormatter = DateFormatter()
        outputFormatter.locale = Locale(identifier: "id_ID")
        outputFormatter.dateFormat = "MMMM yyyy"
        return outputFormatter.string(from: date).capitalized
    }
}

// MARK: - Edit Category Budget Sheet (Soft Tactile Minimalism)

struct EditCategoryBudgetSheet: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: BudgetAnalyticsViewModel
    let categories: [CategoryBudgetBreakdownDTO]
    var initialCategoryId: String? = nil

    @State private var selectedCategoryId: String = ""
    @State private var amountText: String = ""
    @State private var isSaving: Bool = false

    private var selectedCategory: CategoryBudgetBreakdownDTO? {
        categories.first(where: { $0.categoryId == selectedCategoryId }) ?? categories.first
    }

    private var parsedAmount: Int64 {
        Int64(amountText) ?? 0
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: "Atur Target Kategori",
            onClose: { dismiss() },
            errorMessage: viewModel.errorMessage,
            primaryTitle: "Simpan Target Anggaran",
            primaryStyle: .dark,
            isPrimaryLoading: isSaving,
            isPrimaryDisabled: selectedCategory == nil,
            onPrimaryTap: { Task { await save() } }
        ) {
            KosFlowHeroAmountCard(
                label: "Target \(selectedCategory?.categoryName ?? "Kategori")",
                amountText: $amountText
            )

            VStack(alignment: .leading, spacing: 12) {
                Text("Pilih Kategori")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(KosFlowColors.textSecondary)

                LazyVGrid(
                    columns: [GridItem(.flexible()), GridItem(.flexible())],
                    spacing: 10
                ) {
                    ForEach(categories) { category in
                        let isSelected = category.categoryId == selectedCategoryId
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            selectedCategoryId = category.categoryId
                            amountText = category.expectedIdr > 0 ? String(category.expectedIdr) : ""
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: category.icon)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(isSelected ? Color.white : KosFlowColors.textPrimary)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(category.categoryName)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(isSelected ? Color.white : KosFlowColors.textPrimary)
                                        .lineLimit(1)
                                    Text(category.bucket.displayName)
                                        .font(.system(size: 10))
                                        .foregroundStyle(isSelected ? Color.white.opacity(0.8) : KosFlowColors.textSecondary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 10)
                            .frame(height: 46)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(isSelected ? KosFlowColors.accentPrimary : KosFlowColors.bgInset)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(
                                                isSelected ? KosFlowColors.accentPrimary : KosFlowColors.borderSubtle,
                                                lineWidth: 1
                                            )
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .kosFlowCard(radius: 20, padding: 16)
        }
        .onAppear {
            if let initialCategoryId,
               let match = categories.first(where: { $0.categoryId == initialCategoryId }) {
                selectedCategoryId = match.categoryId
                amountText = match.expectedIdr > 0 ? String(match.expectedIdr) : ""
            } else if let first = categories.first {
                selectedCategoryId = first.categoryId
                amountText = first.expectedIdr > 0 ? String(first.expectedIdr) : ""
            }
        }
    }

    private func save() async {
        guard let selectedCategory else { return }
        isSaving = true
        let ok = await viewModel.updateCategoryBudgets(
            items: [
                UpsertBudgetItemRequest(
                    categoryId: selectedCategory.categoryId,
                    expectedAmountIdr: max(0, parsedAmount)
                ),
            ]
        )
        isSaving = false
        if ok {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
        }
    }
}
