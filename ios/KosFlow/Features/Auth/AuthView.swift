import AuthenticationServices
import SwiftUI
import UIKit

struct AuthView: View {
    @Environment(\.colorScheme) private var colorScheme
    let session: SessionViewModel

    @State private var viewModel = AuthViewModel()
    @State private var showEmailAuthSheet = false
    @State private var appleCoordinator = AppleSignInCoordinator()

    private var topWashColors: [Color] {
        if colorScheme == .dark {
            return [
                Color(hex: 0x2C2D36).opacity(0.72),
                Color(hex: 0x1C1D22).opacity(0.28),
                KosFlowColors.bgCanvas,
            ]
        }
        return [
            Color(hex: 0x141418).opacity(0.24),
            Color(hex: 0x1F1F24).opacity(0.09),
            KosFlowColors.bgCanvas,
        ]
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                let hasError = viewModel.errorMessage != nil && !showEmailAuthSheet
                let logoSize: CGFloat = 126
                let logoToEyebrowSpacing: CGFloat = 42
                let washBodyHeight = max(230, geometry.size.height - (hasError ? 464 : 400))

                ZStack(alignment: .top) {
                    KosFlowColors.bgCanvas
                        .ignoresSafeArea()

                    // 1. Top Color Wash (Monochrome Obsidian/Slate matching overalldesign)
                    LinearGradient(
                        stops: [
                            Gradient.Stop(color: topWashColors[0], location: 0.0),
                            Gradient.Stop(color: topWashColors[1], location: 0.55),
                            Gradient.Stop(color: topWashColors[2], location: 1.0),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: washBodyHeight + geometry.safeAreaInsets.top)
                    .ignoresSafeArea(edges: .top)

                    VStack(spacing: 0) {
                        // Centered Logo inside Top Color Wash
                        VStack(spacing: 0) {
                            Spacer(minLength: 36)

                            Image("SplashLogo")
                                .resizable()
                                .scaledToFill()
                                .frame(width: logoSize, height: logoSize)
                                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                                        .stroke(Color.white.opacity(colorScheme == .dark ? 0.22 : 0.35), lineWidth: 1)
                                )
                                .shadow(
                                    color: Color.black.opacity(colorScheme == .dark ? 0.40 : 0.18),
                                    radius: 20,
                                    x: 0,
                                    y: 12
                                )
                                .padding(.bottom, logoToEyebrowSpacing)
                        }
                        .frame(height: washBodyHeight)

                        // 2. Centered Editorial Text Block
                        VStack(spacing: 0) {
                            Text("KosFlow")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(KosFlowColors.textSecondary)
                                .padding(.bottom, 16)

                            Text("Atur Keuangan &\nPatungan Tanpa Ribet")
                                .font(.system(size: 28, weight: .bold))
                                .lineSpacing(3)
                                .foregroundStyle(KosFlowColors.textPrimary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.bottom, 18)

                            Text("Catat saldo dompet, bagi tagihan kos, dan pantau anggaran bulanan dalam satu aplikasi.")
                                .font(.system(size: 14, weight: .regular))
                                .lineSpacing(3)
                                .foregroundStyle(KosFlowColors.textSecondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 308)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 24)
                        .padding(.bottom, 34)

                        if let errorMessage = viewModel.errorMessage, !showEmailAuthSheet {
                            KosFlowErrorBanner(message: errorMessage)
                                .padding(.horizontal, 24)
                                .padding(.bottom, 12)
                        }

                        // 3. Bottom Action Stack
                        VStack(spacing: 14) {
                            // Primary Filled: Email (Matte Obsidian matching overalldesign)
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                viewModel.errorMessage = nil
                                viewModel.mode = .login
                                showEmailAuthSheet = true
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "envelope")
                                        .font(.system(size: 16, weight: .semibold))
                                    Text("Lanjutkan dengan Email")
                                        .font(.system(size: 16, weight: .semibold))
                                }
                                .foregroundStyle(colorScheme == .dark ? Color(hex: 0x111113) : Color.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 54)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(
                                            LinearGradient(
                                                colors: colorScheme == .dark
                                                    ? [Color(hex: 0xF5F5F7), Color(hex: 0xE5E5EA)]
                                                    : [KosFlowColors.surfaceDarkStart, KosFlowColors.surfaceDarkEnd],
                                                startPoint: .top,
                                                endPoint: .bottom
                                            )
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                .stroke(
                                                    Color.white.opacity(colorScheme == .dark ? 0.20 : 0.08),
                                                    lineWidth: 1
                                                )
                                        )
                                )
                                .shadow(
                                    color: Color.black.opacity(colorScheme == .dark ? 0.36 : 0.18),
                                    radius: 12,
                                    x: 0,
                                    y: 6
                                )
                            }
                            .buttonStyle(.plain)
                            .disabled(viewModel.isLoading)

