import LocalAuthentication
import SwiftUI

struct ProfileView: View {
    let session: SessionViewModel

    @AppStorage("isBalanceHidden") private var isBalanceHidden = false
    @AppStorage("monthlyBudgetLimitIdr") private var monthlyBudgetLimitIdr: Int = 2_000_000
    @AppStorage("kosflow_payment_account_info") private var savedPaymentAccountInfo: String = ""
    @AppStorage(BiometricLockManager.enabledStorageKey) private var isBiometricLockEnabled = false

    @State private var showEditProfileSheet = false
    @State private var showChangePasswordSheet = false
    @State private var showPaymentAccountSheet = false
    @State private var showBudgetLimitSheet = false
    @State private var showPaydaySheet = false
    @State private var showShortcutsSheet = false
    @State private var showSignOutAlert = false
    @State private var showDeleteAccountSheet = false

    @StateObject private var biometricLock = BiometricLockManager()
    @State private var biometricErrorMessage: String?

    private var paymentAccountDisplayText: String {
        let trimmed = (session.paymentAccountInfo ?? savedPaymentAccountInfo)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Belum diatur" : trimmed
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
                    integrationsSection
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
                if let me = try? await APIClient.shared.fetchMe() {
                    session.applyUserProfile(me)
                    if let serverInfo = me.paymentAccountInfo, !serverInfo.isEmpty {
                        savedPaymentAccountInfo = serverInfo
                    }
                }
            }
            .sheet(isPresented: $showEditProfileSheet) {
                EditProfileSheet(session: session)
            }
            .sheet(isPresented: $showChangePasswordSheet) {
                ChangePasswordSheet()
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
            .sheet(isPresented: $showDeleteAccountSheet) {
                DeleteAccountSheet(session: session)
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
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            showEditProfileSheet = true
        } label: {
            HStack(spacing: 14) {
                ZStack(alignment: .bottomTrailing) {
                    KosFlowAvatarBadge(
                        name: session.userName,
                        avatarUrl: session.userAvatarUrl,
                        size: 52
                    )
                    Circle()
                        .fill(KosFlowColors.bgCard)
                        .frame(width: 20, height: 20)
                        .overlay(
                            Image(systemName: "camera.fill")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(KosFlowColors.textPrimary)
                        )
                        .overlay(
                            Circle()
                                .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                        )
                }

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

                    if let phone = session.userPhoneNumber, !phone.isEmpty {
                        Text(phone)
                            .font(.system(size: 12, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(KosFlowColors.textSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                HStack(spacing: 4) {
                    Text("Edit")
                        .font(.system(size: 12, weight: .medium))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundStyle(KosFlowColors.textTertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .kosFlowCard(radius: 22, padding: 18)
        .accessibilityLabel("Edit informasi profil")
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

                if session.hasPassword {
                    ProfileInsetDivider()

                    ProfileSettingRow(
                        icon: "key.fill",
                        iconTint: KosFlowColors.accentPrimary,
                        title: "Ubah Kata Sandi"
                    ) {
                        showChangePasswordSheet = true
                    }
                }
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

    // MARK: - d. Integrasi

    private var integrationsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("Integrasi")

            ProfileSettingRow(
                icon: "sparkles",
                iconTint: KosFlowColors.semanticWarning,
                title: "Apple Shortcuts & Siri",
                subtitle: "Catat transaksi & OCR bukti transfer"
            ) {
                showShortcutsSheet = true
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 5)
            .kosFlowCard(radius: 22, padding: 0)
        }
    }

    // MARK: - e. Aksi Akun & Footer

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
}
