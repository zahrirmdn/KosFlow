import AppIntents
import SwiftUI
import UniformTypeIdentifiers

struct ProfileView: View {
    let session: SessionViewModel

    @AppStorage("isBalanceHidden") private var isBalanceHidden = false
    @AppStorage("monthlyBudgetLimitIdr") private var monthlyBudgetLimitIdr: Int = 2_000_000
    @AppStorage("kosflow_payment_account_info") private var savedPaymentAccountInfo: String = ""
    @AppStorage(BiometricLockManager.enabledStorageKey) private var isBiometricLockEnabled = false

    @State private var paymentAccountDraft: String = ""
    @State private var paymentAccountSaved = false
    @State private var isSavingPaymentAccount = false
    @State private var serverURL: String = APIClient.shared.baseURLString
    @State private var savedBanner = false
    @State private var showBudgetLimitSheet = false
    @State private var showPaydaySheet = false
    @State private var showSignOutAlert = false
    @State private var showDeleteAccountSheet = false

    // Data & Portabilitas (CSV)
    @State private var isExportingCSV = false
    @State private var exportedCSVFileURL: URL?
    @State private var showCSVShareSheet = false
    @State private var showCSVFileImporter = false
    @State private var importedCSVRows: [ImportTransactionRowRequest] = []
    @State private var importedWallets: [WalletDTO] = []
    @State private var showCSVImportPreview = false
    @State private var portabilityFeedback: String?
    @State private var portabilityError: String?

