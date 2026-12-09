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
                KosFlowColors.accentPrimary.opacity(0.45),
                KosFlowColors.accentPrimary.opacity(0.14),
                KosFlowColors.bgCanvas,
            ]
        }
        return [
            KosFlowColors.accentPrimary.opacity(0.82),
            KosFlowColors.accentPrimary.opacity(0.28),
            KosFlowColors.bgCanvas,
        ]
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                let topLogoOffset = max(56, geometry.size.height * 0.115)
                let logoSize: CGFloat = 126
                let logoToEyebrowSpacing: CGFloat = 46
                let washBodyHeight = topLogoOffset + logoSize + logoToEyebrowSpacing

                ZStack(alignment: .top) {
                    KosFlowColors.bgCanvas
                        .ignoresSafeArea()

                    // 1. Top Color Wash
                    LinearGradient(
                        stops: [
                            Gradient.Stop(color: topWashColors[0], location: 0.0),
                            Gradient.Stop(color: topWashColors[1], location: 0.52),
                            Gradient.Stop(color: topWashColors[2], location: 1.0),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: washBodyHeight + geometry.safeAreaInsets.top)
                    .ignoresSafeArea(edges: .top)

                    // Centered Logo inside Top Color Wash
                    VStack(spacing: 0) {
                        Image("SplashLogo")
                            .resizable()
                            .scaledToFill()
                            .frame(width: logoSize, height: logoSize)
                            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 28, style: .continuous)
                                    .stroke(Color.white.opacity(0.30), lineWidth: 1)
                            )
                            .shadow(
                                color: Color.black.opacity(colorScheme == .dark ? 0.35 : 0.16),
                                radius: 20,
                                x: 0,
                                y: 12
                            )
                            .padding(.top, topLogoOffset)
                            .padding(.bottom, logoToEyebrowSpacing)

                        // 2. Centered Editorial Text Block
                        VStack(spacing: 0) {
                            Text("KosFlow")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(KosFlowColors.textSecondary)
                                .padding(.bottom, 18)

                            Text("Atur Keuangan &\nPatungan Tanpa Ribet")
                                .font(.system(size: 28, weight: .bold))
                                .lineSpacing(3)
                                .foregroundStyle(KosFlowColors.textPrimary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.bottom, 22)

                            Text("Catat saldo dompet, bagi tagihan kos, dan pantau anggaran bulanan dalam satu aplikasi.")
                                .font(.system(size: 14, weight: .regular))
                                .lineSpacing(3)
                                .foregroundStyle(KosFlowColors.textSecondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 308)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 24)

                        Spacer(minLength: 28)

                        if let errorMessage = viewModel.errorMessage, !showEmailAuthSheet {
                            KosFlowErrorBanner(message: errorMessage)
                                .padding(.horizontal, 24)
                                .padding(.bottom, 12)
                        }

                        // 3. Bottom Action Stack
                        VStack(spacing: 14) {
                            // Primary Filled: Email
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
                                .foregroundStyle(Color.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 54)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(KosFlowColors.accentPrimary)
                                )
                                .shadow(color: KosFlowColors.accentPrimary.opacity(0.24), radius: 12, x: 0, y: 6)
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
    @Bindable var viewModel: AuthViewModel
    let session: SessionViewModel

    @State private var isPasswordVisible = false
    @State private var selectedDetent: PresentationDetent
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case name
        case email
        case password
    }

    init(viewModel: AuthViewModel, session: SessionViewModel) {
        self.viewModel = viewModel
        self.session = session
        _selectedDetent = State(initialValue: viewModel.mode == .register ? .large : .height(460))
    }

    private var sheetTitle: String {
        viewModel.mode == .login ? "Masuk" : "Buat Akun"
    }

    private var passwordPlaceholder: String {
        viewModel.mode == .login ? "Kata sandi" : "Kata sandi (min. 8 karakter)"
    }

    private var primaryCTA: String {
        viewModel.mode == .login ? "Masuk" : "Daftar Sekarang"
    }

    var body: some View {
        VStack(spacing: 0) {
            KosFlowSheetHeader(title: sheetTitle, onClose: { dismiss() })

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    KosFlowPillSwitcher(
                        options: AuthViewModel.Mode.allCases,
                        selection: $viewModel.mode,
                        label: { $0.rawValue }
                    )
                    .padding(.top, 4)
                    .padding(.bottom, 16)
                    .onChange(of: viewModel.mode) { _, newMode in
                        viewModel.errorMessage = nil
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                            if newMode == .register || focusedField != nil {
                                selectedDetent = .large
                            } else {
                                selectedDetent = .height(460)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        if viewModel.mode == .register {
                            labeledField(label: "Nama Lengkap", systemImage: "person", field: .name) {
                                TextField("Nama Lengkap", text: $viewModel.name)
                                    .textContentType(.name)
                                    .textInputAutocapitalization(.words)
                                    .submitLabel(.next)
                                    .focused($focusedField, equals: .name)
                                    .onSubmit { focusedField = .email }
                            }
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }

                        labeledField(label: "Email", systemImage: "envelope", field: .email) {
                            TextField("Email", text: $viewModel.email)
                                .textContentType(.emailAddress)
                                .keyboardType(.emailAddress)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .submitLabel(.next)
                                .focused($focusedField, equals: .email)
                                .onSubmit { focusedField = .password }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            labeledField(label: "Kata Sandi", systemImage: "lock", field: .password) {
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

                    VStack(spacing: 12) {
                        if let errorMessage = viewModel.errorMessage {
                            KosFlowErrorBanner(message: errorMessage)
                        }

                        KosFlowPrimaryCapsuleButton(
                            title: primaryCTA,
                            isLoading: viewModel.isLoading,
                            isDisabled: false,
                            style: .accent
                        ) {
                            submitEmail()
                        }
                    }
                    .padding(.top, 24)
                }
                .padding(.horizontal, KosFlowMetrics.screenPadding)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(KosFlowColors.bgCanvas.ignoresSafeArea())
        .presentationDetents([.height(460), .large], selection: $selectedDetent)
        .kosFlowSheetChrome()
        .onChange(of: focusedField) { _, newFocus in
            if newFocus != nil {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                    selectedDetent = .large
                }
            }
        }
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
                Image(systemName: systemImage)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(isFocused ? KosFlowColors.accentPrimary : KosFlowColors.textSecondary)
                    .frame(width: 20, alignment: .center)

                content()
                    .font(.system(size: 15))
                    .foregroundStyle(KosFlowColors.textPrimary)
            }
            .padding(.horizontal, 14)
            .frame(height: 50)
            .background(KosFlowColors.bgCard)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(
                        isFocused ? KosFlowColors.accentPrimary : KosFlowColors.borderSubtle,
                        lineWidth: isFocused ? 1.5 : 1
                    )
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
