import Foundation
import Observation

@Observable
@MainActor
final class BudgetAnalyticsViewModel {
    var selectedMonth: String
    var budgetsSummary: BudgetsSummaryResponse?
    var analytics: MonthlyAnalyticsResponse?
    var isLoading: Bool = false
    var isOfflineMode: Bool = false
    var errorMessage: String?

    private struct CachePayload: Codable {
        let budgetsSummary: BudgetsSummaryResponse?
        let analytics: MonthlyAnalyticsResponse?
    }

    init(initialMonth: String? = nil, initialSummary: BudgetsSummaryResponse? = nil) {
        self.selectedMonth = initialMonth ?? initialSummary?.month ?? Self.currentMonthKeyWib()
        self.budgetsSummary = initialSummary
    }

    static func currentMonthKeyWib() -> String {
        let wib = Date().addingTimeInterval(7 * 60 * 60)
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM"
        return formatter.string(from: wib)
    }

    func shiftMonth(by delta: Int) async {
        let parts = selectedMonth.split(separator: "-")
        guard parts.count == 2,
              var year = Int(parts[0]),
              var month = Int(parts[1])
        else { return }

        month += delta
        while month > 12 {
            month -= 12
            year += 1
        }
        while month < 1 {
            month += 12
            year -= 1
        }
        selectedMonth = String(format: "%04d-%02d", year, month)
        await load()
    }

    func load() async {
        let cacheKey = "budgets-\(selectedMonth)"
        if let cached = OfflineCacheStore.shared.load(CachePayload.self, forKey: cacheKey) {
            budgetsSummary = cached.budgetsSummary
            analytics = cached.analytics
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            async let budgetsTask = APIClient.shared.fetchBudgets(month: selectedMonth)
            async let analyticsTask = APIClient.shared.fetchMonthlyAnalytics(month: selectedMonth)
            let (fetchedBudgets, fetchedAnalytics) = try await (budgetsTask, analyticsTask)
            budgetsSummary = fetchedBudgets
            analytics = fetchedAnalytics
            isOfflineMode = false
            OfflineCacheStore.shared.save(
                CachePayload(budgetsSummary: fetchedBudgets, analytics: fetchedAnalytics),
                forKey: cacheKey
            )
        } catch {
            if budgetsSummary != nil {
                isOfflineMode = true
            } else {
                errorMessage = error.localizedDescription
            }
        }
    }

    func updateCategoryBudgets(items: [UpsertBudgetItemRequest]) async -> Bool {
        errorMessage = nil
        do {
            let updatedSummary = try await APIClient.shared.updateBudgets(
                month: selectedMonth,
                items: items
            )
            budgetsSummary = updatedSummary
            analytics = try await APIClient.shared.fetchMonthlyAnalytics(month: selectedMonth)
            OfflineCacheStore.shared.save(
                CachePayload(budgetsSummary: updatedSummary, analytics: analytics),
                forKey: "budgets-\(selectedMonth)"
            )
            NotificationCenter.default.post(name: .kosFlowTransactionsDidChange, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
