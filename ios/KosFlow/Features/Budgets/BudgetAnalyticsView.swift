import SwiftUI

struct BudgetAnalyticsView: View {
    @State private var viewModel: BudgetAnalyticsViewModel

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
                        budgetOverviewCard(summary)
                        goalsShortcutCard
                        categoryBreakdownSection(summary)
                    }

                    if let analytics = viewModel.analytics {
                        topSpendingSection(analytics, summary: viewModel.budgetsSummary)
                    }
                }
            }
            .padding(.horizontal, KosFlowMetrics.screenPadding)
            .padding(.top, 12)
            .padding(.bottom, KosFlowMetrics.dockBottomClearance)
        }
        .background(KosFlowColors.bgCanvas.ignoresSafeArea())
        .navigationTitle("Perencanaan & Analitik")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(KosFlowColors.bgCanvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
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
        .onReceive(NotificationCenter.default.publisher(for: .kosFlowTransactionsDidChange)) { _ in
            Task { await viewModel.load() }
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

    // MARK: - Ringkasan Anggaran Hero Card

    private struct OverviewStatusAppearance {
        let title: String
        let foreground: Color
        let background: Color
    }

    private func resolveOverviewStatus(_ summary: BudgetsSummaryResponse) -> OverviewStatusAppearance {
        if summary.totalExpectedExpenseIdr <= 0 {
            return OverviewStatusAppearance(
                title: "Target Belum Diatur",
                foreground: KosFlowColors.textSecondary,
                background: KosFlowColors.bgInset
            )
        }
        if summary.totalActualExpenseIdr > summary.totalExpectedExpenseIdr {
            return OverviewStatusAppearance(
                title: "Melebihi Batas",
                foreground: KosFlowColors.semanticDanger,
                background: KosFlowColors.semanticDanger.opacity(0.12)
            )
        }
        return OverviewStatusAppearance(
            title: "Sesuai Rencana",
            foreground: KosFlowColors.accentPrimary,
            background: KosFlowColors.accentPrimary.opacity(0.12)
        )
    }

    private func budgetOverviewCard(_ summary: BudgetsSummaryResponse) -> some View {
        let statusUI = resolveOverviewStatus(summary)
        let hasOutflowTarget = summary.totalExpectedExpenseIdr > 0
        let heroProgress: Double = hasOutflowTarget
            ? Double(summary.totalActualExpenseIdr) / Double(summary.totalExpectedExpenseIdr)
            : 0.0

        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .center, spacing: 8) {
                    Text("Ringkasan Anggaran")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.9)

                    Spacer(minLength: 6)

                    Text(statusUI.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(statusUI.foreground)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(statusUI.background)
                        .clipShape(Capsule())
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }

                Text("Berbasis porsi pengeluaran pribadi")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)
                    .lineLimit(1)
            }

            // 2 Sub-Kartu Inset: Sisa Bulan Lalu & Sisa Anggaran
            HStack(spacing: 10) {
                insetMetricTile(
                    title: "Sisa Bulan Lalu",
                    value: RupiahFormatter.string(from: summary.rolloverBalanceIdr),
                    tint: KosFlowColors.textPrimary
                )

                insetMetricTile(
                    title: "Sisa Anggaran",
                    value: hasOutflowTarget
                        ? RupiahFormatter.string(from: summary.totalRemainingExpenseIdr)
                        : "Belum diatur",
                    tint: !hasOutflowTarget
                        ? KosFlowColors.textSecondary
                        : (summary.totalRemainingExpenseIdr < 0 ? KosFlowColors.semanticDanger : KosFlowColors.semanticSuccess)
                )
            }

            // 1 Hero Progress Bar (Total Keluar Aktual vs Total Target)
            if hasOutflowTarget {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Total Keluar")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(KosFlowColors.textSecondary)
                        Spacer()
                        Text(
                            "\(RupiahFormatter.string(from: summary.totalActualExpenseIdr)) / \(RupiahFormatter.string(from: summary.totalExpectedExpenseIdr))"
                        )
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(
                            summary.totalActualExpenseIdr > summary.totalExpectedExpenseIdr
                                ? KosFlowColors.semanticDanger
                                : KosFlowColors.textPrimary
                        )
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    }

                    StripedProgressBar(progress: heroProgress)
                }
            } else {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    preselectedCategoryId = nil
                    showEditBudgetSheet = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(KosFlowColors.accentPrimary)
                        Text("Atur target bulanan untuk mulai memantau progres")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(KosFlowColors.textSecondary)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(KosFlowColors.textTertiary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(KosFlowColors.bgInset)
                    )
                }
                .buttonStyle(.plain)
            }

            KosFlowFieldDivider()

            VStack(spacing: 12) {
                ForEach(summary.buckets) { bucketItem in
                    compactBucketProgressRow(bucketItem)
                }
            }
        }
        .kosFlowCard(radius: 24, padding: 18)
    }

    // MARK: - Standalone Shortcut Card (Tabungan & Target)

    private var goalsShortcutCard: some View {
        NavigationLink {
            GoalsTrackerView()
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(KosFlowColors.accentPrimary.opacity(0.12))
                        .frame(width: 40, height: 40)
                    Image(systemName: "target")
                        .font(.system(size: 17, weight: .semibold))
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

    private func compactBucketProgressRow(_ item: BucketSummaryDTO) -> some View {
        let hasTarget = item.expectedIdr > 0
        let isOver = hasTarget && item.bucket != .income && item.actualIdr > item.expectedIdr
        let progressRatio: Double = hasTarget
            ? min(max(Double(item.actualIdr) / Double(item.expectedIdr), 0), 1)
            : (item.actualIdr > 0 ? 1.0 : 0.0)

        let barColor: Color = {
            if !hasTarget { return KosFlowColors.textTertiary.opacity(0.38) }
            return isOver ? KosFlowColors.semanticDanger : KosFlowColors.accentPrimary
        }()

        let iconColor: Color = {
            if !hasTarget { return KosFlowColors.textSecondary }
            return isOver ? KosFlowColors.semanticDanger : KosFlowColors.accentPrimary
        }()

        let bucketTitle = item.bucket == .debt ? "Cicilan" : item.bucket.displayName

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: item.bucket.systemImage)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(iconColor)
                    .frame(width: 18, alignment: .center)

                Text(bucketTitle)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)

                Spacer()

                Text(
                    "\(RupiahFormatter.string(from: item.actualIdr)) / \(RupiahFormatter.string(from: item.expectedIdr))"
                )
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(isOver ? KosFlowColors.semanticDanger : KosFlowColors.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(KosFlowColors.bgInset)
                    if progressRatio > 0 {
                        Capsule()
                            .fill(barColor)
                            .frame(width: max(8, geo.size.width * progressRatio))
                    }
                }
            }
            .frame(height: 5)
        }
    }

    // MARK: - Category Breakdown (Tap to Edit)

    private func categoryBreakdownSection(_ summary: BudgetsSummaryResponse) -> some View {
        let activeRows = summary.categories.filter { $0.expectedIdr > 0 || $0.actualIdr > 0 }
        let uncategorized = viewModel.analytics?.categories.first(where: { $0.categoryId == nil && $0.totalIdr > 0 })

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Anggaran per Kategori")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)
                Spacer()
                Button("Atur Target Anggaran") {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    preselectedCategoryId = activeRows.first?.categoryId
                    showEditBudgetSheet = true
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(KosFlowColors.accentPrimary)
                .disabled(summary.categories.isEmpty)
            }

            if activeRows.isEmpty && uncategorized == nil {
                KosFlowEmptyStateCard(
                    icon: "chart.bar.doc.horizontal",
                    title: "Target Kategori Belum Diatur",
                    message: "Tetapkan anggaran bulanan per kategori untuk memantau seluruh pos secara otomatis.",
                    actionTitle: "Atur Target Sekarang"
                ) {
                    preselectedCategoryId = nil
                    showEditBudgetSheet = true
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(activeRows.enumerated()), id: \.element.id) { index, cat in
                        let catIsOver = cat.expectedIdr > 0 && cat.bucket != .income && cat.actualIdr > cat.expectedIdr
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            preselectedCategoryId = cat.categoryId
                            showEditBudgetSheet = true
                        } label: {
                            HStack(spacing: 12) {
                                ZStack {
                                    Circle()
                                        .fill(
                                            catIsOver
                                                ? KosFlowColors.semanticDanger.opacity(0.12)
                                                : KosFlowColors.accentPrimary.opacity(0.10)
                                        )
                                        .frame(width: 38, height: 38)
                                    Image(systemName: cat.icon)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(
                                            catIsOver
                                                ? KosFlowColors.semanticDanger
                                                : KosFlowColors.accentPrimary
                                        )
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(cat.categoryName)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(KosFlowColors.textPrimary)
                                        .lineLimit(1)
                                    Text(cat.bucket == .debt ? "Cicilan" : cat.bucket.displayName)
                                        .font(.system(size: 12))
                                        .foregroundStyle(KosFlowColors.textSecondary)
                                }

                                Spacer()

                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(RupiahFormatter.string(from: cat.actualIdr))
                                        .font(.system(size: 14, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(
                                            catIsOver
                                                ? KosFlowColors.semanticDanger
                                                : KosFlowColors.textPrimary
                                        )
                                    if cat.expectedIdr > 0 {
                                        Text("Target \(RupiahFormatter.string(from: cat.expectedIdr))")
                                            .font(.system(size: 11))
                                            .monospacedDigit()
                                            .foregroundStyle(KosFlowColors.textTertiary)
                                    } else {
                                        Text("Atur Target")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(KosFlowColors.accentPrimary)
                                    }
                                }
                            }
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if index < activeRows.count - 1 || uncategorized != nil {
                            KosFlowFieldDivider()
                                .padding(.leading, 50)
                        }
                    }

                    if let uncategorized {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            preselectedCategoryId = nil
                            showEditBudgetSheet = true
                        } label: {
                            HStack(spacing: 12) {
                                ZStack {
                                    Circle()
                                        .fill(KosFlowColors.bgInset)
                                        .frame(width: 38, height: 38)
                                    Image(systemName: uncategorized.icon)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(KosFlowColors.textSecondary)
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(uncategorized.categoryName)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(KosFlowColors.textPrimary)
                                        .lineLimit(1)
                                    Text("Belum berkategori • Lengkapi target")
                                        .font(.system(size: 12))
                                        .foregroundStyle(KosFlowColors.textSecondary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(RupiahFormatter.string(from: uncategorized.totalIdr))
                                        .font(.system(size: 14, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(KosFlowColors.textPrimary)
                                    Text("Atur Target")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(KosFlowColors.accentPrimary)
                                }
                            }
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .kosFlowCard(radius: 24, padding: 16)
            }
        }
    }

    // MARK: - Top Spending Analytics

    private func rankAccentColor(for index: Int) -> Color {
        switch index {
        case 0:
            return KosFlowColors.accentPrimary
        case 1:
            return Color(light: Color(hex: 0x475569), dark: Color(hex: 0x94A3B8))
        case 2:
            return Color(light: Color(hex: 0x64748B), dark: Color(hex: 0x788496))
        default:
            return KosFlowColors.textSecondary
        }
    }

    private func topSpendingSection(
        _ analytics: MonthlyAnalyticsResponse,
        summary: BudgetsSummaryResponse?
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Pengeluaran Terbesar")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)
                Spacer()
                Text(RupiahFormatter.string(from: analytics.totalSpendingIdr))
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
                    ForEach(Array(analytics.categories.enumerated()), id: \.element.id) { index, item in
                        let progress = Double(item.percentageBps) / 10_000.0
                        let rankAccent = rankAccentColor(for: index)
                        let hasCategoryTarget = item.categoryId.flatMap { id in
                            summary?.categories.first(where: { $0.categoryId == id })?.expectedIdr
                        } ?? 0 > 0

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            preselectedCategoryId = item.categoryId
                            showEditBudgetSheet = true
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 10) {
                                    ZStack {
                                        Circle()
                                            .fill(rankAccent.opacity(index < 3 ? 0.14 : 0.10))
                                            .frame(width: 36, height: 36)
                                        Image(systemName: item.icon)
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundStyle(rankAccent)
                                    }

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.categoryName)
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundStyle(KosFlowColors.textPrimary)
                                            .lineLimit(1)
                                        HStack(spacing: 6) {
                                            Text(item.bucket == .debt ? "Cicilan" : item.bucket.displayName)
                                                .font(.system(size: 11))
                                                .foregroundStyle(KosFlowColors.textSecondary)

                                            if item.categoryId == nil || !hasCategoryTarget {
                                                Text("• Lengkapi target")
                                                    .font(.system(size: 11, weight: .medium))
                                                    .foregroundStyle(KosFlowColors.accentPrimary)
                                            }
                                        }
                                    }

                                    Spacer()

                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text(RupiahFormatter.string(from: item.totalIdr))
                                            .font(.system(size: 14, weight: .semibold))
                                            .monospacedDigit()
                                            .foregroundStyle(KosFlowColors.textPrimary)
                                        Text(formatPercentage(bps: item.percentageBps))
                                            .font(.system(size: 11, weight: .semibold))
                                            .monospacedDigit()
                                            .foregroundStyle(rankAccent)
                                    }
                                }

                                GeometryReader { geo in
                                    let fillWidth = max(12, geo.size.width * min(max(progress, 0), 1))
                                    ZStack(alignment: .leading) {
                                        Capsule()
                                            .fill(KosFlowColors.bgInset)
                                        Capsule()
                                            .fill(rankAccent)
                                            .frame(width: fillWidth)
                                    }
                                }
                                .frame(height: 6)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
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
        let parts = monthKey.split(separator: "-")
        guard parts.count == 2,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              (1...12).contains(month) else {
            return monthKey
        }

        let monthNames = [
            "Januari", "Februari", "Maret", "April", "Mei", "Juni",
            "Juli", "Agustus", "September", "Oktober", "November", "Desember",
        ]
        return "\(monthNames[month - 1]) \(year)"
    }
}

