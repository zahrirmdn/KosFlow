import AuthenticationServices
import SwiftUI

struct AuthView: View {
    @Environment(\.colorScheme) private var colorScheme
    let session: SessionViewModel

    @State private var viewModel = AuthViewModel()
    @State private var isPasswordVisible = false
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case name
        case email
        case password
    }

    private var headerTitle: String {
        viewModel.mode == .login ? "Masuk ke KosFlow" : "Buat Akun KosFlow"
    }

    private var passwordPlaceholder: String {
        viewModel.mode == .login ? "Kata sandi" : "Kata sandi (min. 8 karakter)"
    }

    private var primaryButtonTitle: String {
        viewModel.mode == .login ? "Masuk" : "Daftar Sekarang"
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        editorialHeader
                        inputCard

                        if let errorMessage = viewModel.errorMessage {
                            KosFlowErrorBanner(message: errorMessage)
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }

                        actionStack

                        Spacer(minLength: 20)

                        modeSwitchFooter
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 28)
                    .padding(.bottom, 20)
                    .frame(minHeight: geometry.size.height, alignment: .top)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .background(KosFlowColors.bgCanvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .animation(.spring(response: 0.3, dampingFraction: 0.85), value: viewModel.mode)
            .animation(.easeInOut(duration: 0.2), value: viewModel.errorMessage)
        }
    }

    // MARK: - Editorial Header (Left-Aligned)

    private var editorialHeader: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image("SplashLogo")
                .resizable()
                .scaledToFill()
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(
                            colorScheme == .dark ? Color.white.opacity(0.12) : Color.clear,
                            lineWidth: 1
                        )
                )
                .shadow(
                    color: colorScheme == .light ? Color.black.opacity(0.10) : Color.clear,
                    radius: colorScheme == .light ? 12 : 0,
                    x: 0,
                    y: colorScheme == .light ? 6 : 0
                )

            VStack(alignment: .leading, spacing: 6) {
                Text(headerTitle)
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(KosFlowColors.textPrimary)
                    .contentTransition(.numericText())

                Text("Catat keuangan pribadi dan patungan kos tanpa ribet.")
                    .font(.system(size: 15, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Minimalist Input Card

    private var inputCard: some View {
        VStack(spacing: 0) {
            if viewModel.mode == .register {
                inputRow(systemImage: "person") {
                    TextField("Nama Lengkap", text: $viewModel.name)
                        .textContentType(.name)
                        .textInputAutocapitalization(.words)
                        .submitLabel(.next)
                        .focused($focusedField, equals: .name)
                        .onSubmit { focusedField = .email }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))

                insetDivider
            }

            inputRow(systemImage: "envelope") {
                TextField("Email", text: $viewModel.email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.next)
                    .focused($focusedField, equals: .email)
                    .onSubmit { focusedField = .password }
            }

            insetDivider

            inputRow(systemImage: "lock") {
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
                    .onSubmit {
                        submitEmail()
                    }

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
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .kosFlowCard(radius: 22, padding: 0)
    }

    private func inputRow<Content: View>(
        systemImage: String,
        @ViewBuilder field: () -> Content
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(KosFlowColors.textSecondary)
                .frame(width: 22, alignment: .center)

            field()
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(KosFlowColors.textPrimary)
        }
        .frame(minHeight: 50)
    }

    private var insetDivider: some View {
        Rectangle()
            .fill(KosFlowColors.borderSubtle)
            .frame(height: 1)
            .padding(.leading, 34)
    }

    // MARK: - Buttons & Divider

    private var actionStack: some View {
        VStack(spacing: 14) {
            KosFlowPrimaryCapsuleButton(
                title: primaryButtonTitle,
                isLoading: viewModel.isLoading,
                isDisabled: false,
                style: .accent
            ) {
                submitEmail()
            }

            HStack(spacing: 12) {
                Rectangle()
                    .fill(KosFlowColors.borderSubtle)
                    .frame(height: 1)

                Text("atau")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)

                Rectangle()
                    .fill(KosFlowColors.borderSubtle)
                    .frame(height: 1)
            }
            .padding(.vertical, 2)

            SignInWithAppleButton(.signIn) { request in
                request.requestedScopes = [.fullName, .email]
            } onCompletion: { result in
                Task {
                    await viewModel.handleAppleSignInResult(result, session: session)
                    if session.isAuthenticated {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    }
                }
            }
            .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
            .id("apple-btn-\(colorScheme == .dark ? "dark" : "light")")
            .frame(height: 54)
            .clipShape(Capsule())
            .disabled(viewModel.isLoading)
            .opacity(viewModel.isLoading ? 0.65 : 1.0)
        }
    }

    // MARK: - Footer Mode Switch

    private var modeSwitchFooter: some View {
        HStack(spacing: 4) {
            Spacer(minLength: 0)

            Text(viewModel.mode == .login ? "Belum punya akun?" : "Sudah punya akun?")
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(KosFlowColors.textSecondary)

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                viewModel.errorMessage = nil
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                    viewModel.mode = (viewModel.mode == .login) ? .register : .login
                }
            } label: {
                Text(viewModel.mode == .login ? "Daftar" : "Masuk")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(KosFlowColors.accentPrimary)
                    .padding(.vertical, 6)
                    .padding(.horizontal, 4)
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isLoading)

            Spacer(minLength: 0)
        }
        .padding(.bottom, 6)
    }

    // MARK: - Actions

    private func submitEmail() {
        focusedField = nil
        Task {
            await viewModel.submitEmailAuth(session: session)
            if session.isAuthenticated {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        }
    }
}
