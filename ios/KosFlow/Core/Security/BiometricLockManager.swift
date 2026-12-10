import Combine
import Foundation
import LocalAuthentication
import SwiftUI

@MainActor
final class BiometricLockManager: ObservableObject {
    static let enabledStorageKey = "isBiometricLockEnabled"

    @Published var isLocked: Bool = false
    @Published var lastAuthError: String?

    var isLockEnabled: Bool {
        UserDefaults.standard.bool(forKey: Self.enabledStorageKey)
    }

    var availableBiometryLabel: String {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return "Kunci Perangkat"
        }
        switch context.biometryType {
        case .faceID:
            return "Face ID"
        case .touchID:
            return "Touch ID"
        default:
            return "Kode Sandi Perangkat"
        }
    }

    var availableBiometryIcon: String {
        let context = LAContext()
        var error: NSError?
        _ = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
        switch context.biometryType {
        case .faceID:
            return "faceid"
        case .touchID:
            return "touchid"
        default:
            return "lock.open.fill"
        }
    }

    func lockIfEnabled(isAuthenticated: Bool) {
        guard isAuthenticated, isLockEnabled else {
            isLocked = false
            return
        }
        isLocked = true
    }

    func unlock() async -> Bool {
        await evaluateAuthentication(policy: .deviceOwnerAuthentication)
    }

    func unlockWithPasscode() async -> Bool {
        await evaluateAuthentication(policy: .deviceOwnerAuthentication)
    }

    private func evaluateAuthentication(policy: LAPolicy) async -> Bool {
        lastAuthError = nil
        let context = LAContext()
        context.localizedCancelTitle = "Batal"

        var policyError: NSError?
        guard context.canEvaluatePolicy(policy, error: &policyError) else {
            lastAuthError = policyError?.localizedDescription
                ?? "Autentikasi perangkat tidak tersedia pada perangkat ini."
            return false
        }

        do {
            let success = try await context.evaluatePolicy(
                policy,
                localizedReason: "Buka kunci aplikasi KosFlow"
            )
            if success {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.easeInOut(duration: 0.25)) {
                    isLocked = false
                }
            }
            return success
        } catch {
            lastAuthError = "Verifikasi gagal. Coba lagi."
            return false
        }
    }

    func verifyBeforeEnabling() async -> Bool {
        await unlock()
    }
}
