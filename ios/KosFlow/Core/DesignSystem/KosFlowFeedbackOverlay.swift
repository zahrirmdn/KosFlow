import SwiftUI
import UIKit

// MARK: - Global Feedback State Manager

@MainActor
final class KosFlowFeedbackCenter: ObservableObject {
    enum Kind {
        case success
        case error
    }

    struct FeedbackItem: Identifiable {
        let id = UUID()
        let kind: Kind
        let title: String
        let message: String
        let buttonTitle: String
        let retryAction: (() -> Void)?
    }

    @Published private(set) var currentFeedback: FeedbackItem?
    private var pendingShowTask: Task<Void, Never>?

    func showSuccess(
        title: String,
        message: String,
        buttonTitle: String = "Selesai"
    ) {
        present(
            FeedbackItem(
                kind: .success,
                title: title,
                message: message,
                buttonTitle: buttonTitle,
                retryAction: nil
            )
        )
    }

    func showError(
        title: String,
        message: String,
        buttonTitle: String = "Tutup",
        retryAction: (() -> Void)? = nil
    ) {
        present(
            FeedbackItem(
                kind: .error,
                title: title,
                message: message,
                buttonTitle: buttonTitle,
                retryAction: retryAction
            )
        )
    }

    func dismiss() {
        pendingShowTask?.cancel()
        pendingShowTask = nil
        withAnimation(.easeOut(duration: 0.20)) {
            currentFeedback = nil
        }
    }

    private func present(_ item: FeedbackItem) {
        pendingShowTask?.cancel()
        pendingShowTask = Task { @MainActor [weak self] in
            // Allow dismissing modal sheets a brief beat to clear before rising from bottom
            try? await Task.sleep(for: .milliseconds(160))
            guard !Task.isCancelled, let self else { return }
            withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
                self.currentFeedback = item
            }
        }
    }
}

// MARK: - Custom Animated Shapes for Checkmark / Xmark

private struct FeedbackCheckmarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height
        path.move(to: CGPoint(x: w * 0.22, y: h * 0.52))
        path.addLine(to: CGPoint(x: w * 0.42, y: h * 0.72))
        path.addLine(to: CGPoint(x: w * 0.78, y: h * 0.30))
        return path
    }
}

private struct FeedbackXmarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height
        path.move(to: CGPoint(x: w * 0.28, y: h * 0.28))
        path.addLine(to: CGPoint(x: w * 0.72, y: h * 0.72))
        path.move(to: CGPoint(x: w * 0.72, y: h * 0.28))
        path.addLine(to: CGPoint(x: w * 0.28, y: h * 0.72))
        return path
    }
}

// MARK: - Overlay Presentation View

private struct KosFlowFeedbackOverlayHost: View {
    @ObservedObject var center: KosFlowFeedbackCenter

    var body: some View {
        ZStack(alignment: .bottom) {
            if let item = center.currentFeedback {
                KosFlowFeedbackCardOverlay(
                    item: item,
                    onDismiss: {
                        center.dismiss()
                    },
                    onRetry: { retry in
                        center.dismiss()
                        retry()
                    }
                )
                .id(item.id)
                .transition(.opacity)
            }
        }
        .animation(.spring(response: 0.36, dampingFraction: 0.84), value: center.currentFeedback?.id)
    }
}

private struct KosFlowFeedbackCardOverlay: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let item: KosFlowFeedbackCenter.FeedbackItem
    let onDismiss: () -> Void
    let onRetry: (@escaping () -> Void) -> Void

    @State private var cardVisible = false
    @State private var sealScale: CGFloat = 0.6
    @State private var sealRotation: Double = -15
    @State private var glyphTrim: CGFloat = 0

    private var isSuccess: Bool {
        item.kind == .success
    }

    private var sealTint: Color {
        if isSuccess {
            return colorScheme == .dark
                ? Color(hex: 0x22C55E).opacity(0.22)
                : Color(hex: 0xD9F99D)
        } else {
            return Color(hex: 0xEF4444).opacity(0.18)
        }
    }

    private var glyphColor: Color {
        if isSuccess {
            return colorScheme == .dark ? Color(hex: 0x4ADE80) : Color(hex: 0x15803D)
        } else {
            return colorScheme == .dark ? Color(hex: 0xF87171) : Color(hex: 0xB91C1C)
        }
    }

    private var primaryButtonBackground: Color {
        colorScheme == .dark ? Color(hex: 0xF4F4F6) : Color(hex: 0x1C1F26)
    }

    private var primaryButtonForeground: Color {
        colorScheme == .dark ? Color(hex: 0x111318) : Color.white
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            // Blurred Backdrop
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(
                    Color.black.opacity(colorScheme == .dark ? 0.45 : 0.22)
                )
                .ignoresSafeArea()
                .onTapGesture {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    onDismiss()
                }

            // Bottom Floating Card
            if cardVisible {
                VStack(spacing: 0) {
                    // Animated Scalloped Seal Badge
                    ZStack {
                        Image(systemName: "seal.fill")
                            .font(.system(size: 84, weight: .regular))
                            .foregroundStyle(sealTint)
                            .scaleEffect(sealScale)
                            .rotationEffect(.degrees(sealRotation))

                        Group {
                            if isSuccess {
                                FeedbackCheckmarkShape()
                                    .trim(from: 0, to: glyphTrim)
                                    .stroke(
                                        glyphColor,
                                        style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round)
                                    )
                            } else {
                                FeedbackXmarkShape()
                                    .trim(from: 0, to: glyphTrim)
                                    .stroke(
                                        glyphColor,
                                        style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round)
                                    )
                            }
                        }
                        .frame(width: 42, height: 42)
                    }
                    .frame(width: 84, height: 84)
                    .padding(.top, 8)
                    .padding(.bottom, 18)

                    Text(item.title)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(KosFlowColors.textPrimary)
                        .multilineTextAlignment(.center)
                        .padding(.bottom, 8)

                    Text(item.message)
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(KosFlowColors.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 24)

                    VStack(spacing: 10) {
                        if item.kind == .error, let retryAction = item.retryAction {
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                onRetry(retryAction)
                            } label: {
                                Text("Coba Lagi")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(Color.white)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 50)
                                    .background(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .fill(KosFlowColors.accentPrimary)
                                    )
                            }
                            .buttonStyle(.plain)
                        }

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            onDismiss()
                        } label: {
                            Text(item.buttonTitle)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(primaryButtonForeground)
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(primaryButtonBackground)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 24)
                .padding(.bottom, 20)
                .frame(maxWidth: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 32, style: .continuous)
                        .fill(KosFlowColors.bgCard)
                        .overlay(
                            RoundedRectangle(cornerRadius: 32, style: .continuous)
                                .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                        )
                        .shadow(
                            color: colorScheme == .light ? Color.black.opacity(0.12) : .clear,
                            radius: 24,
                            x: 0,
                            y: 8
                        )
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onAppear {
            UINotificationFeedbackGenerator().notificationOccurred(isSuccess ? .success : .error)
            if reduceMotion {
                cardVisible = true
                sealScale = 1.0
                sealRotation = 0
                glyphTrim = 1.0
            } else {
                withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
                    cardVisible = true
                    sealScale = 1.0
                    sealRotation = 0
                }
                withAnimation(.easeOut(duration: 0.28).delay(0.10)) {
                    glyphTrim = 1.0
                }
            }
        }
    }
}

// MARK: - View Extension

extension View {
    func kosFlowFeedbackOverlay(_ center: KosFlowFeedbackCenter) -> some View {
        overlay {
            KosFlowFeedbackOverlayHost(center: center)
        }
    }
}
