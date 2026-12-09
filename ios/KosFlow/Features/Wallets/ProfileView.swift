import LocalAuthentication
import SwiftUI
import UniformTypeIdentifiers

struct ProfileView: View {
    let session: SessionViewModel

    @AppStorage("isBalanceHidden") private var isBalanceHidden = false
    @AppStorage("monthlyBudgetLimitIdr") private var monthlyBudgetLimitIdr: Int = 2_000_000
    @AppStorage("kosflow_payment_account_info") private var savedPaymentAccountInfo: String = ""
    @AppStorage(BiometricLockManager.enabledStorageKey) private var isBiometricLockEnabled = false

    @State private var activeServerURL: String = APIClient.shared.baseURLString
    @State private var showPaymentAccountSheet = false
    @State private var showBudgetLimitSheet = false
    @State private var showPaydaySheet = false
    @State private var showShortcutsSheet = false
    @State private var showBackendConfigSheet = false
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

    private var paymentAccountDisplayText: String {
        let trimmed = (session.paymentAccountInfo ?? savedPaymentAccountInfo)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Belum diatur" : trimmed
    }

    private var serverStatusText: String {
        let current = APIClient.normalizeApiBaseURL(activeServerURL)
        let prod = APIClient.normalizeApiBaseURL(AppConfig.apiBaseURL)
        return current == prod ? "Produksi • Vercel" : "Server Kustom"
    }

