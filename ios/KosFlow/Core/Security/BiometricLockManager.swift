import Combine
import Foundation
import LocalAuthentication
import SwiftUI
import UIKit

@MainActor
final class BiometricLockManager: ObservableObject {
    static let shared = BiometricLockManager()
    static let enabledStorageKey = "isBiometricLockEnabled"

    @Published var isLocked: Bool = false
    @Published var lastAuthError: String?
    @Published var hasFailedBiometricAttempt: Bool = false

    private var isEvaluating = false
    private var suppressLockUntil: Date?
    private var activeMediaPickerCount: Int = 0

    func suppressNextBackgroundLock(duration: TimeInterval = 6.0) {
        let candidate = Date().addingTimeInterval(duration)
        if let existing = suppressLockUntil, existing > candidate {
            return
        }
        suppressLockUntil = candidate
    }

    func setMediaPickerActive(_ active: Bool) {
        if active {
            activeMediaPickerCount += 1
            suppressNextBackgroundLock(duration: 8.0)
        } else {
            activeMediaPickerCount = max(0, activeMediaPickerCount - 1)
            suppressNextBackgroundLock(duration: 2.0)
        }
    }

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

    func lockIfEnabled(isAuthenticated: Bool, force: Bool = false) {
        guard isAuthenticated, isLockEnabled else {
            isLocked = false
            lastAuthError = nil
            hasFailedBiometricAttempt = false
            return
        }
        if !force {
            if activeMediaPickerCount > 0 {
                return
            }
            if let suppressUntil = suppressLockUntil, Date() < suppressUntil {
                return
            }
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

/// Presents `BiometricLockView` inside a dedicated top-level `UIWindow` (`windowLevel = .alert + 1`)
/// so active `.sheet` and `.fullScreenCover` modals (like Catat Patungan) stay intact underneath
/// without dismissing or losing form state.
@MainActor
final class BiometricLockWindowPresenter: ObservableObject {
    private var lockWindow: UIWindow?

    func update(
        isPresented: Bool,
        lockManager: BiometricLockManager,
        userName: String?,
        canAutoPrompt: Bool
    ) {
        if isPresented {
            let lockRootView = BiometricLockView(
                lockManager: lockManager,
                userName: userName,
                canAutoPrompt: canAutoPrompt
            )

            if let existingWindow = lockWindow,
               let hosting = existingWindow.rootViewController as? UIHostingController<BiometricLockView> {
                hosting.rootView = lockRootView
                existingWindow.isHidden = false
                existingWindow.makeKeyAndVisible()
                return
            }

            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            guard let targetScene = scenes.first(where: { $0.activationState == .foregroundActive })
                ?? scenes.first(where: { $0.activationState == .foregroundInactive })
                ?? scenes.first
            else {
                return
            }

            let window = UIWindow(windowScene: targetScene)
            window.windowLevel = .alert + 1
            let hosting = UIHostingController(rootView: lockRootView)
            hosting.view.backgroundColor = .clear
            window.rootViewController = hosting
            window.alpha = 0
            window.makeKeyAndVisible()
            UIView.animate(withDuration: 0.22) {
                window.alpha = 1
            }
            lockWindow = window
        } else if let windowToHide = lockWindow {
            lockWindow = nil
            UIView.animate(withDuration: 0.22, animations: {
                windowToHide.alpha = 0
            }) { _ in
                windowToHide.isHidden = true
                windowToHide.rootViewController = nil
            }
        }
    }
}
