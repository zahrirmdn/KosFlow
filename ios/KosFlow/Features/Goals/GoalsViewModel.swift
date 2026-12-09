import Foundation
import Observation

@Observable
@MainActor
final class GoalsViewModel {
    var selectedMonth: String
    var summary: GoalsTrackerSummaryDTO?
    var goals: [FinancialGoalDTO] = []
    var wallets: [WalletDTO] = []
    var isLoading: Bool = false
    var isOfflineMode: Bool = false
    var errorMessage: String?

    private struct CachePayload: Codable {
        let month: String
        let summary: GoalsTrackerSummaryDTO?
        let goals: [FinancialGoalDTO]
        let wallets: [WalletDTO]
    }

    init(initialMonth: String? = nil) {
        self.selectedMonth = initialMonth ?? BudgetAnalyticsViewModel.currentMonthKeyWib()
    }

    func goal(byId id: String) -> FinancialGoalDTO? {
        goals.first(where: { $0.id == id })
    }

    func load() async {
        let cacheKey = "goals-\(selectedMonth)"
        if goals.isEmpty,
           let cached = OfflineCacheStore.shared.load(CachePayload.self, forKey: cacheKey) {
            selectedMonth = cached.month
            summary = cached.summary
            goals = cached.goals
            wallets = cached.wallets
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            async let goalsTask = APIClient.shared.fetchGoals(month: selectedMonth)
            async let walletsTask = APIClient.shared.fetchWallets()
            let (goalsResp, fetchedWallets) = try await (goalsTask, walletsTask)
            selectedMonth = goalsResp.month
            summary = goalsResp.summary
            goals = goalsResp.goals
            wallets = fetchedWallets
            isOfflineMode = false

            OfflineCacheStore.shared.save(
                CachePayload(
                    month: goalsResp.month,
                    summary: goalsResp.summary,
                    goals: goalsResp.goals,
                    wallets: fetchedWallets
                ),
                forKey: cacheKey
            )
        } catch {
            if summary != nil || !goals.isEmpty {
                isOfflineMode = true
            } else {
                errorMessage = error.localizedDescription
            }
        }
    }

    func createGoal(
        areaOfLife: String,
        title: String,
        targetAmountIdr: Int64,
        reward: String?,
        status: GoalStatus,
        deadlineDate: Date?,
        walletId: String?,
        initialStepTitles: [String]
    ) async -> Bool {
        errorMessage = nil
        do {
            let isoDate: String? = deadlineDate.map { date in
                let f = ISO8601DateFormatter()
                f.formatOptions = [.withInternetDateTime]
                return f.string(from: date)
            }
            let stepRequests = initialStepTitles
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .enumerated()
                .map { idx, text in CreateGoalStepItemRequest(title: text, sortOrder: idx) }

            _ = try await APIClient.shared.createGoal(
                CreateGoalRequest(
                    areaOfLife: areaOfLife,
                    title: title,
                    targetAmountIdr: max(0, targetAmountIdr),
                    reward: reward?.isEmpty == true ? nil : reward,
                    status: status,
                    deadlineDate: isoDate,
                    walletId: walletId?.isEmpty == true ? nil : walletId,
                    steps: stepRequests.isEmpty ? nil : stepRequests
                )
            )
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func updateGoal(
        id: String,
        areaOfLife: String,
        title: String,
        targetAmountIdr: Int64,
        reward: String?,
        status: GoalStatus,
        deadlineDate: Date?,
        walletId: String?
    ) async -> Bool {
        errorMessage = nil
        do {
            let isoDate: String? = deadlineDate.map { date in
                let f = ISO8601DateFormatter()
                f.formatOptions = [.withInternetDateTime]
                return f.string(from: date)
            }
            _ = try await APIClient.shared.updateGoal(
                id: id,
                payload: UpdateGoalRequest(
                    areaOfLife: areaOfLife,
                    title: title,
                    targetAmountIdr: max(0, targetAmountIdr),
                    reward: reward?.isEmpty == true ? nil : reward,
                    status: status,
                    deadlineDate: isoDate,
                    walletId: walletId?.isEmpty == true ? nil : walletId
                )
            )
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func deleteGoal(id: String) async -> Bool {
        errorMessage = nil
        do {
            try await APIClient.shared.deleteGoal(id: id)
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func addStep(goalId: String, title: String, sortOrder: Int) async -> Bool {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        errorMessage = nil
        do {
            _ = try await APIClient.shared.createGoalStep(
                goalId: goalId,
                payload: CreateGoalStepRequest(title: trimmed, sortOrder: sortOrder)
            )
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func toggleStep(goalId: String, step: GoalStepDTO) async -> Bool {
        errorMessage = nil
        do {
            _ = try await APIClient.shared.updateGoalStep(
                goalId: goalId,
                stepId: step.id,
                payload: UpdateGoalStepRequest(
                    title: nil,
                    isCompleted: !step.isCompleted,
                    sortOrder: nil
                )
            )
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func deleteStep(goalId: String, stepId: String) async -> Bool {
        errorMessage = nil
        do {
            try await APIClient.shared.deleteGoalStep(goalId: goalId, stepId: stepId)
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func contribute(
        goalId: String,
        amountIdr: Int64,
        walletId: String?,
        note: String?
    ) async -> Bool {
        errorMessage = nil
        do {
            _ = try await APIClient.shared.contributeToGoal(
                goalId: goalId,
                payload: ContributeGoalRequest(
                    amountIdr: amountIdr,
                    walletId: walletId?.isEmpty == true ? nil : walletId,
                    note: note?.isEmpty == true ? nil : note,
                    idempotencyKey: UUID().uuidString
                )
            )
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
