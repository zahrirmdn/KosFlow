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
                highContrastQRCard

                VStack(spacing: 10) {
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

                    Button {
                        copyCode()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: copiedCode ? "checkmark.circle.fill" : "doc.on.doc")
                                .font(.system(size: 15, weight: .semibold))
                            Text(copiedCode ? "Kode Tersalin" : "Salin Kode Undangan")
                                .font(.system(size: 15, weight: .semibold))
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
        HStack(spacing: 8) {
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 15, weight: .semibold))
            Text("Bagikan Gambar QR")
                .font(.system(size: 15, weight: .semibold))
        }
        .foregroundStyle(Color.white)
        .frame(maxWidth: .infinity)
        .frame(height: 50)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(KosFlowColors.accentPrimary)
        )
    }

    /// Always stays solid #FFFFFF even in Dark Mode so cameras scan cleanly.
    private var highContrastQRCard: some View {
        VStack(spacing: 18) {
            HStack(spacing: 12) {
                KosFlowAvatarBadge(name: group.name, size: 38)

                VStack(alignment: .leading, spacing: 2) {
                    Text(group.name)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Color(hex: 0x111113))
                        .lineLimit(1)

                    Text("Grup Patungan KosFlow")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color(hex: 0x6E6E73))
                }

                Spacer(minLength: 0)
            }

            Group {
                if let qrImage {
                    Image(uiImage: qrImage)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 220, height: 220)
                        .padding(10)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                } else {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(hex: 0xF4F4F6))
                        .frame(width: 240, height: 240)
                        .overlay {
                            ProgressView()
                                .tint(Color(hex: 0x0A84FF))
                        }
                }
            }

            VStack(spacing: 4) {
                Text("KODE UNDANGAN")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(Color(hex: 0x6E6E73))

                Text(normalizedCode)
                    .font(.system(size: 24, weight: .bold, design: .monospaced))
                    .tracking(4)
                    .foregroundStyle(Color(hex: 0x111113))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(hex: 0xF4F4F6))
            )

            Text("Pindai QR ini dari tab Grup Kos untuk langsung bergabung.")
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(Color(hex: 0x6E6E73))
                .multilineTextAlignment(.center)
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(Color.black.opacity(0.06), lineWidth: 1)
        )
        .shadow(
            color: colorScheme == .light ? Color.black.opacity(0.05) : .clear,
            radius: 14,
            x: 0,
            y: 6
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

private struct ShareableGroupQRCard: View {
    let groupName: String
    let inviteCode: String
    let qrImage: UIImage

    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 8) {
                Text("KosFlow")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color(hex: 0x181A20)))

                Spacer()

                Text("Undangan Grup Kos")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x6E6E73))
            }

            Text(groupName)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(Color(hex: 0x111113))
                .multilineTextAlignment(.center)
                .lineLimit(2)

            Image(uiImage: qrImage)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .frame(width: 220, height: 220)
                .padding(10)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.black.opacity(0.06), lineWidth: 1)
                )

            VStack(spacing: 4) {
                Text("KODE UNDANGAN")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(Color(hex: 0x6E6E73))

                Text(inviteCode)
                    .font(.system(size: 26, weight: .bold, design: .monospaced))
                    .tracking(4)
                    .foregroundStyle(Color(hex: 0x111113))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(hex: 0xF4F4F6))
            )

            Text("Buka KosFlow → Grup Kos → Gabung Grup lalu scan QR atau masukkan kode di atas.")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color(hex: 0x6E6E73))
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(width: 340)
        .background(Color.white)
    }
}
