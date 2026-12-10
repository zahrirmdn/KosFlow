import PhotosUI
import SwiftUI

struct GroupsView: View {
    let session: SessionViewModel
    @Binding var pendingInviteCode: String?
    @State private var viewModel = GroupsViewModel()
    @State private var showCreateSheet = false
    @State private var showJoinSheet = false
    @State private var showQRScanner = false
    @State private var qrGroupToShare: GroupDTO?
    @State private var joinInitialCode: String = ""
    @State private var copiedGroupId: String?

    init(session: SessionViewModel, pendingInviteCode: Binding<String?> = .constant(nil)) {
        self.session = session
        self._pendingInviteCode = pendingInviteCode
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: KosFlowMetrics.sectionSpacing) {
                    headerBar

                    actionRow

                    if let errorMessage = viewModel.errorMessage {
                        KosFlowErrorBanner(message: errorMessage) {
                            Task { await viewModel.loadGroups() }
                        }
                    }

                    if viewModel.isLoading && viewModel.groups.isEmpty {
                        KosFlowSkeletonCard(height: 136)
                        KosFlowSkeletonCard(height: 136)
                    } else if viewModel.groups.isEmpty {
                        KosFlowEmptyStateCard(
                            icon: "person.3",
                            title: "Belum Ada Grup Kos",
                            message: "Buat grup kos baru atau gabung dengan kode undangan 6 karakter.",
                            actionTitle: "Buat Grup Kos"
                        ) {
                            showCreateSheet = true
                        }
                    } else {
                        LazyVStack(spacing: 12) {
                            ForEach(viewModel.groups) { group in
                                groupCard(group)
                            }
                        }
                    }
                }
                .padding(.horizontal, KosFlowMetrics.screenPadding)
                .padding(.top, 12)
                .padding(.bottom, KosFlowMetrics.dockBottomClearance)
            }
            .background(KosFlowColors.bgCanvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .refreshable {
                await viewModel.loadGroups()
            }
            .task {
                await viewModel.loadGroups()
            }
            .onAppear {
                consumePendingInviteCodeIfNeeded()
            }
            .onChange(of: pendingInviteCode) { _, _ in
                consumePendingInviteCodeIfNeeded()
            }
            .sheet(isPresented: $showCreateSheet) {
                CreateGroupSheet(
                    viewModel: viewModel,
                    defaultDisplayName: session.userName
                )
            }
            .sheet(isPresented: $showJoinSheet, onDismiss: {
                joinInitialCode = ""
            }) {
                JoinGroupSheet(viewModel: viewModel, initialInviteCode: joinInitialCode)
            }
            .sheet(item: $qrGroupToShare) { group in
                GroupInviteQRSheet(group: group)
            }
            .fullScreenCover(isPresented: $showQRScanner) {
                QRCodeScannerView { detectedCode in
                    joinInitialCode = detectedCode
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) {
                        showJoinSheet = true
                    }
                }
            }
        }
    }

    private func consumePendingInviteCodeIfNeeded() {
        guard let code = pendingInviteCode,
              let normalized = GroupQRHelper.normalizeInviteCode(code)
        else {
            return
        }
        pendingInviteCode = nil
        showQRScanner = false
        showCreateSheet = false
        qrGroupToShare = nil
        joinInitialCode = normalized
        if !showJoinSheet {
            showJoinSheet = true
        }
    }

    // MARK: - Header & Actions

    private var headerBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Grup Kos")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(KosFlowColors.textPrimary)
                Text("\(viewModel.groups.count) grup patungan aktif")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)
            }

            Spacer()

            KosFlowCircleIconButton(
                systemImage: "qrcode.viewfinder",
                accessibilityLabel: "Scan QR undangan grup"
            ) {
                showQRScanner = true
            }
        }
    }

    private var actionRow: some View {
        HStack(spacing: 12) {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showJoinSheet = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "person.badge.plus")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Gabung Grup")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(KosFlowColors.textPrimary)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(
                    RoundedRectangle(cornerRadius: KosFlowMetrics.insetRadius, style: .continuous)
                        .fill(KosFlowColors.bgCard)
                        .overlay(
                            RoundedRectangle(cornerRadius: KosFlowMetrics.insetRadius, style: .continuous)
                                .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                        )
                )
            }
            .buttonStyle(.plain)

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showCreateSheet = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Buat Grup")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(
                    RoundedRectangle(cornerRadius: KosFlowMetrics.insetRadius, style: .continuous)
                        .fill(KosFlowColors.accentPrimary)
                )
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Group Card

    private func groupCard(_ group: GroupDTO) -> some View {
        let memberCount = viewModel.memberCounts[group.id]
        let isCopied = copiedGroupId == group.id

        return VStack(alignment: .leading, spacing: 14) {
            NavigationLink {
                GroupDetailView(
                    group: group,
                    session: session,
                    onGroupLeft: {
                        Task { await viewModel.loadGroups() }
                    }
                )
            } label: {
                HStack(spacing: 12) {
                    KosFlowAvatarBadge(name: group.name, size: 44)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(group.name)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(KosFlowColors.textPrimary)
                            .lineLimit(1)

                        if let memberCount {
                            Text("\(memberCount) anggota aktif")
                                .font(.system(size: 13, weight: .regular))
                                .foregroundStyle(KosFlowColors.textSecondary)
                        } else if let desc = group.description, !desc.isEmpty {
                            Text(desc)
                                .font(.system(size: 13, weight: .regular))
                                .foregroundStyle(KosFlowColors.textSecondary)
                                .lineLimit(1)
                        } else {
                            Text("Ketuk untuk lihat ringkasan patungan")
                                .font(.system(size: 13, weight: .regular))
                                .foregroundStyle(KosFlowColors.textSecondary)
                        }
                    }

                    Spacer(minLength: 8)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Text("Kode:")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(KosFlowColors.textSecondary)
                    Text(group.inviteCode)
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(KosFlowColors.textPrimary)
                }

                Spacer()

                Button {
                    UIPasteboard.general.string = group.inviteCode
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.easeInOut(duration: 0.2)) {
                        copiedGroupId = group.id
                    }
                    Task {
                        try? await Task.sleep(for: .seconds(2))
                        if copiedGroupId == group.id {
                            copiedGroupId = nil
                        }
                    }
                } label: {
                    Label(isCopied ? "Tersalin" : "Salin Kode", systemImage: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isCopied ? KosFlowColors.semanticSuccess : KosFlowColors.accentPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            (isCopied ? KosFlowColors.semanticSuccess : KosFlowColors.accentPrimary)
                                .opacity(0.12)
                        )
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    qrGroupToShare = group
                } label: {
                    Image(systemName: "qrcode")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textPrimary)
                        .frame(width: 28, height: 28)
                        .background(KosFlowColors.bgCard)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(KosFlowColors.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("QR undangan \(group.name)")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(KosFlowColors.bgInset)
            )
        }
        .kosFlowCard(radius: KosFlowMetrics.cardRadius, padding: 18)
    }
}

