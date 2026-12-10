import SwiftUI

enum GoalAreaFilter: String, CaseIterable, Identifiable {
    case all = "Semua"
    case finance = "Keuangan"
    case career = "Karier"
    case lifestyle = "Gaya Hidup"
    case education = "Pendidikan"
    case health = "Kesehatan"

    var id: String { rawValue }
}

struct GoalsTrackerView: View {
    @State private var viewModel = GoalsViewModel()
    @AppStorage("isBalanceHidden") private var isBalanceHidden = false

    @State private var selectedArea: GoalAreaFilter = .all
    @State private var selectedStatusFilter: GoalStatus? = nil
    @State private var showCreateSheet = false
    @State private var goalToContribute: FinancialGoalDTO?

    private var filteredGoals: [FinancialGoalDTO] {
        viewModel.goals.filter { goal in
            let matchesArea = selectedArea == .all || goal.areaOfLife.caseInsensitiveCompare(selectedArea.rawValue) == .orderedSame
            let matchesStatus = selectedStatusFilter == nil || goal.status == selectedStatusFilter
            return matchesArea && matchesStatus
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: KosFlowMetrics.sectionSpacing) {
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
                    KosFlowSkeletonCard(height: 140)
                } else {
                    summaryCard
                    filterChipsSection
                    goalsListSection
                }
            }
            .padding(.horizontal, KosFlowMetrics.screenPadding)
            .padding(.top, 12)
            .padding(.bottom, KosFlowMetrics.dockBottomClearance)
        }
        .background(KosFlowColors.bgCanvas.ignoresSafeArea())
        .navigationTitle("Tabungan & Target")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showCreateSheet = true
                } label: {
                    Image(systemName: "plus")
                        .fontWeight(.semibold)
                }
            }
        }
        .refreshable {
            await viewModel.load()
        }
        .task {
            await viewModel.load()
        }
        .sheet(isPresented: $showCreateSheet) {
            GoalFormSheet(viewModel: viewModel)
        }
        .sheet(item: $goalToContribute) { goal in
            ContributeGoalSheet(goal: goal, viewModel: viewModel)
        }
    }

    // MARK: - Akumulasi Tabungan & Investasi Card

    private var summaryCard: some View {
        let totalAccumulated = viewModel.summary?.totalAccumulatedIdr ?? 0
        let monthlyTarget = viewModel.summary?.monthlySavingTargetIdr ?? 0
        let monthlyActual = viewModel.summary?.monthlySavingActualIdr ?? 0
        let monthlyProgress: Double = monthlyTarget > 0
            ? Double(monthlyActual) / Double(monthlyTarget)
            : (monthlyActual > 0 ? 1.0 : 0.0)

        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Akumulasi Tabungan & Investasi")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(KosFlowColors.textSecondary)

                HStack(alignment: .center, spacing: 12) {
                    Text(RupiahFormatter.string(from: totalAccumulated, hidden: isBalanceHidden))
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

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Setoran Pos Tabungan (\(viewModel.selectedMonth))")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)
                    Spacer()
                    Text(
                        "\(RupiahFormatter.string(from: monthlyActual, hidden: isBalanceHidden)) / \(RupiahFormatter.string(from: monthlyTarget, hidden: isBalanceHidden))"
                    )
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(KosFlowColors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                }

                StripedProgressBar(progress: monthlyProgress)
            }

            HStack(spacing: 12) {
                insetStatTile(
                    title: "Target Aktif",
                    value: "\(viewModel.summary?.activeGoalsCount ?? 0)",
                    color: KosFlowColors.accentPrimary
                )
                insetStatTile(
                    title: "Target Tercapai",
                    value: "\(viewModel.summary?.completedGoalsCount ?? 0)",
                    color: KosFlowColors.semanticSuccess
                )
            }
        }
        .kosFlowCard(radius: 26, padding: 20)
    }

    private func insetStatTile(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(KosFlowColors.textSecondary)
            Text(value)
                .font(.system(size: 18, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: KosFlowMetrics.insetRadius, style: .continuous)
                .fill(KosFlowColors.bgInset)
        )
    }

    // MARK: - Filter Chips

    private var filterChipsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(GoalAreaFilter.allCases) { area in
                        let isSelected = selectedArea == area
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                selectedArea = area
                            }
                        } label: {
                            Text(area.rawValue)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(isSelected ? Color.white : KosFlowColors.textPrimary)
                                .padding(.horizontal, 14)
                                .frame(height: 36)
                                .background(
                                    Capsule()
                                        .fill(isSelected ? KosFlowColors.accentPrimary : KosFlowColors.bgCard)
                                        .overlay(
                                            Capsule()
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

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    statusFilterChip(title: "Semua Status", status: nil)
                    ForEach(GoalStatus.allCases) { status in
                        statusFilterChip(title: status.displayName, status: status)
                    }
                }
            }
        }
    }

    private func statusFilterChip(title: String, status: GoalStatus?) -> some View {
        let isSelected = selectedStatusFilter == status
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                selectedStatusFilter = status
            }
        } label: {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isSelected ? KosFlowColors.accentPrimary : KosFlowColors.textSecondary)
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(
                    Capsule()
                        .fill(isSelected ? KosFlowColors.accentPrimary.opacity(0.12) : KosFlowColors.bgInset)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Goals List

    private var goalsListSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            if filteredGoals.isEmpty {
                KosFlowEmptyStateCard(
                    icon: "target",
                    title: "Belum Ada Target",
                    message: "Buat target tabungan, dana darurat, investasi, atau target hidup Anda di sini.",
                    actionTitle: "Buat Target Baru"
                ) {
                    showCreateSheet = true
                }
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(filteredGoals) { goal in
                        goalCard(goal)
                    }
                }
            }
        }
    }

    private func goalCard(_ goal: FinancialGoalDTO) -> some View {
        let progress = Double(goal.progressBps) / 10_000.0
        let statusColor = goalStatusColor(goal.status)
        let deadlineText = GoalDeadlineHelper.remainingLabel(from: goal.deadlineDate)

        return VStack(alignment: .leading, spacing: 12) {
            NavigationLink {
                GoalDetailView(goalId: goal.id, viewModel: viewModel)
            } label: {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Text(goal.areaOfLife)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(KosFlowColors.textSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(KosFlowColors.bgInset)
                            .clipShape(Capsule())

                        Text(goal.status.displayName)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(statusColor)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(statusColor.opacity(0.12))
                            .clipShape(Capsule())

                        Spacer()

                        if let deadlineText {
                            Text(deadlineText)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(KosFlowColors.textTertiary)
                        }
                    }

                    Text(goal.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textPrimary)
                        .multilineTextAlignment(.leading)

                    StripedProgressBar(progress: progress)

                    HStack(alignment: .center) {
                        if goal.targetAmountIdr > 0 {
                            Text(
                                "\(RupiahFormatter.string(from: goal.currentAmountIdr, hidden: isBalanceHidden)) / \(RupiahFormatter.string(from: goal.targetAmountIdr, hidden: isBalanceHidden))"
                            )
                            .font(.system(size: 13, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(KosFlowColors.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        } else {
                            let doneCount = goal.steps.filter(\.isCompleted).count
                            Text("\(doneCount)/\(goal.steps.count) langkah selesai")
                                .font(.system(size: 13, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(KosFlowColors.textSecondary)
                        }

                        Spacer()

                        Text("\(goal.progressBps / 100)%")
                            .font(.system(size: 12, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(KosFlowColors.accentPrimary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack {
                if let reward = goal.reward, !reward.isEmpty {
                    Label(reward, systemImage: "gift.fill")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)
                        .lineLimit(1)
                }

                Spacer()

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    goalToContribute = goal
                } label: {
                    Text("Setor Dana")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 14)
                        .frame(height: 34)
                        .background(KosFlowColors.accentPrimary)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .kosFlowCard(radius: 20, padding: 16)
    }

    private func goalStatusColor(_ status: GoalStatus) -> Color {
        switch status {
        case .notStarted: return KosFlowColors.textSecondary
        case .inProgress: return KosFlowColors.accentPrimary
        case .completed: return KosFlowColors.semanticSuccess
        case .paused: return KosFlowColors.semanticWarning
        }
    }
}

@MainActor
enum GoalDeadlineHelper {
    static func remainingLabel(from isoString: String?) -> String? {
        guard let isoString, let deadline = KosFlowDateHelper.parse(isoString) else { return nil }
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: Date())
        let targetStart = calendar.startOfDay(for: deadline)
        let days = calendar.dateComponents([.day], from: todayStart, to: targetStart).day ?? 0
        if days < 0 { return "Lewat \(abs(days)) hari" }
        if days == 0 { return "Hari ini" }
        return "\(days) hari lagi"
    }
}

// MARK: - Goal Form Sheet (Add / Edit)

struct GoalFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var feedbackCenter: KosFlowFeedbackCenter
    let viewModel: GoalsViewModel
    var editingGoal: FinancialGoalDTO? = nil

    @State private var areaOfLife: String = "Keuangan"
    @State private var title: String = ""
    @State private var targetAmountText: String = ""
    @State private var reward: String = ""
    @State private var status: GoalStatus = .notStarted
    @State private var hasDeadline: Bool = false
    @State private var deadlineDate: Date = Calendar.current.date(byAdding: .month, value: 3, to: Date()) ?? Date()
    @State private var selectedWalletId: String = ""
    @State private var initialStepDraft: String = ""
    @State private var initialSteps: [String] = []
    @State private var isSaving: Bool = false

    private let areaOptions = ["Keuangan", "Karier", "Gaya Hidup", "Pendidikan", "Kesehatan"]

    private var isEditing: Bool { editingGoal != nil }

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: isEditing ? "Edit Target" : "Target Baru",
            onClose: { dismiss() },
            errorMessage: viewModel.errorMessage,
            primaryTitle: isEditing ? "Simpan Perubahan" : "Buat Target",
            primaryStyle: .dark,
            isPrimaryLoading: isSaving,
            isPrimaryDisabled: trimmedTitle.isEmpty,
            onPrimaryTap: { Task { await save() } }
        ) {
            KosFlowHeroAmountCard(
                label: "Target Nominal (Opsional, 0 jika non-finansial)",
                amountText: $targetAmountText
            )

            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Area Kehidupan")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(areaOptions, id: \.self) { area in
                                let isSelected = areaOfLife == area
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    areaOfLife = area
                                } label: {
                                    Text(area)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(isSelected ? Color.white : KosFlowColors.textPrimary)
                                        .padding(.horizontal, 12)
                                        .frame(height: 36)
                                        .background(
                                            Capsule()
                                                .fill(isSelected ? KosFlowColors.accentPrimary : KosFlowColors.bgInset)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                KosFlowFieldDivider()

                VStack(alignment: .leading, spacing: 6) {
                    Text("Judul Target")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)

                    TextField("Mis. Dana Darurat Kos 3 Bulan", text: $title)
                        .font(.system(size: 15, weight: .medium))
                        .padding(12)
                        .background(KosFlowColors.bgInset)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                KosFlowFieldDivider()

                VStack(alignment: .leading, spacing: 6) {
                    Text("Reward / Hadiah Pencapaian (Opsional)")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)

                    TextField("Mis. Traktir kopi spesial saat tercapai", text: $reward)
                        .font(.system(size: 14))
                        .padding(12)
                        .background(KosFlowColors.bgInset)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                if isEditing {
                    KosFlowFieldDivider()

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Status Target")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(KosFlowColors.textSecondary)

                        KosFlowPillSwitcher(
                            options: GoalStatus.allCases,
                            selection: $status,
                            label: { $0.displayName }
                        )
                    }
                }

                KosFlowFieldDivider()

                Toggle("Pasang Target Tenggat (Deadline)", isOn: $hasDeadline)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(KosFlowColors.textPrimary)
                    .tint(KosFlowColors.accentPrimary)

                if hasDeadline {
                    DatePicker(
                        "Tanggal Tenggat",
                        selection: $deadlineDate,
                        displayedComponents: [.date]
                    )
                    .font(.system(size: 14))
                }

                if !viewModel.wallets.isEmpty {
                    KosFlowFieldDivider()

                    KosFlowWalletChipSelector(
                        title: "Dompet Utama Target (Opsional)",
                        wallets: viewModel.wallets,
                        selectedWalletId: $selectedWalletId,
                        includeNoneOption: "Pilih saat setor"
                    )
                }
            }
            .kosFlowCard(radius: 20, padding: 16)

            if !isEditing {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Langkah Awal (Opsional)")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textPrimary)

                    HStack(spacing: 8) {
                        TextField("Mis. Sisihkan Rp250rb tiap awal bulan", text: $initialStepDraft)
                            .font(.system(size: 14))
                            .padding(12)
                            .background(KosFlowColors.bgInset)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                        Button("Tambah") {
                            let trimmed = initialStepDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            initialSteps.append(trimmed)
                            initialStepDraft = ""
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 14)
                        .frame(height: 44)
                        .background(KosFlowColors.accentPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    ForEach(Array(initialSteps.enumerated()), id: \.offset) { index, step in
                        HStack {
                            Image(systemName: "circle")
                                .font(.system(size: 14))
                                .foregroundStyle(KosFlowColors.textTertiary)
                            Text(step)
                                .font(.system(size: 13))
                                .foregroundStyle(KosFlowColors.textPrimary)
                            Spacer()
                            Button {
                                initialSteps.remove(at: index)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(KosFlowColors.textTertiary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 4)
                    }
                }
                .kosFlowCard(radius: 20, padding: 16)
            }

            if let editingGoal {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    Task {
                        isSaving = true
                        let ok = await viewModel.deleteGoal(id: editingGoal.id)
                        isSaving = false
                        if ok {
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                            dismiss()
                        }
                    }
                } label: {
                    Label("Hapus Target", systemImage: "trash")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(KosFlowColors.semanticDanger)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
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
                .disabled(isSaving)
            }
        }
        .onAppear {
            if let editingGoal {
                areaOfLife = editingGoal.areaOfLife
                title = editingGoal.title
                targetAmountText = editingGoal.targetAmountIdr > 0 ? String(editingGoal.targetAmountIdr) : ""
                reward = editingGoal.reward ?? ""
                status = editingGoal.status
                selectedWalletId = editingGoal.walletId ?? ""
                if let deadlineIso = editingGoal.deadlineDate,
                   let parsed = KosFlowDateHelper.parse(deadlineIso) {
                    hasDeadline = true
                    deadlineDate = parsed
                }
            }
        }
    }

    private func save() async {
        guard !trimmedTitle.isEmpty else { return }
        let targetAmount = Int64(targetAmountText) ?? 0
        isSaving = true
        let ok: Bool
        if let editingGoal {
            ok = await viewModel.updateGoal(
                id: editingGoal.id,
                areaOfLife: areaOfLife,
                title: trimmedTitle,
                targetAmountIdr: targetAmount,
                reward: reward,
                status: status,
                deadlineDate: hasDeadline ? deadlineDate : nil,
                walletId: selectedWalletId.isEmpty ? nil : selectedWalletId
            )
        } else {
            ok = await viewModel.createGoal(
                areaOfLife: areaOfLife,
                title: trimmedTitle,
                targetAmountIdr: targetAmount,
                reward: reward,
                status: .notStarted,
                deadlineDate: hasDeadline ? deadlineDate : nil,
                walletId: selectedWalletId.isEmpty ? nil : selectedWalletId,
                initialStepTitles: initialSteps
            )
        }
        isSaving = false
        if ok {
            feedbackCenter.showSuccess(
                title: isEditing ? "Target Diperbarui" : "Target Dibuat",
                message: "Target '\(trimmedTitle)' berhasil disimpan."
            )
            dismiss()
        } else if let errorMessage = viewModel.errorMessage {
            feedbackCenter.showError(
                title: "Gagal Menyimpan Target",
                message: errorMessage
            )
        }
    }
}

// MARK: - Contribute Goal Sheet

struct ContributeGoalSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var feedbackCenter: KosFlowFeedbackCenter
    let goal: FinancialGoalDTO
    let viewModel: GoalsViewModel

    @State private var amountText: String = ""
    @State private var selectedWalletId: String = ""
    @State private var note: String = ""
    @State private var isSaving: Bool = false

    private var parsedAmount: Int64 {
        Int64(amountText) ?? 0
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: "Setor Dana Target",
            onClose: { dismiss() },
            errorMessage: viewModel.errorMessage,
            primaryTitle: "Konfirmasi Setoran",
            primaryStyle: .dark,
            isPrimaryLoading: isSaving,
            isPrimaryDisabled: parsedAmount <= 0,
            onPrimaryTap: { Task { await submit() } }
        ) {
            VStack(alignment: .leading, spacing: 6) {
                Text(goal.title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)
                if goal.targetAmountIdr > 0 {
                    let remaining = max(Int64(0), goal.targetAmountIdr - goal.currentAmountIdr)
                    Text("Sisa menuju target: \(RupiahFormatter.string(from: remaining))")
                        .font(.system(size: 12, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(KosFlowColors.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .kosFlowCard(radius: 20, padding: 16)

            KosFlowHeroAmountCard(
                label: "Nominal Setoran",
                amountText: $amountText
            )

            VStack(alignment: .leading, spacing: 14) {
                KosFlowWalletChipSelector(
                    title: "Dompet Sumber (Mencatat Pos Tabungan)",
                    wallets: viewModel.wallets,
                    selectedWalletId: $selectedWalletId,
                    includeNoneOption: "Tanpa potong dompet"
                )

                KosFlowFieldDivider()

                VStack(alignment: .leading, spacing: 6) {
                    Text("Catatan")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)

                    TextField("Catatan setoran (opsional)", text: $note)
                        .font(.system(size: 14))
                        .padding(12)
                        .background(KosFlowColors.bgInset)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .kosFlowCard(radius: 20, padding: 16)
        }
        .onAppear {
            selectedWalletId = goal.walletId
                ?? viewModel.wallets.first(where: { $0.isDefault })?.id
                ?? ""
        }
    }

    private func submit() async {
        guard parsedAmount > 0 else { return }
        isSaving = true
        let ok = await viewModel.contribute(
            goalId: goal.id,
            amountIdr: parsedAmount,
            walletId: selectedWalletId.isEmpty ? nil : selectedWalletId,
            note: note
        )
        isSaving = false
        if ok {
            feedbackCenter.showSuccess(
                title: "Setoran Berhasil",
                message: "Setoran sebesar \(RupiahFormatter.string(from: parsedAmount)) ke target '\(goal.title)' berhasil dicatat."
            )
            dismiss()
        } else if let errorMessage = viewModel.errorMessage {
            feedbackCenter.showError(
                title: "Setoran Gagal",
                message: errorMessage
            )
        }
    }
}
