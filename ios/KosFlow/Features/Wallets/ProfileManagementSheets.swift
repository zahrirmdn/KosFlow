import AppIntents
import SwiftUI

// MARK: - Sheet 1: Payday Day Picker (1..28)

struct PaydayDayPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let session: SessionViewModel

    @State private var selectedDay: Int
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(session: SessionViewModel) {
        self.session = session
        self._selectedDay = State(initialValue: session.paydayDay)
    }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 7)

    var body: some View {
        KosFlowSheetScaffold(
            title: "Awal Siklus Gajian",
            onClose: { dismiss() },
            errorMessage: errorMessage,
            primaryTitle: "Simpan Tanggal \(selectedDay)",
            primaryStyle: .accent,
            isPrimaryLoading: isSaving,
            isPrimaryDisabled: false,
            onPrimaryTap: {
                Task { await savePayday() }
            }
        ) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Siklus Anggaran Custom")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)

                Text("Pilih tanggal mulai periode keuangan setiap bulan (1 sampai 28). Beranda, anggaran 5-bucket, dan analitik akan otomatis menyesuaikan rentang tanggal ini.")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)

                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(1...28, id: \.self) { day in
                        let isSelected = selectedDay == day
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                selectedDay = day
                            }
                        } label: {
                            Text("\(day)")
                                .font(.system(size: 15, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(isSelected ? Color.white : KosFlowColors.textPrimary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(isSelected ? KosFlowColors.accentPrimary : KosFlowColors.bgInset)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .stroke(isSelected ? KosFlowColors.accentPrimary : KosFlowColors.borderSubtle, lineWidth: 1)
                                        )
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 4)
            }
            .kosFlowCard(radius: 20, padding: 18)
        }
    }

    private func savePayday() async {
        errorMessage = nil
        isSaving = true
        defer { isSaving = false }

        do {
            let updated = try await APIClient.shared.updateMe(
                UpdateMeRequest(
                    displayName: nil,
                    paymentAccountInfo: nil,
                    paydayDay: selectedDay
                )
            )
            session.applyUserProfile(updated)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Sheet 2: Delete Account (2-Step Permanent Deletion)

struct DeleteAccountSheet: View {
    @Environment(\.dismiss) private var dismiss
    let session: SessionViewModel

    @State private var confirmationText: String = ""
    @State private var isDeleting = false
    @State private var errorMessage: String?

    private var canSubmit: Bool {
        confirmationText.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "HAPUS"
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: "Hapus Akun Permanen",
            onClose: { dismiss() },
            errorMessage: errorMessage,
            primaryTitle: "Hapus Akun Secara Permanen",
            primaryStyle: .dark,
            isPrimaryLoading: isDeleting,
            isPrimaryDisabled: !canSubmit,
            onPrimaryTap: {
                Task { await executeDelete() }
            }
        ) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(KosFlowColors.semanticDanger.opacity(0.14))
                            .frame(width: 42, height: 42)
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(KosFlowColors.semanticDanger)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tindakan Tidak Dapat Dibatalkan")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(KosFlowColors.semanticDanger)
                        Text("Pastikan semua saldo grup kos sudah lunas (Rp0).")
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(KosFlowColors.textSecondary)
                    }
                }

                Rectangle()
                    .fill(KosFlowColors.borderSubtle)
                    .frame(height: 1)

                bulletRow("Seluruh dompet, transaksi pribadi, anggaran, tagihan, dan target tabungan Anda akan dihapus permanen.")
                bulletRow("Catatan patungan historis pada grup kos bersama teman akan dianonimkan menjadi \"Mantan Anggota\".")
                bulletRow("Jika masih ada utang atau piutang grup yang belum Rp0, penghapusan akun akan ditolak otomatis.")
            }
            .kosFlowCard(radius: 20, padding: 18)

            VStack(alignment: .leading, spacing: 10) {
                Text("Konfirmasi Keamanan")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)

                Text("Ketik HAPUS di bawah ini untuk mengonfirmasi penghapusan akun \(session.userName).")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)

                TextField("Ketik HAPUS", text: $confirmationText)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .font(.system(size: 16, weight: .semibold))
                    .padding(14)
                    .background(KosFlowColors.bgInset)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                    )
            }
            .kosFlowCard(radius: 20, padding: 18)
        }
    }

    private func bulletRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "circle.fill")
                .font(.system(size: 5))
                .foregroundStyle(KosFlowColors.textSecondary)
                .padding(.top, 6)
            Text(text)
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(KosFlowColors.textSecondary)
        }
    }

    private func executeDelete() async {
        errorMessage = nil
        isDeleting = true
        defer { isDeleting = false }

        do {
            _ = try await APIClient.shared.deleteAccount()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            session.signOut()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Reusable Profile Row & Inset Divider

struct ProfileSettingRow<Trailing: View>: View {
    let icon: String
    var iconTint: Color = KosFlowColors.accentPrimary
    let title: String
    var subtitle: String? = nil
    var monospacedSubtitle: Bool = false
    var trailingText: String? = nil
    var monospacedTrailingText: Bool = false
    var showChevron: Bool = false
    @ViewBuilder let trailing: () -> Trailing
    var action: (() -> Void)? = nil

    var body: some View {
        let rowContent = HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(iconTint.opacity(0.12))
                    .frame(width: 32, height: 32)
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(iconTint)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(KosFlowColors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.88)

                if let subtitle, !subtitle.isEmpty {
                    Group {
                        if monospacedSubtitle {
                            Text(subtitle).monospacedDigit()
                        } else {
                            Text(subtitle)
                        }
                    }
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)
                    .lineLimit(1)
                }
            }
            .layoutPriority(2)

            Spacer(minLength: 6)

            if let trailingText, !trailingText.isEmpty {
                Group {
                    if monospacedTrailingText {
                        Text(trailingText).monospacedDigit()
                    } else {
                        Text(trailingText)
                    }
                }
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(KosFlowColors.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.88)
                .layoutPriority(1)
            }

            trailing()

            if showChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textTertiary)
            }
        }
        .padding(.vertical, 11)
        .contentShape(Rectangle())

        if let action {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                action()
            } label: {
                rowContent
            }
            .buttonStyle(.plain)
        } else {
            rowContent
        }
    }
}

