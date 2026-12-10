import SwiftUI
import UIKit

struct GroupInviteQRSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    let group: GroupDTO

    @State private var qrImage: UIImage?
    @State private var shareImageURL: URL?
    @State private var copiedCode = false

    private var normalizedCode: String {
        GroupQRHelper.normalizeInviteCode(group.inviteCode) ?? group.inviteCode.uppercased()
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: "QR Undangan Grup",
            onClose: { dismiss() }
        ) {
            VStack(spacing: 20) {
                tactilePassCard

                actionButtonsRow
            }
        }
        .task {
            let generated = GroupQRHelper.generateQRCode(for: normalizedCode)
            qrImage = generated
            if let generated {
                renderShareCardFile(qrImage: generated)
            }
        }
    }

    // MARK: - Tactile KosFlow Member Pass Card

    private var tactilePassCard: some View {
        VStack(spacing: 0) {
            passHeaderBand

            // High-Contrast Solid #FFFFFF QR Stage (always white even in Dark Mode)
            VStack(spacing: 14) {
                qrStageView

                Text("Pindai kode QR ini lewat tab Grup Kos")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color(hex: 0x6E6E73))
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24)
            .padding(.top, 22)
            .padding(.bottom, 18)
            .frame(maxWidth: .infinity)
            .background(Color.white)

            perforatedStitchDivider

            codeTicketStub
        }
        .clipShape(TicketCardShape(cornerRadius: 26, notchRadius: 10, notchOffsetFromBottom: 84))
        .overlay(
            TicketCardShape(cornerRadius: 26, notchRadius: 10, notchOffsetFromBottom: 84)
                .stroke(
                    colorScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.06),
                    lineWidth: 1
                )
        )
        .shadow(
            color: colorScheme == .light ? Color.black.opacity(0.06) : .clear,
            radius: 16,
            x: 0,
            y: 8
        )
    }

    private var passHeaderBand: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(
                colors: [
                    Color(hex: 0x22252E),
                    KosFlowColors.surfaceDarkStart,
                    KosFlowColors.surfaceDarkEnd,
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            HStack(spacing: 12) {
                Image("SplashLogo")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 38, height: 38)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color.white.opacity(0.16), lineWidth: 1)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(group.name)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Color.white)
                        .lineLimit(1)

                    Text("Grup Patungan KosFlow")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.64))
                }

                Spacer(minLength: 8)

                Text("UNDANGAN")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.1)
                    .foregroundStyle(Color.white.opacity(0.88))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        Capsule()
                            .fill(Color.white.opacity(0.12))
                            .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
                    )
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 18)

            Rectangle()
                .fill(Color.clear)
                .frame(height: 1)
                .overlay(
                    DashedHorizontalLine()
                        .stroke(Color.white.opacity(0.16), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .padding(.horizontal, 16)
                )
        }
    }

    private var qrStageView: some View {
        ZStack {
            QRCornerBrackets()
                .stroke(Color(hex: 0x0A84FF).opacity(0.85), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .frame(width: 236, height: 236)

            Group {
                if let qrImage {
                    ZStack {
                        Image(uiImage: qrImage)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 204, height: 204)

                        // Centered KosFlow emblem (<5% QR area; safe with correctionLevel "H")
                        Image("SplashLogo")
                            .resizable()
                            .scaledToFill()
                            .frame(width: 34, height: 34)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .padding(4)
                            .background(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(Color.white)
                            )
                            .shadow(color: Color.black.opacity(0.08), radius: 3, x: 0, y: 1)
                    }
                    .padding(10)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                } else {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(hex: 0xF4F4F6))
                        .frame(width: 224, height: 224)
                        .overlay {
                            ProgressView()
                                .tint(Color(hex: 0x0A84FF))
                        }
                }
            }
        }
    }

    private var perforatedStitchDivider: some View {
        ZStack {
            Color.white
                .frame(height: 20)

            DashedHorizontalLine()
                .stroke(Color(hex: 0xD1D5DB), style: StrokeStyle(lineWidth: 1.2, dash: [5, 5]))
                .padding(.horizontal, 20)
        }
    }

    private var codeTicketStub: some View {
        Button {
            copyCode()
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("KODE UNDANGAN")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1.3)
                        .foregroundStyle(Color(hex: 0x6E6E73))

                    Text(normalizedCode)
                        .font(.system(size: 24, weight: .bold, design: .monospaced))
                        .tracking(4)
                        .foregroundStyle(Color(hex: 0x111113))
                }

                Spacer(minLength: 8)

                HStack(spacing: 5) {
                    Image(systemName: copiedCode ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 12, weight: .semibold))
                    Text(copiedCode ? "Tersalin" : "Salin")
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(copiedCode ? Color(hex: 0x15803D) : Color(hex: 0x0A84FF))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    Capsule()
                        .fill(copiedCode ? Color(hex: 0x22C55E).opacity(0.14) : Color(hex: 0x0A84FF).opacity(0.10))
                )
            }
            .padding(.horizontal, 22)
            .frame(maxWidth: .infinity)
            .frame(height: 74)
            .background(Color(hex: 0xFAFAFC))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Bottom Action Hierarchy

    private var actionButtonsRow: some View {
        HStack(spacing: 10) {
            Button {
                copyCode()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: copiedCode ? "checkmark.circle.fill" : "doc.on.doc")
                        .font(.system(size: 14, weight: .semibold))
                    Text(copiedCode ? "Tersalin" : "Salin Kode")
                        .font(.system(size: 15, weight: .semibold))
                }
                .foregroundStyle(copiedCode ? KosFlowColors.semanticSuccess : KosFlowColors.textPrimary)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(
                    Capsule()
                        .fill(KosFlowColors.bgCard)
                        .overlay(
                            Capsule()
                                .stroke(
                                    copiedCode ? KosFlowColors.semanticSuccess.opacity(0.45) : KosFlowColors.borderSubtle,
                                    lineWidth: 1
                                )
                        )
                )
            }
            .buttonStyle(.plain)

            Group {
                if let shareImageURL {
                    ShareLink(
                        item: shareImageURL,
                        preview: SharePreview(
                            "QR Undangan \(group.name)",
                            image: Image(uiImage: qrImage ?? UIImage())
                        )
                    ) {
                        sharePrimaryCapsuleLabel
                    }
                    .buttonStyle(.plain)
                } else if let qrImage {
                    let rendered = Image(uiImage: qrImage)
                    ShareLink(
                        item: rendered,
                        preview: SharePreview("QR Undangan \(group.name)", image: rendered)
                    ) {
                        sharePrimaryCapsuleLabel
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var sharePrimaryCapsuleLabel: some View {
        HStack(spacing: 7) {
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 14, weight: .semibold))
            Text("Bagikan QR")
                .font(.system(size: 15, weight: .semibold))
        }
        .foregroundStyle(Color.white)
        .frame(maxWidth: .infinity)
        .frame(height: 52)
        .background(Capsule().fill(KosFlowColors.accentPrimary))
    }

    // MARK: - Actions & Render

    private func copyCode() {
        UIPasteboard.general.string = normalizedCode
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.easeInOut(duration: 0.2)) {
            copiedCode = true
        }
        Task {
            try? await Task.sleep(for: .seconds(2))
            copiedCode = false
        }
    }

    @MainActor
    private func renderShareCardFile(qrImage: UIImage) {
        let shareCard = ShareableGroupQRCard(
            groupName: group.name,
            inviteCode: normalizedCode,
            qrImage: qrImage
        )
        let renderer = ImageRenderer(content: shareCard)
        renderer.scale = 3.0
        guard let renderedUIImage = renderer.uiImage,
              let pngData = renderedUIImage.pngData()
        else {
            return
        }

        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("KosFlow-QR-\(normalizedCode).png")
        do {
            try pngData.write(to: fileURL, options: .atomic)
            shareImageURL = fileURL
        } catch {
            shareImageURL = nil
        }
    }
}