                            // Secondary Card: Apple
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                viewModel.errorMessage = nil
                                appleCoordinator.startSignIn { result in
                                    Task {
                                        await viewModel.handleAppleSignInResult(result, session: session)
                                        if session.isAuthenticated {
                                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 10) {
                                    if viewModel.isLoading {
                                        ProgressView()
                                            .tint(KosFlowColors.textPrimary)
                                    } else {
                                        Image(systemName: "applelogo")
                                            .font(.system(size: 17, weight: .semibold))
                                    }
                                    Text("Lanjutkan dengan Apple")
                                        .font(.system(size: 16, weight: .semibold))
                                }
                                .foregroundStyle(KosFlowColors.textPrimary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 54)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(KosFlowColors.bgCard)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                            .disabled(viewModel.isLoading)

                            // Bottom Link: Register
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                viewModel.errorMessage = nil
                                viewModel.mode = .register
                                showEmailAuthSheet = true
                            } label: {
                                Text("Belum punya akun? Daftar sekarang")
                                    .font(.system(size: 14, weight: .medium))
                                    .underline()
                                    .foregroundStyle(KosFlowColors.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .frame(minHeight: 40)
                            }
                            .buttonStyle(.plain)
                            .disabled(viewModel.isLoading)
                            .padding(.top, 4)
                        }
                        .padding(.horizontal, 24)
                        .padding(.bottom, 24)
                    }
                    .frame(width: geometry.size.width, height: geometry.size.height)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showEmailAuthSheet) {
                EmailAuthSheet(viewModel: viewModel, session: session)
            }
        }
    }
}

// MARK: - Email Auth Modal Sheet