extension ProfileSettingRow where Trailing == EmptyView {
    init(
        icon: String,
        iconTint: Color = KosFlowColors.accentPrimary,
        title: String,
        subtitle: String? = nil,
        monospacedSubtitle: Bool = false,
        trailingText: String? = nil,
        monospacedTrailingText: Bool = false,
        showChevron: Bool = true,
        action: (() -> Void)? = nil
    ) {
        self.icon = icon
        self.iconTint = iconTint
        self.title = title
        self.subtitle = subtitle
        self.monospacedSubtitle = monospacedSubtitle
        self.trailingText = trailingText
        self.monospacedTrailingText = monospacedTrailingText
        self.showChevron = showChevron
        self.trailing = { EmptyView() }
        self.action = action
    }
}

struct ProfileInsetDivider: View {
    var body: some View {
        Rectangle()
            .fill(KosFlowColors.borderSubtle)
            .frame(height: 1)
            .padding(.leading, 44)
    }
}

// MARK: - Sheet 4: Rekening Tujuan Transfer

struct PaymentAccountSheet: View {
    @Environment(\.dismiss) private var dismiss
    let session: SessionViewModel
    @Binding var savedPaymentAccountInfo: String

    @State private var draft: String = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        KosFlowSheetScaffold(
            title: "Rekening Tujuan Transfer",
            onClose: { dismiss() },
            errorMessage: errorMessage,
            primaryTitle: "Simpan Rekening Tujuan",
            primaryStyle: .accent,
            isPrimaryLoading: isSaving,
            isPrimaryDisabled: false,
            onPrimaryTap: {
                Task { await save() }
            }
        ) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Nomor Rekening / E-Wallet")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)

