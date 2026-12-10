import Foundation
import Observation

@Observable
@MainActor
final class SessionViewModel {
    private static let paydayDefaultsKey = "kosflow_user_payday_day"
    private static let paymentInfoDefaultsKey = "kosflow_user_payment_account_info"
    private static let cachedUserProfileKey = "session_user_profile_v1"

    private(set) var isAuthenticated: Bool
    private(set) var userId: String?
    private(set) var userName: String
    private(set) var userEmail: String?
    private(set) var userAvatarUrl: String?
    private(set) var userPhoneNumber: String?
    private(set) var hasPassword: Bool
    private(set) var paydayDay: Int
    private(set) var paymentAccountInfo: String?

    init() {
        let token = KeychainManager.shared.getAccessToken()
        self.isAuthenticated = (token != nil && !(token?.isEmpty ?? true))
        let cachedUser = OfflineCacheStore.shared.load(UserDTO.self, forKey: Self.cachedUserProfileKey)
        self.userId = cachedUser?.id ?? KeychainManager.shared.getUserId()
        self.userName = cachedUser?.name ?? KeychainManager.shared.getUserName() ?? "Pengguna KosFlow"
        self.userEmail = cachedUser?.email ?? KeychainManager.shared.getUserEmail()
        self.userAvatarUrl = cachedUser?.avatarUrl
        self.userPhoneNumber = cachedUser?.phoneNumber
        self.hasPassword = cachedUser?.hasPassword ?? false
        let savedPayday = cachedUser?.paydayDay ?? UserDefaults.standard.integer(forKey: Self.paydayDefaultsKey)
        self.paydayDay = (1...28).contains(savedPayday) ? savedPayday : 1
        self.paymentAccountInfo = cachedUser?.paymentAccountInfo ?? UserDefaults.standard.string(forKey: Self.paymentInfoDefaultsKey)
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
        OfflineCacheStore.shared.save(user, forKey: Self.cachedUserProfileKey)
        userId = user.id
        userName = user.name
        userEmail = user.email
        userAvatarUrl = user.avatarUrl
        userPhoneNumber = user.phoneNumber
        if let serverHasPassword = user.hasPassword {
            hasPassword = serverHasPassword
        }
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
        userAvatarUrl = nil
        userPhoneNumber = nil
        hasPassword = false
        paydayDay = 1
        paymentAccountInfo = nil
        isAuthenticated = false
    }
}
