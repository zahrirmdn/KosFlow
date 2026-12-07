import SwiftUI

struct GroupsView: View {
    let session: SessionViewModel
    @State private var viewModel = GroupsViewModel()
    @State private var showCreateSheet = false
    @State private var showJoinSheet = false

    var body: some View {
        NavigationStack {
            List {
                if let errorMessage = viewModel.errorMessage {
                    Section {
                        ErrorBannerView(message: errorMessage)
                    }
                }

                if viewModel.groups.isEmpty && !viewModel.isLoading {
                    ContentUnavailableView(
                        "Belum Ada Grup Kos",
                        systemImage: "person.3",
                        description: Text("Buat grup kos baru atau gabung dengan kode undangan 6 karakter.")
                    )
                } else {
                    ForEach(viewModel.groups) { group in
                        NavigationLink {
                            GroupDetailView(
                                group: group,
                                session: session,
                                onGroupLeft: {
                                    Task { await viewModel.loadGroups() }
                                }
                            )
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(group.name)
                                        .font(.headline)
                                    Spacer()
                                    Text(group.inviteCode)
                                        .font(.caption.monospaced().weight(.semibold))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Color.teal.opacity(0.15))
                                        .foregroundStyle(.teal)
                                        .clipShape(Capsule())
                                }
                                if let desc = group.description, !desc.isEmpty {
                                    Text(desc)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
            .navigationTitle("Grup Kos")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showJoinSheet = true
                    } label: {
                        Label("Gabung", systemImage: "person.badge.plus")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showCreateSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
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
}

struct CreateGroupSheet: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: GroupsViewModel

    @State private var name: String = ""
    @State private var description: String = ""
    @State private var displayName: String = ""
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            Form {
                TextField("Nama Grup (mis. Kos Melati Lt. 2)", text: $name)
                TextField("Deskripsi (opsional)", text: $description)
                TextField("Nama Tampilan Anda (opsional)", text: $displayName)
            }
            .navigationTitle("Buat Grup Kos")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Batal") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Buat") {
                        Task {
                            isSaving = true
                            let created = await viewModel.createGroup(
                                name: name,
                                description: description,
                                displayName: displayName
                            )
                            isSaving = false
                            if created != nil { dismiss() }
                        }
                    }
                    .disabled(isSaving || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct JoinGroupSheet: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: GroupsViewModel

    @State private var inviteCode: String = ""
    @State private var displayName: String = ""
    @State private var isJoining = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Kode Undangan") {
                    TextField("6 Karakter (mis. K7M2P9)", text: $inviteCode)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(.title3.monospaced())
                    TextField("Nama Tampilan Anda (opsional)", text: $displayName)
                }
            }
            .navigationTitle("Gabung Grup")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Batal") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Gabung") {
                        Task {
                            isJoining = true
                            let joined = await viewModel.joinGroup(
                                inviteCode: inviteCode,
                                displayName: displayName
                            )
                            isJoining = false
                            if joined != nil { dismiss() }
                        }
                    }
                    .disabled(
                        isJoining ||
                        inviteCode.trimmingCharacters(in: .whitespacesAndNewlines).count != 6
                    )
                }
            }
        }
    }
}
