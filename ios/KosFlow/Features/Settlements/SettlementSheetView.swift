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
    @State private var localError: String?
    @State private var isWorking = false

    private var activeMembers: [MemberBalanceDTO] {
        (viewModel.balances?.memberBalances ?? []).filter(\.isActive)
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

                // Pending Settlements waiting for confirmation
                if !pendingCandidates.isEmpty {
                    Section("Pelunasan Pending Cocok (Konfirmasi Kreditur)") {
                        ForEach(pendingCandidates) { item in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text("\(item.fromDisplayName) → \(item.toDisplayName)")
                                        .font(.subheadline.weight(.semibold))
                                    Spacer()
                                    Text(IDRFormatter.format(item.settlement.amountIdr))
                                        .font(.subheadline.bold())
                                }

                                if item.viewerRole == .creditor {
                                    Picker("Masukkan ke Dompet", selection: $selectedToWalletId) {
                                        Text("Tanpa Dompet").tag("")
                                        ForEach(viewModel.wallets) { wallet in
                                            Text(wallet.name).tag(wallet.id)
                                        }
                                    }

                                    Button("Konfirmasi Terima Pelunasan") {
                                        Task {
                                            isWorking = true
                                            let ok = await viewModel.confirmSettlement(
                                                settlementId: item.settlement.id,
                                                toWalletId: selectedToWalletId.isEmpty ? nil : selectedToWalletId
                                            )
                                            isWorking = false
                                            if ok { dismiss() }
                                        }
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(.teal)
                                    .disabled(isWorking)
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
