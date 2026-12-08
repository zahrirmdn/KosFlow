import Foundation
import Security

/// Thread-safe Keychain wrapper using a Shared Keychain Access Group so both
/// the main KosFlow app and background App Intents can read/write JWT tokens.
final class KeychainManager: @unchecked Sendable {
    static let shared = KeychainManager()

    /// Matches Xcode Signing & Capabilities > Keychain Sharing (`com.kosflow.shared`),
    /// automatically prefixed at runtime with `$(AppIdentifierPrefix)` from Info.plist.
    static let sharedAccessGroupSuffix = AppConfig.keychainSharingGroupSuffix
    private static let serviceName = "com.kosflow.auth"

    private enum AccountKey: String {
        case accessToken = "jwt_access_token"
        case refreshToken = "jwt_refresh_token"
        case userId = "current_user_id"
        case userName = "current_user_name"
        case userEmail = "current_user_email"
    }

    private let lock = NSLock()
    private let accessGroup: String?

    init(accessGroup: String? = AppConfig.resolvedKeychainAccessGroup) {
        self.accessGroup = accessGroup
    }

    // MARK: - Tokens

    func saveTokens(accessToken: String, refreshToken: String? = nil) {
        save(value: accessToken, for: .accessToken)
        if let refreshToken {
            save(value: refreshToken, for: .refreshToken)
        }
    }

    func getAccessToken() -> String? {
        read(for: .accessToken)
    }

    func getRefreshToken() -> String? {
        read(for: .refreshToken)
    }

    // MARK: - User Metadata

    func saveUserSession(userId: String, name: String, email: String?) {
        save(value: userId, for: .userId)
        save(value: name, for: .userName)
        if let email {
            save(value: email, for: .userEmail)
        } else {
            delete(for: .userEmail)
        }
    }

    func getUserId() -> String? {
        read(for: .userId)
    }

    func getUserName() -> String? {
        read(for: .userName)
    }

    func getUserEmail() -> String? {
        read(for: .userEmail)
    }

    func clearAll() {
        for key in [
            AccountKey.accessToken,
            .refreshToken,
            .userId,
            .userName,
            .userEmail,
        ] {
            delete(for: key)
        }
    }

    // MARK: - Low-Level Security Operations

    private func baseQuery(for key: AccountKey, includeAccessGroup: Bool) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.serviceName,
            kSecAttrAccount as String: key.rawValue,
        ]
        if includeAccessGroup, let accessGroup, !accessGroup.isEmpty {
            query[kSecAttrAccessGroup as String] = accessGroup
        }
        return query
    }

    private func save(value: String, for key: AccountKey) {
        lock.lock()
        defer { lock.unlock() }

        guard let data = value.data(using: .utf8) else { return }

        let status = upsert(data: data, for: key, includeAccessGroup: true)
        if status == errSecMissingEntitlement {
            // Fallback for unsigned local simulator builds without keychain-access-groups entitlement.
            _ = upsert(data: data, for: key, includeAccessGroup: false)
        }
    }

    private func upsert(data: Data, for key: AccountKey, includeAccessGroup: Bool) -> OSStatus {
        let query = baseQuery(for: key, includeAccessGroup: includeAccessGroup)
        let attributesToUpdate: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributesToUpdate as CFDictionary)
        if updateStatus == errSecSuccess {
            return errSecSuccess
        }

        if updateStatus == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            return SecItemAdd(addQuery as CFDictionary, nil)
        }

        return updateStatus
    }

    private func read(for key: AccountKey) -> String? {
        lock.lock()
        defer { lock.unlock() }

        if let value = readItem(for: key, includeAccessGroup: true) {
            return value
        }
        return readItem(for: key, includeAccessGroup: false)
    }

    private func readItem(for key: AccountKey, includeAccessGroup: Bool) -> String? {
        var query = baseQuery(for: key, includeAccessGroup: includeAccessGroup)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let string = String(data: data, encoding: .utf8)
        else {
            return nil
        }
        return string
    }

    private func delete(for key: AccountKey) {
        lock.lock()
        defer { lock.unlock() }

        SecItemDelete(baseQuery(for: key, includeAccessGroup: true) as CFDictionary)
        SecItemDelete(baseQuery(for: key, includeAccessGroup: false) as CFDictionary)
    }
}