struct EmailAuthSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Bindable var viewModel: AuthViewModel
    let session: SessionViewModel

    @State private var isPasswordVisible = false
    @State private var selectedDetent: PresentationDetent
    @FocusState private var focusedField: Field?
    @Namespace private var modePillNamespace

    private enum Field: Hashable {
        case name
        case email
        case password
    }

    init(viewModel: AuthViewModel, session: SessionViewModel) {
        self.viewModel = viewModel
        self.session = session
        _selectedDetent = State(initialValue: viewModel.mode == .register ? .large : .height(530))
    }

    private var greetingTitle: String {
        viewModel.mode == .login ? "Selamat Datang Kembali" : "Buat Akun KosFlow"
    }

    private var greetingSubtitle: String {
        viewModel.mode == .login
            ? "Masuk dengan email untuk lanjut mencatat keuangan."
            : "Mulai atur saldo dompet dan patungan kos lebih rapi."
    }

    private var passwordPlaceholder: String {
        viewModel.mode == .login ? "Masukkan kata sandi" : "Minimal 8 karakter"
    }

    private var primaryCTA: String {
        viewModel.mode == .login ? "Masuk Sekarang" : "Daftar Sekarang"
    }

    var body: some View {
        ZStack(alignment: .top) {
            KosFlowColors.bgCanvas
                .ignoresSafeArea()

            // Soft top charcoal tint tying sheet into welcome screen
            LinearGradient(
                colors: [
                    Color(hex: colorScheme == .dark ? 0x2C2D36 : 0x1F1F24)
                        .opacity(colorScheme == .dark ? 0.42 : 0.08),
                    KosFlowColors.bgCanvas.opacity(0.0),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 150)
            .ignoresSafeArea(edges: .top)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // Brand + Close Header
                    HStack(alignment: .center) {
                        Image("SplashLogo")
                            .resizable()
                            .scaledToFill()
                            .frame(width: 40, height: 40)
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .stroke(Color.white.opacity(0.24), lineWidth: 1)
                            )
                            .shadow(
                                color: Color.black.opacity(colorScheme == .dark ? 0.30 : 0.10),
                                radius: 8,
                                x: 0,
                                y: 4
                            )

                        Spacer()

                        KosFlowCircleIconButton(
                            systemImage: "xmark",
                            accessibilityLabel: "Tutup"
                        ) {
                            dismiss()
                        }
                    }
                    .padding(.top, 18)
                    .padding(.bottom, 14)

                    // Editorial Greeting
                    VStack(alignment: .leading, spacing: 4) {
                        Text(greetingTitle)
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(KosFlowColors.textPrimary)

                        Text(greetingSubtitle)
                            .font(.system(size: 13.5, weight: .regular))
                            .foregroundStyle(KosFlowColors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.bottom, 18)

                    // High-Contrast Mode Switcher
                    modeSwitcher
                        .padding(.bottom, 18)

                    // Form Inputs directly on canvas with tactile focus rings
                    VStack(alignment: .leading, spacing: 14) {
                        if viewModel.mode == .register {
                            labeledField(label: "Nama Lengkap", systemImage: "person.fill", field: .name) {
                                TextField("Contoh: Budi Santoso", text: $viewModel.name)
                                    .textContentType(.name)
                                    .textInputAutocapitalization(.words)
                                    .submitLabel(.next)
                                    .focused($focusedField, equals: .name)
                                    .onSubmit { focusedField = .email }
                            }
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }

                        labeledField(label: "Email", systemImage: "envelope.fill", field: .email) {
                            TextField("nama@email.com", text: $viewModel.email)
                                .textContentType(.emailAddress)
                                .keyboardType(.emailAddress)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .submitLabel(.next)
                                .focused($focusedField, equals: .email)
                                .onSubmit { focusedField = .password }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            labeledField(label: "Kata Sandi", systemImage: "lock.fill", field: .password) {
                                HStack(spacing: 8) {
                                    Group {
                                        if isPasswordVisible {
                                            TextField(passwordPlaceholder, text: $viewModel.password)
                                                .textInputAutocapitalization(.never)
                                                .autocorrectionDisabled()
                                        } else {
                                            SecureField(passwordPlaceholder, text: $viewModel.password)
                                        }
                                    }
                                    .textContentType(viewModel.mode == .register ? .newPassword : .password)
                                    .submitLabel(.go)
                                    .focused($focusedField, equals: .password)
                                    .onSubmit { submitEmail() }

                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        isPasswordVisible.toggle()
                                    } label: {
                                        Image(systemName: isPasswordVisible ? "eye.slash" : "eye")
                                            .font(.system(size: 15, weight: .medium))
                                            .foregroundStyle(KosFlowColors.textSecondary)
                                            .frame(width: 34, height: 34)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(isPasswordVisible ? "Sembunyikan kata sandi" : "Lihat kata sandi")
                                }
                            }

                            if viewModel.mode == .register {
                                Text("Minimal 8 karakter dengan kombinasi huruf dan angka.")
                                    .font(.system(size: 12, weight: .regular))
                                    .foregroundStyle(KosFlowColors.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.leading, 2)
                                    .transition(.opacity)
                            }
                        }
                    }
                    .animation(.spring(response: 0.3, dampingFraction: 0.84), value: viewModel.mode)

                    // Error Banner + Primary CTA
                    VStack(spacing: 12) {
                        if let errorMessage = viewModel.errorMessage {
                            KosFlowErrorBanner(message: errorMessage)
                        }

                        KosFlowPrimaryCapsuleButton(
                            title: primaryCTA,
                            isLoading: viewModel.isLoading,
                            isDisabled: false,
                            style: .dark
                        ) {
                            submitEmail()
                        }
                    }
                    .padding(.top, 22)

                    // Quick inline switch prompt
                    HStack(spacing: 4) {
                        Spacer()
                        Text(viewModel.mode == .login ? "Belum punya akun?" : "Sudah punya akun?")
                            .foregroundStyle(KosFlowColors.textSecondary)
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                                viewModel.mode = viewModel.mode == .login ? .register : .login
                            }
                        } label: {
                            Text(viewModel.mode == .login ? "Daftar di sini" : "Masuk di sini")
                                .fontWeight(.semibold)
                                .underline()
                                .foregroundStyle(KosFlowColors.textPrimary)
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                    .font(.system(size: 13))
                    .padding(.top, 16)
                }
                .padding(.horizontal, KosFlowMetrics.screenPadding)
                .padding(.bottom, 22)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .presentationDetents([.height(530), .large], selection: $selectedDetent)
        .kosFlowSheetChrome()
        .onChange(of: viewModel.mode) { _, newMode in
            viewModel.errorMessage = nil
            withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                if newMode == .register || focusedField != nil {
                    selectedDetent = .large
                } else {
                    selectedDetent = .height(530)
                }
            }
        }
        .onChange(of: focusedField) { _, newFocus in
            if newFocus != nil {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                    selectedDetent = .large
                }
            }
        }
    }

    private var modeSwitcher: some View {
        HStack(spacing: 4) {
            ForEach(AuthViewModel.Mode.allCases) { option in
                let isSelected = viewModel.mode == option
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                        viewModel.mode = option
                    }
                } label: {
                    Text(option.rawValue)
                        .font(.system(size: 13.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? KosFlowColors.textPrimary : KosFlowColors.textSecondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(KosFlowColors.bgCard)
                                    .overlay(
                                        Capsule()
                                            .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                                    )
                                    .shadow(
                                        color: colorScheme == .light ? Color.black.opacity(0.06) : .clear,
                                        radius: 6,
                                        x: 0,
                                        y: 2
                                    )
                                    .matchedGeometryEffect(id: "AUTH_MODE_PILL", in: modePillNamespace)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(
            Capsule()
                .fill(
                    Color(
                        light: Color(hex: 0xE7E8ED),
                        dark: Color(hex: 0x1D1E22)
                    )
                )
        )
    }

    private func labeledField<Content: View>(
        label: String,
        systemImage: String,
        field: Field,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let isFocused = focusedField == field

        return VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(KosFlowColors.textSecondary)

            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(
                            isFocused
                                ? KosFlowColors.textPrimary.opacity(0.09)
                                : KosFlowColors.bgInset
                        )
                    Image(systemName: systemImage)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isFocused ? KosFlowColors.textPrimary : KosFlowColors.textSecondary)
                }
                .frame(width: 30, height: 30)

                content()
                    .font(.system(size: 15))
                    .foregroundStyle(KosFlowColors.textPrimary)
            }
            .padding(.leading, 10)
            .padding(.trailing, 14)
            .frame(height: 52)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(KosFlowColors.bgCard)
                    .shadow(
                        color: colorScheme == .light ? Color.black.opacity(0.03) : .clear,
                        radius: 6,
                        x: 0,
                        y: 2
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(
                        isFocused ? KosFlowColors.textPrimary.opacity(0.75) : KosFlowColors.borderSubtle,
                        lineWidth: isFocused ? 1.5 : 1
                    )
            )
            .shadow(
                color: isFocused ? Color.black.opacity(colorScheme == .dark ? 0.25 : 0.08) : .clear,
                radius: 5,
                x: 0,
                y: 0
            )
            .animation(.easeOut(duration: 0.16), value: isFocused)
        }
    }

    private func submitEmail() {
        focusedField = nil
        Task {
            await viewModel.submitEmailAuth(session: session)
            if session.isAuthenticated {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                dismiss()
            }
        }
    }
}

// MARK: - Apple Sign-In Coordinator (for Custom Secondary Card Button)

@MainActor
private final class AppleSignInCoordinator: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var completion: ((Result<ASAuthorization, Error>) -> Void)?

    func startSignIn(completion: @escaping (Result<ASAuthorization, Error>) -> Void) {
        self.completion = completion
        let provider = ASAuthorizationAppleIDProvider()
        let request = provider.createRequest()
        request.requestedScopes = [.fullName, .email]

        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        controller.performRequests()
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
            ?? ASPresentationAnchor()
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        completion?(.success(authorization))
        completion = nil
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithError error: Error
    ) {
        completion?(.failure(error))
        completion = nil
    }
}
