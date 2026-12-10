import SwiftUI

struct BillsTrackerView: View {
    @State private var viewModel = BillsTrackerViewModel()
    @AppStorage("isBalanceHidden") private var isBalanceHidden = false

    @State private var selectedFilter: BillFilter = .all
    @State private var showCreateSheet = false
    @State private var editingBill: RecurringBillDTO?
    @State private var billToPay: RecurringBillDTO?

    enum BillFilter: String, CaseIterable, Hashable {
        case all = "Semua"
        case bill = "Tagihan"
        case debt = "Cicilan"
    }

    private var filteredBills: [RecurringBillDTO] {
        switch selectedFilter {
        case .all: return viewModel.bills
        case .bill: return viewModel.bills.filter { $0.billType == .bill }
        case .debt: return viewModel.bills.filter { $0.billType == .debt }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: KosFlowMetrics.sectionSpacing) {
                KosFlowPillSwitcher(
                    options: BillFilter.allCases,
                    selection: $selectedFilter,
                    label: { $0.rawValue }
                )

                if viewModel.isOfflineMode {
                    KosFlowOfflineBanner()
                }

                if let errorMessage = viewModel.errorMessage {
                    KosFlowErrorBanner(message: errorMessage) {
                        Task { await viewModel.load() }
                    }
                }

                if viewModel.isLoading && viewModel.bills.isEmpty {
                    KosFlowSkeletonCard(height: 130)
                    KosFlowSkeletonCard(height: 130)
                } else if filteredBills.isEmpty {
                    KosFlowEmptyStateCard(
                        icon: "calendar.badge.clock",
                        title: "Belum Ada Tagihan Rutin",
                        message: "Catat sewa kos, listrik, Wi-Fi, atau cicilan agar diingatkan otomatis H-1.",
                        actionTitle: "Tambah Tagihan Rutin"
                    ) {
                        showCreateSheet = true
                    }
                } else {
                    LazyVStack(spacing: 12) {
                        ForEach(filteredBills) { bill in
                            billCard(bill)
                        }
                    }
                }
            }
            .padding(.horizontal, KosFlowMetrics.screenPadding)
            .padding(.top, 12)
            .padding(.bottom, KosFlowMetrics.dockBottomClearance)
        }
        .background(KosFlowColors.bgCanvas.ignoresSafeArea())
        .navigationTitle("Tagihan & Cicilan")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    showCreateSheet = true
                } label: {
                    Image(systemName: "plus")
                        .fontWeight(.semibold)
                }
            }
        }
        .refreshable {
            await viewModel.load()
        }
        .task {
            await viewModel.load()
        }
        .sheet(isPresented: $showCreateSheet) {
            RecurringBillFormSheet(viewModel: viewModel)
        }
        .sheet(item: $editingBill) { bill in
            RecurringBillFormSheet(viewModel: viewModel, editingBill: bill)
        }
        .sheet(item: $billToPay) { bill in
            PayBillSheet(
                bill: bill,
                monthKey: viewModel.selectedMonth,
                wallets: viewModel.wallets
            ) { walletId, amountIdr, note in
                await viewModel.payBill(
                    billId: bill.id,
                    walletId: walletId,
                    amountIdr: amountIdr,
                    note: note
                )
            }
        }
    }

    private func billCard(_ bill: RecurringBillDTO) -> some View {
        let iconTint: Color = switch bill.monthStatus {
        case .paid: KosFlowColors.accentPrimary
        case .overdue: KosFlowColors.semanticDanger
        case .unpaid: KosFlowColors.semanticWarning
        }

        let subtitle: String = {
            if let walletName = bill.walletName {
                return "\(bill.categoryName) • \(walletName)"
            }
            return bill.categoryName
        }()

        return KosFlowRichStatusCard(
            icon: bill.billType == .bill ? "bolt.fill" : "creditcard.fill",
            iconTint: iconTint,
            iconBackground: iconTint.opacity(0.14),
            title: bill.title,
            subtitle: subtitle,
            amountText: RupiahFormatter.string(from: bill.amountIdr, hidden: isBalanceHidden),
            dateText: "Jatuh tempo tgl \(bill.dueDay)",
            footerLeftText: bill.billType.displayName
        ) {
            HStack(spacing: 8) {
                Button("Ubah") {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    editingBill = bill
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(KosFlowColors.textSecondary)

                switch bill.monthStatus {
                case .paid:
                    Text("Lunas")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(KosFlowColors.accentPrimary)

                case .unpaid, .overdue:
                    if bill.monthStatus == .overdue {
                        Text("Terlambat")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(KosFlowColors.semanticDanger)
                    }

                    Button("Bayar") {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        billToPay = bill
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(KosFlowColors.accentPrimary)
                    .clipShape(Capsule())
                }
            }
        }
    }
}

// MARK: - 1-Tap Pay Bill Sheet (Soft Tactile Minimalism)

struct PayBillSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var feedbackCenter: KosFlowFeedbackCenter
    let bill: RecurringBillDTO
    let monthKey: String
    let wallets: [WalletDTO]
    let onPay: (_ walletId: String?, _ amountIdr: Int64?, _ note: String?) async -> Bool

    @State private var selectedWalletId: String = ""
    @State private var amountText: String = ""
    @State private var note: String = ""
    @State private var isPaying: Bool = false
    @State private var localError: String?

    private var parsedAmount: Int64 {
        Int64(amountText) ?? 0
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: "Bayar Tagihan",
            onClose: { dismiss() },
            errorMessage: localError,
            primaryTitle: "Konfirmasi Pembayaran",
            primaryStyle: .dark,
            isPrimaryLoading: isPaying,
            isPrimaryDisabled: parsedAmount <= 0 || selectedWalletId.isEmpty,
            onPrimaryTap: { Task { await submit() } }
        ) {
            VStack(alignment: .leading, spacing: 8) {
                Text(bill.title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)
                Text("\(bill.categoryName) • Periode \(monthKey) • Jatuh tempo tgl \(bill.dueDay)")
                    .font(.system(size: 12))
                    .foregroundStyle(KosFlowColors.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .kosFlowCard(radius: 20, padding: 16)

            KosFlowHeroAmountCard(
                label: "Nominal Pembayaran",
                amountText: $amountText
            )

            VStack(alignment: .leading, spacing: 14) {
                KosFlowWalletChipSelector(
                    title: "Potong dari Dompet",
                    wallets: wallets,
                    selectedWalletId: $selectedWalletId
                )

                KosFlowFieldDivider()

                VStack(alignment: .leading, spacing: 6) {
                    Text("Catatan")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)

                    TextField("Pembayaran Tagihan: \(bill.title)", text: $note)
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
            amountText = String(bill.amountIdr)
            selectedWalletId = bill.walletId
                ?? wallets.first(where: { $0.isDefault })?.id
                ?? wallets.first?.id
                ?? ""
        }
    }

    private func submit() async {
        guard parsedAmount > 0, !selectedWalletId.isEmpty else { return }
        localError = nil
        isPaying = true
        let ok = await onPay(selectedWalletId, parsedAmount, note)
        isPaying = false
        if ok {
            feedbackCenter.showSuccess(
                title: "Tagihan Dibayar",
                message: "Pembayaran '\(bill.title)' sebesar \(RupiahFormatter.string(from: parsedAmount)) untuk periode \(monthKey) selesai."
            )
            dismiss()
        } else {
            localError = "Gagal memproses pembayaran. Periksa saldo atau status bulan ini."
        }
    }
}

// MARK: - Add / Edit Recurring Bill Sheet (Soft Tactile Minimalism)

struct RecurringBillFormSheet: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: BillsTrackerViewModel
    var editingBill: RecurringBillDTO? = nil

    @State private var title: String = ""
    @State private var billType: RecurringBillType = .bill
    @State private var amountText: String = ""
    @State private var dueDay: Int = 10
    @State private var selectedCategoryId: String = ""
    @State private var selectedWalletId: String = ""
    @State private var isSaving: Bool = false

    private var isEditing: Bool { editingBill != nil }

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredCategories: [CategoryBudgetBreakdownDTO] {
        let expenseCats = viewModel.categories.filter { $0.type == "expense" }
        let preferred = expenseCats.filter {
            billType == .bill ? ($0.bucket == .bill || $0.bucket == .expense) : ($0.bucket == .debt || $0.bucket == .bill)
        }
        return preferred.isEmpty ? expenseCats : preferred
    }

    private var isValid: Bool {
        !trimmedTitle.isEmpty && (Int64(amountText) ?? 0) > 0 && !selectedCategoryId.isEmpty
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: isEditing ? "Edit Tagihan Rutin" : "Tambah Tagihan Rutin",
            onClose: { dismiss() },
            errorMessage: viewModel.errorMessage,
            primaryTitle: isEditing ? "Simpan Perubahan" : "Simpan Tagihan",
            primaryStyle: .dark,
            isPrimaryLoading: isSaving,
            isPrimaryDisabled: !isValid,
            onPrimaryTap: { Task { await save() } }
        ) {
            KosFlowPillSwitcher(
                options: RecurringBillType.allCases,
                selection: $billType,
                label: { $0.displayName }
            )

            KosFlowHeroAmountCard(
                label: "Nominal Tagihan",
                amountText: $amountText
            )

            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Nama Tagihan / Cicilan")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)

                    TextField("Mis. Sewa Kamar Kos, Wi-Fi, PayLater", text: $title)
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

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tanggal Jatuh Tempo")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(KosFlowColors.textPrimary)
                        Text("Pengingat H-1 pukul 09:00")
                            .font(.system(size: 12))
                            .foregroundStyle(KosFlowColors.textSecondary)
                    }

                    Spacer()

                    Stepper("Tgl \(dueDay)", value: $dueDay, in: 1...31)
                        .labelsHidden()

                    Text("Tgl \(dueDay)")
                        .font(.system(size: 14, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(KosFlowColors.accentPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(KosFlowColors.accentPrimary.opacity(0.12))
                        .clipShape(Capsule())
                }

                KosFlowFieldDivider()

                VStack(alignment: .leading, spacing: 8) {
                    Text("Kategori")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(filteredCategories) { cat in
                                let isSelected = cat.categoryId == selectedCategoryId
                                Button {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    selectedCategoryId = cat.categoryId
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: cat.icon)
                                            .font(.system(size: 12, weight: .semibold))
                                        Text(cat.categoryName)
                                            .font(.system(size: 12, weight: .semibold))
                                            .lineLimit(1)
                                    }
                                    .foregroundStyle(isSelected ? Color.white : KosFlowColors.textPrimary)
                                    .padding(.horizontal, 12)
                                    .frame(height: 36)
                                    .background(
                                        Capsule()
                                            .fill(isSelected ? KosFlowColors.accentPrimary : KosFlowColors.bgInset)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                KosFlowFieldDivider()

                KosFlowWalletChipSelector(
                    title: "Dompet Pembayar Default (Opsional)",
                    wallets: viewModel.wallets,
                    selectedWalletId: $selectedWalletId,
                    includeNoneOption: "Pilih saat bayar"
                )
            }
            .kosFlowCard(radius: 20, padding: 16)

            if let editingBill {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    Task {
                        isSaving = true
                        let ok = await viewModel.deleteBill(id: editingBill.id)
                        isSaving = false
                        if ok {
                            UINotificationFeedbackGenerator().notificationOccurred(.success)
                            dismiss()
                        }
                    }
                } label: {
                    Label("Hapus Tagihan Rutin", systemImage: "trash")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(KosFlowColors.semanticDanger)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(KosFlowColors.bgCard)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .stroke(KosFlowColors.semanticDanger.opacity(0.24), lineWidth: 1)
                                )
                        )
                }
                .buttonStyle(.plain)
                .disabled(isSaving)
            }
        }
        .onAppear {
            if let editingBill {
                title = editingBill.title
                billType = editingBill.billType
                amountText = String(editingBill.amountIdr)
                dueDay = editingBill.dueDay
                selectedCategoryId = editingBill.categoryId
                selectedWalletId = editingBill.walletId ?? ""
            } else {
                selectedCategoryId = filteredCategories.first?.categoryId ?? ""
                selectedWalletId = viewModel.wallets.first(where: { $0.isDefault })?.id ?? ""
            }
        }
        .onChange(of: billType) { _, _ in
            if !filteredCategories.contains(where: { $0.categoryId == selectedCategoryId }) {
                selectedCategoryId = filteredCategories.first?.categoryId ?? ""
            }
        }
    }

    private func save() async {
        guard let amountIdr = Int64(amountText), amountIdr > 0, !trimmedTitle.isEmpty else { return }
        isSaving = true
        let ok: Bool
        if let editingBill {
            ok = await viewModel.updateBill(
                id: editingBill.id,
                title: trimmedTitle,
                categoryId: selectedCategoryId,
                walletId: selectedWalletId.isEmpty ? nil : selectedWalletId,
                billType: billType,
                amountIdr: amountIdr,
                dueDay: dueDay
            )
        } else {
            ok = await viewModel.createBill(
                title: trimmedTitle,
                categoryId: selectedCategoryId,
                walletId: selectedWalletId.isEmpty ? nil : selectedWalletId,
                billType: billType,
                amountIdr: amountIdr,
                dueDay: dueDay
            )
        }
        isSaving = false
        if ok {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
        }
    }
}
