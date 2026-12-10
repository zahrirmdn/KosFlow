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
            VStack(spacing: 18) {
                GroupQRPassCard(
                    groupName: group.name,
                    inviteCode: normalizedCode,
                    qrImage: qrImage,
                    copiedCode: copiedCode,
                    notchColor: KosFlowColors.bgCanvas,
                    onCopyTap: copyCode
                )
                .shadow(
                    color: colorScheme == .light ? Color.black.opacity(0.08) : .clear,
                    radius: 18,
                    x: 0,
                    y: 8
                )

                HStack(spacing: 10) {
                    Button {
                        copyCode()
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: copiedCode ? "checkmark.circle.fill" : "doc.on.doc")
                                .font(.system(size: 14, weight: .semibold))
                            Text(copiedCode ? "Tersalin" : "Salin Kode")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        .foregroundStyle(copiedCode ? KosFlowColors.semanticSuccess : KosFlowColors.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(KosFlowColors.bgCard)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .stroke(
                                            copiedCode ? KosFlowColors.semanticSuccess.opacity(0.45) : KosFlowColors.borderSubtle,
                                            lineWidth: 1
                                        )
                                )
                        )
                    }
                    .buttonStyle(.plain)

                    if let shareImageURL {
                        ShareLink(
                            item: shareImageURL,
                            preview: SharePreview(
                                "QR Undangan \(group.name)",
                                image: Image(uiImage: qrImage ?? UIImage())
                            )
                        ) {
                            shareButtonLabel
                        }
                        .buttonStyle(.plain)
                    } else if let qrImage {
                        let rendered = Image(uiImage: qrImage)
                        ShareLink(
                            item: rendered,
                            preview: SharePreview("QR Undangan \(group.name)", image: rendered)
                        ) {
                            shareButtonLabel
                        }
                        .buttonStyle(.plain)
                    }
                }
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

    private var shareButtonLabel: some View {
        HStack(spacing: 7) {
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 14, weight: .semibold))
            Text("Bagikan QR")
                .font(.system(size: 14, weight: .semibold))
        }
        .foregroundStyle(Color.white)
        .frame(maxWidth: .infinity)
        .frame(height: 50)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(KosFlowColors.accentPrimary)
        )
    }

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
        let shareCanvas = Color(hex: 0xF4F4F6)
        let shareCard = VStack(spacing: 0) {
            GroupQRPassCard(
                groupName: group.name,
                inviteCode: normalizedCode,
                qrImage: qrImage,
                copiedCode: false,
                notchColor: shareCanvas,
                onCopyTap: nil
            )
            .shadow(color: Color.black.opacity(0.08), radius: 14, x: 0, y: 6)
        }
        .padding(20)
        .frame(width: 370)
        .background(shareCanvas)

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

/// Ticket-style Tactile QR Pass combining a Matte Obsidian header anchor
/// with a solid pure-white scannable QR stage and perforated divider.
private struct GroupQRPassCard: View {
    let groupName: String
    let inviteCode: String
    let qrImage: UIImage?
    let copiedCode: Bool
    let notchColor: Color
    let onCopyTap: (() -> Void)?

    var body: some View {
        VStack(spacing: 0) {
            // Top Matte Obsidian Pass Header
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center) {
                    HStack(spacing: 8) {
                        Image("SplashLogo")
                            .resizable()
                            .scaledToFill()
                            .frame(width: 24, height: 24)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(Color.white.opacity(0.18), lineWidth: 0.75)
                            )

                        Text("KosFlow Pass")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.88))
                    }

                    Spacer()

                    Text("GRUP KOS")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(0.9)
                        .foregroundStyle(Color(hex: 0x0A84FF))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color(hex: 0x0A84FF).opacity(0.16)))
                }

                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(groupName)
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(Color.white)
                            .lineLimit(1)

                        Text("Pindai QR untuk bergabung otomatis")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Color.white.opacity(0.64))
                    }

                    Spacer(minLength: 8)

                    ZStack {
                        Circle()
                            .fill(Color.white.opacity(0.10))
                            .frame(width: 38, height: 38)
                        Image(systemName: "person.3.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.88))
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 20)
            .padding(.bottom, 18)
            .background(
                LinearGradient(
                    colors: [Color(hex: 0x22252E), Color(hex: 0x15171D)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )

            // Perforated Ticket Tear Line with Side Notches
            ZStack {
                Rectangle()
                    .fill(Color.white)
                    .frame(height: 18)

                PassPerforationLine()
                    .stroke(
                        Color(hex: 0xD1D5DB),
                        style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])
                    )
                    .frame(height: 1.5)
                    .padding(.horizontal, 16)

                HStack {
                    Circle()
                        .fill(notchColor)
                        .frame(width: 18, height: 18)
                        .offset(x: -9)
                    Spacer()
                    Circle()
                        .fill(notchColor)
                        .frame(width: 18, height: 18)
                        .offset(x: 9)
                }
            }
            .background(Color.white)

            // Solid Pure White Scannable QR Stage (High Contrast in Light & Dark Mode)
            VStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color(hex: 0xF8F9FB))
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .stroke(Color(hex: 0xE5E7EB), lineWidth: 1)
                        )
                        .frame(width: 246, height: 246)

                    if let qrImage {
                        Image(uiImage: qrImage)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 218, height: 218)
                            .padding(8)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    } else {
                        ProgressView()
                            .tint(Color(hex: 0x0A84FF))
                    }
                }

                // Tappable Code Pill
                Group {
                    if let onCopyTap {
                        Button {
                            onCopyTap()
                        } label: {
                            codePillContent
                        }
                        .buttonStyle(.plain)
                    } else {
                        codePillContent
                    }
                }

                Text("Buka KosFlow → Grup Kos → Ikon Scan QR di kanan atas")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color(hex: 0x6E6E73))
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 22)
            .padding(.top, 10)
            .padding(.bottom, 22)
            .frame(maxWidth: .infinity)
            .background(Color.white)
        }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(Color.black.opacity(0.08), lineWidth: 1)
        )
    }

    private var codePillContent: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("KODE UNDANGAN")
                    .font(.system(size: 9.5, weight: .bold))
                    .tracking(1.1)
                    .foregroundStyle(Color(hex: 0x6E6E73))

                Text(inviteCode)
                    .font(.system(size: 20, weight: .bold, design: .monospaced))
                    .tracking(3.5)
                    .foregroundStyle(Color(hex: 0x111113))
            }

            Spacer(minLength: 8)

            if onCopyTap != nil {
                HStack(spacing: 5) {
                    Image(systemName: copiedCode ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text(copiedCode ? "Tersalin" : "Salin")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(copiedCode ? Color(hex: 0x10B981) : Color(hex: 0x0A84FF))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    Capsule()
                        .fill((copiedCode ? Color(hex: 0x10B981) : Color(hex: 0x0A84FF)).opacity(0.12))
                )
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .frame(width: 246)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(hex: 0xF4F4F6))
        )
    }
}

private struct PassPerforationLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.width, y: rect.midY))
        return path
    }
}
