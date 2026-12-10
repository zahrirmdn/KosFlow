import Foundation
import Observation

@Observable
@MainActor
final class TransactionsViewModel {
    var transactions: [TransactionDTO] = []
    var wallets: [WalletDTO] = []
    var categories: [CategoryBudgetBreakdownDTO] = []
    var isLoading: Bool = false
    var isOfflineMode: Bool = false
    var errorMessage: String?

    private struct CachePayload: Codable {
        let transactions: [TransactionDTO]
        let wallets: [WalletDTO]
        let categories: [CategoryBudgetBreakdownDTO]
    }

    func load() async {
        if transactions.isEmpty,
           let cached = OfflineCacheStore.shared.load(CachePayload.self, forKey: "transactions") {
            transactions = cached.transactions
            wallets = cached.wallets
            categories = cached.categories
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            async let txTask = APIClient.shared.fetchTransactions(limit: 50)
            async let walletTask = APIClient.shared.fetchWallets()
            async let budgetsTask = try? APIClient.shared.fetchBudgets()
            let (txs, fetchedWallets, fetchedBudgets) = await (try txTask, try walletTask, budgetsTask)
            transactions = txs
            wallets = fetchedWallets
            if let fetchedBudgets {
                categories = fetchedBudgets.categories
            }
            isOfflineMode = false
            OfflineCacheStore.shared.save(
                CachePayload(transactions: transactions, wallets: wallets, categories: categories),
                forKey: "transactions"
            )
        } catch {
            if !transactions.isEmpty || !wallets.isEmpty {
                isOfflineMode = true
            } else {
                errorMessage = error.localizedDescription
            }
        }
    }

    func createPersonalTransaction(
        type: TransactionType,
        walletId: String,
        toWalletId: String?,
        categoryId: String? = nil,
        amountIdr: Int64,
        note: String?,
        occurredAt: Date? = nil
    ) async -> Bool {
        errorMessage = nil
        do {
            let occurredAtISO: String? = occurredAt.map { date in
                let f = ISO8601DateFormatter()
                f.formatOptions = [.withInternetDateTime]
                return f.string(from: date)
            }
            let payload = CreateTransactionRequest(
                type: type,
                walletId: walletId,
                useDefaultWallet: false,
                toWalletId: type == .transfer ? toWalletId : nil,
                categoryId: type == .transfer ? nil : categoryId,
                groupId: nil,
                totalAmountIdr: amountIdr,
                note: note?.isEmpty == true ? nil : note,
                source: .app,
                idempotencyKey: UUID().uuidString,
                occurredAt: occurredAtISO,
                splitMethod: nil,
                participantMemberIds: nil,
                exactAllocations: nil
            )
            _ = try await APIClient.shared.createTransaction(payload)
            await load()
            NotificationCenter.default.post(name: .kosFlowTransactionsDidChange, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func deleteTransaction(id: String) async -> Bool {
        errorMessage = nil
        do {
            _ = try await APIClient.shared.deleteTransaction(id: id)
            await load()
            NotificationCenter.default.post(name: .kosFlowTransactionsDidChange, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
