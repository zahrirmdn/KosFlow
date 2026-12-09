import AuthenticationServices
import SwiftUI

struct AuthView: View {
    @Environment(\.colorScheme) private var colorScheme
    let session: SessionViewModel
    @State private var viewModel = AuthViewModel()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    VStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [KosFlowColors.surfaceDarkStart, KosFlowColors.surfaceDarkEnd],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 72, height: 72)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                                )
                                .shadow(color: Color.black.opacity(0.16), radius: 14, x: 0, y: 6)

                            Image(systemName: "wallet.bifold.fill")
                                .font(.system(size: 30, weight: .semibold))
                                .foregroundStyle(Color.white)
                        }

                        Text("KosFlow")
                            .font(.system(size: 30, weight: .bold))
                            .foregroundStyle(KosFlowColors.textPrimary)

                        Text("Keuangan pribadi & patungan kos tanpa ribet")
                            .font(.system(size: 14, weight: .regular))
                            .foregroundStyle(KosFlowColors.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 28)

                    VStack(spacing: 16) {
                        Picker("Mode", selection: $viewModel.mode) {
                            ForEach(AuthViewModel.Mode.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)

                        VStack(spacing: 12) {
                            if viewModel.mode == .register {
                                TextField("Nama Lengkap", text: $viewModel.name)
                                    .textContentType(.name)
                                    .textInputAutocapitalization(.words)
                                    .padding(14)
                                    .background(KosFlowColors.bgInset)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                                    )
                            }

                            TextField("Email", text: $viewModel.email)
                                .textContentType(.emailAddress)
                                .keyboardType(.emailAddress)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(14)
                                .background(KosFlowColors.bgInset)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                                )

                            SecureField("Password (minimal 8 karakter)", text: $viewModel.password)
                                .textContentType(viewModel.mode == .register ? .newPassword : .password)
                                .padding(14)
                                .background(KosFlowColors.bgInset)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                                )
                        }

                        if let errorMessage = viewModel.errorMessage {
                            KosFlowErrorBanner(message: errorMessage)
                        }

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            Task {
                                await viewModel.submitEmailAuth(session: session)
                                if session.isAuthenticated {
                                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                                }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                if viewModel.isLoading {
                                    ProgressView()
                                        .tint(.white)
                                }
                                Text(viewModel.mode.rawValue)
                                    .font(.system(size: 16, weight: .semibold))
                            }
                            .foregroundStyle(Color.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(KosFlowColors.accentPrimary)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(viewModel.isLoading)
                        .opacity(viewModel.isLoading ? 0.7 : 1)

                        HStack(spacing: 12) {
                            Rectangle()
                                .fill(KosFlowColors.borderSubtle)
                                .frame(height: 1)
                            Text("atau")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(KosFlowColors.textSecondary)
                            Rectangle()
                                .fill(KosFlowColors.borderSubtle)
                                .frame(height: 1)
                        }
                        .padding(.vertical, 4)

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
                        .frame(height: 50)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .disabled(viewModel.isLoading)
                    }
                    .kosFlowCard(radius: 26, padding: 20)
                }
                .padding(.horizontal, KosFlowMetrics.screenPadding)
                .padding(.bottom, 32)
            }
            .background(KosFlowColors.bgCanvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}
