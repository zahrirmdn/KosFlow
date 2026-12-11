import LocalAuthentication
import SwiftUI
import UIKit

struct BiometricLockView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject var lockManager: BiometricLockManager
    var userName: String? = nil
    var canAutoPrompt: Bool = true
    @State private var didAutoPromptForCurrentLock = false

    private var greetingEyebrow: String {
        let trimmed = (userName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if let first = trimmed.split(separator: " ").first, !first.isEmpty {
            return "Hai, \(first)"
        }
        return "Keamanan Aktif"
    }

    private var topWashColors: [Color] {
        if colorScheme == .dark {
            return [
                Color(hex: 0x32343E).opacity(0.62),
                Color(hex: 0x1D1E24).opacity(0.24),
                KosFlowColors.bgCanvas,
            ]
        }
        return [
            Color(hex: 0x0C0C0E).opacity(0.84),
            Color(hex: 0x141418).opacity(0.30),
            KosFlowColors.bgCanvas,
        ]
    }

    var body: some View {
        GeometryReader { geometry in
            let showFailureControls = lockManager.hasFailedBiometricAttempt || lockManager.lastAuthError != nil
            let logoSize: CGFloat = 126
            let logoToEyebrowSpacing: CGFloat = 42
            let washBodyHeight = max(230, geometry.size.height - (showFailureControls ? 430 : 326))

            ZStack(alignment: .top) {
                KosFlowColors.bgCanvas
                    .ignoresSafeArea()

                // 1. Top Monochrome Slate/Obsidian Wash matching AuthView
                LinearGradient(
                    stops: [
                        Gradient.Stop(color: topWashColors[0], location: 0.0),
                        Gradient.Stop(color: topWashColors[1], location: 0.55),
                        Gradient.Stop(color: topWashColors[2], location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: washBodyHeight + geometry.safeAreaInsets.top)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)

                VStack(spacing: 0) {
                    // Centered SplashLogo inside Top Wash
                    VStack(spacing: 0) {
                        Spacer(minLength: 36)

                        Image("SplashLogo")
                            .resizable()
                            .scaledToFill()
                            .frame(width: logoSize, height: logoSize)
                            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 28, style: .continuous)
                                    .stroke(Color.white.opacity(colorScheme == .dark ? 0.22 : 0.35), lineWidth: 1)
                            )
                            .shadow(
                                color: Color.black.opacity(colorScheme == .dark ? 0.40 : 0.18),
                                radius: 20,
                                x: 0,
                                y: 12
                            )
                            .padding(.bottom, logoToEyebrowSpacing)
                    }
                    .frame(height: washBodyHeight)

                    // 2. Centered Editorial Text Block
                    VStack(spacing: 0) {
                        HStack(spacing: 6) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 13, weight: .semibold))
                            Text(greetingEyebrow)
                                .font(.system(size: 16, weight: .medium))
                        }
                        .foregroundStyle(KosFlowColors.textSecondary)
                        .padding(.bottom, 16)

                        Text("KosFlow Terkunci")
                            .font(.system(size: 28, weight: .bold))
                            .lineSpacing(3)
                            .foregroundStyle(KosFlowColors.textPrimary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.bottom, 18)

                        Text("Saldo dompet dan catatan keuanganmu tetap aman terlindungi.")
                            .font(.system(size: 14, weight: .regular))
                            .lineSpacing(3)
                            .foregroundStyle(KosFlowColors.textSecondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 308)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, showFailureControls ? 18 : 34)

                    // 3. Soft Error Pill (muncul hanya setelah gagal verifikasi)
                    if let error = lockManager.lastAuthError {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.circle.fill")
                                .font(.system(size: 13, weight: .semibold))
                            Text(error)
                                .font(.system(size: 13, weight: .medium))
                        }
                        .foregroundStyle(KosFlowColors.semanticDanger)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(
                            Capsule()
                                .fill(KosFlowColors.semanticDanger.opacity(0.12))
                        )
                        .padding(.horizontal, 24)
                        .padding(.bottom, 16)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    }

                    // 4. Bottom Action Stack (matching AuthView 16pt rounded cards)
                    VStack(spacing: 14) {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            Task {
                                _ = await lockManager.unlock()
                            }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: lockManager.availableBiometryIcon)
                                    .font(.system(size: 17, weight: .semibold))
                                Text("Buka dengan \(lockManager.availableBiometryLabel)")
                                    .font(.system(size: 16, weight: .semibold))
                            }
                            .foregroundStyle(colorScheme == .dark ? Color(hex: 0x111113) : Color.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(
                                        LinearGradient(
                                            colors: colorScheme == .dark
                                                ? [Color(hex: 0xF5F5F7), Color(hex: 0xE5E5EA)]
                                                : [KosFlowColors.surfaceDarkStart, KosFlowColors.surfaceDarkEnd],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .stroke(
                                                Color.white.opacity(colorScheme == .dark ? 0.20 : 0.08),
                                                lineWidth: 1
                                            )
                                    )
                            )
                            .shadow(
                                color: Color.black.opacity(colorScheme == .dark ? 0.36 : 0.18),
                                radius: 12,
                                x: 0,
                                y: 6
                            )
                        }
                        .buttonStyle(.plain)

                        if showFailureControls {
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                Task {
                                    _ = await lockManager.unlockWithPasscode()
                                }
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "key.fill")
                                        .font(.system(size: 15, weight: .semibold))
                                    Text("Gunakan Kode Sandi iPhone")
                                        .font(.system(size: 16, weight: .semibold))
                                }
                                .foregroundStyle(KosFlowColors.textPrimary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 54)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(KosFlowColors.bgCard)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: lockManager.lastAuthError)
        .animation(.easeInOut(duration: 0.25), value: lockManager.hasFailedBiometricAttempt)
        .task(id: canAutoPrompt) {
            guard canAutoPrompt,
                  UIApplication.shared.applicationState == .active,
                  !didAutoPromptForCurrentLock
            else { return }
            didAutoPromptForCurrentLock = true
            _ = await lockManager.unlock()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            guard canAutoPrompt, !didAutoPromptForCurrentLock else { return }
            didAutoPromptForCurrentLock = true
            Task { _ = await lockManager.unlock() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            didAutoPromptForCurrentLock = false
        }
    }
}