struct CreateGroupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var feedbackCenter: KosFlowFeedbackCenter
    let viewModel: GroupsViewModel
    var defaultDisplayName: String = ""

    @State private var name: String = ""
    @State private var description: String = ""
    @State private var displayName: String = ""
    @State private var isSaving = false
    @State private var selectedDetent: PresentationDetent = .height(540)
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case name
        case description
        case displayName
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var groupInitials: String {
        let words = trimmedName
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
        if words.count >= 2 {
            return String((words[0].prefix(1) + words[1].prefix(1))).uppercased()
        }
        return String(trimmedName.prefix(2)).uppercased()
    }

    private var nicknamePlaceholder: String {
        let cleaned = defaultDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleaned.isEmpty && cleaned != "Pengguna KosFlow" {
            return "Default: \(cleaned)"
        }
        return "Nama panggilan kamu di grup"
    }

    var body: some View {
        ZStack(alignment: .top) {
            KosFlowColors.bgCanvas
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    sheetHeader
                        .padding(.top, 16)
                        .padding(.bottom, 18)

                    liveGroupPreview
                        .padding(.bottom, 20)

                    VStack(alignment: .leading, spacing: 16) {
                        labeledInputField(
                            label: "Nama Grup",
                            systemImage: "house",
                            field: .name
                        ) {
                            TextField("Mis. Kos Melati Lt. 2", text: $name)
                                .textInputAutocapitalization(.words)
                                .submitLabel(.next)
                                .focused($focusedField, equals: .name)
                                .onSubmit { focusedField = .description }
                        }

                        labeledInputField(
                            label: "Deskripsi (Opsional)",
                            systemImage: "text.alignleft",
                            field: .description
                        ) {
                            TextField("Mis. Patungan galon, Wi-Fi & listrik", text: $description)
                                .textInputAutocapitalization(.sentences)
                                .submitLabel(.next)
                                .focused($focusedField, equals: .description)
                                .onSubmit { focusedField = .displayName }
                        }

                        labeledInputField(
                            label: "Nama Panggilan di Grup (Opsional)",
                            systemImage: "person",
                            field: .displayName
                        ) {
                            TextField(nicknamePlaceholder, text: $displayName)
                                .textInputAutocapitalization(.words)
                                .submitLabel(.done)
                                .focused($focusedField, equals: .displayName)
                                .onSubmit { focusedField = nil }
                        }
                    }

                    VStack(spacing: 12) {
                        if let errorMessage = viewModel.errorMessage {
                            KosFlowErrorBanner(message: errorMessage)
                        }

                        KosFlowPrimaryCapsuleButton(
                            title: "Buat Grup",
                            isLoading: isSaving,
                            isDisabled: trimmedName.isEmpty || isSaving,
                            style: .dark
                        ) {
                            Task { await submit() }
                        }
                    }
                    .padding(.top, 24)
                }
                .padding(.horizontal, KosFlowMetrics.screenPadding)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .presentationDetents([.height(540), .large], selection: $selectedDetent)
        .presentationCornerRadius(28)
        .presentationDragIndicator(.visible)
        .onAppear {
            viewModel.errorMessage = nil
        }
        .onChange(of: focusedField) { _, newFocus in
            if newFocus != nil {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                    selectedDetent = .large
                }
            }
        }
    }

    private var sheetHeader: some View {
        ZStack {
            Text("Buat Grup Kos")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(KosFlowColors.textPrimary)

            HStack {
                KosFlowCircleIconButton(
                    systemImage: "xmark",
                    accessibilityLabel: "Tutup"
                ) {
                    dismiss()
                }
                Spacer()
            }
        }
    }

    private var liveGroupPreview: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(
                        trimmedName.isEmpty
                            ? AnyShapeStyle(KosFlowColors.accentPrimary.opacity(0.12))
                            : AnyShapeStyle(
                                LinearGradient(
                                    colors: [KosFlowColors.surfaceDarkStart, KosFlowColors.surfaceDarkEnd],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .stroke(
                                trimmedName.isEmpty
                                    ? KosFlowColors.accentPrimary.opacity(0.24)
                                    : Color.white.opacity(0.12),
                                lineWidth: 1
                            )
                    )

                if trimmedName.isEmpty {
                    Image(systemName: "house.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(KosFlowColors.accentPrimary)
                } else {
                    Text(groupInitials)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Color.white)
                }
            }
            .frame(width: 52, height: 52)
            .animation(.easeInOut(duration: 0.18), value: trimmedName.isEmpty)

            VStack(alignment: .leading, spacing: 3) {
                Text(trimmedName.isEmpty ? "Nama Grup Baru" : trimmedName)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(trimmedName.isEmpty ? KosFlowColors.textSecondary : KosFlowColors.textPrimary)
                    .lineLimit(1)

                Text("Kode undangan 6 karakter & QR akan dibuat otomatis.")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func labeledInputField<Content: View>(
        label: String,
        systemImage: String,
        field: Field,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let isFocused = focusedField == field
        VStack(alignment: .leading, spacing: 7) {
            Text(label)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(KosFlowColors.textSecondary)

            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(isFocused ? KosFlowColors.accentPrimary : KosFlowColors.textSecondary)
                    .frame(width: 22)

                content()
                    .font(.system(size: 15))
                    .foregroundStyle(KosFlowColors.textPrimary)
            }
            .padding(.horizontal, 14)
            .frame(height: 50)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(KosFlowColors.bgCard)
                    .shadow(
                        color: colorScheme == .light ? Color.black.opacity(0.025) : .clear,
                        radius: 6,
                        x: 0,
                        y: 2
                    )
            )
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

    private func submit() async {
        guard !trimmedName.isEmpty else { return }
        focusedField = nil
        isSaving = true
        let created = await viewModel.createGroup(
            name: trimmedName,
            description: description,
            displayName: displayName
        )
        isSaving = false
        if let created {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
            feedbackCenter.showSuccess(
                title: "Grup Berhasil Dibuat",
                message: "Grup \"\(created.name)\" siap digunakan dengan kode undangan \(created.inviteCode)."
            )
        }
    }
}

struct JoinGroupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var feedbackCenter: KosFlowFeedbackCenter
    let viewModel: GroupsViewModel
    var initialInviteCode: String = ""

    @State private var inviteCode: String = ""
    @State private var displayName: String = ""
    @State private var isJoining = false
    @State private var showScanner = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var isScanningPhoto = false
    @State private var scanErrorMessage: String?

    private var sanitizedCode: String {
        String(
            inviteCode
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .uppercased()
                .filter { $0.isLetter || $0.isNumber }
                .prefix(6)
        )
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: "Gabung Grup",
            onClose: { dismiss() },
            errorMessage: scanErrorMessage ?? viewModel.errorMessage,
            primaryTitle: "Gabung Grup",
            primaryStyle: .accent,
            isPrimaryLoading: isJoining,
            isPrimaryDisabled: sanitizedCode.count != 6,
            onPrimaryTap: {
                Task {
                    isJoining = true
                    let joined = await viewModel.joinGroup(
                        inviteCode: sanitizedCode,
                        displayName: displayName
                    )
                    isJoining = false
                    if let joined {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        dismiss()
                        feedbackCenter.showSuccess(
                            title: "Berhasil Bergabung",
                            message: "Anda kini tergabung di grup \"\(joined.name)\"."
                        )
                    }
                }
            }
        ) {
            // Reclub-style large 6-char invite code card
            VStack(spacing: 12) {
                Text("Kode Undangan 6 Karakter")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(KosFlowColors.textSecondary)

                TextField("K7M2P9", text: $inviteCode)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .multilineTextAlignment(.center)
                    .font(.system(size: 30, weight: .bold, design: .monospaced))
                    .tracking(8)
                    .foregroundStyle(KosFlowColors.textPrimary)
                    .padding(.vertical, 16)
                    .padding(.horizontal, 12)
                    .background(KosFlowColors.bgInset)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(
                                sanitizedCode.count == 6 ? KosFlowColors.accentPrimary.opacity(0.45) : KosFlowColors.borderSubtle,
                                lineWidth: 1.5
                            )
                    )
                    .onChange(of: inviteCode) { _, newValue in
                        let filtered = String(
                            newValue
                                .uppercased()
                                .filter { $0.isLetter || $0.isNumber }
                                .prefix(6)
                        )
                        if filtered != newValue {
                            inviteCode = filtered
                        }
                    }

                HStack(spacing: 10) {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        scanErrorMessage = nil
                        showScanner = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "qrcode.viewfinder")
                                .font(.system(size: 13.5, weight: .semibold))
                            Text("Scan QR Grup")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .foregroundStyle(KosFlowColors.accentPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(Capsule().fill(KosFlowColors.accentPrimary.opacity(0.10)))
                    }
                    .buttonStyle(.plain)

                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        HStack(spacing: 6) {
                            if isScanningPhoto {
                                ProgressView().scaleEffect(0.8)
                            } else {
                                Image(systemName: "photo.on.rectangle.angled")
                                    .font(.system(size: 13.5, weight: .semibold))
                            }
                            Text("Dari Galeri")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .foregroundStyle(KosFlowColors.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(
                            Capsule()
                                .fill(KosFlowColors.bgInset)
                                .overlay(Capsule().stroke(KosFlowColors.borderSubtle, lineWidth: 1))
                        )
                    }
                    .disabled(isScanningPhoto)
                }

                Text("Minta kode undangan dari admin atau pindai QR undangan grup KosFlow.")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .kosFlowCard(radius: 24, padding: 20)

            VStack(alignment: .leading, spacing: 6) {
                Text("Nama Tampilan Anda")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(KosFlowColors.textSecondary)

                TextField("Nama panggilan di grup (opsional)", text: $displayName)
                    .font(.system(size: 14))
                    .padding(12)
                    .background(KosFlowColors.bgInset)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                    )
            }
            .kosFlowCard(radius: 20, padding: 16)
        }
        .onAppear {
            if !initialInviteCode.isEmpty, inviteCode.isEmpty {
                inviteCode = initialInviteCode
            }
        }
        .fullScreenCover(isPresented: $showScanner) {
            QRCodeScannerView { detectedCode in
                inviteCode = detectedCode
                scanErrorMessage = nil
            }
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task { await detectQRFromGallery(newItem) }
        }
    }

    private func detectQRFromGallery(_ item: PhotosPickerItem) async {
        isScanningPhoto = true
        scanErrorMessage = nil
        defer {
            isScanningPhoto = false
            selectedPhotoItem = nil
        }

        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data)
        else {
            scanErrorMessage = "Gambar tidak dapat dibaca."
            return
        }

        let detected = await Task.detached(priority: .userInitiated) {
            GroupQRHelper.detectInviteCode(in: image)
        }.value

        if let detected {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            inviteCode = detected
        } else {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            scanErrorMessage = "QR ini bukan undangan grup KosFlow."
        }
    }
}
