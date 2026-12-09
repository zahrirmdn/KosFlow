import Foundation
import Observation

@Observable
@MainActor
final class BillsTrackerViewModel {
    var selectedMonth: String
    var bills: [RecurringBillDTO] = []
    var wallets: [WalletDTO] = []
    var categories: [CategoryBudgetBreakdownDTO] = []
    var isLoading: Bool = false
    var isOfflineMode: Bool = false
    var errorMessage: String?

    private struct CachePayload: Codable {
        let month: String
        let bills: [RecurringBillDTO]
        let wallets: [WalletDTO]
        let categories: [CategoryBudgetBreakdownDTO]
    }

    init(initialMonth: String? = nil) {
        self.selectedMonth = initialMonth ?? BudgetAnalyticsViewModel.currentMonthKeyWib()
    }

    func load() async {
        let cacheKey = "bills-\(selectedMonth)"
        if bills.isEmpty,
           let cached = OfflineCacheStore.shared.load(CachePayload.self, forKey: cacheKey) {
            selectedMonth = cached.month
            bills = cached.bills
            wallets = cached.wallets
            categories = cached.categories
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            async let billsTask = APIClient.shared.fetchBills(month: selectedMonth)
            async let walletsTask = APIClient.shared.fetchWallets()
            async let budgetsTask = APIClient.shared.fetchBudgets(month: selectedMonth)

            let (billsResp, fetchedWallets, budgetsResp) = try await (
                billsTask,
                walletsTask,
                budgetsTask
            )
            selectedMonth = billsResp.month
            bills = billsResp.bills
            wallets = fetchedWallets
            categories = budgetsResp.categories
            isOfflineMode = false

            OfflineCacheStore.shared.save(
                CachePayload(
                    month: billsResp.month,
                    bills: billsResp.bills,
                    wallets: fetchedWallets,
                    categories: budgetsResp.categories
                ),
                forKey: cacheKey
            )

            await BillNotificationManager.shared.syncNotifications(
                for: billsResp.bills,
                monthKey: billsResp.month
            )
        } catch {
            if !bills.isEmpty {
                isOfflineMode = true
            } else {
                errorMessage = error.localizedDescription
            }
        }
    }

    func createBill(
        title: String,
        categoryId: String,
        walletId: String?,
        billType: RecurringBillType,
        amountIdr: Int64,
        dueDay: Int
    ) async -> Bool {
        errorMessage = nil
        do {
            _ = try await APIClient.shared.createBill(
                CreateBillRequest(
                    title: title,
                    categoryId: categoryId,
                    walletId: walletId?.isEmpty == true ? nil : walletId,
                    billType: billType,
                    amountIdr: amountIdr,
                    dueDay: dueDay
                )
            )
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func updateBill(
        id: String,
        title: String,
        categoryId: String,
        walletId: String?,
        billType: RecurringBillType,
        amountIdr: Int64,
        dueDay: Int
    ) async -> Bool {
        errorMessage = nil
        do {
            _ = try await APIClient.shared.updateBill(
                id: id,
                payload: UpdateBillRequest(
                    title: title,
                    categoryId: categoryId,
                    walletId: walletId?.isEmpty == true ? nil : walletId,
                    billType: billType,
                    amountIdr: amountIdr,
                    dueDay: dueDay,
                    isActive: true
                )
            )
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func deleteBill(id: String) async -> Bool {
        errorMessage = nil
        do {
            try await APIClient.shared.deleteBill(id: id)
            BillNotificationManager.shared.cancelNotification(billId: id, monthKey: selectedMonth)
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
                    monthKey: selectedMonth,
                    walletId: walletId?.isEmpty == true ? nil : walletId,
                    amountIdr: amountIdr,
                    note: note?.isEmpty == true ? nil : note
                )
            )
            BillNotificationManager.shared.cancelNotification(billId: billId, monthKey: selectedMonth)
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
