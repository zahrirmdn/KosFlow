import AuthenticationServices
import Foundation
import Observation

@Observable
@MainActor
final class AuthViewModel {
    enum Mode: String, CaseIterable, Identifiable {
        case login = "Masuk"
        case register = "Daftar"

        var id: String { rawValue }
    }

    var mode: Mode = .login
    var name: String = ""
    var email: String = ""
    var password: String = ""
    var isLoading: Bool = false
    var errorMessage: String?

    func submitEmailAuth(session: SessionViewModel) async {
        errorMessage = nil
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedEmail.isEmpty, !password.isEmpty else {
            errorMessage = "Email dan password wajib diisi."
            return
        }
        if mode == .register && trimmedName.isEmpty {
            errorMessage = "Nama lengkap wajib diisi saat mendaftar."
            return
        }

        isLoading = true
        defer { isLoading = false }

        do {
            let response: AuthResponse
            switch mode {
            case .login:
                response = try await APIClient.shared.login(email: trimmedEmail, password: password)
            case .register:
                response = try await APIClient.shared.register(
                    name: trimmedName,
                    email: trimmedEmail,
                    password: password
                )
            }
            session.applyAuthResponse(response)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func handleAppleSignInResult(
        _ result: Result<ASAuthorization, Error>,
        session: SessionViewModel
    ) async {
        errorMessage = nil

        switch result {
        case .failure(let error):
            // Ignore user cancellation silently
            if (error as? ASAuthorizationError)?.code == .canceled {
                return
            }
            errorMessage = error.localizedDescription

        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = credential.identityToken,
                  let identityToken = String(data: tokenData, encoding: .utf8)
            else {
                errorMessage = "Gagal membaca token identitas Apple."
                return
            }

            let fullName: String? = {
                guard let nameComponents = credential.fullName else { return nil }
                let formatted = PersonNameComponentsFormatter.localizedString(
                    from: nameComponents,
                    style: .default
                ).trimmingCharacters(in: .whitespacesAndNewlines)
                return formatted.isEmpty ? nil : formatted
            }()

            isLoading = true
            defer { isLoading = false }

            do {
                let response = try await APIClient.shared.loginWithApple(
                    identityToken: identityToken,
                    fullName: fullName,
                    email: credential.email
                )
                session.applyAuthResponse(response)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
