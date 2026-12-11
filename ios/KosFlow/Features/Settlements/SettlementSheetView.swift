import PhotosUI
import SwiftUI

struct SettlementSheetView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var feedbackCenter: KosFlowFeedbackCenter
    let viewModel: GroupDetailViewModel
    let currentUserId: String?
    var prefilledFromMemberId: String? = nil
    var prefilledToMemberId: String? = nil
    var prefilledAmountIdr: Int64? = nil
    var prefilledCreditorAccountInfo: String? = nil
    var onSubmitted: (() -> Void)? = nil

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
    @State private var copiedCreditorAccount = false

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

    private var isSubmitValid: Bool {
        (Int64(amountText) ?? 0) > 0 &&
        !fromMemberId.isEmpty &&
        !toMemberId.isEmpty &&
        fromMemberId != toMemberId
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: "Pelunasan",
            onClose: { dismiss() },
            errorMessage: localError ?? viewModel.errorMessage,
            primaryTitle: "Ajukan Pelunasan",
            primaryStyle: .dark,
            isPrimaryLoading: isWorking,
            isPrimaryDisabled: !isSubmitValid,
            onPrimaryTap: { Task { await submitSettlement() } }
        ) {
            // 1. Vision OCR Receipt Scanner
            VStack(alignment: .leading, spacing: 12) {
                Text("Scan Bukti Transfer (Vision OCR)")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)

                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Label("Pilih Screenshot Bukti Transfer", systemImage: "doc.text.viewfinder")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(KosFlowColors.accentPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(KosFlowColors.accentPrimary.opacity(0.10))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                if let ocrAmount = ocrExtractedAmountIdr {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Nominal Terdeteksi: \(RupiahFormatter.string(from: ocrAmount))")
                            .font(.system(size: 13, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(KosFlowColors.accentPrimary)
                        if let snippet = ocrRawSnippet {
                            Text(snippet)
                                .font(.system(size: 11))
                                .foregroundStyle(KosFlowColors.textSecondary)
                                .lineLimit(2)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(KosFlowColors.bgInset)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .kosFlowCard(radius: 20, padding: 16)

            // 2. Pending Settlements waiting for confirmation / rejection
            if !displayedPendingSettlements.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text(
                        pendingCandidates.isEmpty
                            ? "Pelunasan Pending di Grup"
                            : "Pelunasan Pending Cocok"
                    )
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)

                    if displayedPendingSettlements.contains(where: { $0.viewerRole == .creditor }) {
                        VStack(alignment: .leading, spacing: 8) {
                            KosFlowWalletChipSelector(
                                title: "Masukkan Dana ke Dompet (Kreditur)",
                                wallets: viewModel.wallets,
                                selectedWalletId: $selectedToWalletId,
                                includeNoneOption: "Tanpa Dompet"
                            )
                        }
                        .kosFlowCard(radius: 20, padding: 16)
                    }

                    ForEach(displayedPendingSettlements) { item in
                        KosFlowRichStatusCard(
                            icon: "checkmark.shield.fill",
                            iconTint: KosFlowColors.semanticWarning,
                            iconBackground: KosFlowColors.semanticWarning.opacity(0.14),
                            title: "\(item.fromDisplayName) ke \(item.toDisplayName)",
                            subtitle: item.viewerRole == .creditor
                                ? "Menunggu konfirmasi Anda"
                                : "Menunggu konfirmasi dari \(item.toDisplayName)",
                            amountText: RupiahFormatter.string(from: item.amountIdr),
                            dateText: "Pending",
                            footerLeftText: viewModel.group.name
                        ) {
                            if item.viewerRole == .creditor {
                                HStack(spacing: 8) {
                                    Button("Tolak") {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        settlementToReject = item
                                    }
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(KosFlowColors.semanticDanger)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(KosFlowColors.semanticDanger.opacity(0.12))
                                    .clipShape(Capsule())
                                    .disabled(isWorking)

                                    Button("Konfirmasi") {
                                        Task {
                                            isWorking = true
                                            let ok = await viewModel.confirmSettlement(
                                                settlementId: item.id,
                                                toWalletId: selectedToWalletId.isEmpty ? nil : selectedToWalletId
                                            )
                                            isWorking = false
                                            if ok {
                                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                                                dismiss()
                                            }
                                        }
                                    }
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Color.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(KosFlowColors.accentPrimary)
                                    .clipShape(Capsule())
                                    .disabled(isWorking)
                                }
                            } else {
                                Text("Menunggu Konfirmasi")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(KosFlowColors.semanticWarning)
                            }
                        }
                    }
                }
            }

            // 3. Hero Amount Input for New Settlement
            KosFlowHeroAmountCard(
                label: "Nominal Pelunasan Baru",
                amountText: $amountText
            )

            // 3b. Rekening Tujuan Pentalang (1-Tap Copy)
            if let creditorAccountText = resolvedCreditorAccountInfo, !creditorAccountText.isEmpty {
                let creditorName = activeMembers.first(where: { $0.memberId == toMemberId })?.displayName ?? "Penerima"
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(KosFlowColors.accentPrimary.opacity(0.12))
                            .frame(width: 34, height: 34)
                        Image(systemName: "building.columns.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(KosFlowColors.accentPrimary)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Rekening Tujuan \(creditorName)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(KosFlowColors.textSecondary)
                        Text(creditorAccountText)
                            .font(.system(size: 14, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(KosFlowColors.textPrimary)
                            .lineLimit(2)
                    }

                    Spacer(minLength: 8)

                    Button {
                        UIPasteboard.general.string = copyableAccountNumber(from: creditorAccountText)
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        copiedCreditorAccount = true
                        Task {
                            try? await Task.sleep(for: .seconds(2))
                            copiedCreditorAccount = false
                        }
                    } label: {
                        Label(copiedCreditorAccount ? "Tersalin" : "Salin", systemImage: copiedCreditorAccount ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(copiedCreditorAccount ? KosFlowColors.semanticSuccess : KosFlowColors.accentPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                Capsule()
                                    .fill((copiedCreditorAccount ? KosFlowColors.semanticSuccess : KosFlowColors.accentPrimary).opacity(0.12))
                            )
                    }
                    .buttonStyle(.plain)
                }
                .kosFlowCard(radius: 20, padding: 16)
            }

            // 4. Member, Wallet & Note Card
            VStack(alignment: .leading, spacing: 14) {
                memberChipSelector(
                    title: "Pembayar (Debitur)",
                    members: activeMembers,
                    selectedId: $fromMemberId
                )

                KosFlowFieldDivider()

                memberChipSelector(
                    title: "Penerima (Kreditur)",
                    members: activeMembers.filter { $0.memberId != fromMemberId },
                    selectedId: $toMemberId
                )

                KosFlowFieldDivider()

                KosFlowWalletChipSelector(
                    title: "Potong Saldo Dompet Pembayar",
                    wallets: viewModel.wallets,
                    selectedWalletId: $selectedFromWalletId,
                    includeNoneOption: "Tidak potong"
                )

                KosFlowFieldDivider()

                VStack(alignment: .leading, spacing: 6) {
                    Text("Catatan")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)

                    TextField("Catatan pelunasan (opsional)", text: $note)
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
        .onAppear {
            if let prefilledFromMemberId, !prefilledFromMemberId.isEmpty {
                fromMemberId = prefilledFromMemberId
            } else if fromMemberId.isEmpty {
                fromMemberId = activeMembers.first(where: { $0.userId == currentUserId })?.memberId
                    ?? activeMembers.first?.memberId
                    ?? ""
            }
            if let prefilledToMemberId, !prefilledToMemberId.isEmpty, prefilledToMemberId != fromMemberId {
                toMemberId = prefilledToMemberId
            } else if toMemberId.isEmpty || toMemberId == fromMemberId {
                toMemberId = activeMembers.first(where: { $0.memberId != fromMemberId })?.memberId ?? ""
            }
            if let prefilledAmountIdr, prefilledAmountIdr > 0, amountText.isEmpty {
                amountText = String(prefilledAmountIdr)
            }
            if selectedToWalletId.isEmpty {
                selectedToWalletId = viewModel.wallets.first(where: { $0.isDefault })?.id ?? ""
            }
        }
        .onChange(of: fromMemberId) { _, newId in
            if toMemberId == newId {
                toMemberId = activeMembers.first(where: { $0.memberId != newId })?.memberId ?? ""
            }
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            BiometricLockManager.shared.suppressNextBackgroundLock()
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

    private func memberChipSelector(
        title: String,
        members: [MemberBalanceDTO],
        selectedId: Binding<String>
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(KosFlowColors.textSecondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(members) { member in
                        let isSelected = selectedId.wrappedValue == member.memberId
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                selectedId.wrappedValue = member.memberId
                            }
                        } label: {
                            HStack(spacing: 6) {
                                KosFlowAvatarBadge(name: member.displayName, size: 22)
                                Text(member.displayName)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(isSelected ? Color.white : KosFlowColors.textPrimary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 12)
                            .frame(height: 38)
                            .background(
                                Capsule()
                                    .fill(isSelected ? KosFlowColors.accentPrimary : KosFlowColors.bgInset)
                                    .overlay(
                                        Capsule()
                                            .stroke(
                                                isSelected ? KosFlowColors.accentPrimary : KosFlowColors.borderSubtle,
                                                lineWidth: 1
                                            )
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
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

            if let uiImage = UIImage(data: data) {
                Task {
                    _ = await ImageUploadService.shared.uploadReceiptImage(uiImage)
                }
            }

            let matches = try await APIClient.shared.matchSettlementCandidates(
                amountIdr: result.extractedAmountIdr
            )
            pendingCandidates = matches.exactMatches + matches.nearMatches
        } catch {
            localError = error.localizedDescription
        }
    }

    private var resolvedCreditorAccountInfo: String? {
        if let memberAccount = activeMembers.first(where: { $0.memberId == toMemberId })?.paymentAccountInfo,
           !memberAccount.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return memberAccount
        }
        if toMemberId == prefilledToMemberId,
           let prefilled = prefilledCreditorAccountInfo,
           !prefilled.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return prefilled
        }
        return nil
    }

    private func copyableAccountNumber(from raw: String) -> String {
        if let range = raw.range(of: #"\d[\d\s-]{4,}\d"#, options: .regularExpression) {
            return raw[range].filter(\.isNumber)
        }
        return raw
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
        if created != nil {
            feedbackCenter.showSuccess(
                title: "Pelunasan Diajukan",
                message: "Pengajuan pelunasan sebesar \(RupiahFormatter.string(from: amountIdr)) menunggu konfirmasi penerima."
            )
            onSubmitted?()
            dismiss()
        }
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
        KosFlowSheetScaffold(
            title: "Tolak Pelunasan",
            onClose: { dismiss() },
            primaryTitle: "Tolak Pelunasan",
            primaryStyle: .danger,
            isPrimaryLoading: isSubmitting,
            isPrimaryDisabled: trimmedReason.count < 3,
            onPrimaryTap: {
                Task {
                    isSubmitting = true
                    let ok = await onSubmit(trimmedReason)
                    isSubmitting = false
                    if ok {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        dismiss()
                    }
                }
            }
        ) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Detail Pelunasan")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(KosFlowColors.textSecondary)

                HStack {
                    Text("Pengirim")
                        .font(.system(size: 14))
                        .foregroundStyle(KosFlowColors.textSecondary)
                    Spacer()
                    Text(fromDisplayName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textPrimary)
                }

                KosFlowFieldDivider()

                HStack {
                    Text("Nominal")
                        .font(.system(size: 14))
                        .foregroundStyle(KosFlowColors.textSecondary)
                    Spacer()
                    Text(RupiahFormatter.string(from: amountIdr))
                        .font(.system(size: 15, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(KosFlowColors.textPrimary)
                }
            }
            .kosFlowCard(radius: 20, padding: 16)

            VStack(alignment: .leading, spacing: 10) {
                Text("Alasan Penolakan")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(KosFlowColors.textSecondary)

                TextField("Minimal 3 karakter (mis. nominal belum masuk)", text: $reason, axis: .vertical)
                    .lineLimit(3...5)
                    .font(.system(size: 14))
                    .padding(12)
                    .background(KosFlowColors.bgInset)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                    )

                Text("Penolakan tidak mengubah saldo dompet maupun utang grup; pengirim dapat mengajukan pelunasan ulang.")
                    .font(.system(size: 12))
                    .foregroundStyle(KosFlowColors.textSecondary)
            }
            .kosFlowCard(radius: 20, padding: 16)
        }
    }
}
