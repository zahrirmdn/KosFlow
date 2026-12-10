import Combine
import Foundation
import LocalAuthentication
import SwiftUI
import UIKit

@MainActor
final class BiometricLockManager: ObservableObject {
    static let enabledStorageKey = "isBiometricLockEnabled"

    @Published var isLocked: Bool = false
    @Published var lastAuthError: String?
    @Published var hasFailedBiometricAttempt: Bool = false

    private var isEvaluating = false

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
            lastAuthError = nil
            hasFailedBiometricAttempt = false
            return
        }
        if !isLocked {
            lastAuthError = nil
            hasFailedBiometricAttempt = false
            isLocked = true
        }
    }

    func unlock() async -> Bool {
        await evaluateAuthentication(allowPasscodeFallback: false)
    }

    func unlockWithPasscode() async -> Bool {
        await evaluateAuthentication(allowPasscodeFallback: true)
    }

    private func evaluateAuthentication(allowPasscodeFallback: Bool) async -> Bool {
        guard !isEvaluating else { return false }
        isEvaluating = true
        defer { isEvaluating = false }

        lastAuthError = nil
        let context = LAContext()
        context.localizedCancelTitle = "Batal"

        let policy: LAPolicy
        var policyError: NSError?
        if allowPasscodeFallback {
            policy = .deviceOwnerAuthentication
        } else if context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &policyError) {
            policy = .deviceOwnerAuthenticationWithBiometrics
            context.localizedFallbackTitle = "Gunakan Kode Sandi"
        } else {
            policy = .deviceOwnerAuthentication
        }

        guard context.canEvaluatePolicy(policy, error: &policyError) else {
            hasFailedBiometricAttempt = true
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
                lastAuthError = nil
                hasFailedBiometricAttempt = false
                withAnimation(.easeInOut(duration: 0.25)) {
                    isLocked = false
                }
            }
            return success
        } catch let laError as LAError {
            switch laError.code {
            case .appCancel, .systemCancel:
                // Interrupted by lifecycle/splash transition, not a user failure.
                return false
            case .userFallback:
                isEvaluating = false
                return await evaluateAuthentication(allowPasscodeFallback: true)
            default:
                hasFailedBiometricAttempt = true
                lastAuthError = "Verifikasi gagal. Coba lagi."
                return false
            }
        } catch {
            hasFailedBiometricAttempt = true
            lastAuthError = "Verifikasi gagal. Coba lagi."
            return false
        }
    }

    func verifyBeforeEnabling() async -> Bool {
        await evaluateAuthentication(allowPasscodeFallback: true)
    }
}
