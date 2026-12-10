import SwiftUI

struct TransactionsView: View {
    @EnvironmentObject private var feedbackCenter: KosFlowFeedbackCenter
    @State private var viewModel = TransactionsViewModel()
    @State private var showCreateSheet = false
    @State private var selectedPersonalTx: TransactionDTO?
    @State private var selectedGroupSplitTx: TransactionDTO?
    @State private var transactionToDelete: TransactionDTO?

    private var groupedTransactions: [TransactionDateGroup] {
        TransactionDateGroup.group(viewModel.transactions)
    }

    private func walletName(for walletId: String) -> String? {
        viewModel.wallets.first(where: { $0.id == walletId })?.name
    }

    var body: some View {
        Group {
            if viewModel.isLoading && viewModel.transactions.isEmpty {
                ScrollView {
                    VStack(spacing: KosFlowMetrics.sectionSpacing) {
                        KosFlowSkeletonCard(height: 160)
                        KosFlowSkeletonCard(height: 160)
                    }
                    .padding(.horizontal, KosFlowMetrics.screenPadding)
                    .padding(.top, 12)
                    .padding(.bottom, KosFlowMetrics.dockBottomClearance)
                }
            } else if viewModel.transactions.isEmpty {
                ScrollView {
                    VStack(spacing: KosFlowMetrics.sectionSpacing) {
                        if let errorMessage = viewModel.errorMessage {
                            KosFlowErrorBanner(message: errorMessage) {
                                Task { await viewModel.load() }
                            }
                        }

                        KosFlowEmptyStateCard(
                            icon: "tray",
                            title: "Belum Ada Transaksi",
                            message: "Catat pemasukan, pengeluaran, transfer, atau patungan kos.",
                            actionTitle: viewModel.wallets.isEmpty ? nil : "Catat Transaksi"
                        ) {
                            showCreateSheet = true
                        }
                    }
                    .padding(.horizontal, KosFlowMetrics.screenPadding)
                    .padding(.top, 12)
                    .padding(.bottom, KosFlowMetrics.dockBottomClearance)
                }
            } else {
                List {
                    if let errorMessage = viewModel.errorMessage {
                        KosFlowErrorBanner(message: errorMessage) {
                            Task { await viewModel.load() }
                        }
                        .listRowInsets(EdgeInsets(top: 8, leading: KosFlowMetrics.screenPadding, bottom: 8, trailing: KosFlowMetrics.screenPadding))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    }

                    ForEach(groupedTransactions) { dateGroup in
                        GroupedTransactionSectionHeader(title: dateGroup.title)
                            .listRowInsets(EdgeInsets(top: 12, leading: KosFlowMetrics.screenPadding + 4, bottom: 6, trailing: KosFlowMetrics.screenPadding))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)

                        ForEach(Array(dateGroup.items.enumerated()), id: \.element.id) { index, tx in
                            let isFirst = index == 0
                            let isLast = index == dateGroup.items.count - 1
                            KosFlowTransactionCardRow(
                                transaction: tx,
                                walletName: walletName(for: tx.walletId),
                                isFirst: isFirst,
                                isLast: isLast
                            ) {
                                if tx.type == .groupSplit {
                                    selectedGroupSplitTx = tx
                                } else {
                                    selectedPersonalTx = tx
                                }
                            }
                            .listRowInsets(EdgeInsets(top: 0, leading: KosFlowMetrics.screenPadding, bottom: isLast ? 8 : 0, trailing: KosFlowMetrics.screenPadding))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                    transactionToDelete = tx
                                } label: {
                                    Label("Hapus", systemImage: "trash")
                                }
                            }
                        }
                    }

                    Color.clear
                        .frame(height: KosFlowMetrics.dockBottomClearance)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .background(KosFlowColors.bgCanvas.ignoresSafeArea())
        .navigationTitle("Semua Transaksi")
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
                .disabled(viewModel.wallets.isEmpty)
            }
        }
        .refreshable {
            await viewModel.load()
        }
        .task {
            await viewModel.load()
        }
        .onReceive(NotificationCenter.default.publisher(for: .kosFlowTransactionsDidChange)) { _ in
            Task { await viewModel.load() }
        }
        .navigationDestination(item: $selectedGroupSplitTx) { tx in
            SplitTransactionDetailView(
                transactionId: tx.id,
                currentUserId: nil,
                onSettlementSubmitted: {
                    Task { await viewModel.load() }
                }
            )
        }
        .sheet(isPresented: $showCreateSheet) {
            CreateTransactionSheet(viewModel: viewModel)
        }
        .sheet(item: $selectedPersonalTx) { tx in
            TransactionDetailSheet(
                transaction: tx,
                walletName: walletName(for: tx.walletId)
            ) {
                Task { await viewModel.load() }
            }
        }
        .alert(
            "Hapus Catatan Transaksi?",
            isPresented: Binding(
                get: { transactionToDelete != nil },
                set: { if !$0 { transactionToDelete = nil } }
            ),
            presenting: transactionToDelete
        ) { tx in
            Button("Batal", role: .cancel) {
                transactionToDelete = nil
            }
            Button("Hapus & Kembalikan Saldo", role: .destructive) {
                Task {
                    let ok = await viewModel.deleteTransaction(id: tx.id)
                    if ok {
                        feedbackCenter.showSuccess(
                            title: "Transaksi Dihapus",
                            message: "Catatan berhasil dihapus dan saldo dompet telah dikembalikan."
                        )
                    } else {
                        let msg = viewModel.errorMessage ?? "Gagal menghapus catatan transaksi."
                        feedbackCenter.showError(
                            title: "Gagal Menghapus",
                            message: msg
                        ) {
                            Task { _ = await viewModel.deleteTransaction(id: tx.id) }
                        }
                    }
                    transactionToDelete = nil
                }
            }
        } message: { tx in
            Text(
                TransactionDeletionHelper.confirmationMessage(
                    for: tx,
                    walletName: walletName(for: tx.walletId)
                )
            )
        }
    }
}

