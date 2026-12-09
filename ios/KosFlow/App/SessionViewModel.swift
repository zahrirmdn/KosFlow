import Foundation
import Observation

@Observable
@MainActor
final class SessionViewModel {
    private static let paydayDefaultsKey = "kosflow_user_payday_day"
    private static let paymentInfoDefaultsKey = "kosflow_user_payment_account_info"

    private(set) var isAuthenticated: Bool
    private(set) var userId: String?
    private(set) var userName: String
    private(set) var userEmail: String?
    private(set) var paydayDay: Int
    private(set) var paymentAccountInfo: String?

    init() {
        let token = KeychainManager.shared.getAccessToken()
        self.isAuthenticated = (token != nil && !(token?.isEmpty ?? true))
        self.userId = KeychainManager.shared.getUserId()
        self.userName = KeychainManager.shared.getUserName() ?? "Pengguna KosFlow"
        self.userEmail = KeychainManager.shared.getUserEmail()
        let savedPayday = UserDefaults.standard.integer(forKey: Self.paydayDefaultsKey)
        self.paydayDay = (1...28).contains(savedPayday) ? savedPayday : 1
        self.paymentAccountInfo = UserDefaults.standard.string(forKey: Self.paymentInfoDefaultsKey)
    }

    func applyAuthResponse(_ response: AuthResponse) {
        KeychainManager.shared.saveTokens(
            accessToken: response.accessToken,
            refreshToken: response.refreshToken
        )
        applyUserProfile(response.user)
        isAuthenticated = true
    }

    func applyUserProfile(_ user: UserDTO) {
        KeychainManager.shared.saveUserSession(
            userId: user.id,
            name: user.name,
            email: user.email
        )
        userId = user.id
        userName = user.name
        userEmail = user.email
        let resolvedPayday = (1...28).contains(user.paydayDay ?? 1) ? (user.paydayDay ?? 1) : 1
        paydayDay = resolvedPayday
        paymentAccountInfo = user.paymentAccountInfo
        UserDefaults.standard.set(resolvedPayday, forKey: Self.paydayDefaultsKey)
        if let info = user.paymentAccountInfo, !info.isEmpty {
            UserDefaults.standard.set(info, forKey: Self.paymentInfoDefaultsKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.paymentInfoDefaultsKey)
        }
    }

    func signOut() {
        KeychainManager.shared.clearAll()
        OfflineCacheStore.shared.clearAll()
        UserDefaults.standard.removeObject(forKey: Self.paydayDefaultsKey)
        UserDefaults.standard.removeObject(forKey: Self.paymentInfoDefaultsKey)
        UserDefaults.standard.set(false, forKey: BiometricLockManager.enabledStorageKey)
        userId = nil
        userName = "Pengguna KosFlow"
        userEmail = nil
        paydayDay = 1
        paymentAccountInfo = nil
        isAuthenticated = false
    }
}
