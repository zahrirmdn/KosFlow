import Foundation
import Observation

@Observable
@MainActor
final class WalletsViewModel {
    var wallets: [WalletDTO] = []
    var isLoading: Bool = false
    var errorMessage: String?

    func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            wallets = try await APIClient.shared.fetchWallets()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func createWallet(
        name: String,
        type: WalletType,
        initialBalanceIdr: Int64,
        isDefault: Bool
    ) async -> Bool {
        errorMessage = nil
        do {
            _ = try await APIClient.shared.createWallet(
                CreateWalletRequest(
                    name: name,
                    type: type,
                    initialBalanceIdr: initialBalanceIdr,
                    isDefault: isDefault
                )
            )
            await load()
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
                    isDefault: true,
                    isArchived: nil
                )
            )
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
