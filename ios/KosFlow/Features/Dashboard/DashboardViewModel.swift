import Foundation
import Observation

@Observable
@MainActor
final class DashboardViewModel {
    struct PendingNotificationItem: Identifiable {
        var id: String { item.id }
        let groupId: String
        let groupName: String
        let item: GroupSettlementItemDTO
    }

    var summary: DashboardSummaryDTO?
    var wallets: [WalletDTO] = []
    var recentTransactions: [TransactionDTO] = []
    var groups: [GroupDTO] = []
    var pendingSettlements: [PendingNotificationItem] = []
    var budgetsSummary: BudgetsSummaryResponse?
    var billsMonthKey: String = BudgetAnalyticsViewModel.currentMonthKeyWib()
    var upcomingBills: [RecurringBillDTO] = []
    var allBillsCount: Int = 0
    var isLoading: Bool = false
    var isOfflineMode: Bool = false
    var errorMessage: String?

    private struct CachePayload: Codable {
        let summary: DashboardSummaryDTO?
        let wallets: [WalletDTO]
        let recentTransactions: [TransactionDTO]
        let groups: [GroupDTO]
        let budgetsSummary: BudgetsSummaryResponse?
        let billsMonthKey: String
        let upcomingBills: [RecurringBillDTO]
        let allBillsCount: Int
    }

    private func hydrateFromCacheIfNeeded() {
        guard summary == nil,
              let cached = OfflineCacheStore.shared.load(CachePayload.self, forKey: "dashboard")
        else { return }
        summary = cached.summary
        wallets = cached.wallets
        recentTransactions = cached.recentTransactions
        groups = cached.groups
        budgetsSummary = cached.budgetsSummary
        billsMonthKey = cached.billsMonthKey
        upcomingBills = cached.upcomingBills
        allBillsCount = cached.allBillsCount
    }

    var pendingCreditorCount: Int {
        pendingSettlements.filter { $0.item.viewerRole == .creditor }.count
    }

    var totalPendingCount: Int {
        pendingSettlements.count
    }

    func walletName(for walletId: String) -> String? {
        wallets.first(where: { $0.id == walletId })?.name
    }

    func load() async {
        hydrateFromCacheIfNeeded()
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            async let summaryTask = APIClient.shared.fetchDashboardSummary()
            async let walletsTask = APIClient.shared.fetchWallets()
            async let txTask = APIClient.shared.fetchTransactions(limit: 20)
            async let groupsTask = APIClient.shared.fetchGroups()

            let (fetchedSummary, fetchedWallets, fetchedTxs, fetchedGroups) = try await (
                summaryTask,
                walletsTask,
                txTask,
                groupsTask
            )
            summary = fetchedSummary
            wallets = fetchedWallets
            recentTransactions = fetchedTxs
            groups = fetchedGroups
            isOfflineMode = false

            async let pendingTask = fetchPendingSettlements(for: fetchedGroups)
            async let budgetsTask = try? APIClient.shared.fetchBudgets()
            async let billsTask = try? APIClient.shared.fetchBills()

            let (fetchedPending, fetchedBudgets, fetchedBills) = await (
                pendingTask,
                budgetsTask,
                billsTask
            )
            pendingSettlements = fetchedPending
            if let fetchedBudgets {
                budgetsSummary = fetchedBudgets
            }
            if let fetchedBills {
                billsMonthKey = fetchedBills.month
                allBillsCount = fetchedBills.bills.count
                upcomingBills = fetchedBills.bills
                    .filter { $0.monthStatus != .paid }
                    .sorted { lhs, rhs in
                        if lhs.monthStatus != rhs.monthStatus {
                            return lhs.monthStatus == .overdue
                        }
                        return lhs.dueDay < rhs.dueDay
                    }
                await BillNotificationManager.shared.syncNotifications(
                    for: fetchedBills.bills,
                    monthKey: fetchedBills.month
                )
            }

            OfflineCacheStore.shared.save(
                CachePayload(
                    summary: summary,
                    wallets: wallets,
                    recentTransactions: recentTransactions,
                    groups: groups,
                    budgetsSummary: budgetsSummary,
                    billsMonthKey: billsMonthKey,
                    upcomingBills: upcomingBills,
                    allBillsCount: allBillsCount
                ),
                forKey: "dashboard"
            )
        } catch {
            if summary != nil {
                isOfflineMode = true
            } else {
                errorMessage = error.localizedDescription
            }
        }
    }

    func confirmSettlement(settlementId: String, toWalletId: String?) async -> Bool {
        errorMessage = nil
        do {
            _ = try await APIClient.shared.confirmSettlement(
                settlementId: settlementId,
                toWalletId: toWalletId
            )
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func rejectSettlement(settlementId: String, reason: String) async -> Bool {
        errorMessage = nil
        do {
            _ = try await APIClient.shared.rejectSettlement(
                settlementId: settlementId,
                reason: reason.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func payBill(
        billId: String,
        walletId: String?,
        amountIdr: Int64?,
        note: String?
    ) async -> Bool {
        errorMessage = nil
        do {
            _ = try await APIClient.shared.payBill(
                id: billId,
                payload: PayBillRequest(
                    monthKey: billsMonthKey,
                    walletId: walletId?.isEmpty == true ? nil : walletId,
                    amountIdr: amountIdr,
                    note: note?.isEmpty == true ? nil : note
                )
            )
            BillNotificationManager.shared.cancelNotification(
                billId: billId,
                monthKey: billsMonthKey
            )
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    private func fetchPendingSettlements(for groups: [GroupDTO]) async -> [PendingNotificationItem] {
        guard !groups.isEmpty else { return [] }
        return await withTaskGroup(of: [PendingNotificationItem].self) { taskGroup in
            for group in groups {
                taskGroup.addTask {
                    guard let items = try? await APIClient.shared.fetchGroupSettlements(groupId: group.id) else {
                        return []
                    }
                    return items
                        .filter { $0.settlement.status == .pending }
                        .map { PendingNotificationItem(groupId: group.id, groupName: group.name, item: $0) }
                }
            }
            var collected: [PendingNotificationItem] = []
            for await batch in taskGroup {
                collected.append(contentsOf: batch)
            }
            return collected
        }
    }
}
