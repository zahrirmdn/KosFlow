import SwiftUI

struct BiometricLockView: View {
    @ObservedObject var lockManager: BiometricLockManager

    var body: some View {
        ZStack {
            KosFlowColors.bgCanvas
                .ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()

                ZStack {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [KosFlowColors.surfaceDarkStart, KosFlowColors.surfaceDarkEnd],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 88, height: 88)
                        .shadow(color: Color.black.opacity(0.14), radius: 16, x: 0, y: 10)

                    Image(systemName: lockManager.availableBiometryIcon)
                        .font(.system(size: 36, weight: .semibold))
                        .foregroundStyle(Color.white)
                }

                VStack(spacing: 8) {
                    Text("KosFlow Terkunci")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(KosFlowColors.textPrimary)

                    Text("Gunakan \(lockManager.availableBiometryLabel) untuk membuka akses dompet dan catatan Anda.")
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(KosFlowColors.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                }

                if let error = lockManager.lastAuthError {
                    Text(error)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KosFlowColors.semanticDanger)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }

                Spacer()

                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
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
                }
                .buttonStyle(.plain)
                .padding(.horizontal, KosFlowMetrics.screenPadding)
                .padding(.bottom, 28)
            }
        }
        .task {
            _ = await lockManager.unlock()
        }
    }
}