// MARK: - Edit Category Budget Sheet (Soft Tactile Minimalism)

struct EditCategoryBudgetSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var feedbackCenter: KosFlowFeedbackCenter
    let viewModel: BudgetAnalyticsViewModel
    let categories: [CategoryBudgetBreakdownDTO]
    var initialCategoryId: String? = nil

    @State private var selectedCategoryId: String = ""
    @State private var amountText: String = ""
    @State private var isSaving: Bool = false

    private var displayedCategories: [CategoryBudgetBreakdownDTO] {
        let live = viewModel.budgetsSummary?.categories ?? []
        return live.isEmpty ? categories : live
    }

    private var selectedCategory: CategoryBudgetBreakdownDTO? {
        displayedCategories.first(where: { $0.categoryId == selectedCategoryId })
            ?? preferredInitialCategory(in: displayedCategories)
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
            if viewModel.isLoading && displayedCategories.isEmpty {
                KosFlowSkeletonCard(height: 120)
                KosFlowSkeletonCard(height: 200)
            } else {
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
                        ForEach(displayedCategories) { category in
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
                                        Text(category.bucket == .debt ? "Cicilan" : category.bucket.displayName)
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

                    KosFlowFieldDivider()

                    Text("Total batas beban bulanan di Beranda otomatis dihitung dari target pos Pengeluaran, Tagihan, dan Cicilan.")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(KosFlowColors.textSecondary)
                }
                .kosFlowCard(radius: 20, padding: 16)
            }
        }
        .onAppear {
            syncInitialSelectionIfNeeded()
        }
        .task {
            if displayedCategories.isEmpty {
                await viewModel.load()
                syncInitialSelectionIfNeeded()
            }
        }
    }

    private func preferredInitialCategory(
        in list: [CategoryBudgetBreakdownDTO]
    ) -> CategoryBudgetBreakdownDTO? {
        if let initialCategoryId,
           let match = list.first(where: { $0.categoryId == initialCategoryId }) {
            return match
        }
        return list.first(where: {
            $0.bucket == .expense || $0.bucket == .bill || $0.bucket == .debt
        }) ?? list.first
    }

    private func syncInitialSelectionIfNeeded() {
        guard selectedCategoryId.isEmpty,
              let target = preferredInitialCategory(in: displayedCategories)
        else { return }
        selectedCategoryId = target.categoryId
        amountText = target.expectedIdr > 0 ? String(target.expectedIdr) : ""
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
            feedbackCenter.showSuccess(
                title: "Target Disimpan",
                message: "Anggaran kategori '\(selectedCategory.categoryName)' sebesar \(RupiahFormatter.string(from: max(0, parsedAmount))) berhasil diperbarui."
            )
            dismiss()
        }
    }
}
