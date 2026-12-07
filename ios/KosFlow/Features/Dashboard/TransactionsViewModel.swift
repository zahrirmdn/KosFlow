import Foundation
import Observation

@Observable
@MainActor
final class TransactionsViewModel {
    var transactions: [TransactionDTO] = []
    var wallets: [WalletDTO] = []
    var isLoading: Bool = false
    var errorMessage: String?

    func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            async let txTask = APIClient.shared.fetchTransactions(limit: 50)
            async let walletTask = APIClient.shared.fetchWallets()
            let (txs, fetchedWallets) = try await (txTask, walletTask)
            transactions = txs
            wallets = fetchedWallets
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func createPersonalTransaction(
        type: TransactionType,
        walletId: String,
        toWalletId: String?,
        amountIdr: Int64,
        note: String?
    ) async -> Bool {
        errorMessage = nil
        do {
            let payload = CreateTransactionRequest(
                type: type,
                walletId: walletId,
                useDefaultWallet: false,
                toWalletId: type == .transfer ? toWalletId : nil,
                categoryId: nil,
                groupId: nil,
                totalAmountIdr: amountIdr,
                note: note?.isEmpty == true ? nil : note,
                source: .app,
                idempotencyKey: UUID().uuidString,
                occurredAt: nil,
                splitMethod: nil,
                participantMemberIds: nil,
                exactAllocations: nil
            )
            _ = try await APIClient.shared.createTransaction(payload)
            await load()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
