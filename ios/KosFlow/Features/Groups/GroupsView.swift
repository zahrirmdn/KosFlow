import SwiftUI

struct GroupsView: View {
    let session: SessionViewModel
    @State private var viewModel = GroupsViewModel()
    @State private var showCreateSheet = false
    @State private var showJoinSheet = false
    @State private var copiedGroupId: String?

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
            .sheet(isPresented: $showCreateSheet) {
                CreateGroupSheet(viewModel: viewModel)
            }
            .sheet(isPresented: $showJoinSheet) {
                JoinGroupSheet(viewModel: viewModel)
            }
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
    let viewModel: GroupsViewModel

    @State private var name: String = ""
    @State private var description: String = ""
    @State private var displayName: String = ""
    @State private var isSaving = false

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: "Buat Grup Kos",
            onClose: { dismiss() },
            errorMessage: viewModel.errorMessage,
            primaryTitle: "Buat Grup",
            primaryStyle: .dark,
            isPrimaryLoading: isSaving,
            isPrimaryDisabled: trimmedName.isEmpty,
            onPrimaryTap: {
                Task {
                    isSaving = true
                    let created = await viewModel.createGroup(
                        name: trimmedName,
                        description: description,
                        displayName: displayName
                    )
                    isSaving = false
                    if created != nil {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        dismiss()
                    }
                }
            }
        ) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Nama Grup")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)

                    TextField("Mis. Kos Melati Lt. 2", text: $name)
                        .font(.system(size: 15, weight: .medium))
                        .padding(12)
                        .background(KosFlowColors.bgInset)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                        )
                }

                KosFlowFieldDivider()

                VStack(alignment: .leading, spacing: 6) {
                    Text("Deskripsi")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)

                    TextField("Deskripsi grup (opsional)", text: $description)
                        .font(.system(size: 14))
                        .padding(12)
                        .background(KosFlowColors.bgInset)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                        )
                }

                KosFlowFieldDivider()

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
            }
            .kosFlowCard(radius: 20, padding: 16)
        }
    }
}

struct JoinGroupSheet: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: GroupsViewModel

    @State private var inviteCode: String = ""
    @State private var displayName: String = ""
    @State private var isJoining = false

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
            errorMessage: viewModel.errorMessage,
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
                    if joined != nil {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        dismiss()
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

                Text("Minta kode undangan dari admin atau teman satu kos Anda.")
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
    }
}
