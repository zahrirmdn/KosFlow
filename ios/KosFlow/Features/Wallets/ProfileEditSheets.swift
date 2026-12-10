import PhotosUI
import SwiftUI
import UIKit

// MARK: - Edit Profile Sheet

struct EditProfileSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var feedbackCenter: KosFlowFeedbackCenter
    let session: SessionViewModel

    @State private var displayName: String
    @State private var phoneNumber: String
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedUIImage: UIImage?
    @State private var removePhotoRequested = false
    @State private var showPhotoSourceDialog = false
    @State private var showPhotoLibraryPicker = false
    @State private var showCameraPicker = false
    @State private var isSaving = false
    @State private var errorMessage: String?

    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case displayName
        case phoneNumber
    }

    init(session: SessionViewModel) {
        self.session = session
        self._displayName = State(initialValue: session.userName)
        self._phoneNumber = State(initialValue: session.userPhoneNumber ?? "")
    }

    private var trimmedDisplayName: String {
        displayName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedPhoneNumber: String {
        phoneNumber.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasExistingServerAvatar: Bool {
        guard let url = session.userAvatarUrl?.trimmingCharacters(in: .whitespacesAndNewlines) else {
            return false
        }
        return !url.isEmpty
    }

    private var hasVisiblePhoto: Bool {
        selectedUIImage != nil || (!removePhotoRequested && hasExistingServerAvatar)
    }

    private var canSave: Bool {
        !trimmedDisplayName.isEmpty && !isSaving
    }

    private var isCameraAvailable: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: "Edit Profil",
            onClose: { dismiss() },
            errorMessage: errorMessage,
            primaryTitle: "Simpan Perubahan",
            primaryStyle: .dark,
            isPrimaryLoading: isSaving,
            isPrimaryDisabled: !canSave,
            onPrimaryTap: {
                Task { await saveProfile() }
            }
        ) {
            // Avatar Hero & Photo Controls
            VStack(spacing: 14) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    openPhotoSelector()
                } label: {
                    ZStack(alignment: .bottomTrailing) {
                        avatarPreview
                        Circle()
                            .fill(KosFlowColors.accentPrimary)
                            .frame(width: 28, height: 28)
                            .overlay(
                                Image(systemName: "camera.fill")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Color.white)
                            )
                            .overlay(
                                Circle()
                                    .stroke(KosFlowColors.bgCanvas, lineWidth: 2)
                            )
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Ubah foto profil")

                HStack(spacing: 10) {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        openPhotoSelector()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "photo")
                                .font(.system(size: 12, weight: .semibold))
                            Text("Pilih Foto")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .foregroundStyle(KosFlowColors.textPrimary)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(KosFlowColors.bgCard)
                        .clipShape(Capsule())
                        .overlay(
                            Capsule()
                                .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)

                    if hasVisiblePhoto {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            selectedPhotoItem = nil
                            selectedUIImage = nil
                            removePhotoRequested = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "trash")
                                    .font(.system(size: 12, weight: .semibold))
                                Text("Hapus Foto")
                                    .font(.system(size: 13, weight: .semibold))
                            }
                            .foregroundStyle(KosFlowColors.semanticDanger)
                            .padding(.horizontal, 14)
                            .frame(height: 36)
                            .background(KosFlowColors.semanticDanger.opacity(0.10))
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
            .padding(.bottom, 6)

            // Clean Labeled Inputs Directly on Canvas
            VStack(alignment: .leading, spacing: 14) {
                labeledInputField(
                    label: "Nama Tampilan",
                    systemImage: "person.fill",
                    field: .displayName
                ) {
                    TextField("Nama tampilan kamu", text: $displayName)
                        .textContentType(.name)
                        .textInputAutocapitalization(.words)
                        .submitLabel(.next)
                        .focused($focusedField, equals: .displayName)
                        .onSubmit { focusedField = .phoneNumber }
                }

                labeledInputField(
                    label: "Nomor WhatsApp (Opsional)",
                    systemImage: "phone.fill",
                    field: .phoneNumber
                ) {
                    TextField("Contoh: 081234567890", text: $phoneNumber)
                        .textContentType(.telephoneNumber)
                        .keyboardType(.phonePad)
                        .focused($focusedField, equals: .phoneNumber)
                }

                // Read-Only Connected Email Row
                VStack(alignment: .leading, spacing: 6) {
                    Text("Email")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textSecondary)

                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(KosFlowColors.bgCard.opacity(colorScheme == .dark ? 0.5 : 0.9))
                            Image(systemName: "envelope.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(KosFlowColors.textSecondary)
                        }
                        .frame(width: 30, height: 30)

                        Text(session.userEmail?.isEmpty == false ? (session.userEmail ?? "") : "Email tidak tersedia")
                            .font(.system(size: 15))
                            .foregroundStyle(KosFlowColors.textSecondary)
                            .lineLimit(1)

                        Spacer(minLength: 6)

                        Text("Terhubung")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(KosFlowColors.semanticSuccess)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(KosFlowColors.semanticSuccess.opacity(0.12))
                            .clipShape(Capsule())
                    }
                    .padding(.leading, 10)
                    .padding(.trailing, 12)
                    .frame(height: 52)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(KosFlowColors.bgInset)
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                            )
                    )
                }
            }
        }
        .confirmationDialog("Foto Profil", isPresented: $showPhotoSourceDialog, titleVisibility: .visible) {
            Button("Pilih dari Galeri") {
                showPhotoLibraryPicker = true
            }
            if isCameraAvailable {
                Button("Ambil Foto") {
                    showCameraPicker = true
                }
            }
            Button("Batal", role: .cancel) {}
        }
        .photosPicker(
            isPresented: $showPhotoLibraryPicker,
            selection: $selectedPhotoItem,
            matching: .images,
            photoLibrary: .shared()
        )
        .sheet(isPresented: $showCameraPicker) {
            ProfileCameraPicker { captured in
                if let captured {
                    selectedUIImage = captured
                    removePhotoRequested = false
                }
            }
            .ignoresSafeArea()
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let uiImage = UIImage(data: data) {
                    selectedUIImage = uiImage
                    removePhotoRequested = false
                }
            }
        }
    }

    @ViewBuilder
    private var avatarPreview: some View {
        if let selectedUIImage {
            Image(uiImage: selectedUIImage)
                .resizable()
                .scaledToFill()
                .frame(width: 88, height: 88)
                .clipShape(Circle())
                .overlay(
                    Circle()
                        .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                )
        } else {
            KosFlowAvatarBadge(
                name: trimmedDisplayName.isEmpty ? session.userName : trimmedDisplayName,
                avatarUrl: removePhotoRequested ? nil : session.userAvatarUrl,
                size: 88
            )
        }
    }

    private func openPhotoSelector() {
        if isCameraAvailable {
            showPhotoSourceDialog = true
        } else {
            showPhotoLibraryPicker = true
        }
    }

    private func labeledInputField<Content: View>(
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
                        .fill(isFocused ? KosFlowColors.textPrimary.opacity(0.09) : KosFlowColors.bgInset)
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
            .animation(.easeOut(duration: 0.16), value: isFocused)
        }
    }

    private func saveProfile() async {
        focusedField = nil
        errorMessage = nil

        guard !trimmedDisplayName.isEmpty else {
            errorMessage = "Nama tampilan tidak boleh kosong."
            return
        }

        if !trimmedPhoneNumber.isEmpty {
            let validPhone = trimmedPhoneNumber.range(
                of: #"^[+\d][\d\s-]{5,31}$"#,
                options: .regularExpression
            ) != nil
            if !validPhone {
                errorMessage = "Format nomor WhatsApp tidak valid."
                return
            }
        }

        isSaving = true
        defer { isSaving = false }

        var avatarPayload: String? = nil
        if let selectedUIImage {
            guard let prepared = await ImageUploadService.shared.prepareAvatarUrl(for: selectedUIImage) else {
                errorMessage = "Gagal memproses foto profil. Coba pilih foto lain."
                return
            }
            avatarPayload = prepared
        } else if removePhotoRequested {
            avatarPayload = ""
        }

        let phonePayload: String?
        if !trimmedPhoneNumber.isEmpty {
            phonePayload = trimmedPhoneNumber
        } else if (session.userPhoneNumber ?? "").isEmpty == false {
            phonePayload = ""
        } else {
            phonePayload = nil
        }

        do {
            let updated = try await APIClient.shared.updateMe(
                UpdateMeRequest(
                    displayName: trimmedDisplayName,
                    phoneNumber: phonePayload,
                    avatarUrl: avatarPayload
                )
            )
            session.applyUserProfile(updated)
            feedbackCenter.showSuccess(
                title: "Profil Diperbarui",
                message: "Informasi profil Anda berhasil disimpan."
            )
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct ProfileCameraPicker: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let onPicked: (UIImage?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.allowsEditing = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        private let parent: ProfileCameraPicker

        init(parent: ProfileCameraPicker) {
            self.parent = parent
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            let image = (info[.editedImage] ?? info[.originalImage]) as? UIImage
            parent.onPicked(image)
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onPicked(nil)
            parent.dismiss()
        }
    }
}

// MARK: - Change Password Sheet

struct ChangePasswordSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var feedbackCenter: KosFlowFeedbackCenter

    @State private var currentPassword = ""
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var showCurrentPassword = false
    @State private var showNewPassword = false
    @State private var showConfirmPassword = false
    @State private var isSaving = false
    @State private var errorMessage: String?

    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case current
        case next
        case confirm
    }

    private var canSubmit: Bool {
        !currentPassword.isEmpty && !newPassword.isEmpty && !confirmPassword.isEmpty && !isSaving
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: "Ubah Kata Sandi",
            onClose: { dismiss() },
            errorMessage: errorMessage,
            primaryTitle: "Simpan Kata Sandi",
            primaryStyle: .dark,
            isPrimaryLoading: isSaving,
            isPrimaryDisabled: !canSubmit,
            onPrimaryTap: {
                Task { await submitPasswordChange() }
            }
        ) {
            VStack(alignment: .leading, spacing: 14) {
                passwordField(
                    label: "Kata Sandi Saat Ini",
                    placeholder: "Masukkan kata sandi saat ini",
                    systemImage: "lock.fill",
                    text: $currentPassword,
                    isVisible: $showCurrentPassword,
                    field: .current,
                    contentType: .password,
                    submitLabel: .next,
                    onSubmit: { focusedField = .next }
                )

                VStack(alignment: .leading, spacing: 6) {
                    passwordField(
                        label: "Kata Sandi Baru",
                        placeholder: "Minimal 8 karakter",
                        systemImage: "key.fill",
                        text: $newPassword,
                        isVisible: $showNewPassword,
                        field: .next,
                        contentType: .newPassword,
                        submitLabel: .next,
                        onSubmit: { focusedField = .confirm }
                    )

                    Text("Minimal 8 karakter dengan kombinasi huruf dan angka.")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(KosFlowColors.textSecondary)
                        .padding(.leading, 2)
                }

                passwordField(
                    label: "Konfirmasi Kata Sandi Baru",
                    placeholder: "Ulangi kata sandi baru",
                    systemImage: "checkmark.shield.fill",
                    text: $confirmPassword,
                    isVisible: $showConfirmPassword,
                    field: .confirm,
                    contentType: .newPassword,
                    submitLabel: .go,
                    onSubmit: {
                        Task { await submitPasswordChange() }
                    }
                )
            }
        }
    }

    private func passwordField(
        label: String,
        placeholder: String,
        systemImage: String,
        text: Binding<String>,
        isVisible: Binding<Bool>,
        field: Field,
        contentType: UITextContentType,
        submitLabel: SubmitLabel,
        onSubmit: @escaping () -> Void
    ) -> some View {
        let isFocused = focusedField == field

        return VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(KosFlowColors.textSecondary)

            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isFocused ? KosFlowColors.textPrimary.opacity(0.09) : KosFlowColors.bgInset)
                    Image(systemName: systemImage)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isFocused ? KosFlowColors.textPrimary : KosFlowColors.textSecondary)
                }
                .frame(width: 30, height: 30)

                Group {
                    if isVisible.wrappedValue {
                        TextField(placeholder, text: text)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } else {
                        SecureField(placeholder, text: text)
                    }
                }
                .font(.system(size: 15))
                .foregroundStyle(KosFlowColors.textPrimary)
                .textContentType(contentType)
                .submitLabel(submitLabel)
                .focused($focusedField, equals: field)
                .onSubmit(onSubmit)

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    isVisible.wrappedValue.toggle()
                } label: {
                    Image(systemName: isVisible.wrappedValue ? "eye.slash" : "eye")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isVisible.wrappedValue ? "Sembunyikan kata sandi" : "Lihat kata sandi")
            }
            .padding(.leading, 10)
            .padding(.trailing, 8)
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
            .animation(.easeOut(duration: 0.16), value: isFocused)
        }
    }

    private func submitPasswordChange() async {
        focusedField = nil
        errorMessage = nil

        guard !currentPassword.isEmpty else {
            errorMessage = "Kata sandi saat ini wajib diisi."
            return
        }

        let hasLetter = newPassword.range(of: "[A-Za-z]", options: .regularExpression) != nil
        let hasDigit = newPassword.range(of: "[0-9]", options: .regularExpression) != nil
        guard newPassword.count >= 8, hasLetter, hasDigit else {
            errorMessage = "Kata sandi baru minimal 8 karakter dengan kombinasi huruf dan angka."
            return
        }

        guard newPassword == confirmPassword else {
            errorMessage = "Konfirmasi kata sandi baru tidak cocok."
            return
        }

        isSaving = true
        defer { isSaving = false }

        do {
            _ = try await APIClient.shared.changePassword(
                ChangePasswordRequest(
                    currentPassword: currentPassword,
                    newPassword: newPassword
                )
            )
            feedbackCenter.showSuccess(
                title: "Kata Sandi Diubah",
                message: "Kata sandi akun Anda berhasil diperbarui."
            )
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
