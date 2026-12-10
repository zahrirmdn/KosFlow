import LocalAuthentication
import SwiftUI
import UIKit

struct BiometricLockView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var lockManager: BiometricLockManager
    var userName: String? = nil

    private var greetingEyebrow: String {
        let trimmed = (userName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if let first = trimmed.split(separator: " ").first, !first.isEmpty {
            return "Hai, \(first)"
        }
        return "Keamanan Aktif"
    }

    private var topWashColor: Color {
        Color(hex: 0x0A84FF).opacity(colorScheme == .dark ? 0.28 : 0.45)
    }

    var body: some View {
        GeometryReader { geometry in
            let washHeight = (geometry.size.height * 0.34) + geometry.safeAreaInsets.top

            ZStack(alignment: .top) {
                // 1. Privacy Shield Backdrop
                KosFlowColors.bgCanvas
                    .opacity(0.90)
                    .ignoresSafeArea()
                    .background(.regularMaterial)
                    .ignoresSafeArea()

                // Soft Top Blue Wash matching AuthView
                LinearGradient(
                    colors: [
                        topWashColor,
                        Color.clear,
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: washHeight)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)

                VStack(spacing: 0) {
                    Spacer()

                    // 2. Hero Brand Emblem + Personal Greeting
                    VStack(spacing: 22) {
                        ZStack {
                            Circle()
                                .fill(KosFlowColors.bgCard.opacity(0.55))
                                .frame(width: 124, height: 124)
                                .overlay(
                                    Circle()
                                        .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                                )

                            ZStack(alignment: .bottomTrailing) {
                                Image("SplashLogo")
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 84, height: 84)
                                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                                            .stroke(
                                                colorScheme == .dark ? Color.white.opacity(0.14) : Color.clear,
                                                lineWidth: 1
                                            )
                                    )
                                    .shadow(
                                        color: colorScheme == .light ? Color.black.opacity(0.14) : .clear,
                                        radius: 14,
                                        x: 0,
                                        y: 6
                                    )

                                ZStack {
                                    Circle()
                                        .fill(KosFlowColors.accentPrimary)
                                        .frame(width: 28, height: 28)

                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(Color.white)
                                }
                                .overlay(
                                    Circle()
                                        .stroke(KosFlowColors.bgCanvas, lineWidth: 3)
                                )
                                .offset(x: 6, y: 6)
                            }
                        }

                        VStack(spacing: 8) {
                            Text(greetingEyebrow)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(KosFlowColors.textSecondary)

                            Text("KosFlow Terkunci")
                                .font(.system(size: 26, weight: .bold))
                                .foregroundStyle(KosFlowColors.textPrimary)

                            Text("Saldo dompet dan catatan keuanganmu tetap aman terlindungi.")
                                .font(.system(size: 14, weight: .regular))
                                .foregroundStyle(KosFlowColors.textSecondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 270)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.top, 2)
                        }

                        // 3. Soft Error Pill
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
                            .transition(.opacity.combined(with: .scale(scale: 0.96)))
                        }
                    }
                    .offset(y: -24)
                    .padding(.horizontal, 24)

                    Spacer()

                    // 4. Bottom Action Stack + Passcode Fallback
                    VStack(spacing: 12) {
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
                            .foregroundStyle(Color.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .background(
                                Capsule()
                                    .fill(KosFlowColors.accentPrimary)
                            )
                            .shadow(
                                color: KosFlowColors.accentPrimary.opacity(0.24),
                                radius: 12,
                                x: 0,
                                y: 6
                            )
                        }
                        .buttonStyle(.plain)

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            Task {
                                _ = await lockManager.unlockWithPasscode()
                            }
                        } label: {
                            Text("Gunakan Kode Sandi iPhone")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(KosFlowColors.textSecondary)
                                .frame(minHeight: 36)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 28)
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: lockManager.lastAuthError)
        .task {
            _ = await lockManager.unlock()
        }
    }
}