struct CreateTransactionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var feedbackCenter: KosFlowFeedbackCenter
    let viewModel: TransactionsViewModel

    @State private var selectedType: TransactionType = .expense
    @State private var selectedWalletId: String = ""
    @State private var amountText: String = ""
    @State private var selectedCategoryId: String? = nil
    @State private var selectedCategoryName: String? = nil
    @State private var note: String = ""
    @State private var occurredAt: Date = Date()
    @State private var activeDateTimePicker: DateTimePickerKind? = nil
    @State private var isSaving = false

    private enum DateTimePickerKind {
        case date
        case time
    }

    private let personalTypes: [TransactionType] = [.expense, .income]

    private struct CategoryPreset: Identifiable {
        let id: String
        let categoryId: String?
        let name: String
        let icon: String
    }

    private var availableCategories: [CategoryPreset] {
        switch selectedType {
        case .expense, .groupSplit:
            let serverExpense = viewModel.categories.filter { $0.type == "expense" }
            if !serverExpense.isEmpty {
                return serverExpense.map {
                    CategoryPreset(id: $0.categoryId, categoryId: $0.categoryId, name: $0.categoryName, icon: $0.icon)
                }
            }
            return [
                CategoryPreset(id: "Makan & Minum", categoryId: nil, name: "Makan & Minum", icon: "fork.knife"),
                CategoryPreset(id: "Transportasi", categoryId: nil, name: "Transportasi", icon: "car.fill"),
                CategoryPreset(id: "Utilitas Kos", categoryId: nil, name: "Utilitas Kos", icon: "house.fill"),
                CategoryPreset(id: "Belanja", categoryId: nil, name: "Belanja", icon: "bag.fill"),
                CategoryPreset(id: "Hiburan", categoryId: nil, name: "Hiburan", icon: "gamecontroller.fill"),
                CategoryPreset(id: "Lainnya", categoryId: nil, name: "Lainnya", icon: "ellipsis.circle.fill"),
            ]
        case .income:
            let serverIncome = viewModel.categories.filter { $0.type == "income" }
            if !serverIncome.isEmpty {
                return serverIncome.map {
                    CategoryPreset(id: $0.categoryId, categoryId: $0.categoryId, name: $0.categoryName, icon: $0.icon)
                }
            }
            return [
                CategoryPreset(id: "Gaji / Uang Saku", categoryId: nil, name: "Gaji / Uang Saku", icon: "banknote.fill"),
                CategoryPreset(id: "Bonus / Lainnya", categoryId: nil, name: "Bonus / Lainnya", icon: "plus.circle.fill"),
            ]
        case .transfer:
            return []
        }
    }

    private var isFormValid: Bool {
        let validAmount = (Int64(amountText) ?? 0) > 0
        let validSource = !selectedWalletId.isEmpty
        let validCategory = availableCategories.isEmpty || selectedCategoryName != nil
        return validAmount && validSource && validCategory
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: "Catat Transaksi",
            onClose: { dismiss() },
            errorMessage: viewModel.errorMessage,
            primaryTitle: "Simpan Transaksi",
            primaryStyle: .dark,
            isPrimaryLoading: isSaving,
            isPrimaryDisabled: !isFormValid,
            onPrimaryTap: { Task { await save() } }
        ) {
            KosFlowPillSwitcher(
                options: personalTypes,
                selection: $selectedType,
                label: { $0.displayName }
            )
            .onChange(of: selectedType) { _, _ in
                selectedCategoryId = nil
                selectedCategoryName = nil
            }

            KosFlowHeroAmountCard(
                label: "Nominal \(selectedType.displayName)",
                amountText: $amountText
            )

            // Dompet card
            KosFlowWalletChipSelector(
                title: "Pilih Dompet",
                wallets: viewModel.wallets,
                selectedWalletId: $selectedWalletId
            )
            .kosFlowCard(radius: 20, padding: 16)

            // Kategori card (expense & income)
            if !availableCategories.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Kategori")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(KosFlowColors.textSecondary)

                        Spacer()

                        if selectedCategoryName == nil {
                            Text("Wajib pilih")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(KosFlowColors.semanticWarning)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(KosFlowColors.semanticWarning.opacity(0.12)))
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
                .kosFlowCard(radius: 20, padding: 16)
            }

            // Tanggal & Catatan card
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Tanggal & Waktu")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(KosFlowColors.textSecondary)

                        Spacer()

                        if !Calendar.current.isDateInToday(occurredAt) || activeDateTimePicker != nil {
                            Button("Sekarang") {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                                    occurredAt = Date()
                                    activeDateTimePicker = nil
                                }
                            }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(KosFlowColors.accentPrimary)
                        }
                    }

                    HStack(spacing: 10) {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                                activeDateTimePicker = activeDateTimePicker == .date ? nil : .date
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "calendar")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(
                                        activeDateTimePicker == .date
                                            ? KosFlowColors.accentPrimary
                                            : KosFlowColors.textSecondary
                                    )
                                Text(formattedDateLabel(occurredAt))
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(KosFlowColors.textPrimary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 12)
                            .frame(height: 46)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(KosFlowColors.bgInset)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(
                                                activeDateTimePicker == .date
                                                    ? KosFlowColors.accentPrimary
                                                    : KosFlowColors.borderSubtle,
                                                lineWidth: activeDateTimePicker == .date ? 1.5 : 1
                                            )
                                    )
                            )
                        }
                        .buttonStyle(.plain)

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                                activeDateTimePicker = activeDateTimePicker == .time ? nil : .time
                            }
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: "clock")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(
                                        activeDateTimePicker == .time
                                            ? KosFlowColors.accentPrimary
                                            : KosFlowColors.textSecondary
                                    )
                                Text(formattedTimeLabel(occurredAt))
                                    .font(.system(size: 14, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(KosFlowColors.textPrimary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 46)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(KosFlowColors.bgInset)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(
                                                activeDateTimePicker == .time
                                                    ? KosFlowColors.accentPrimary
                                                    : KosFlowColors.borderSubtle,
                                                lineWidth: activeDateTimePicker == .time ? 1.5 : 1
                                            )
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    if activeDateTimePicker == .date {
                        DatePicker(
                            "",
                            selection: $occurredAt,
                            displayedComponents: .date
                        )
                        .datePickerStyle(.graphical)
                        .labelsHidden()
                        .tint(KosFlowColors.accentPrimary)
                        .padding(8)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(KosFlowColors.bgInset)
                        )
                        .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                    } else if activeDateTimePicker == .time {
                        DatePicker(
                            "",
                            selection: $occurredAt,
                            displayedComponents: .hourAndMinute
                        )
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                        .frame(height: 150)
                        .clipped()
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(KosFlowColors.bgInset)
                        )
                        .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                    }
                }

                KosFlowFieldDivider()

                VStack(alignment: .leading, spacing: 6) {
                    Text("Catatan")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(KosFlowColors.textSecondary)

                    TextField(
                        selectedCategoryName.map { "Mis. \($0) (opsional)" } ?? "Catatan transaksi (opsional)",
                        text: $note
                    )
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
            if selectedWalletId.isEmpty {
                selectedWalletId = viewModel.wallets.first(where: { $0.isDefault })?.id
                    ?? viewModel.wallets.first?.id
                    ?? ""
            }
        }
        .task {
            if viewModel.categories.isEmpty || viewModel.wallets.isEmpty {
                await viewModel.load()
                if selectedWalletId.isEmpty {
                    selectedWalletId = viewModel.wallets.first(where: { $0.isDefault })?.id
                        ?? viewModel.wallets.first?.id
                        ?? ""
                }
            }
        }
    }

    private func formattedDateLabel(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "id_ID")
        formatter.dateFormat = "EEE, d MMM yyyy"
        return formatter.string(from: date)
    }

    private func formattedTimeLabel(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "id_ID")
        formatter.dateFormat = "HH.mm"
        return formatter.string(from: date)
    }

    private func save() async {
        guard let amountIdr = Int64(amountText),
              amountIdr > 0,
              !selectedWalletId.isEmpty,
              availableCategories.isEmpty || selectedCategoryName != nil else {
            return
        }
        let resolvedCategoryId = selectedCategoryId
            ?? availableCategories.first(where: { $0.name == selectedCategoryName })?.categoryId
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalNote: String?
        if !trimmedNote.isEmpty {
            finalNote = trimmedNote
        } else if let selectedCategoryName {
            finalNote = selectedCategoryName
        } else {
            finalNote = nil
        }

        isSaving = true
        let ok = await viewModel.createPersonalTransaction(
            type: selectedType,
            walletId: selectedWalletId,
            toWalletId: nil,
            categoryId: resolvedCategoryId,
            amountIdr: amountIdr,
            note: finalNote,
            occurredAt: occurredAt
        )
        isSaving = false
        if ok {
            feedbackCenter.showSuccess(
                title: "Transaksi Tercatat",
                message: "\(selectedType.displayName) sebesar \(RupiahFormatter.string(from: amountIdr)) berhasil disimpan."
            )
            dismiss()
        }
    }
}
