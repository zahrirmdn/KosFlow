import PhotosUI
import SwiftUI
import UIKit

struct QuickScanExpenseSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var feedbackCenter: KosFlowFeedbackCenter

    let wallets: [WalletDTO]
    let initialCategories: [CategoryBudgetBreakdownDTO]
    var onSaved: (() -> Void)? = nil

    @State private var loadedCategories: [CategoryBudgetBreakdownDTO] = []
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedImage: UIImage?
    @State private var showCameraPicker = false
    @State private var showGalleryPicker = false
    @State private var showFullImagePreview = false

    @State private var isScanning = false
    @State private var hasScannedPhoto = false
    @State private var scanSummarySubtitle: String = ""
    @State private var selectedDetent: PresentationDetent = .height(430)

    @State private var amountText: String = ""
    @State private var selectedWalletId: String = ""
    @State private var selectedCategoryId: String? = nil
    @State private var selectedCategoryName: String? = nil
    @State private var isSuggestedCategory = false
    @State private var note: String = ""
    @State private var scannedItems: [ScannedReceiptItem] = []
    @State private var isItemsExpanded = false

    @State private var isSaving = false
    @State private var errorMessage: String?

    private struct CategoryPreset: Identifiable {
        let id: String
        let categoryId: String?
        let name: String
        let icon: String
    }

    private var activeWallets: [WalletDTO] {
        wallets.filter { !$0.isArchived }
    }

    private var resolvedCategories: [CategoryBudgetBreakdownDTO] {
        let source = loadedCategories.isEmpty ? initialCategories : loadedCategories
        return source.filter { $0.type != "income" }
    }

    private var availableCategories: [CategoryPreset] {
        let serverExpense = resolvedCategories
        if !serverExpense.isEmpty {
            return serverExpense.map {
                CategoryPreset(
                    id: $0.categoryId,
                    categoryId: $0.categoryId,
                    name: $0.categoryName,
                    icon: $0.icon
                )
            }
        }
        return [
            CategoryPreset(id: "Makan & Minum", categoryId: nil, name: "Makan & Minum", icon: "fork.knife"),
            CategoryPreset(id: "Transportasi", categoryId: nil, name: "Transportasi", icon: "car.fill"),
            CategoryPreset(id: "Belanja", categoryId: nil, name: "Belanja", icon: "bag.fill"),
            CategoryPreset(id: "Utilitas Kos", categoryId: nil, name: "Utilitas Kos", icon: "house.fill"),
            CategoryPreset(id: "Hiburan", categoryId: nil, name: "Hiburan", icon: "gamecontroller.fill"),
            CategoryPreset(id: "Lainnya", categoryId: nil, name: "Lainnya", icon: "ellipsis.circle.fill"),
        ]
    }

    private var parsedAmountIdr: Int64 {
        Int64(amountText.filter(\.isNumber)) ?? 0
    }

    private var isFormValid: Bool {
        parsedAmountIdr > 0 && !selectedWalletId.isEmpty && selectedCategoryName != nil
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: "Scan Pengeluaran",
            onClose: { dismiss() },
            errorMessage: errorMessage,
            primaryTitle: hasScannedPhoto && !isScanning ? "Simpan Pengeluaran" : nil,
            primaryStyle: .dark,
            isPrimaryLoading: isSaving,
            isPrimaryDisabled: !isFormValid,
            onPrimaryTap: { Task { await saveExpense() } }
        ) {
            if isScanning {
                scanningCard
            } else if !hasScannedPhoto {
                sourcePickerCard
            } else {
                if selectedImage != nil {
                    receiptThumbnailStripCard
                }

                KosFlowHeroAmountCard(
                    label: "Nominal Pengeluaran",
                    amountText: $amountText
                )

                walletCategoryNoteCard

                if !scannedItems.isEmpty {
                    collapsibleItemsCard
                }
            }
        }
        .presentationDetents([.height(430), .large], selection: $selectedDetent)
        .onChange(of: hasScannedPhoto) { _, scanned in
            if scanned {
                withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                    selectedDetent = .large
                }
            }
        }
        .onChange(of: isScanning) { _, scanning in
            if scanning {
                withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                    selectedDetent = .large
                }
            }
        }
        .onAppear {
            selectedWalletId = activeWallets.first(where: { $0.isDefault })?.id
                ?? activeWallets.first?.id
                ?? ""
        }
        .task {
            if initialCategories.isEmpty {
                if let summary = try? await APIClient.shared.fetchBudgets() {
                    loadedCategories = summary.categories
                }
            }
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task { await handlePickedPhotoItem(newItem) }
        }
        .photosPicker(isPresented: $showGalleryPicker, selection: $selectedPhotoItem, matching: .images)
        .fullScreenCover(isPresented: $showCameraPicker) {
            ReceiptCameraPicker { capturedImage in
                if let capturedImage {
                    Task { await processCapturedImage(capturedImage) }
                }
            }
            .ignoresSafeArea()
        }
        .fullScreenCover(isPresented: $showFullImagePreview) {
            if let selectedImage {
                ReceiptZoomPreviewModal(image: selectedImage)
            }
        }
    }

    // MARK: - Stage 1: Source Picker

    private var sourcePickerCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(KosFlowColors.accentPrimary.opacity(0.12))
                        .frame(width: 52, height: 52)
                    Image(systemName: "doc.viewfinder")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(KosFlowColors.accentPrimary)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("Scan Struk & Bukti Bayar")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(KosFlowColors.textPrimary)

                    Text("Ambil foto struk atau pilih screenshot pembayaran untuk mengisi detail otomatis.")
                        .font(.system(size: 13))
                        .foregroundStyle(KosFlowColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.bottom, 4)

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                openCameraTapped()
            } label: {
                sourceActionRow(
                    title: "Ambil Foto dengan Kamera",
                    subtitle: "Gunakan kamera bawaan iPhone",
                    systemImage: "camera.fill",
                    iconBackground: LinearGradient(
                        colors: [KosFlowColors.surfaceDarkStart, KosFlowColors.surfaceDarkEnd],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    iconColor: .white
                )
            }
            .buttonStyle(.plain)

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showGalleryPicker = true
            } label: {
                sourceActionRow(
                    title: "Pilih Foto / Screenshot",
                    subtitle: "Struk galeri, QRIS, atau bukti m-banking",
                    systemImage: "photo.on.rectangle",
                    iconBackground: LinearGradient(
                        colors: [KosFlowColors.accentPrimary, KosFlowColors.accentPrimary],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    iconColor: .white
                )
            }
            .buttonStyle(.plain)

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                jumpToManualEntry()
            } label: {
                Text("Atau isi detail secara manual")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(KosFlowColors.accentPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 36)
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
    }

    private func sourceActionRow(
        title: String,
        subtitle: String,
        systemImage: String,
        iconBackground: LinearGradient,
        iconColor: Color
    ) -> some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(iconBackground)
                    .frame(width: 44, height: 44)
                Image(systemName: systemImage)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(iconColor)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15.5, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)
                Text(subtitle)
                    .font(.system(size: 12.5))
                    .foregroundStyle(KosFlowColors.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(KosFlowColors.textTertiary)
        }
        .kosFlowCard(radius: 20, padding: 14)
    }

    // MARK: - Stage 2: Scanning Loading

    private var scanningCard: some View {
        VStack(spacing: 16) {
            if let selectedImage {
                Image(uiImage: selectedImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 84, height: 104)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                    )
            }

            ProgressView()
                .controlSize(.regular)
                .tint(KosFlowColors.accentPrimary)

            VStack(spacing: 4) {
                Text("Membaca Struk...")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(KosFlowColors.textPrimary)
                Text("Mengenali nominal, merchant, dan rincian belanja secara lokal.")
                    .font(.system(size: 13))
                    .foregroundStyle(KosFlowColors.textSecondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .kosFlowCard(radius: 24, padding: 26)
    }

    // MARK: - Stage 3: Scanned Confirmation Cards

    private var receiptThumbnailStripCard: some View {
        HStack(spacing: 12) {
            if let selectedImage {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showFullImagePreview = true
                } label: {
                    Image(uiImage: selectedImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 52, height: 66)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Lihat foto struk penuh")
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(KosFlowColors.semanticSuccess)
                    Text(note.isEmpty ? "Struk Terbaca" : note)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textPrimary)
                        .lineLimit(1)
                }

                Text(scanSummarySubtitle)
                    .font(.system(size: 12.5))
                    .foregroundStyle(KosFlowColors.textSecondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 6)

            Menu {
                Button {
                    openCameraTapped()
                } label: {
                    Label("Ambil Ulang (Kamera)", systemImage: "camera")
                }

                Button {
                    showGalleryPicker = true
                } label: {
                    Label("Pilih Foto dari Galeri", systemImage: "photo.on.rectangle")
                }
            } label: {
                Text("Ganti")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(KosFlowColors.accentPrimary)
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(Capsule().fill(KosFlowColors.accentPrimary.opacity(0.12)))
            }
        }
        .kosFlowCard(radius: 20, padding: 14)
    }

    private var walletCategoryNoteCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            if activeWallets.isEmpty {
                Text("Belum ada dompet aktif. Tambahkan dompet terlebih dahulu.")
                    .font(.system(size: 13))
                    .foregroundStyle(KosFlowColors.semanticDanger)
            } else {
                KosFlowWalletChipSelector(
                    title: "Dompet Pembayar",
                    wallets: activeWallets,
                    selectedWalletId: $selectedWalletId,
                    showBalance: true
                )
            }

            KosFlowFieldDivider()

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Kategori")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)

                    Spacer()

                    if isSuggestedCategory {
                        Text("Saran Otomatis")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(KosFlowColors.accentPrimary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(KosFlowColors.accentPrimary.opacity(0.12)))
                    }
                }

                LazyVGrid(
                    columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())],
                    spacing: 10
                ) {
                    ForEach(availableCategories) { category in
                        let isSelected = selectedCategoryName == category.name
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                selectedCategoryId = category.categoryId
                                selectedCategoryName = category.name
                                isSuggestedCategory = false
                            }
                        } label: {
                            VStack(spacing: 6) {
                                ZStack {
                                    Circle()
                                        .fill(isSelected ? KosFlowColors.accentPrimary : KosFlowColors.bgInset)
                                        .frame(width: 38, height: 38)
                                    Image(systemName: category.icon)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(isSelected ? Color.white : KosFlowColors.textPrimary)
                                }
                                Text(category.name)
                                    .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                                    .foregroundStyle(isSelected ? KosFlowColors.accentPrimary : KosFlowColors.textSecondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(isSelected ? KosFlowColors.accentPrimary.opacity(0.08) : Color.clear)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .stroke(
                                                isSelected ? KosFlowColors.accentPrimary.opacity(0.35) : KosFlowColors.borderSubtle,
                                                lineWidth: 1
                                            )
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            KosFlowFieldDivider()

            VStack(alignment: .leading, spacing: 6) {
                Text("Catatan / Merchant")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(KosFlowColors.textSecondary)

                TextField("Nama toko / keterangan (opsional)", text: $note)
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

    private var collapsibleItemsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                    isItemsExpanded.toggle()
                }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Rincian Barang (\(scannedItems.count))")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(KosFlowColors.textPrimary)
                        Text(isItemsExpanded ? "Ketuk untuk sembunyikan" : "Ikut tersimpan ke detail transaksi")
                            .font(.system(size: 11.5))
                            .foregroundStyle(KosFlowColors.textSecondary)
                    }

                    Spacer()

                    Image(systemName: isItemsExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textSecondary)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(KosFlowColors.bgInset))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isItemsExpanded {
                KosFlowFieldDivider()

                VStack(spacing: 10) {
                    ForEach(scannedItems) { item in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(item.quantity)x")
                                .font(.system(size: 12, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(KosFlowColors.textSecondary)
                                .frame(width: 26, alignment: .leading)

                            Text(item.name)
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundStyle(KosFlowColors.textPrimary)
                                .lineLimit(2)

                            Spacer(minLength: 8)

                            Text(RupiahFormatter.string(from: item.subtotalIdr))
                                .font(.system(size: 13.5, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(KosFlowColors.textPrimary)
                        }
                    }
                }
            }
        }
        .kosFlowCard(radius: 20, padding: 16)
    }

    // MARK: - OCR Processing & Save

    private func jumpToManualEntry() {
        errorMessage = nil
        selectedImage = nil
        scannedItems = []
        scanSummarySubtitle = "Lengkapi detail pengeluaran secara manual"
        if selectedCategoryName == nil {
            applySuggestedCategory(.other)
        }
        hasScannedPhoto = true
        isScanning = false
    }

    private func openCameraTapped() {
        errorMessage = nil
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            errorMessage = "Kamera tidak tersedia di perangkat/Simulator ini. Gunakan Pilih Galeri untuk memindai foto struk."
            return
        }
        showCameraPicker = true
    }

    private func handlePickedPhotoItem(_ item: PhotosPickerItem) async {
        errorMessage = nil
        isScanning = true
        guard let data = try? await item.loadTransferable(type: Data.self),
              let uiImage = UIImage(data: data)
        else {
            isScanning = false
            selectedPhotoItem = nil
            errorMessage = "Gambar struk tidak dapat dimuat."
            return
        }
        selectedPhotoItem = nil
        await runOCR(image: uiImage, data: data)
    }

    private func processCapturedImage(_ image: UIImage) async {
        errorMessage = nil
        isScanning = true
        guard let data = image.jpegData(compressionQuality: 0.92) else {
            isScanning = false
            errorMessage = "Foto kamera tidak dapat diproses."
            return
        }
        await runOCR(image: image, data: data)
    }

    private func runOCR(image: UIImage, data: Data) async {
        selectedImage = image
        do {
            let result = try await ReceiptItemScanner.scanPersonalExpense(imageData: data)
            hasScannedPhoto = true
            scannedItems = result.items
            isItemsExpanded = !result.items.isEmpty && result.items.count <= 4

            if result.detectedTotalIdr > 0 {
                amountText = String(result.detectedTotalIdr)
            } else {
                amountText = ""
            }

            if let merchant = result.merchantName, !merchant.isEmpty {
                note = merchant
            }

            applySuggestedCategory(result.suggestedCategory)

            if !result.items.isEmpty {
                scanSummarySubtitle = "\(result.items.count) item terdeteksi • bisa diedit manual"
            } else if result.detectedTotalIdr > 0 {
                scanSummarySubtitle = "Nominal terbaca dari bukti bayar"
            } else {
                scanSummarySubtitle = "Lengkapi nominal transaksi secara manual"
                errorMessage = "Nominal belum terdeteksi otomatis. Silakan ketik nominalnya secara manual."
            }

            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            hasScannedPhoto = true
            scannedItems = []
            scanSummarySubtitle = "Isi detail transaksi secara manual"
            applySuggestedCategory(.other)
            errorMessage = error.localizedDescription
        }
        isScanning = false
    }

    private func applySuggestedCategory(_ suggestion: ExpenseCategorySuggestion) {
        if let matchedServer = ReceiptItemScanner.matchCategory(suggestion: suggestion, in: resolvedCategories) {
            selectedCategoryId = matchedServer.categoryId
            selectedCategoryName = matchedServer.categoryName
            isSuggestedCategory = suggestion != .other
            return
        }

        let targetName: String
        switch suggestion {
        case .foodAndDrink: targetName = "Makan"
        case .transport: targetName = "Transport"
        case .shopping: targetName = "Belanja"
        case .bills: targetName = "Utilitas"
        case .other: targetName = ""
        }

        if !targetName.isEmpty,
           let matchedPreset = availableCategories.first(where: { $0.name.lowercased().contains(targetName.lowercased()) }) {
            selectedCategoryId = matchedPreset.categoryId
            selectedCategoryName = matchedPreset.name
            isSuggestedCategory = true
        } else if let first = availableCategories.first {
            selectedCategoryId = first.categoryId
            selectedCategoryName = first.name
            isSuggestedCategory = false
        }
    }

    private func saveExpense() async {
        guard parsedAmountIdr > 0, !selectedWalletId.isEmpty else { return }
        errorMessage = nil
        isSaving = true
        defer { isSaving = false }

        var uploadedReceiptUrl: String?
        if let selectedImage {
            if case .uploaded(_, let publicUrl) = await ImageUploadService.shared.uploadReceiptImage(selectedImage) {
                uploadedReceiptUrl = publicUrl
            }
        }

        let mappedItems: [TransactionItemInputRequest]? = scannedItems.isEmpty
            ? nil
            : scannedItems.map {
                TransactionItemInputRequest(
                    name: $0.name,
                    quantity: $0.quantity,
                    unitPriceIdr: $0.unitPriceIdr,
                    subtotalIdr: $0.subtotalIdr,
                    assignedMemberId: nil
                )
            }

        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let payload = CreateTransactionRequest(
            type: .expense,
            walletId: selectedWalletId,
            useDefaultWallet: false,
            toWalletId: nil,
            categoryId: selectedCategoryId,
            groupId: nil,
            totalAmountIdr: parsedAmountIdr,
            note: trimmedNote.isEmpty ? nil : trimmedNote,
            receiptUrl: uploadedReceiptUrl,
            source: .app,
            idempotencyKey: UUID().uuidString,
            occurredAt: nil,
            splitMethod: nil,
            participantMemberIds: nil,
            exactAllocations: nil,
            items: mappedItems
        )

        do {
            _ = try await APIClient.shared.createTransaction(payload)
            let walletName = activeWallets.first(where: { $0.id == selectedWalletId })?.name ?? "dompet terpilih"
            NotificationCenter.default.post(name: .kosFlowTransactionsDidChange, object: nil)
            onSaved?()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
            feedbackCenter.showSuccess(
                title: "Pengeluaran Tercatat",
                message: "\(RupiahFormatter.string(from: parsedAmountIdr)) berhasil dicatat ke \(walletName)."
            )
        } catch {
            errorMessage = error.localizedDescription
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }
}

// MARK: - Camera & Preview Helpers

private struct ReceiptCameraPicker: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let onPicked: (UIImage?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.allowsEditing = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        private let parent: ReceiptCameraPicker

        init(parent: ReceiptCameraPicker) {
            self.parent = parent
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            let image = (info[.originalImage] ?? info[.editedImage]) as? UIImage
            parent.onPicked(image)
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onPicked(nil)
            parent.dismiss()
        }
    }
}

private struct ReceiptZoomPreviewModal: View {
    @Environment(\.dismiss) private var dismiss
    let image: UIImage

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.ignoresSafeArea()

            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(16)

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(width: 38, height: 38)
                    .background(Color.white.opacity(0.18))
                    .clipShape(Circle())
            }
            .padding(.top, 18)
            .padding(.leading, 20)
        }
    }
}
