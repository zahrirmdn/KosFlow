import Foundation
import Observation

@Observable
@MainActor
final class SessionViewModel {
    private(set) var isAuthenticated: Bool
    private(set) var userId: String?
    private(set) var userName: String
    private(set) var userEmail: String?

    init() {
        let token = KeychainManager.shared.getAccessToken()
        self.isAuthenticated = (token != nil && !(token?.isEmpty ?? true))
        self.userId = KeychainManager.shared.getUserId()
        self.userName = KeychainManager.shared.getUserName() ?? "Pengguna KosFlow"
        self.userEmail = KeychainManager.shared.getUserEmail()
    }

    func applyAuthResponse(_ response: AuthResponse) {
        KeychainManager.shared.saveTokens(
            accessToken: response.accessToken,
            refreshToken: response.refreshToken
        )
        KeychainManager.shared.saveUserSession(
            userId: response.user.id,
            name: response.user.name,
            email: response.user.email
        )
        userId = response.user.id
        userName = response.user.name
        userEmail = response.user.email
        isAuthenticated = true
    }

    func signOut() {
        KeychainManager.shared.clearAll()
        userId = nil
        userName = "Pengguna KosFlow"
        userEmail = nil
        isAuthenticated = false
    }
}