    private var appVersionLabel: String {
        "KosFlow v2.0"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Profil")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(KosFlowColors.textPrimary)

                    accountHeroCard
                    financeSection
                    privacySecuritySection
                    integrationsDataSection
                    advancedSection
                    signOutCard
                    deleteAccountTextButton
                    versionFooter
                }
                .padding(.horizontal, KosFlowMetrics.screenPadding)
                .padding(.top, 12)
                .padding(.bottom, KosFlowMetrics.dockBottomClearance)
            }
            .background(KosFlowColors.bgCanvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .task {
                activeServerURL = APIClient.shared.baseURLString
                if let me = try? await APIClient.shared.fetchMe() {
                    session.applyUserProfile(me)
                    if let serverInfo = me.paymentAccountInfo, !serverInfo.isEmpty {
                        savedPaymentAccountInfo = serverInfo
                    }
                }
            }
            .sheet(isPresented: $showPaymentAccountSheet) {
                PaymentAccountSheet(
                    session: session,
                    savedPaymentAccountInfo: $savedPaymentAccountInfo
                )
            }
            .sheet(isPresented: $showBudgetLimitSheet) {
                MonthlyBudgetLimitSheet(monthlyBudgetLimitIdr: $monthlyBudgetLimitIdr)
            }
            .sheet(isPresented: $showPaydaySheet) {
                PaydayDayPickerSheet(session: session)
            }
            .sheet(isPresented: $showShortcutsSheet) {
                ShortcutsGuideSheet()
            }
            .sheet(isPresented: $showBackendConfigSheet) {
                BackendConfigSheet { updatedURL in
                    activeServerURL = updatedURL
                }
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

    // MARK: - a. Kartu Akun (Hero)

    private var accountHeroCard: some View {
        HStack(spacing: 14) {
            KosFlowAvatarBadge(name: session.userName, size: 48)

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

            Spacer(minLength: 0)
        }
        .kosFlowCard(radius: 22, padding: 18)
    }

    // MARK: - b. Keuangan & Tagihan

    private var financeSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("Keuangan & Tagihan")

            VStack(spacing: 0) {
                ProfileSettingRow(
                    icon: "building.columns.fill",
                    iconTint: KosFlowColors.accentPrimary,
                    title: "Rekening Tujuan Transfer",
                    subtitle: paymentAccountDisplayText
                ) {
                    showPaymentAccountSheet = true
                }

                ProfileInsetDivider()

                ProfileSettingRow(
                    icon: "chart.bar.fill",
                    iconTint: KosFlowColors.accentPrimary,
                    title: "Batas Beban Bulanan",
                    trailingText: RupiahFormatter.string(
                        from: Int64(monthlyBudgetLimitIdr),
                        hidden: isBalanceHidden
                    ),
                    monospacedTrailingText: true
                ) {
                    showBudgetLimitSheet = true
                }

                ProfileInsetDivider()

                ProfileSettingRow(
                    icon: "calendar",
                    iconTint: KosFlowColors.semanticSuccess,
                    title: "Siklus Gajian",
                    trailingText: "Tanggal \(session.paydayDay) tiap bulan",
                    monospacedTrailingText: true
                ) {
                    showPaydaySheet = true
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 5)
            .kosFlowCard(radius: 22, padding: 0)
        }
    }

    // MARK: - c. Privasi & Keamanan

    private var privacySecuritySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("Privasi & Keamanan")

            VStack(spacing: 0) {
                ProfileSettingRow(
                    icon: "eye.slash.fill",
                    iconTint: KosFlowColors.textPrimary,
                    title: "Sembunyikan Saldo",
                    showChevron: false,
                    trailing: {
                        Toggle("", isOn: $isBalanceHidden)
                            .labelsHidden()
                            .tint(KosFlowColors.accentPrimary)
                            .onChange(of: isBalanceHidden) { _, _ in
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                    }
                )

                ProfileInsetDivider()

                ProfileSettingRow(
                    icon: biometricRowIcon,
                    iconTint: KosFlowColors.accentPrimary,
                    title: biometricRowTitle,
                    showChevron: false,
                    trailing: {
                        Toggle(
                            "",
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
                        )
                        .labelsHidden()
                        .tint(KosFlowColors.accentPrimary)
                    }
                )
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 5)
            .kosFlowCard(radius: 22, padding: 0)

            if let biometricErrorMessage {
                Text(biometricErrorMessage)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(KosFlowColors.semanticDanger)
                    .padding(.horizontal, 4)
            }
        }
    }

    private var biometricRowIcon: String {
        let context = LAContext()
        var error: NSError?
        _ = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
        return context.biometryType == .touchID ? "touchid" : "faceid"
    }

    private var biometricRowTitle: String {
        let context = LAContext()
        var error: NSError?
        _ = context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
        return context.biometryType == .touchID ? "Kunci dengan Touch ID" : "Kunci dengan Face ID"
    }

    // MARK: - d. Integrasi & Data

    private var integrationsDataSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("Integrasi & Data")

            VStack(spacing: 0) {
                ProfileSettingRow(
                    icon: "sparkles",
                    iconTint: KosFlowColors.semanticWarning,
                    title: "Apple Shortcuts & Siri",
                    subtitle: "Catat transaksi & OCR bukti transfer"
                ) {
                    showShortcutsSheet = true
                }

                ProfileInsetDivider()

                ProfileSettingRow(
                    icon: "square.and.arrow.up",
                    iconTint: KosFlowColors.accentPrimary,
                    title: "Ekspor Transaksi (CSV)",
                    showChevron: !isExportingCSV,
                    trailing: {
                        if isExportingCSV {
                            ProgressView()
                        }
                    },
                    action: {
                        guard !isExportingCSV else { return }
                        Task { await exportCSV() }
                    }
                )

                ProfileInsetDivider()

                ProfileSettingRow(
                    icon: "square.and.arrow.down",
                    iconTint: KosFlowColors.semanticSuccess,
                    title: "Impor Transaksi (CSV)"
                ) {
                    portabilityError = nil
                    portabilityFeedback = nil
                    showCSVFileImporter = true
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 5)
            .kosFlowCard(radius: 22, padding: 0)

            if let portabilityFeedback {
                Label(portabilityFeedback, systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(KosFlowColors.semanticSuccess)
                    .padding(.horizontal, 4)
            }

            if let portabilityError {
                Label(portabilityError, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(KosFlowColors.semanticDanger)
                    .padding(.horizontal, 4)
            }
        }
    }

    // MARK: - e. Lanjutan

    private var advancedSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("Lanjutan")

            ProfileSettingRow(
                icon: "server.rack",
                iconTint: KosFlowColors.textSecondary,
                title: "Koneksi Server",
                trailingText: serverStatusText
            ) {
                showBackendConfigSheet = true
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 5)
            .kosFlowCard(radius: 22, padding: 0)
        }
    }

    // MARK: - f. Aksi Akun & Footer

    private var signOutCard: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            showSignOutAlert = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "rectangle.portrait.and.arrow.right")
                    .font(.system(size: 15, weight: .semibold))
                Text("Keluar")
                    .font(.system(size: 15, weight: .semibold))
            }
            .foregroundStyle(KosFlowColors.semanticDanger)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
        .kosFlowCard(radius: 18, padding: 16)
    }

    private var deleteAccountTextButton: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            showDeleteAccountSheet = true
        } label: {
            Text("Hapus Akun Permanen")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(KosFlowColors.semanticDanger.opacity(0.75))
                .frame(maxWidth: .infinity)
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
    }

    private var versionFooter: some View {
        Text(appVersionLabel)
            .font(.system(size: 12, weight: .regular))
            .foregroundStyle(KosFlowColors.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.top, 2)
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(KosFlowColors.textSecondary)
            .padding(.horizontal, 4)
    }

    // MARK: - CSV Handlers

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
}
