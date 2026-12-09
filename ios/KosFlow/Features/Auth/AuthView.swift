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
                let washHeight = max(280, geometry.size.height * 0.38)

                ZStack(alignment: .top) {
                    KosFlowColors.bgCanvas
                        .ignoresSafeArea()

                    // 1. Top Color Wash
                    LinearGradient(
                        stops: [
                            Gradient.Stop(color: topWashColors[0], location: 0.0),
                            Gradient.Stop(color: topWashColors[1], location: 0.50),
                            Gradient.Stop(color: topWashColors[2], location: 1.0),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: washHeight + geometry.safeAreaInsets.top)
                    .ignoresSafeArea(edges: .top)

                    // Centered Logo inside Top Color Wash
                    VStack(spacing: 0) {
                        ZStack {
                            Image("SplashLogo")
                                .resizable()
                                .scaledToFill()
                                .frame(width: 104, height: 104)
                                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                                        .stroke(Color.white.opacity(0.30), lineWidth: 1)
                                )
                                .shadow(
                                    color: Color.black.opacity(colorScheme == .dark ? 0.35 : 0.16),
                                    radius: 18,
                                    x: 0,
                                    y: 10
                                )
                        }
                        .frame(height: washHeight)

                        // 2. Centered Editorial Text Block
                        VStack(spacing: 12) {
                            Text("KosFlow")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(KosFlowColors.textSecondary)

                            Text("Atur Keuangan &\nPatungan Tanpa Ribet")
                                .font(.system(size: 28, weight: .bold))
                                .foregroundStyle(KosFlowColors.textPrimary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)

                            Text("Catat saldo dompet, bagi tagihan kos, dan pantau anggaran bulanan dalam satu aplikasi.")
                                .font(.system(size: 14, weight: .regular))
                                .foregroundStyle(KosFlowColors.textSecondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 300)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 24)

                        Spacer(minLength: 20)

                        if let errorMessage = viewModel.errorMessage, !showEmailAuthSheet {
                            KosFlowErrorBanner(message: errorMessage)
                                .padding(.horizontal, 24)
                                .padding(.bottom, 12)
                        }

                        // 3. Bottom Action Stack
                        VStack(spacing: 12) {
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
                            .padding(.top, 2)
                        }
                        .padding(.horizontal, 24)
                        .padding(.bottom, 16)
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
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case name
        case email
        case password
    }

    private var sheetTitle: String {
        viewModel.mode == .login ? "Masuk dengan Email" : "Daftar Akun Baru"
    }

    private var passwordPlaceholder: String {
        viewModel.mode == .login ? "Kata sandi" : "Kata sandi (min. 8 karakter)"
    }

    private var primaryCTA: String {
        viewModel.mode == .login ? "Masuk" : "Daftar Sekarang"
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: sheetTitle,
            onClose: { dismiss() },
            errorMessage: viewModel.errorMessage,
            primaryTitle: primaryCTA,
            primaryStyle: .accent,
            isPrimaryLoading: viewModel.isLoading,
            isPrimaryDisabled: false,
            onPrimaryTap: {
                submitEmail()
            }
        ) {
            KosFlowPillSwitcher(
                options: AuthViewModel.Mode.allCases,
                selection: $viewModel.mode,
                label: { $0.rawValue }
            )
            .onChange(of: viewModel.mode) { _, _ in
                viewModel.errorMessage = nil
            }

            VStack(spacing: 12) {
                if viewModel.mode == .register {
                    fieldBox(systemImage: "person") {
                        TextField("Nama Lengkap", text: $viewModel.name)
                            .textContentType(.name)
                            .textInputAutocapitalization(.words)
                            .submitLabel(.next)
                            .focused($focusedField, equals: .name)
                            .onSubmit { focusedField = .email }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                fieldBox(systemImage: "envelope") {
                    TextField("Email", text: $viewModel.email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.next)
                        .focused($focusedField, equals: .email)
                        .onSubmit { focusedField = .password }
                }

                fieldBox(systemImage: "lock") {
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
            }
            .kosFlowCard(radius: 20, padding: 16)
            .animation(.spring(response: 0.3, dampingFraction: 0.84), value: viewModel.mode)
        }
    }

    private func fieldBox<Content: View>(
        systemImage: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(KosFlowColors.textSecondary)
                .frame(width: 20, alignment: .center)

            content()
                .font(.system(size: 15))
                .foregroundStyle(KosFlowColors.textPrimary)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 50)
        .background(KosFlowColors.bgInset)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
        )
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
