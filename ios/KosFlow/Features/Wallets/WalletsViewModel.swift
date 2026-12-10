import Foundation
import Observation

@Observable
@MainActor
final class WalletsViewModel {
    var wallets: [WalletDTO] = []
    var selectedWalletTransactions: [TransactionDTO] = []
    var isLoading: Bool = false
    var isLoadingTransactions: Bool = false
    var isOfflineMode: Bool = false
    var errorMessage: String?

    private struct CachePayload: Codable {
        let wallets: [WalletDTO]
        let selectedWalletTransactions: [TransactionDTO]
    }

    var activeWallets: [WalletDTO] {
        wallets.filter { !$0.isArchived }
    }

    var archivedWallets: [WalletDTO] {
        wallets.filter { $0.isArchived }
    }

    func load(selectedWalletId: String? = nil) async {
        if wallets.isEmpty,
           let cached = OfflineCacheStore.shared.load(CachePayload.self, forKey: "wallets") {
            wallets = cached.wallets
            selectedWalletTransactions = cached.selectedWalletTransactions
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            wallets = try await APIClient.shared.fetchWallets(includeArchived: true)
            isOfflineMode = false
            let targetId = selectedWalletId ?? activeWallets.first(where: { $0.isDefault })?.id ?? activeWallets.first?.id
            if let targetId {
                await loadTransactions(for: targetId)
            } else {
                selectedWalletTransactions = []
            }
            OfflineCacheStore.shared.save(
                CachePayload(wallets: wallets, selectedWalletTransactions: selectedWalletTransactions),
                forKey: "wallets"
            )
        } catch {
            if !wallets.isEmpty {
                isOfflineMode = true
            } else {
                errorMessage = error.localizedDescription
            }
        }
    }

    func loadTransactions(for walletId: String) async {
        isLoadingTransactions = true
        defer { isLoadingTransactions = false }

        do {
            selectedWalletTransactions = try await APIClient.shared.fetchTransactions(
                walletId: walletId,
                limit: 30
            )
            isOfflineMode = false
            OfflineCacheStore.shared.save(
                CachePayload(wallets: wallets, selectedWalletTransactions: selectedWalletTransactions),
                forKey: "wallets"
            )
        } catch {
            if !selectedWalletTransactions.isEmpty || !wallets.isEmpty {
                isOfflineMode = true
            } else {
                errorMessage = error.localizedDescription
            }
        }
    }

    func createWallet(
        name: String,
        type: WalletType,
        institutionCode: String? = nil,
        cardNumber: String? = nil,
        initialBalanceIdr: Int64,
        isDefault: Bool
    ) async -> Bool {
        errorMessage = nil
        do {
            let created = try await APIClient.shared.createWallet(
                CreateWalletRequest(
                    name: name,
                    type: type,
                    institutionCode: institutionCode,
                    cardNumber: cardNumber,
                    initialBalanceIdr: initialBalanceIdr,
                    isDefault: isDefault
                )
            )
            await load(selectedWalletId: created.id)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func setDefaultWallet(_ wallet: WalletDTO) async {
        errorMessage = nil
        do {
            _ = try await APIClient.shared.updateWallet(
                id: wallet.id,
                payload: UpdateWalletRequest(
                    name: nil,
                    type: nil,
                    institutionCode: nil,
                    cardNumber: nil,
                    isDefault: true,
                    isArchived: nil
                )
            )
            await load(selectedWalletId: wallet.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func updateWallet(
        id: String,
        name: String,
        type: WalletType,
        institutionCode: String? = nil,
        cardNumber: String? = nil,
        isDefault: Bool
    ) async -> Bool {
        errorMessage = nil
        do {
            _ = try await APIClient.shared.updateWallet(
                id: id,
                payload: UpdateWalletRequest(
                    name: name,
                    type: type,
                    institutionCode: institutionCode,
                    cardNumber: cardNumber,
                    isDefault: isDefault,
                    isArchived: nil
                )
            )
            await load(selectedWalletId: id)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func archiveWallet(_ wallet: WalletDTO) async -> Bool {
        errorMessage = nil
        do {
            _ = try await APIClient.shared.updateWallet(
                id: wallet.id,
                payload: UpdateWalletRequest(
                    name: nil,
                    type: nil,
                    institutionCode: nil,
                    cardNumber: nil,
                    isDefault: nil,
                    isArchived: true
                )
            )
            await load()
            NotificationCenter.default.post(name: .kosFlowTransactionsDidChange, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func restoreWallet(_ wallet: WalletDTO) async -> Bool {
        errorMessage = nil
        do {
            _ = try await APIClient.shared.updateWallet(
                id: wallet.id,
                payload: UpdateWalletRequest(
                    name: nil,
                    type: nil,
                    institutionCode: nil,
                    cardNumber: nil,
                    isDefault: nil,
                    isArchived: false
                )
            )
            await load(selectedWalletId: wallet.id)
            NotificationCenter.default.post(name: .kosFlowTransactionsDidChange, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func transferBetweenWallets(
        fromWalletId: String,
        toWalletId: String,
        amountIdr: Int64,
        note: String?
    ) async -> Bool {
        errorMessage = nil
        do {
            let payload = CreateTransactionRequest(
                type: .transfer,
                walletId: fromWalletId,
                useDefaultWallet: false,
                toWalletId: toWalletId,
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
            await load(selectedWalletId: fromWalletId)
            NotificationCenter.default.post(name: .kosFlowTransactionsDidChange, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    func deleteTransaction(id: String, selectedWalletId: String?) async -> Bool {
        errorMessage = nil
        do {
            _ = try await APIClient.shared.deleteTransaction(id: id)
            await load(selectedWalletId: selectedWalletId)
            NotificationCenter.default.post(name: .kosFlowTransactionsDidChange, object: nil)
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
