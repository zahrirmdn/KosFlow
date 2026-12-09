import SwiftUI

struct GoalDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let goalId: String
    let viewModel: GoalsViewModel

    @AppStorage("isBalanceHidden") private var isBalanceHidden = false
    @State private var newStepTitle: String = ""
    @State private var showEditSheet = false
    @State private var showContributeSheet = false

    private var goal: FinancialGoalDTO? {
        viewModel.goal(byId: goalId)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: KosFlowMetrics.sectionSpacing) {
                if let errorMessage = viewModel.errorMessage {
                    KosFlowErrorBanner(message: errorMessage) {
                        Task { await viewModel.load() }
                    }
                }

                if let goal {
                    progressHeroCard(goal)
                    stepsChecklistCard(goal)
                    contributionsHistoryCard(goal)
                } else {
                    KosFlowEmptyStateCard(
                        icon: "target",
                        title: "Target Tidak Ditemukan",
                        message: "Target ini mungkin sudah dihapus."
                    )
                }
            }
            .padding(.horizontal, KosFlowMetrics.screenPadding)
            .padding(.top, 12)
            .padding(.bottom, KosFlowMetrics.dockBottomClearance)
        }
        .background(KosFlowColors.bgCanvas.ignoresSafeArea())
        .navigationTitle(goal?.title ?? "Detail Target")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            if goal != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Ubah") {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        showEditSheet = true
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .refreshable {
            await viewModel.load()
        }
        .sheet(isPresented: $showEditSheet, onDismiss: {
            if viewModel.goal(byId: goalId) == nil {
                dismiss()
            }
        }) {
            if let goal {
                GoalFormSheet(viewModel: viewModel, editingGoal: goal)
            }
        }
        .sheet(isPresented: $showContributeSheet) {
            if let goal {
                ContributeGoalSheet(goal: goal, viewModel: viewModel)
            }
        }
    }

    // MARK: - Progress Hero Card

    private func progressHeroCard(_ goal: FinancialGoalDTO) -> some View {
        let progress = Double(goal.progressBps) / 10_000.0
        let deadlineText = GoalDeadlineHelper.remainingLabel(from: goal.deadlineDate)

        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Text(goal.areaOfLife)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(KosFlowColors.bgInset)
                    .clipShape(Capsule())

                Text(goal.status.displayName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(goal.status == .completed ? KosFlowColors.semanticSuccess : KosFlowColors.accentPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        (goal.status == .completed ? KosFlowColors.semanticSuccess : KosFlowColors.accentPrimary)
                            .opacity(0.12)
                    )
                    .clipShape(Capsule())

                Spacer()

                if let deadlineText {
                    Text(deadlineText)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)
                }
            }

            if goal.targetAmountIdr > 0 {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Terkumpul")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)

                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(RupiahFormatter.string(from: goal.currentAmountIdr, hidden: isBalanceHidden))
                            .font(.system(size: 28, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(KosFlowColors.textPrimary)

                        Text("/ \(RupiahFormatter.string(from: goal.targetAmountIdr, hidden: isBalanceHidden))")
                            .font(.system(size: 14, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(KosFlowColors.textSecondary)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                }
            }

            StripedProgressBar(progress: progress)

            if let reward = goal.reward, !reward.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "gift.fill")
                        .foregroundStyle(KosFlowColors.semanticWarning)
                    Text("Reward: \(reward)")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KosFlowColors.textPrimary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(KosFlowColors.bgInset)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            KosFlowPrimaryCapsuleButton(
                title: "Setor Dana",
                style: .dark
            ) {
                showContributeSheet = true
            }
        }
        .kosFlowCard(radius: 26, padding: 20)
    }

    // MARK: - Steps Checklist

    private func stepsChecklistCard(_ goal: FinancialGoalDTO) -> some View {
        let completedCount = goal.steps.filter(\.isCompleted).count

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Langkah Pencapaian")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)
                Spacer()
                Text("\(completedCount)/\(goal.steps.count)")
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(KosFlowColors.accentPrimary)
            }

            HStack(spacing: 8) {
                TextField("Tambah langkah baru...", text: $newStepTitle)
                    .font(.system(size: 14))
                    .padding(12)
                    .background(KosFlowColors.bgInset)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                Button("Tambah") {
                    let title = newStepTitle
                    newStepTitle = ""
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    Task {
                        _ = await viewModel.addStep(
                            goalId: goal.id,
                            title: title,
                            sortOrder: goal.steps.count
                        )
                    }
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 14)
                .frame(height: 44)
                .background(KosFlowColors.accentPrimary)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .disabled(newStepTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if goal.steps.isEmpty {
                Text("Belum ada langkah checklist. Tambahkan langkah kecil agar progres target makin terukur.")
                    .font(.system(size: 13))
                    .foregroundStyle(KosFlowColors.textSecondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(goal.steps.enumerated()), id: \.element.id) { index, step in
                        HStack(spacing: 12) {
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                Task { _ = await viewModel.toggleStep(goalId: goal.id, step: step) }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: step.isCompleted ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 22))
                                        .foregroundStyle(step.isCompleted ? KosFlowColors.accentPrimary : KosFlowColors.textTertiary)

                                    Text(step.title)
                                        .font(.system(size: 14, weight: .medium))
                                        .strikethrough(step.isCompleted)
                                        .foregroundStyle(step.isCompleted ? KosFlowColors.textSecondary : KosFlowColors.textPrimary)
                                        .multilineTextAlignment(.leading)

                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                Task { _ = await viewModel.deleteStep(goalId: goal.id, stepId: step.id) }
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 13))
                                    .foregroundStyle(KosFlowColors.textTertiary)
                                    .frame(width: 32, height: 32)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Hapus langkah \(step.title)")
                        }
                        .padding(.vertical, 10)

                        if index < goal.steps.count - 1 {
                            KosFlowFieldDivider()
                        }
                    }
                }
            }
        }
        .kosFlowCard(radius: 20, padding: 18)
    }

    // MARK: - Contribution History

    private func contributionsHistoryCard(_ goal: FinancialGoalDTO) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Riwayat Setoran Terbaru")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(KosFlowColors.textPrimary)

            if goal.contributions.isEmpty {
                Text("Belum ada setoran dana pada target ini.")
                    .font(.system(size: 13))
                    .foregroundStyle(KosFlowColors.textSecondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(goal.contributions.enumerated()), id: \.element.id) { index, contrib in
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(KosFlowColors.semanticSuccess.opacity(0.12))
                                    .frame(width: 36, height: 36)
                                Image(systemName: "arrow.up.right")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(KosFlowColors.semanticSuccess)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(contrib.note ?? contrib.walletName ?? "Setoran Dana")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(KosFlowColors.textPrimary)
                                    .lineLimit(1)

                                Text(
                                    contrib.walletName != nil
                                        ? "\(contrib.walletName!) • \(KosFlowDateHelper.shortDate(from: contrib.contributedAt))"
                                        : KosFlowDateHelper.shortDate(from: contrib.contributedAt)
                                )
                                .font(.system(size: 12))
                                .foregroundStyle(KosFlowColors.textSecondary)
                            }

                            Spacer()

                            Text(
                                RupiahFormatter.signedString(
                                    from: contrib.amountIdr,
                                    isPositive: true,
                                    hidden: isBalanceHidden
                                )
                            )
                            .font(.system(size: 14, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(KosFlowColors.semanticSuccess)
                        }
                        .padding(.vertical, 8)

                        if index < goal.contributions.count - 1 {
                            KosFlowFieldDivider()
                                .padding(.leading, 48)
                        }
                    }
                }
            }
        }
        .kosFlowCard(radius: 20, padding: 18)
    }
}