    @StateObject private var biometricLock = BiometricLockManager()
    @State private var biometricErrorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: KosFlowMetrics.sectionSpacing) {
                    Text("Profil")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(KosFlowColors.textPrimary)

                    accountCard
                    paymentAccountCard
                    preferencesCard
                    portabilityCard
                    shortcutsCard
                    backendConnectionCard
                    signOutButton
                    deleteAccountButton
                }
                .padding(.horizontal, KosFlowMetrics.screenPadding)
                .padding(.top, 12)
                .padding(.bottom, KosFlowMetrics.dockBottomClearance)
            }
            .background(KosFlowColors.bgCanvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                if paymentAccountDraft.isEmpty {
                    paymentAccountDraft = session.paymentAccountInfo ?? savedPaymentAccountInfo
                }
            }
            .task {
                if let me = try? await APIClient.shared.fetchMe() {
                    session.applyUserProfile(me)
                    if let serverInfo = me.paymentAccountInfo, !serverInfo.isEmpty {
                        savedPaymentAccountInfo = serverInfo
                        if paymentAccountDraft.isEmpty {
                            paymentAccountDraft = serverInfo
                        }
                    }
                }
            }
            .sheet(isPresented: $showBudgetLimitSheet) {
                MonthlyBudgetLimitSheet(monthlyBudgetLimitIdr: $monthlyBudgetLimitIdr)
            }
            .sheet(isPresented: $showPaydaySheet) {
                PaydayDayPickerSheet(session: session)
            }
            .sheet(isPresented: $showCSVShareSheet) {
                if let url = exportedCSVFileURL {
                    ActivityShareSheet(activityItems: [url])
                }
            }
            .sheet(isPresented: $showCSVImportPreview) {
                CSVImportPreviewSheet(
                    rows: importedCSVRows,
                    wallets: importedWallets
                ) { importedCount in
                    portabilityError = nil
                    portabilityFeedback = "Berhasil mengimpor \(importedCount) transaksi ke dompet Anda."
                }
            }
            .sheet(isPresented: $showDeleteAccountSheet) {
                DeleteAccountSheet(session: session)
            }
            .fileImporter(
                isPresented: $showCSVFileImporter,
                allowedContentTypes: [.commaSeparatedText, .plainText],
                allowsMultipleSelection: false
            ) { result in
                handleCSVFileImport(result)
            }
            .alert("Keluar dari KosFlow?", isPresented: $showSignOutAlert) {
                Button("Batal", role: .cancel) {}
                Button("Keluar", role: .destructive) {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    session.signOut()
                }
            } message: {
                Text("Anda perlu masuk kembali untuk mengakses dompet dan grup kos Anda.")
            }
        }
    }

    // MARK: - Account Card

    private var accountCard: some View {
        HStack(spacing: 14) {
            KosFlowAvatarBadge(name: session.userName, size: 54)

            VStack(alignment: .leading, spacing: 3) {
                Text(session.userName)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)
                    .lineLimit(1)

                if let email = session.userEmail, !email.isEmpty {
                    Text(email)
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(KosFlowColors.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer()
        }
        .kosFlowCard(radius: KosFlowMetrics.cardRadius, padding: 18)
    }

    // MARK: - Rekening Tujuan Transfer

    private var paymentAccountCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Rekening Tujuan Transfer")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)
                Text("Otomatis dilampirkan saat kirim ringkasan tagihan ke WhatsApp.")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)
            }

            TextField("Mis. BCA 1234567890 a.n. Nama Anda", text: $paymentAccountDraft)
                .font(.system(size: 14))
                .padding(12)
                .background(KosFlowColors.bgInset)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                )

            Button {
                let cleaned = paymentAccountDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                savedPaymentAccountInfo = cleaned
                Task {
                    isSavingPaymentAccount = true
                    defer { isSavingPaymentAccount = false }
                    if let updated = try? await APIClient.shared.updateMe(
                        UpdateMeRequest(displayName: nil, paymentAccountInfo: cleaned, paydayDay: nil)
                    ) {
                        session.applyUserProfile(updated)
                    }
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    paymentAccountSaved = true
                    try? await Task.sleep(for: .seconds(2.5))
                    paymentAccountSaved = false
                }
            } label: {
                HStack(spacing: 8) {
                    if isSavingPaymentAccount {
                        ProgressView()
                            .tint(Color.white)
                    }
                    Text("Simpan Rekening Tujuan")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(KosFlowColors.accentPrimary)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(isSavingPaymentAccount)

            if paymentAccountSaved {
                Label("Rekening tujuan berhasil disimpan.", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(KosFlowColors.semanticSuccess)
            }
        }
        .kosFlowCard(radius: KosFlowMetrics.cardRadius, padding: 18)
    }

    // MARK: - Preferensi Tampilan

    private var preferencesCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Preferensi Tampilan")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(KosFlowColors.textPrimary)

            Toggle(isOn: $isBalanceHidden) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sembunyikan Saldo")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(KosFlowColors.textPrimary)
                    Text("Samarkan nominal Rupiah di Beranda, Dompet, dan Grup")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(KosFlowColors.textSecondary)
                }
            }
            .tint(KosFlowColors.accentPrimary)
            .onChange(of: isBalanceHidden) { _, _ in
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }

            Rectangle()
                .fill(KosFlowColors.borderSubtle)
                .frame(height: 1)

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showBudgetLimitSheet = true
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Batas Beban Pribadi Bulanan")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(KosFlowColors.textPrimary)
                        Text(RupiahFormatter.string(from: Int64(monthlyBudgetLimitIdr)))
                            .font(.system(size: 13, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(KosFlowColors.accentPrimary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Rectangle()
                .fill(KosFlowColors.borderSubtle)
                .frame(height: 1)

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showPaydaySheet = true
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tanggal Awal Siklus (Gajian)")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(KosFlowColors.textPrimary)
                        Text("Setiap tanggal \(session.paydayDay) per bulan")
                            .font(.system(size: 13, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(KosFlowColors.accentPrimary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Rectangle()
                .fill(KosFlowColors.borderSubtle)
                .frame(height: 1)

            Toggle(
                isOn: Binding(
                    get: { isBiometricLockEnabled },
                    set: { wantEnable in
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        biometricErrorMessage = nil
                        if wantEnable {
                            Task {
                                let ok = await biometricLock.verifyBeforeEnabling()
                                isBiometricLockEnabled = ok
                                if !ok {
                                    biometricErrorMessage = biometricLock.lastAuthError
                                }
                            }
                        } else {
                            isBiometricLockEnabled = false
                        }
                    }
                )
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Kunci dengan \(biometricLock.availableBiometryLabel)")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(KosFlowColors.textPrimary)
                    Text("Minta verifikasi saat kembali membuka KosFlow")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(KosFlowColors.textSecondary)
                }
            }
            .tint(KosFlowColors.accentPrimary)

            if let biometricErrorMessage {
                Text(biometricErrorMessage)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(KosFlowColors.semanticDanger)
            }
        }
        .kosFlowCard(radius: KosFlowMetrics.cardRadius, padding: 18)
    }

    // MARK: - Data & Portabilitas (CSV)

    private var portabilityCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Data & Portabilitas")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)
                Text("Cadangkan atau pindahkan riwayat transaksi dalam format CSV.")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)
            }

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                Task { await exportCSV() }
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(KosFlowColors.accentPrimary.opacity(0.12))
                            .frame(width: 38, height: 38)
                        if isExportingCSV {
                            ProgressView()
                        } else {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(KosFlowColors.accentPrimary)
                        }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ekspor Transaksi (CSV)")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(KosFlowColors.textPrimary)
                        Text("Unduh periode aktif sesuai siklus gajian")
                            .font(.system(size: 12, weight: .regular))
                            .foregroundStyle(KosFlowColors.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isExportingCSV)

            Rectangle()
                .fill(KosFlowColors.borderSubtle)
                .frame(height: 1)

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                portabilityError = nil
                portabilityFeedback = nil
                showCSVFileImporter = true
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(KosFlowColors.semanticSuccess.opacity(0.12))
                            .frame(width: 38, height: 38)
                        Image(systemName: "square.and.arrow.down")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(KosFlowColors.semanticSuccess)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Impor Transaksi (CSV)")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(KosFlowColors.textPrimary)
                        Text("Pilih file .csv dan pratinjau sebelum disimpan")
                            .font(.system(size: 12, weight: .regular))
                            .foregroundStyle(KosFlowColors.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if let portabilityFeedback {
                Label(portabilityFeedback, systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(KosFlowColors.semanticSuccess)
            }

            if let portabilityError {
                Label(portabilityError, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(KosFlowColors.semanticDanger)
            }
        }
        .kosFlowCard(radius: KosFlowMetrics.cardRadius, padding: 18)
    }

    private func exportCSV() async {
        portabilityError = nil
        portabilityFeedback = nil
        isExportingCSV = true
        defer { isExportingCSV = false }

        do {
            let csvContent = try await APIClient.shared.exportTransactionsCSV()
            let fileURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("kosflow-transaksi.csv")
            try csvContent.write(to: fileURL, atomically: true, encoding: .utf8)
            exportedCSVFileURL = fileURL
            showCSVShareSheet = true
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            portabilityError = error.localizedDescription
        }
    }

    private func handleCSVFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let err):
            portabilityError = err.localizedDescription
        case .success(let urls):
            guard let url = urls.first else { return }
            let didAccess = url.startAccessingSecurityScopedResource()
            defer {
                if didAccess { url.stopAccessingSecurityScopedResource() }
            }

            do {
                let text = try String(contentsOf: url, encoding: .utf8)
                let parsed = CSVImportParser.parse(csvText: text)
                guard !parsed.isEmpty else {
                    portabilityError = "File CSV kosong atau tidak memiliki baris transaksi valid."
                    return
                }
                Task {
                    let wallets = (try? await APIClient.shared.fetchWallets().filter { !$0.isArchived }) ?? []
                    importedWallets = wallets
                    importedCSVRows = parsed
                    showCSVImportPreview = true
                }
            } catch {
                portabilityError = "Gagal membaca file CSV: \(error.localizedDescription)"
            }
        }
    }

    // MARK: - Apple Shortcuts & Siri

    private var shortcutsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Apple Shortcuts & Siri")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(KosFlowColors.textPrimary)

            shortcutGuideRow(
                icon: "plus.circle.fill",
                title: "Catat Transaksi KosFlow",
                phrase: "\"Hey Siri, Catat transaksi di KosFlow\""
            )

            Rectangle()
                .fill(KosFlowColors.borderSubtle)
                .frame(height: 1)

            shortcutGuideRow(
                icon: "checkmark.shield.fill",
                title: "Verifikasi Bukti Transfer KosFlow",
                phrase: "\"Hey Siri, Verifikasi transfer di KosFlow\""
            )

            ShortcutsLink()
                .shortcutsLinkStyle(.dark)
                .padding(.top, 4)
        }
        .kosFlowCard(radius: KosFlowMetrics.cardRadius, padding: 18)
    }

    private func shortcutGuideRow(icon: String, title: String, phrase: String) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(KosFlowColors.accentPrimary.opacity(0.12))
                    .frame(width: 36, height: 36)
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(KosFlowColors.accentPrimary)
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

    // MARK: - Koneksi Backend

    private var backendConnectionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Koneksi Backend")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(KosFlowColors.textPrimary)

            TextField("Base URL Backend", text: $serverURL)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.system(size: 14))
                .padding(12)
                .background(KosFlowColors.bgInset)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                )

            Button {
                APIClient.shared.updateBaseURL(serverURL)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                savedBanner = true
            } label: {
                Text("Simpan URL Server")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(KosFlowColors.accentPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)

            if savedBanner {
                Text("URL server diperbarui: \(APIClient.shared.baseURLString)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(KosFlowColors.semanticSuccess)
            }

            Text("Default produksi: \(AppConfig.apiBaseURL). Dapat diganti ke http://localhost:3000/api/v1 untuk pengujian lokal.")
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(KosFlowColors.textSecondary)
        }
        .kosFlowCard(radius: KosFlowMetrics.cardRadius, padding: 18)
    }

    // MARK: - Keluar

    private var signOutButton: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            showSignOutAlert = true
        } label: {
            Text("Keluar")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(KosFlowColors.semanticDanger)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(KosFlowColors.bgCard)
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(KosFlowColors.semanticDanger.opacity(0.24), lineWidth: 1)
                        )
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Hapus Akun

    private var deleteAccountButton: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            showDeleteAccountSheet = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "trash")
                    .font(.system(size: 14, weight: .semibold))
                Text("Hapus Akun Permanen")
                    .font(.system(size: 14, weight: .semibold))
            }
            .foregroundStyle(KosFlowColors.semanticDanger)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(KosFlowColors.semanticDanger.opacity(0.08))
            )
        }
        .buttonStyle(.plain)
    }
}
