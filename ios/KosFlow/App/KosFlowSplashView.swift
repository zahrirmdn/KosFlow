import SwiftUI

struct KosFlowSplashView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var isSessionReady: Bool = true
    let onFinished: () -> Void

    @State private var logoScale: CGFloat = 0.94
    @State private var logoOpacity: Double = 0
    @State private var isDismissing: Bool = false
    @State private var minDurationElapsed: Bool = false

    var body: some View {
        ZStack {
            KosFlowColors.bgCanvas
                .ignoresSafeArea()

            Image("SplashLogo")
                .resizable()
                .scaledToFill()
                .frame(width: 88, height: 88)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(
                            colorScheme == .dark ? Color.white.opacity(0.10) : Color.clear,
                            lineWidth: 1
                        )
                )
                .shadow(
                    color: colorScheme == .light ? Color.black.opacity(0.10) : Color.clear,
                    radius: colorScheme == .light ? 18 : 0,
                    x: 0,
                    y: colorScheme == .light ? 8 : 0
                )
                .offset(y: -12)
                .scaleEffect(logoScale)
                .opacity(logoOpacity)

            VStack {
                Spacer()
                Text("KosFlow")
                    .font(.system(size: 15, weight: .semibold))
                    .tracking(0.3)
                    .foregroundStyle(KosFlowColors.textSecondary)
                    .padding(.bottom, 36)
            }
            .opacity(logoOpacity)
        }
        .opacity(isDismissing ? 0 : 1)
        .task {
            if reduceMotion {
                logoScale = 1.0
                logoOpacity = 1.0
            } else {
                withAnimation(.easeOut(duration: 0.28)) {
                    logoScale = 1.0
                    logoOpacity = 1.0
                }
            }

            try? await Task.sleep(for: .milliseconds(650))
            minDurationElapsed = true
            if isSessionReady {
                await dismissSplash()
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
        let duration = reduceMotion ? 0.16 : 0.24
        withAnimation(.easeInOut(duration: duration)) {
            isDismissing = true
        }
        try? await Task.sleep(for: .milliseconds(Int(duration * 1000)))
        onFinished()
    }
}
