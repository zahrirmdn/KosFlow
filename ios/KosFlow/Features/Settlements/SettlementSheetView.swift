import PhotosUI
import SwiftUI

struct SettlementSheetView: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: GroupDetailViewModel
    let currentUserId: String?

    @State private var fromMemberId: String = ""
    @State private var toMemberId: String = ""
    @State private var amountText: String = ""
    @State private var selectedFromWalletId: String = ""
    @State private var selectedToWalletId: String = ""
    @State private var note: String = ""
    @State private var ocrExtractedAmountIdr: Int64?
    @State private var ocrRawSnippet: String?
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var pendingCandidates: [MatchCandidateItemDTO] = []
    @State private var settlementToReject: PendingSettlementTarget?
    @State private var localError: String?
    @State private var isWorking = false

    struct PendingSettlementTarget: Identifiable {
        let id: String
        let fromDisplayName: String
        let toDisplayName: String
        let amountIdr: Int64
        let viewerRole: SettlementViewerRole
    }

    private var activeMembers: [MemberBalanceDTO] {
        (viewModel.balances?.memberBalances ?? []).filter(\.isActive)
    }

    private var displayedPendingSettlements: [PendingSettlementTarget] {
        if !pendingCandidates.isEmpty {
            return pendingCandidates.map {
                PendingSettlementTarget(
                    id: $0.settlement.id,
                    fromDisplayName: $0.fromDisplayName,
                    toDisplayName: $0.toDisplayName,
                    amountIdr: $0.settlement.amountIdr,
                    viewerRole: $0.viewerRole
                )
            }
        }
        return viewModel.settlements
            .filter { $0.settlement.status == .pending }
            .map {
                PendingSettlementTarget(
                    id: $0.settlement.id,
                    fromDisplayName: $0.fromDisplayName,
                    toDisplayName: $0.toDisplayName,
                    amountIdr: $0.settlement.amountIdr,
                    viewerRole: $0.viewerRole
                )
            }
    }

    var body: some View {
        NavigationStack {
            Form {
                if let localError {
                    Section {
                        ErrorBannerView(message: localError)
                    }
                }

                // Vision OCR Receipt Scanner
                Section("Scan Bukti Transfer (Vision OCR)") {
                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Label("Pilih Screenshot Bukti Transfer", systemImage: "doc.text.viewfinder")
                    }

                    if let ocrAmount = ocrExtractedAmountIdr {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Nominal Terdeteksi: \(IDRFormatter.format(ocrAmount))")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.teal)
                            if let snippet = ocrRawSnippet {
                                Text(snippet)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                        }
                    }
                }

                // Pending Settlements waiting for confirmation / rejection
                if !displayedPendingSettlements.isEmpty {
                    Section(
                        pendingCandidates.isEmpty
                            ? "Pelunasan Pending di Grup"
                            : "Pelunasan Pending Cocok (Konfirmasi Kreditur)"
                    ) {
                        ForEach(displayedPendingSettlements) { item in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("\(item.fromDisplayName) → \(item.toDisplayName)")
                                        .font(.subheadline.weight(.semibold))
                                    Spacer()
                                    Text(IDRFormatter.format(item.amountIdr))
                                        .font(.subheadline.bold())
                                }

                                if item.viewerRole == .creditor {
                                    Picker("Masukkan ke Dompet", selection: $selectedToWalletId) {
                                        Text("Tanpa Dompet").tag("")
                                        ForEach(viewModel.wallets) { wallet in
                                            Text(wallet.name).tag(wallet.id)
                                        }
                                    }

                                    HStack(spacing: 10) {
                                        Button("Konfirmasi") {
                                            Task {
                                                isWorking = true
                                                let ok = await viewModel.confirmSettlement(
                                                    settlementId: item.id,
                                                    toWalletId: selectedToWalletId.isEmpty ? nil : selectedToWalletId
                                                )
                                                isWorking = false
                                                if ok { dismiss() }
                                            }
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .tint(.teal)
                                        .disabled(isWorking)

                                        Button("Tolak", role: .destructive) {
                                            settlementToReject = item
                                        }
                                        .buttonStyle(.bordered)
                                        .disabled(isWorking)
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

                // Create Pending Settlement
                Section("Ajukan Pelunasan Baru") {
                    Picker("Pembayar (Debitur)", selection: $fromMemberId) {
                        ForEach(activeMembers) { member in
                            Text(member.displayName).tag(member.memberId)
                        }
                    }

                    Picker("Penerima (Kreditur)", selection: $toMemberId) {
                        ForEach(activeMembers.filter { $0.memberId != fromMemberId }) { member in
                            Text(member.displayName).tag(member.memberId)
                        }
                    }

                    TextField("Nominal Pelunasan (Rp)", text: $amountText)
                        .keyboardType(.numberPad)

                    Picker("Potong Saldo Dompet Pembayar", selection: $selectedFromWalletId) {
                        Text("Tidak potong dompet").tag("")
                        ForEach(viewModel.wallets) { wallet in
                            Text(wallet.name).tag(wallet.id)
                        }
                    }

                    TextField("Catatan (opsional)", text: $note)

                    Button("Ajukan Pelunasan") {
                        Task { await submitSettlement() }
                    }
                    .disabled(
                        isWorking ||
                        Int64(amountText) == nil ||
                        fromMemberId.isEmpty ||
                        toMemberId.isEmpty ||
                        fromMemberId == toMemberId
                    )
                }
            }
            .navigationTitle("Pelunasan")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Tutup") { dismiss() }
                }
            }
            .onAppear {
                if fromMemberId.isEmpty {
                    fromMemberId = activeMembers.first(where: { $0.userId == currentUserId })?.memberId
                        ?? activeMembers.first?.memberId
                        ?? ""
                }
                if toMemberId.isEmpty {
                    toMemberId = activeMembers.first(where: { $0.memberId != fromMemberId })?.memberId ?? ""
                }
                if selectedToWalletId.isEmpty {
                    selectedToWalletId = viewModel.wallets.first(where: { $0.isDefault })?.id ?? ""
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task { await processReceiptPhoto(newItem) }
            }
            .sheet(item: $settlementToReject) { item in
                RejectSettlementSheet(
                    fromDisplayName: item.fromDisplayName,
                    amountIdr: item.amountIdr
                ) { reason in
                    let ok = await viewModel.rejectSettlement(
                        settlementId: item.id,
                        reason: reason
                    )
                    if ok {
                        pendingCandidates.removeAll { $0.settlement.id == item.id }
                    }
                    return ok
                }
            }
        }
    }

    private func processReceiptPhoto(_ item: PhotosPickerItem) async {
        localError = nil
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                localError = "Gagal memuat data gambar."
                return
            }
            let result = try await TransferOCRParser.parse(imageData: data)
            ocrExtractedAmountIdr = result.extractedAmountIdr
            ocrRawSnippet = result.rawSnippet
            amountText = String(result.extractedAmountIdr)

            let matches = try await APIClient.shared.matchSettlementCandidates(
                amountIdr: result.extractedAmountIdr
            )
            pendingCandidates = matches.exactMatches + matches.nearMatches
        } catch {
            localError = error.localizedDescription
        }
    }

    private func submitSettlement() async {
        guard let amountIdr = Int64(amountText), amountIdr > 0 else { return }
        localError = nil
        isWorking = true
        let created = await viewModel.createSettlement(
            fromMemberId: fromMemberId,
            toMemberId: toMemberId,
            amountIdr: amountIdr,
            fromWalletId: selectedFromWalletId.isEmpty ? nil : selectedFromWalletId,
            note: note,
            ocrExtractedAmountIdr: ocrExtractedAmountIdr,
            ocrRawSnippet: ocrRawSnippet
        )
        isWorking = false
        if created != nil { dismiss() }
    }
}

struct RejectSettlementSheet: View {
    @Environment(\.dismiss) private var dismiss
    let fromDisplayName: String
    let amountIdr: Int64
    let onSubmit: (String) async -> Bool

    @State private var reason: String = ""
    @State private var isSubmitting = false

    private var trimmedReason: String {
        reason.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Detail Pelunasan") {
                    LabeledContent("Pengirim", value: fromDisplayName)
                    LabeledContent("Nominal", value: IDRFormatter.format(amountIdr))
                }

                Section {
                    TextField("Alasan penolakan (minimal 3 karakter)", text: $reason, axis: .vertical)
                        .lineLimit(3...5)
                } header: {
                    Text("Alasan Penolakan")
                } footer: {
                    Text("Penolakan tidak mengubah saldo dompet maupun utang grup; pengirim dapat mengajukan pelunasan ulang.")
                }
            }
            .navigationTitle("Tolak Pelunasan")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Batal") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Tolak", role: .destructive) {
                        Task {
                            isSubmitting = true
                            let ok = await onSubmit(trimmedReason)
                            isSubmitting = false
                            if ok { dismiss() }
                        }
                    }
                    .disabled(isSubmitting || trimmedReason.count < 3)
                }
            }
        }
    }
}
