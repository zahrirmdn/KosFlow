import SwiftUI

struct GroupDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let group: GroupDTO
    let session: SessionViewModel
    let onGroupLeft: () -> Void

    @State private var viewModel: GroupDetailViewModel
    @State private var showSplitSheet = false
    @State private var showSettlementSheet = false
    @State private var showGuestSheet = false
    @State private var settlementToReject: GroupSettlementItemDTO?
    @State private var paymentAccountInfo: String = "BCA 1234567890 a.n. Bendahara Kos"
    @State private var copiedInvite = false

    init(group: GroupDTO, session: SessionViewModel, onGroupLeft: @escaping () -> Void) {
        self.group = group
        self.session = session
        self.onGroupLeft = onGroupLeft
        self._viewModel = State(initialValue: GroupDetailViewModel(group: group))
    }

    var body: some View {
        List {
            if let errorMessage = viewModel.errorMessage {
                Section {
                    ErrorBannerView(message: errorMessage)
                }
            }

            if let successMessage = viewModel.successMessage {
                Section {
                    Label(successMessage, systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.footnote)
                }
            }

            // Invite Code & Quick Actions
            Section("Info Grup & Aksi") {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Kode Undangan")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(group.inviteCode)
                            .font(.title3.monospaced().bold())
                    }
                    Spacer()
                    Button {
                        UIPasteboard.general.string = group.inviteCode
                        copiedInvite = true
                    } label: {
                        Label(copiedInvite ? "Tersalin" : "Salin", systemImage: "doc.on.doc")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .tint(.teal)
                }

                Button {
                    showSplitSheet = true
                } label: {
                    Label("Catat Pengeluaran Patungan", systemImage: "plus.circle.fill")
                }
                .disabled(viewModel.wallets.isEmpty)

                Button {
                    showSettlementSheet = true
                } label: {
                    Label("Pelunasan & Verifikasi Transfer", systemImage: "checkmark.shield.fill")
                }

                Button {
                    showGuestSheet = true
                } label: {
                    Label("Tambah Guest Member", systemImage: "person.badge.plus")
                }
            }

            // Pending Settlements (Konfirmasi / Tolak oleh Kreditur)
            let pendingSettlements = viewModel.settlements.filter { $0.settlement.status == .pending }
            if !pendingSettlements.isEmpty {
                Section("Pelunasan Menunggu Konfirmasi") {
                    ForEach(pendingSettlements) { item in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("\(item.fromDisplayName) → \(item.toDisplayName)")
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                Text(IDRFormatter.format(item.settlement.amountIdr))
                                    .font(.subheadline.bold())
                            }

                            if let note = item.settlement.note, !note.isEmpty {
                                Text(note)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            if item.viewerRole == .creditor {
                                HStack(spacing: 10) {
                                    Button("Konfirmasi") {
                                        let defaultWalletId = viewModel.wallets.first(where: { $0.isDefault })?.id
                                        Task {
                                            _ = await viewModel.confirmSettlement(
                                                settlementId: item.settlement.id,
                                                toWalletId: defaultWalletId
                                            )
                                        }
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(.teal)

                                    Button("Tolak", role: .destructive) {
                                        settlementToReject = item
                                    }
                                    .buttonStyle(.bordered)
                                }
                            } else {
                                Text("Menunggu konfirmasi dari \(item.toDisplayName)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }

            // Recent Processed Settlements
            let processedSettlements = viewModel.settlements.filter { $0.settlement.status != .pending }
            if !processedSettlements.isEmpty {
                Section("Riwayat Pelunasan Terbaru") {
                    ForEach(processedSettlements.prefix(5)) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("\(item.fromDisplayName) → \(item.toDisplayName)")
                                    .font(.subheadline.weight(.medium))
                                Spacer()
                                Text(IDRFormatter.format(item.settlement.amountIdr))
                                    .font(.subheadline.weight(.semibold))
                            }
                            HStack(spacing: 6) {
                                Text(item.settlement.status == .confirmed ? "Terkonfirmasi" : "Ditolak")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(
                                        (item.settlement.status == .confirmed ? Color.green : Color.red)
                                            .opacity(0.15)
                                    )
                                    .foregroundStyle(
                                        item.settlement.status == .confirmed ? .green : .red
                                    )
                                    .clipShape(Capsule())
                                if let reason = item.settlement.rejectionReason,
                                   item.settlement.status == .rejected {
                                    Text("Alasan: \(reason)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }

            // Debt Simplification
            Section("Ringkasan Transfer (Debt Simplification)") {
                let debts = viewModel.balances?.simplifiedDebts ?? []
                if debts.isEmpty {
                    Text("Semua anggota sudah lunas.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(debts) { debt in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(debt.fromDisplayName) → \(debt.toDisplayName)")
                                    .font(.subheadline.weight(.medium))
                                Text("Saran transfer paling ringkas")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(IDRFormatter.format(debt.amountIdr))
                                .font(.subheadline.bold())
                                .foregroundStyle(.orange)
                        }
                    }
                }
            }

            // WhatsApp Share Sheet
            Section("Bagikan Tagihan ke WhatsApp") {
                TextField("Nomor Rekening / E-Wallet Anda", text: $paymentAccountInfo)
                    .font(.subheadline)

                ShareLink(
                    item: viewModel.buildShareSummaryText(paymentAccountInfo: paymentAccountInfo),
                    subject: Text("Tagihan Patungan \(group.name)")
                ) {
                    Label("Kirim Ringkasan Tagihan (WhatsApp / Share)", systemImage: "square.and.arrow.up")
                        .fontWeight(.semibold)
                        .foregroundStyle(.teal)
                }
            }

            // Member Balances
            Section("Saldo Anggota") {
                let members = viewModel.balances?.memberBalances.filter(\.isActive) ?? []
                ForEach(members) { member in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(member.displayName)
                                    .font(.subheadline.weight(.medium))
                                if member.isGuest {
                                    Text("Guest")
                                        .font(.caption2)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.secondary.opacity(0.18))
                                        .clipShape(Capsule())
                                }
                            }
                            Text(balanceLabel(member.netBalanceIdr))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(IDRFormatter.format(member.netBalanceIdr))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(balanceColor(member.netBalanceIdr))
                    }
                }
            }

            // Soft-leave
            Section {
                Button(role: .destructive) {
                    Task {
                        let left = await viewModel.leaveGroup()
                        if left {
                            onGroupLeft()
                            dismiss()
                        }
                    }
                } label: {
                    Label("Keluar dari Grup (Soft-Leave)", systemImage: "rectangle.portrait.and.arrow.right")
                }
            } footer: {
                Text("Anda hanya bisa keluar dari grup jika saldo bersih Anda tepat Rp0.")
            }
        }
        .navigationTitle(group.name)
        .refreshable {
            await viewModel.load()
        }
        .task {
            await viewModel.load()
        }
        .sheet(isPresented: $showSplitSheet) {
            GroupSplitExpenseSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $showSettlementSheet) {
            SettlementSheetView(viewModel: viewModel, currentUserId: session.userId)
        }
        .sheet(isPresented: $showGuestSheet) {
            AddGuestMemberSheet(viewModel: viewModel)
        }
        .sheet(item: $settlementToReject) { item in
            RejectSettlementSheet(
                fromDisplayName: item.fromDisplayName,
                amountIdr: item.settlement.amountIdr
            ) { reason in
                await viewModel.rejectSettlement(
                    settlementId: item.settlement.id,
                    reason: reason
                )
            }
        }
    }

    private func balanceLabel(_ amount: Int64) -> String {
        if amount > 0 { return "Piutang (harus menerima)" }
        if amount < 0 { return "Utang (harus membayar)" }
        return "Lunas"
    }

    private func balanceColor(_ amount: Int64) -> Color {
        if amount > 0 { return .green }
        if amount < 0 { return .red }
        return .secondary
    }
}

struct GroupSplitExpenseSheet: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: GroupDetailViewModel

    @State private var selectedWalletId: String = ""
    @State private var totalAmountText: String = ""
    @State private var note: String = ""
    @State private var splitMethod: SplitMethod = .equal
    @State private var selectedMemberIds: Set<String> = []
    @State private var exactAmountTexts: [String: String] = [:]
    @State private var isSaving = false

    private var activeMembers: [MemberBalanceDTO] {
        (viewModel.balances?.memberBalances ?? []).filter(\.isActive)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Detail Pembayaran") {
                    Picker("Dompet Pentalang", selection: $selectedWalletId) {
                        ForEach(viewModel.wallets) { wallet in
                            Text("\(wallet.name) (\(IDRFormatter.format(wallet.balanceIdr)))")
                                .tag(wallet.id)
                        }
                    }

                    TextField("Total Tagihan (Rp)", text: $totalAmountText)
                        .keyboardType(.numberPad)

                    TextField("Keterangan (mis. Listrik / Galon)", text: $note)
                }

                Section("Metode Pembagian") {
                    Picker("Metode", selection: $splitMethod) {
                        ForEach(SplitMethod.allCases) { method in
                            Text(method.displayName).tag(method)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Peserta Patungan") {
                    if splitMethod == .equal {
                        ForEach(activeMembers) { member in
                            Button {
                                toggleMember(member.memberId)
                            } label: {
                                HStack {
                                    Image(
                                        systemName: selectedMemberIds.contains(member.memberId)
                                            ? "checkmark.circle.fill"
                                            : "circle"
                                    )
                                    .foregroundStyle(.teal)
                                    Text(member.displayName)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                }
                            }
                        }
                    } else {
                        ForEach(activeMembers) { member in
                            HStack {
                                Text(member.displayName)
                                Spacer()
                                TextField(
                                    "Rp",
                                    text: Binding(
                                        get: { exactAmountTexts[member.memberId] ?? "" },
                                        set: { exactAmountTexts[member.memberId] = $0 }
                                    )
                                )
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 120)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Patungan Baru")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Batal") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Simpan") {
                        Task { await save() }
                    }
                    .disabled(isSaving || Int64(totalAmountText) == nil || selectedWalletId.isEmpty)
                }
            }
            .onAppear {
                if selectedWalletId.isEmpty {
                    selectedWalletId = viewModel.wallets.first(where: { $0.isDefault })?.id
                        ?? viewModel.wallets.first?.id
                        ?? ""
                }
                if selectedMemberIds.isEmpty {
                    selectedMemberIds = Set(activeMembers.map(\.memberId))
                }
            }
        }
    }

    private func toggleMember(_ memberId: String) {
        if selectedMemberIds.contains(memberId) {
            selectedMemberIds.remove(memberId)
        } else {
            selectedMemberIds.insert(memberId)
        }
    }

    private func save() async {
        guard let totalAmountIdr = Int64(totalAmountText), totalAmountIdr > 0 else { return }

        let allocations: [ExactAllocationRequest] = activeMembers.compactMap { member in
            guard let text = exactAmountTexts[member.memberId],
                  let value = Int64(text),
                  value > 0
            else { return nil }
            return ExactAllocationRequest(memberId: member.memberId, amountIdr: value)
        }

        isSaving = true
        let ok = await viewModel.createGroupSplitExpense(
            walletId: selectedWalletId,
            totalAmountIdr: totalAmountIdr,
            note: note,
            splitMethod: splitMethod,
            participantMemberIds: Array(selectedMemberIds),
            exactAllocations: allocations
        )
        isSaving = false
        if ok { dismiss() }
    }
}

struct AddGuestMemberSheet: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: GroupDetailViewModel
    @State private var displayName = ""
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            Form {
                TextField("Nama Guest Member (mis. Budi Kamar 4)", text: $displayName)
            }
            .navigationTitle("Tambah Guest")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Batal") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Tambah") {
                        Task {
                            isSaving = true
                            let ok = await viewModel.addGuestMember(
                                displayName: displayName.trimmingCharacters(in: .whitespacesAndNewlines)
                            )
                            isSaving = false
                            if ok { dismiss() }
                        }
                    }
                    .disabled(isSaving || displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
