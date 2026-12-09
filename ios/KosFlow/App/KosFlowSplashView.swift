import SwiftUI

struct KosFlowSplashView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var isSessionReady: Bool = true
    let onFinished: () -> Void

    @State private var logoScale: CGFloat = 0.86
    @State private var logoOpacity: Double = 0
    @State private var textOffsetY: CGFloat = 8
    @State private var textOpacity: Double = 0
    @State private var isDismissing: Bool = false
    @State private var showSlowSessionSpinner: Bool = false
    @State private var minDurationElapsed: Bool = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0x1A1D24), Color(hex: 0x0E1014)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 18) {
                ZStack {
                    Circle()
                        .fill(Color(hex: 0x0A84FF).opacity(0.18))
                        .frame(width: 210, height: 210)
                        .blur(radius: 48)

                    Image("SplashLogo")
                        .resizable()
                        .scaledToFill()
                        .frame(width: 104, height: 104)
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .stroke(Color.white.opacity(0.12), lineWidth: 1)
                        )
                        .shadow(color: Color.black.opacity(0.45), radius: 20, x: 0, y: 10)
                }
                .scaleEffect(logoScale)
                .opacity(logoOpacity)

                VStack(spacing: 6) {
                    Text("KosFlow")
                        .font(.system(size: 28, weight: .bold))
                        .tracking(-0.5)
                        .foregroundStyle(Color.white)

                    Text("Keuangan Pribadi & Patungan Kos")
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(Color.white.opacity(0.58))
                }
                .offset(y: textOffsetY)
                .opacity(textOpacity)
            }

            if showSlowSessionSpinner {
                VStack {
                    Spacer()
                    ProgressView()
                        .controlSize(.small)
                        .tint(Color.white.opacity(0.55))
                        .padding(.bottom, 44)
                }
                .transition(.opacity)
            }
        }
        .scaleEffect(isDismissing && !reduceMotion ? 1.04 : 1.0)
        .opacity(isDismissing ? 0 : 1)
        .task {
            if reduceMotion {
                logoScale = 1.0
                logoOpacity = 1.0
                textOffsetY = 0
                textOpacity = 1.0
            } else {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.78)) {
                    logoScale = 1.0
                    logoOpacity = 1.0
                }
                withAnimation(.easeOut(duration: 0.32).delay(0.14)) {
                    textOffsetY = 0
                    textOpacity = 1.0
                }
            }

            try? await Task.sleep(for: .milliseconds(950))
            minDurationElapsed = true
            if isSessionReady {
                await dismissSplash()
            } else {
                withAnimation(.easeIn(duration: 0.2)) {
                    showSlowSessionSpinner = true
                }
            }
        }
        .onChange(of: isSessionReady) { _, ready in
            guard ready, minDurationElapsed, !isDismissing else { return }
            Task { await dismissSplash() }
        }
    }

    @MainActor
    private func dismissSplash() async {
        guard !isDismissing else { return }
        let exitDuration = reduceMotion ? 0.18 : 0.32
        withAnimation(.easeOut(duration: exitDuration)) {
            isDismissing = true
        }
        try? await Task.sleep(for: .milliseconds(Int(exitDuration * 1000)))
        onFinished()
    }
}
