import Foundation

/// Centralized configuration shared by the main KosFlow app and App Intents.
enum AppConfig {
    #if DEBUG
    static let apiBaseURL = "https://kosflow-backend-iota.vercel.app/api/v1"
    #else
    static let apiBaseURL = "https://kosflow-backend-iota.vercel.app/api/v1"
    #endif

    /// Keychain Sharing suffix configured in Xcode Signing & Capabilities > Keychain Sharing.
    /// Combined with `$(AppIdentifierPrefix)` from Info.plist at runtime.
    static let keychainSharingGroupSuffix = "com.kosflow.shared"

    static var resolvedKeychainAccessGroup: String? {
        let prefix = Bundle.main.object(forInfoDictionaryKey: "AppIdentifierPrefix") as? String ?? ""
        let trimmedPrefix = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPrefix.isEmpty, !trimmedPrefix.contains("$(") else {
            return nil
        }
        return "\(trimmedPrefix)\(keychainSharingGroupSuffix)"
    }
}