                Text("Otomatis dilampirkan saat Anda menagih atau mengirim ringkasan patungan ke WhatsApp.")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)

                TextField("Mis. BCA 1234567890 a.n. Nama Anda", text: $draft)
                    .font(.system(size: 15))
                    .padding(14)
                    .background(KosFlowColors.bgInset)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                    )
            }
            .kosFlowCard(radius: 20, padding: 18)
        }
        .onAppear {
            draft = session.paymentAccountInfo ?? savedPaymentAccountInfo
        }
    }

    private func save() async {
        errorMessage = nil
        let cleaned = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        savedPaymentAccountInfo = cleaned
        isSaving = true
        defer { isSaving = false }

        do {
            let updated = try await APIClient.shared.updateMe(
                UpdateMeRequest(displayName: nil, paymentAccountInfo: cleaned, paydayDay: nil)
            )
            session.applyUserProfile(updated)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
        } catch {
            // Local preference is saved; surface backend sync issue clearly
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Sheet 5: Koneksi Server Backend

struct BackendConfigSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onSaved: (String) -> Void

    @State private var serverURLDraft: String = APIClient.shared.baseURLString

    private var isProductionSelected: Bool {
        APIClient.normalizeApiBaseURL(serverURLDraft)
            == APIClient.normalizeApiBaseURL(AppConfig.apiBaseURL)
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: "Koneksi Server",
            onClose: { dismiss() },
            primaryTitle: "Simpan URL Server",
            primaryStyle: .accent,
            isPrimaryLoading: false,
            isPrimaryDisabled: serverURLDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            onPrimaryTap: {
                save()
            }
        ) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Endpoint API")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textPrimary)
                    Spacer()
                    Text(isProductionSelected ? "Produksi • Vercel" : "Server Kustom")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isProductionSelected ? KosFlowColors.semanticSuccess : KosFlowColors.accentPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule()
                                .fill((isProductionSelected ? KosFlowColors.semanticSuccess : KosFlowColors.accentPrimary).opacity(0.12))
                        )
                }

                TextField("Base URL Backend", text: $serverURLDraft)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 14))
                    .padding(14)
                    .background(KosFlowColors.bgInset)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                    )

                HStack(spacing: 8) {
                    presetChip(title: "Produksi (Vercel)", url: AppConfig.apiBaseURL)
                    presetChip(title: "Lokal (localhost:3000)", url: "http://localhost:3000/api/v1")
                }

                Text("Default produksi: \(AppConfig.apiBaseURL). Ubah ke localhost hanya untuk pengujian pengembangan lokal.")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)
            }
            .kosFlowCard(radius: 20, padding: 18)
        }
    }

    private func presetChip(title: String, url: String) -> some View {
        let active = APIClient.normalizeApiBaseURL(serverURLDraft) == APIClient.normalizeApiBaseURL(url)
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            serverURLDraft = url
        } label: {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(active ? Color.white : KosFlowColors.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    Capsule()
                        .fill(active ? KosFlowColors.accentPrimary : KosFlowColors.bgInset)
                )
        }
        .buttonStyle(.plain)
    }

    private func save() {
        APIClient.shared.updateBaseURL(serverURLDraft)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onSaved(APIClient.shared.baseURLString)
        dismiss()
    }
}

// MARK: - Sheet 6: Panduan Apple Shortcuts & Siri

struct ShortcutsGuideSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        KosFlowSheetScaffold(
            title: "Apple Shortcuts & Siri",
            onClose: { dismiss() }
        ) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Perintah Suara Siap Pakai")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)

                guideRow(
                    icon: "plus.circle.fill",
                    tint: KosFlowColors.accentPrimary,
                    title: "Catat Transaksi KosFlow",
                    phrase: "\"Hey Siri, Catat transaksi di KosFlow\""
                )

                ProfileInsetDivider()

                guideRow(
                    icon: "checkmark.shield.fill",
                    tint: KosFlowColors.semanticSuccess,
                    title: "Verifikasi Bukti Transfer KosFlow",
                    phrase: "\"Hey Siri, Verifikasi transfer di KosFlow\""
                )
            }
            .kosFlowCard(radius: 20, padding: 18)

            VStack(spacing: 12) {
                Text("Buka aplikasi Shortcuts untuk memasang pintasan otomatis atau melihat semua aksi KosFlow.")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)
                    .multilineTextAlignment(.center)

                HStack {
                    Spacer(minLength: 0)
                    ShortcutsLink()
                        .shortcutsLinkStyle(.dark)
                    Spacer(minLength: 0)
                }
            }
            .kosFlowCard(radius: 20, padding: 18)
        }
    }

    private func guideRow(icon: String, tint: Color, title: String, phrase: String) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(tint.opacity(0.12))
                    .frame(width: 36, height: 36)
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(tint)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)
                Text(phrase)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)
            }

            Spacer()
        }
    }
}
