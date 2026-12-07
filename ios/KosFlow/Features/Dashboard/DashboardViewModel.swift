import Foundation
import Observation

@Observable
@MainActor
final class DashboardViewModel {
    var summary: DashboardSummaryDTO?
    var wallets: [WalletDTO] = []
    var isLoading: Bool = false
    var errorMessage: String?

    func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            async let summaryTask = APIClient.shared.fetchDashboardSummary()
            async let walletsTask = APIClient.shared.fetchWallets()
            let (fetchedSummary, fetchedWallets) = try await (summaryTask, walletsTask)
            summary = fetchedSummary
            wallets = fetchedWallets
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