// MARK: - Custom Ticket & Bracket Shapes

private struct TicketCardShape: Shape {
    var cornerRadius: CGFloat = 26
    var notchRadius: CGFloat = 10
    var notchOffsetFromBottom: CGFloat = 104

    func path(in rect: CGRect) -> Path {
        let notchY = max(cornerRadius + notchRadius + 8, rect.height - notchOffsetFromBottom)
        var path = Path()

        path.move(to: CGPoint(x: rect.minX + cornerRadius, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - cornerRadius, y: rect.minY))
        path.addArc(
            center: CGPoint(x: rect.maxX - cornerRadius, y: rect.minY + cornerRadius),
            radius: cornerRadius,
            startAngle: .degrees(-90),
            endAngle: .degrees(0),
            clockwise: false
        )

        path.addLine(to: CGPoint(x: rect.maxX, y: notchY - notchRadius))
        path.addArc(
            center: CGPoint(x: rect.maxX, y: notchY),
            radius: notchRadius,
            startAngle: .degrees(-90),
            endAngle: .degrees(90),
            clockwise: true
        )

        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - cornerRadius))
        path.addArc(
            center: CGPoint(x: rect.maxX - cornerRadius, y: rect.maxY - cornerRadius),
            radius: cornerRadius,
            startAngle: .degrees(0),
            endAngle: .degrees(90),
            clockwise: false
        )

        path.addLine(to: CGPoint(x: rect.minX + cornerRadius, y: rect.maxY))
        path.addArc(
            center: CGPoint(x: rect.minX + cornerRadius, y: rect.maxY - cornerRadius),
            radius: cornerRadius,
            startAngle: .degrees(90),
            endAngle: .degrees(180),
            clockwise: false
        )

        path.addLine(to: CGPoint(x: rect.minX, y: notchY + notchRadius))
        path.addArc(
            center: CGPoint(x: rect.minX, y: notchY),
            radius: notchRadius,
            startAngle: .degrees(90),
            endAngle: .degrees(270),
            clockwise: true
        )

        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + cornerRadius))
        path.addArc(
            center: CGPoint(x: rect.minX + cornerRadius, y: rect.minY + cornerRadius),
            radius: cornerRadius,
            startAngle: .degrees(180),
            endAngle: .degrees(270),
            clockwise: false
        )
        path.closeSubpath()
        return path
    }
}

