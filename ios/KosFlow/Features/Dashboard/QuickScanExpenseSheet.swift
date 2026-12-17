@preconcurrency import AVFoundation
import PhotosUI
import SwiftUI
import UIKit

struct QuickScanExpenseSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var feedbackCenter: KosFlowFeedbackCenter

    let wallets: [WalletDTO]
    let initialCategories: [CategoryBudgetBreakdownDTO]
    var onSaved: (() -> Void)? = nil

    enum ScanStage {
        case camera
        case review
    }

    enum CameraState: Equatable {
        case checking
        case ready
        case unavailable
        case denied
    }

    @State private var stage: ScanStage = .camera
    @State private var cameraState: CameraState = .checking
    @State private var isFlashOn = false
    @State private var hasFlashHardware = false
    @State private var captureTrigger = 0
    @State private var isCapturingPhoto = false
    @State private var isShutterPressed = false

    @State private var loadedWallets: [WalletDTO] = []
    @State private var loadedCategories: [CategoryBudgetBreakdownDTO] = []
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedImage: UIImage?
    @State private var showFullImagePreview = false

    @State private var isScanning = false
    @State private var scanSummarySubtitle: String = ""

    @State private var amountText: String = ""
    @State private var selectedWalletId: String = ""
    @State private var selectedCategoryId: String? = nil
    @State private var selectedCategoryName: String? = nil
    @State private var isSuggestedCategory = false
    @State private var note: String = ""
    @State private var occurredAt: Date = Date()
    @State private var detectedReceiptDate: Date? = nil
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
        let source = loadedWallets.isEmpty ? wallets : loadedWallets
        return source.filter { !$0.isArchived }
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
        Group {
            if stage == .camera {
                cameraStageView
                    .environment(\.colorScheme, .dark)
            } else {
                reviewStageView
            }
        }
        .onAppear {
            if selectedWalletId.isEmpty {
                selectedWalletId = activeWallets.first(where: { $0.isDefault })?.id
                    ?? activeWallets.first?.id
                    ?? ""
            }
        }
        .task {
            await resolveCameraAvailability()
            if wallets.isEmpty {
                if let fetchedWallets = try? await APIClient.shared.fetchWallets() {
                    loadedWallets = fetchedWallets
                    if selectedWalletId.isEmpty {
                        selectedWalletId = activeWallets.first(where: { $0.isDefault })?.id
                            ?? activeWallets.first?.id
                            ?? ""
                    }
                }
            }
            if initialCategories.isEmpty {
                if let summary = try? await APIClient.shared.fetchBudgets() {
                    loadedCategories = summary.categories
                }
            }
        }
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            BiometricLockManager.shared.suppressNextBackgroundLock()
            Task { await handlePickedPhotoItem(newItem) }
        }
        .fullScreenCover(isPresented: $showFullImagePreview) {
            if let selectedImage {
                ReceiptZoomPreviewModal(image: selectedImage)
            }
        }
    }

    // MARK: - Stage 1: Live Camera Viewfinder

    private var cameraStageView: some View {
        ZStack(alignment: .top) {
            cameraBackgroundStage

            VStack(spacing: 0) {
                cameraTopBar
                    .padding(.horizontal, 20)
                    .padding(.top, 12)

                Spacer()

                if cameraState == .checking {
                    ProgressView()
                        .tint(.white)
                        .scaleEffect(1.1)
                } else if cameraState != .ready {
                    cameraFallbackOverlay
                }

                Spacer()

                if cameraState == .ready {
                    Text("Arahkan ke struk belanja atau pilih dari Galeri")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.92))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 16)
                }

                cameraBottomControlBar
                    .padding(.horizontal, 28)
                    .padding(.bottom, 22)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var cameraBackgroundStage: some View {
        if cameraState == .ready {
            ZStack {
                ReceiptCameraPreviewView(
                    isFlashOn: $isFlashOn,
                    hasFlashHardware: $hasFlashHardware,
                    captureTrigger: captureTrigger,
                    isActive: stage == .camera,
                    onCameraUnavailable: {
                        cameraState = .unavailable
                    },
                    onPhotoCaptured: { result in
                        isCapturingPhoto = false
                        switch result {
                        case .success(let image):
                            Task { await processCapturedImage(image) }
                        case .failure:
                            errorMessage = "Gagal mengambil foto struk. Coba ulangi atau pilih dari Galeri."
                            UINotificationFeedbackGenerator().notificationOccurred(.error)
                        }
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea()

                VStack(spacing: 0) {
                    LinearGradient(
                        colors: [Color.black.opacity(0.45), Color.clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 150)

                    Spacer()

                    LinearGradient(
                        colors: [Color.clear, Color.black.opacity(0.60)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 220)
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
            }
        } else {
            Color(hex: 0x111318)
                .ignoresSafeArea()
        }
    }

    private var cameraTopBar: some View {
        HStack {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                isFlashOn = false
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(width: 40, height: 40)
                    .background(.ultraThinMaterial)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.16), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Tutup kamera")

            Spacer()

            Text("Scan Struk")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1))

            Spacer()

            if cameraState == .ready && hasFlashHardware {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    isFlashOn.toggle()
                } label: {
                    Image(systemName: isFlashOn ? "bolt.fill" : "bolt.slash.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isFlashOn ? KosFlowColors.semanticWarning : Color.white)
                        .frame(width: 40, height: 40)
                        .background(.ultraThinMaterial)
                        .clipShape(Circle())
                        .overlay(
                            Circle().stroke(
                                isFlashOn ? KosFlowColors.semanticWarning.opacity(0.55) : Color.white.opacity(0.16),
                                lineWidth: 1
                            )
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isFlashOn ? "Matikan flash" : "Nyalakan flash")
            } else {
                Color.clear
                    .frame(width: 40, height: 40)
            }
        }
    }

    private var cameraFallbackOverlay: some View {
        VStack(spacing: 20) {
            ZStack {
                ReceiptCornerBrackets(size: CGSize(width: 240, height: 290), cornerLength: 24, cornerRadius: 20)

                VStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(Color.white.opacity(0.08))
                            .frame(width: 58, height: 58)
                        Image(systemName: cameraState == .denied ? "camera.badge.ellipsis" : "photo.on.rectangle.angled")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(Color.white)
                    }

                    Text(cameraState == .denied ? "Izin Kamera Ditolak" : "Kamera Tidak Tersedia")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Color.white)

                    Text(
                        cameraState == .denied
                            ? "Aktifkan izin kamera di Pengaturan atau pilih foto struk dari Galeri."
                            : "Perangkat ini tidak memiliki kamera aktif. Pilih foto struk langsung dari Galeri."
                    )
                    .font(.system(size: 13))
                    .foregroundStyle(Color.white.opacity(0.72))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 206)
                }
            }

            VStack(spacing: 10) {
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    HStack(spacing: 8) {
                        Image(systemName: "photo.on.rectangle")
                            .font(.system(size: 15, weight: .semibold))
                        Text("Pilih Foto dari Galeri")
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 22)
                    .frame(height: 48)
                    .background(Capsule().fill(KosFlowColors.accentPrimary))
                }

                if cameraState == .denied {
                    Button {
                        if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                            openURL(settingsURL)
                        }
                    } label: {
                        Text("Buka Pengaturan")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(KosFlowColors.accentPrimary)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 24)
    }

    private var cameraBottomControlBar: some View {
        HStack(alignment: .center) {
            // Left: Gallery Picker
            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                VStack(spacing: 6) {
                    Image(systemName: "photo.on.rectangle")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .frame(width: 48, height: 48)
                        .background(.ultraThinMaterial)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Color.white.opacity(0.16), lineWidth: 1))

                    Text("Galeri")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.88))
                }
            }

            Spacer()

            // Center: 72pt Tactile Shutter Button
            Button {
                guard cameraState == .ready, !isCapturingPhoto else { return }
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                withAnimation(.spring(response: 0.18, dampingFraction: 0.7)) {
                    isShutterPressed = true
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.75)) {
                        isShutterPressed = false
                    }
                }
                isCapturingPhoto = true
                captureTrigger += 1
            } label: {
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(cameraState == .ready ? 1.0 : 0.35), lineWidth: 3.5)
                        .frame(width: 72, height: 72)

                    Circle()
                        .fill(Color.white.opacity(cameraState == .ready ? 1.0 : 0.35))
                        .frame(width: 58, height: 58)
                        .scaleEffect(isShutterPressed ? 0.88 : 1.0)
                }
            }
            .buttonStyle(.plain)
            .disabled(cameraState != .ready || isCapturingPhoto)
            .accessibilityLabel("Potret struk")

            Spacer()

            // Right: Manual Entry Shortcut
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                jumpToManualEntry()
            } label: {
                VStack(spacing: 6) {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .frame(width: 48, height: 48)
                        .background(.ultraThinMaterial)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Color.white.opacity(0.16), lineWidth: 1))

                    Text("Manual")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.88))
                }
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Stage 2: Scan Loading + Confirmation Review

    private var reviewStageView: some View {
        VStack(spacing: 0) {
            reviewHeaderBar

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if isScanning {
                        scanningBannerCard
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
                .padding(.horizontal, KosFlowMetrics.screenPadding)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(KosFlowColors.bgCanvas.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            if !isScanning {
                VStack(spacing: 10) {
                    if let errorMessage {
                        KosFlowErrorBanner(message: errorMessage)
                    }

                    KosFlowPrimaryCapsuleButton(
                        title: "Simpan Pengeluaran",
                        isLoading: isSaving,
                        isDisabled: !isFormValid,
                        style: .accent
                    ) {
                        Task { await saveExpense() }
                    }
                }
                .padding(.horizontal, KosFlowMetrics.screenPadding)
                .padding(.top, 10)
                .padding(.bottom, 12)
                .background(
                    LinearGradient(
                        colors: [
                            KosFlowColors.bgCanvas.opacity(0.0),
                            KosFlowColors.bgCanvas.opacity(0.95),
                            KosFlowColors.bgCanvas,
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
        }
    }

    private var reviewHeaderBar: some View {
        ZStack {
            Text("Konfirmasi")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(KosFlowColors.textPrimary)
                .lineLimit(1)

            HStack {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    retakePhoto()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "camera")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Foto Ulang")
                            .font(.system(size: 13.5, weight: .semibold))
                    }
                    .foregroundStyle(KosFlowColors.accentPrimary)
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    .background(Capsule().fill(KosFlowColors.accentPrimary.opacity(0.12)))
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    dismiss()
                } label: {
                    Text("Tutup")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textSecondary)
                        .padding(.horizontal, 12)
                        .frame(height: 36)
                        .background(
                            Capsule()
                                .fill(KosFlowColors.bgCard)
                                .overlay(Capsule().stroke(KosFlowColors.borderSubtle, lineWidth: 1))
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, KosFlowMetrics.screenPadding)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var scanningBannerCard: some View {
        VStack(spacing: 16) {
            if let selectedImage {
                ZStack {
                    Image(uiImage: selectedImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 112, height: 144)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color.black.opacity(0.32))
                        )

                    ProgressView()
                        .controlSize(.regular)
                        .tint(.white)
                }
            } else {
                ProgressView()
                    .controlSize(.regular)
                    .tint(KosFlowColors.accentPrimary)
            }

            VStack(spacing: 4) {
                Text("Membaca struk...")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(KosFlowColors.textPrimary)
                Text("Mengenali nominal, merchant, dan daftar belanja.")
                    .font(.system(size: 13))
                    .foregroundStyle(KosFlowColors.textSecondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .kosFlowCard(radius: 24, padding: 26)
    }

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
                    Text("Struk Terbaca")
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

            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                Text("Galeri")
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

                ScrollViewReader { scrollProxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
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
                                    HStack(spacing: 6) {
                                        Image(systemName: category.icon)
                                            .font(.system(size: 12.5, weight: .semibold))
                                        Text(category.name)
                                            .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                                            .lineLimit(1)
                                    }
                                    .foregroundStyle(isSelected ? Color.white : KosFlowColors.textPrimary)
                                    .padding(.horizontal, 12)
                                    .frame(height: 36)
                                    .background(
                                        Capsule()
                                            .fill(isSelected ? KosFlowColors.accentPrimary : KosFlowColors.bgInset)
                                            .overlay(
                                                Capsule()
                                                    .stroke(
                                                        isSelected ? Color.clear : KosFlowColors.borderSubtle,
                                                        lineWidth: 1
                                                    )
                                            )
                                    )
                                }
                                .buttonStyle(.plain)
                                .id(category.name)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .onAppear {
                        if let selectedCategoryName {
                            scrollProxy.scrollTo(selectedCategoryName, anchor: .center)
                        }
                    }
                    .onChange(of: selectedCategoryName) { _, newValue in
                        if let newValue {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                scrollProxy.scrollTo(newValue, anchor: .center)
                            }
                        }
                    }
                }
            }

            KosFlowFieldDivider()

            HStack(spacing: 12) {
                Text("Tanggal")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(KosFlowColors.textSecondary)

                Spacer()

                DatePicker(
                    "Tanggal Transaksi",
                    selection: $occurredAt,
                    displayedComponents: [.date]
                )
                .labelsHidden()
                .environment(\.locale, Locale(identifier: "id_ID"))
            }

            KosFlowFieldDivider()

            VStack(alignment: .leading, spacing: 6) {
                Text("Catatan")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(KosFlowColors.textSecondary)

                TextField("Tambahkan catatan (opsional)", text: $note)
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

    // MARK: - Camera & Stage Transitions

    private func resolveCameraAvailability() async {
        guard AVCaptureDevice.default(for: .video) != nil else {
            cameraState = .unavailable
            return
        }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            cameraState = .ready
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            cameraState = granted ? .ready : .denied
        case .denied, .restricted:
            cameraState = .denied
        @unknown default:
            cameraState = .unavailable
        }
    }

    private func jumpToManualEntry() {
        isFlashOn = false
        errorMessage = nil
        selectedImage = nil
        scannedItems = []
        scanSummarySubtitle = "Lengkapi nominal dan kategori pengeluaran"
        if selectedCategoryName == nil {
            applySuggestedCategory(.other)
        }
        isScanning = false
        withAnimation(.easeInOut(duration: 0.22)) {
            stage = .review
        }
    }

    private func retakePhoto() {
        errorMessage = nil
        isScanning = false
        selectedImage = nil
        scannedItems = []
        amountText = ""
        note = ""
        occurredAt = Date()
        detectedReceiptDate = nil
        withAnimation(.easeInOut(duration: 0.22)) {
            stage = .camera
        }
    }

    // MARK: - OCR Processing & Save

    private func handlePickedPhotoItem(_ item: PhotosPickerItem) async {
        isFlashOn = false
        errorMessage = nil
        withAnimation(.easeInOut(duration: 0.2)) {
            stage = .review
            isScanning = true
        }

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
        isFlashOn = false
        errorMessage = nil
        selectedImage = image
        withAnimation(.easeInOut(duration: 0.2)) {
            stage = .review
            isScanning = true
        }

        guard let data = image.jpegData(compressionQuality: 0.92) else {
            isScanning = false
            errorMessage = "Foto kamera tidak dapat diproses."
            return
        }
        await runOCR(image: image, data: data)
    }

    private func runOCR(image: UIImage, data: Data) async {
        selectedImage = image
        note = ""
        do {
            let categoryNames = availableCategories.map(\.name)
            let result = try await ReceiptScanService.shared.scanPersonalExpense(
                image: image,
                rawData: data,
                categoryNames: categoryNames
            )
            scannedItems = result.items
            isItemsExpanded = !result.items.isEmpty && result.items.count <= 4

            if result.detectedTotalIdr > 0 {
                amountText = String(result.detectedTotalIdr)
            } else {
                amountText = ""
            }

            // Do not auto-populate note with noisy OCR text; user fills it optionally.
            note = ""
            detectedReceiptDate = result.detectedDate
            if let detectedDate = result.detectedDate {
                occurredAt = detectedDate
            } else {
                occurredAt = Date()
            }

            applySuggestedCategoryName(result.suggestedCategoryName, fallback: result.suggestedCategory)

            let dateSummaryText = result.detectedDate.map {
                "Tanggal struk: \(Self.formattedReceiptDate($0))"
            }

            if result.detectedTotalIdr > 0 {
                if let dateSummaryText {
                    scanSummarySubtitle = result.items.isEmpty
                        ? dateSummaryText
                        : "\(dateSummaryText) • \(result.items.count) item"
                } else {
                    scanSummarySubtitle = result.items.isEmpty
                        ? "Nominal siap disimpan"
                        : "Nominal siap disimpan • \(result.items.count) item"
                }
            } else {
                scanSummarySubtitle = dateSummaryText ?? "Lengkapi nominal transaksi secara manual"
                errorMessage = "Nominal belum terdeteksi otomatis. Silakan ketik nominalnya secara manual."
            }

            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            scannedItems = []
            detectedReceiptDate = nil
            occurredAt = Date()
            note = ""
            scanSummarySubtitle = "Isi detail transaksi secara manual"
            applySuggestedCategory(.other)
            errorMessage = error.localizedDescription
        }
        isScanning = false
    }

    private func applySuggestedCategoryName(
        _ suggestedName: String?,
        fallback: ExpenseCategorySuggestion
    ) {
        if let suggestedName {
            let normalized = suggestedName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !normalized.isEmpty,
               let matchedPreset = availableCategories.first(where: {
                   $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalized
               }) {
                selectedCategoryId = matchedPreset.categoryId
                selectedCategoryName = matchedPreset.name
                isSuggestedCategory = true
                return
            }
        }
        applySuggestedCategory(fallback)
    }

    private static let receiptDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "id_ID")
        formatter.timeZone = TimeZone(identifier: "Asia/Jakarta") ?? .current
        formatter.dateFormat = "d MMM yyyy"
        return formatter
    }()

    private static func formattedReceiptDate(_ date: Date) -> String {
        receiptDateFormatter.string(from: date)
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

        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime]
        let occurredAtISO = isoFormatter.string(from: occurredAt)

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
            occurredAt: occurredAtISO,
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

// MARK: - Viewfinder Overlay Shapes

private struct ReceiptCutoutMask: Shape {
    let frameSize: CGSize
    let centerY: CGFloat
    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(rect)
        let cutoutRect = CGRect(
            x: (rect.width - frameSize.width) / 2,
            y: centerY - (frameSize.height / 2),
            width: frameSize.width,
            height: frameSize.height
        )
        path.addRoundedRect(in: cutoutRect, cornerSize: CGSize(width: cornerRadius, height: cornerRadius))
        return path
    }
}

private struct ReceiptCornerBrackets: View {
    let size: CGSize
    let cornerLength: CGFloat
    let cornerRadius: CGFloat

    var body: some View {
        Canvas { context, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let r = cornerRadius
            let len = cornerLength

            var path = Path()

            // Top-left
            path.move(to: CGPoint(x: 0, y: r + len))
            path.addLine(to: CGPoint(x: 0, y: r))
            path.addQuadCurve(to: CGPoint(x: r, y: 0), control: CGPoint(x: 0, y: 0))
            path.addLine(to: CGPoint(x: r + len, y: 0))

            // Top-right
            path.move(to: CGPoint(x: w - r - len, y: 0))
            path.addLine(to: CGPoint(x: w - r, y: 0))
            path.addQuadCurve(to: CGPoint(x: w, y: r), control: CGPoint(x: w, y: 0))
            path.addLine(to: CGPoint(x: w, y: r + len))

            // Bottom-right
            path.move(to: CGPoint(x: w, y: h - r - len))
            path.addLine(to: CGPoint(x: w, y: h - r))
            path.addQuadCurve(to: CGPoint(x: w - r, y: h), control: CGPoint(x: w, y: h))
            path.addLine(to: CGPoint(x: w - r - len, y: h))

            // Bottom-left
            path.move(to: CGPoint(x: r + len, y: h))
            path.addLine(to: CGPoint(x: r, y: h))
            path.addQuadCurve(to: CGPoint(x: 0, y: h - r), control: CGPoint(x: 0, y: h))
            path.addLine(to: CGPoint(x: 0, y: h - r - len))

            context.stroke(
                path,
                with: .color(.white),
                style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round)
            )
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
    }
}

// MARK: - Live AVFoundation Camera Preview View

private final class CameraPreviewUIView: UIView {
    override class var layerClass: AnyClass {
        AVCaptureVideoPreviewLayer.self
    }

    var videoPreviewLayer: AVCaptureVideoPreviewLayer {
        layer as! AVCaptureVideoPreviewLayer
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        videoPreviewLayer.videoGravity = .resizeAspectFill
        videoPreviewLayer.backgroundColor = UIColor.black.cgColor
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

private struct ReceiptCameraPreviewView: UIViewRepresentable {
    @Binding var isFlashOn: Bool
    @Binding var hasFlashHardware: Bool
    let captureTrigger: Int
    let isActive: Bool
    let onCameraUnavailable: @MainActor @Sendable () -> Void
    let onPhotoCaptured: @MainActor @Sendable (Result<UIImage, Error>) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            lastTrigger: captureTrigger,
            onCameraUnavailable: onCameraUnavailable,
            onPhotoCaptured: onPhotoCaptured
        )
    }

    func makeUIView(context: Context) -> CameraPreviewUIView {
        let previewView = CameraPreviewUIView()
        context.coordinator.attachPreviewView(previewView)
        context.coordinator.startSetup { hasFlash in
            hasFlashHardware = hasFlash
        }
        return previewView
    }

    func updateUIView(_ uiView: CameraPreviewUIView, context: Context) {
        context.coordinator.onCameraUnavailable = onCameraUnavailable
        context.coordinator.onPhotoCaptured = onPhotoCaptured

        if context.coordinator.lastIsActive != isActive {
            context.coordinator.lastIsActive = isActive
            context.coordinator.setActive(isActive)
        }

        if context.coordinator.lastFlashOn != isFlashOn {
            context.coordinator.lastFlashOn = isFlashOn
            context.coordinator.setTorchEnabled(isFlashOn)
        }

        if context.coordinator.lastTrigger != captureTrigger {
            context.coordinator.lastTrigger = captureTrigger
            context.coordinator.capturePhoto(flashEnabled: isFlashOn)
        }
    }

    static func dismantleUIView(_ uiView: CameraPreviewUIView, coordinator: Coordinator) {
        coordinator.stopAndCleanup()
    }

    @MainActor
    final class Coordinator {
        var lastTrigger: Int
        var lastIsActive: Bool = true
        var lastFlashOn: Bool = false
        var onCameraUnavailable: @MainActor @Sendable () -> Void
        var onPhotoCaptured: @MainActor @Sendable (Result<UIImage, Error>) -> Void

        private let worker = CameraSessionWorker()

        init(
            lastTrigger: Int,
            onCameraUnavailable: @escaping @MainActor @Sendable () -> Void,
            onPhotoCaptured: @escaping @MainActor @Sendable (Result<UIImage, Error>) -> Void
        ) {
            self.lastTrigger = lastTrigger
            self.onCameraUnavailable = onCameraUnavailable
            self.onPhotoCaptured = onPhotoCaptured
        }

        func attachPreviewView(_ previewView: CameraPreviewUIView) {
            previewView.videoPreviewLayer.videoGravity = .resizeAspectFill
            previewView.videoPreviewLayer.session = worker.session
        }

        func startSetup(onFlashReady: @escaping @MainActor @Sendable (Bool) -> Void) {
            worker.configureAndStart(
                onConfigured: { hasFlash in
                    Task { @MainActor in
                        onFlashReady(hasFlash)
                    }
                },
                onUnavailable: { [weak self] in
                    Task { @MainActor [weak self] in
                        self?.onCameraUnavailable()
                    }
                }
            )
        }

        func setActive(_ active: Bool) {
            worker.setActive(active)
        }

        func setTorchEnabled(_ enabled: Bool) {
            worker.setTorchEnabled(enabled)
        }

        func capturePhoto(flashEnabled: Bool) {
            worker.capturePhoto(flashEnabled: flashEnabled) { [weak self] result in
                Task { @MainActor [weak self] in
                    self?.onPhotoCaptured(result)
                }
            }
        }

        func stopAndCleanup() {
            worker.stopAndCleanup()
        }
    }

    private final class CameraSessionWorker: @unchecked Sendable {
        let session = AVCaptureSession()
        private let photoOutput = AVCapturePhotoOutput()
        private let sessionQueue = DispatchQueue(label: "com.kosflow.receipt.camera")
        private var videoDevice: AVCaptureDevice?
        private var isConfigured = false
        private var inFlightDelegates: [Int64: PhotoCaptureDelegate] = [:]

        deinit {
            let captureSession = session
            sessionQueue.async {
                if captureSession.isRunning {
                    captureSession.stopRunning()
                }
            }
        }

        func configureAndStart(
            onConfigured: @escaping @Sendable (Bool) -> Void,
            onUnavailable: @escaping @Sendable () -> Void
        ) {
            sessionQueue.async {
                if !self.isConfigured {
                    let device =
                        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
                        ?? AVCaptureDevice.default(.builtInDualWideCamera, for: .video, position: .back)
                        ?? AVCaptureDevice.default(.builtInTripleCamera, for: .video, position: .back)
                        ?? AVCaptureDevice.default(for: .video)

                    guard let device,
                          let input = try? AVCaptureDeviceInput(device: device),
                          self.session.canAddInput(input)
                    else {
                        onUnavailable()
                        return
                    }

                    self.videoDevice = device
                    self.session.beginConfiguration()
                    if self.session.canSetSessionPreset(.photo) {
                        self.session.sessionPreset = .photo
                    } else if self.session.canSetSessionPreset(.high) {
                        self.session.sessionPreset = .high
                    }
                    self.session.addInput(input)

                    if self.session.canAddOutput(self.photoOutput) {
                        self.session.addOutput(self.photoOutput)
                    }
                    self.session.commitConfiguration()
                    self.isConfigured = true

                    let hasFlash = device.hasFlash || device.hasTorch
                    onConfigured(hasFlash)
                }

                if self.isConfigured && !self.session.isRunning {
                    self.session.startRunning()
                }
            }
        }

        func setActive(_ active: Bool) {
            sessionQueue.async {
                guard self.isConfigured else { return }
                if active {
                    if !self.session.isRunning {
                        self.session.startRunning()
                    }
                } else {
                    self.applyTorch(false)
                    if self.session.isRunning {
                        self.session.stopRunning()
                    }
                }
            }
        }

        func setTorchEnabled(_ enabled: Bool) {
            sessionQueue.async {
                self.applyTorch(enabled)
            }
        }

        private func applyTorch(_ enabled: Bool) {
            guard let device = videoDevice, device.hasTorch else { return }
            let desiredMode: AVCaptureDevice.TorchMode = enabled ? .on : .off
            guard device.torchMode != desiredMode else { return }
            do {
                try device.lockForConfiguration()
                device.torchMode = desiredMode
                device.unlockForConfiguration()
            } catch {
                // Ignore torch configuration errors gracefully
            }
        }

        func capturePhoto(
            flashEnabled: Bool,
            completion: @escaping @Sendable (Result<UIImage, Error>) -> Void
        ) {
            sessionQueue.async {
                guard self.isConfigured else {
                    completion(.failure(ReceiptCaptureError.cameraNotReady))
                    return
                }

                if !self.session.isRunning {
                    self.session.startRunning()
                }

                guard self.photoOutput.connection(with: .video) != nil else {
                    completion(.failure(ReceiptCaptureError.cameraNotReady))
                    return
                }

                let settings = AVCapturePhotoSettings()
                if self.photoOutput.supportedFlashModes.contains(.on),
                   self.photoOutput.supportedFlashModes.contains(.off) {
                    settings.flashMode = flashEnabled ? .on : .off
                }

                let uniqueID = settings.uniqueID
                let captureDelegate = PhotoCaptureDelegate { [weak self] result in
                    self?.sessionQueue.async {
                        self?.inFlightDelegates.removeValue(forKey: uniqueID)
                    }
                    completion(result)
                }
                self.inFlightDelegates[uniqueID] = captureDelegate
                self.photoOutput.capturePhoto(with: settings, delegate: captureDelegate)
            }
        }

        func stopAndCleanup() {
            sessionQueue.async {
                self.inFlightDelegates.removeAll()
                self.applyTorch(false)
                if self.session.isRunning {
                    self.session.stopRunning()
                }
            }
        }
    }

    private final class PhotoCaptureDelegate: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
        private let completion: @Sendable (Result<UIImage, Error>) -> Void

        init(completion: @escaping @Sendable (Result<UIImage, Error>) -> Void) {
            self.completion = completion
        }

        nonisolated func photoOutput(
            _ output: AVCapturePhotoOutput,
            didFinishProcessingPhoto photo: AVCapturePhoto,
            error: Error?
        ) {
            if let error {
                completion(.failure(error))
                return
            }

            guard let data = photo.fileDataRepresentation(),
                  let image = UIImage(data: data)
            else {
                completion(.failure(ReceiptCaptureError.emptyImageData))
                return
            }

            completion(.success(image))
        }
    }
}

private enum ReceiptCaptureError: LocalizedError {
    case emptyImageData
    case cameraNotReady

    var errorDescription: String? {
        switch self {
        case .emptyImageData:
            return "Data foto struk kosong."
        case .cameraNotReady:
            return "Kamera belum siap. Tunggu sebentar lalu coba lagi."
        }
    }
}

// MARK: - Fullscreen Receipt Zoom Viewer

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