private struct DashedHorizontalLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

private struct QRCornerBrackets: Shape {
    var armLength: CGFloat = 22
    var cornerRadius: CGFloat = 14

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let l = armLength
        let r = cornerRadius

        // Top-Left
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + l))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + r, y: rect.minY),
            control: CGPoint(x: rect.minX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.minX + l, y: rect.minY))

        // Top-Right
        path.move(to: CGPoint(x: rect.maxX - l, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + r),
            control: CGPoint(x: rect.maxX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + l))

        // Bottom-Right
        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - l))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - r, y: rect.maxY),
            control: CGPoint(x: rect.maxX, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.maxX - l, y: rect.maxY))

        // Bottom-Left
        path.move(to: CGPoint(x: rect.minX + l, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY - r),
            control: CGPoint(x: rect.minX, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - l))

        return path
    }
}

// MARK: - Shareable Pass Export View (ImageRenderer)

private struct ShareableGroupQRCard: View {
    let groupName: String
    let inviteCode: String
    let qrImage: UIImage

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                LinearGradient(
                    colors: [
                        Color(hex: 0x22252E),
                        Color(hex: 0x181A20),
                        Color(hex: 0x111318),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                HStack(spacing: 12) {
                    Image("SplashLogo")
                        .resizable()
                        .scaledToFill()
                        .frame(width: 38, height: 38)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(groupName)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(Color.white)
                            .lineLimit(1)

                        Text("Grup Patungan KosFlow")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.64))
                    }

                    Spacer()

                    Text("UNDANGAN")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1.1)
                        .foregroundStyle(Color.white.opacity(0.88))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.white.opacity(0.14)))
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 18)
            }

            VStack(spacing: 16) {
                ZStack {
                    QRCornerBrackets()
                        .stroke(Color(hex: 0x0A84FF).opacity(0.85), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .frame(width: 236, height: 236)

                    ZStack {
                        Image(uiImage: qrImage)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 204, height: 204)

                        Image("SplashLogo")
                            .resizable()
                            .scaledToFill()
                            .frame(width: 34, height: 34)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .padding(4)
                            .background(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(Color.white)
                            )
                    }
                    .padding(10)
                    .background(Color.white)
                }

                Text("Pindai QR ini lewat tab Grup Kos")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color(hex: 0x6E6E73))
            }
            .padding(.horizontal, 24)
            .padding(.top, 22)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity)
            .background(Color.white)

            ZStack {
                Color.white.frame(height: 20)
                DashedHorizontalLine()
                    .stroke(Color(hex: 0xD1D5DB), style: StrokeStyle(lineWidth: 1.2, dash: [5, 5]))
                    .padding(.horizontal, 20)
            }

            VStack(spacing: 4) {
                Text("KODE UNDANGAN")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1.3)
                    .foregroundStyle(Color(hex: 0x6E6E73))

                Text(inviteCode)
                    .font(.system(size: 25, weight: .bold, design: .monospaced))
                    .tracking(4)
                    .foregroundStyle(Color(hex: 0x111113))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 76)
            .background(Color(hex: 0xFAFAFC))
        }
        .frame(width: 340)
        .clipShape(TicketCardShape(cornerRadius: 26, notchRadius: 10, notchOffsetFromBottom: 86))
        .overlay(
            TicketCardShape(cornerRadius: 26, notchRadius: 10, notchOffsetFromBottom: 86)
                .stroke(Color.black.opacity(0.08), lineWidth: 1)
        )
        .padding(16)
        .background(Color(hex: 0xF4F4F6))
    }
}
