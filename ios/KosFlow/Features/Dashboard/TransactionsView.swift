import SwiftUI

struct TransactionsView: View {
    @State private var viewModel = TransactionsViewModel()
    @State private var showCreateSheet = false

    var body: some View {
        NavigationStack {
            List {
                if let errorMessage = viewModel.errorMessage {
                    Section {
                        ErrorBannerView(message: errorMessage)
                    }
                }

                if viewModel.transactions.isEmpty && !viewModel.isLoading {
                    ContentUnavailableView(
                        "Belum Ada Transaksi",
                        systemImage: "tray",
                        description: Text("Catat pemasukan, pengeluaran, transfer, atau patungan kos.")
                    )
                } else {
                    ForEach(viewModel.transactions) { tx in
                        HStack(spacing: 12) {
                            Image(systemName: iconFor(tx.type))
                                .font(.title3)
                                .foregroundStyle(colorFor(tx.type))
                                .frame(width: 32)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(tx.note ?? tx.type.displayName)
                                    .font(.subheadline.weight(.medium))
                                HStack(spacing: 6) {
                                    Text(tx.type.displayName)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    if tx.source == .shortcut {
                                        Text("Shortcut")
                                            .font(.caption2.weight(.semibold))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.teal.opacity(0.15))
                                            .foregroundStyle(.teal)
                                            .clipShape(Capsule())
                                    }
                                }
                            }

                            Spacer()

                            VStack(alignment: .trailing, spacing: 2) {
                                Text(formattedPrefix(tx.type) + IDRFormatter.format(tx.totalAmountIdr))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(colorFor(tx.type))
                                if tx.type == .groupSplit {
                                    Text("Porsi: \(IDRFormatter.format(tx.personalShareIdr))")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .navigationTitle("Transaksi")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showCreateSheet = true
                    } label: {
                        Image(systemName: "plus")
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
            .sheet(isPresented: $showCreateSheet) {
                CreateTransactionSheet(viewModel: viewModel)
            }
        }
    }

    private func iconFor(_ type: TransactionType) -> String {
        switch type {
        case .income: return "arrow.down.left.circle.fill"
        case .expense: return "arrow.up.right.circle.fill"
        case .transfer: return "arrow.left.arrow.right.circle.fill"
        case .groupSplit: return "person.2.circle.fill"
        }
    }

    private func colorFor(_ type: TransactionType) -> Color {
        switch type {
        case .income: return .green
        case .expense: return .pink
        case .transfer: return .blue
        case .groupSplit: return .orange
        }
    }

    private func formattedPrefix(_ type: TransactionType) -> String {
        switch type {
        case .income: return "+"
        case .expense, .groupSplit: return "-"
        case .transfer: return ""
        }
    }
}

struct CreateTransactionSheet: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: TransactionsViewModel

    @State private var selectedType: TransactionType = .expense
    @State private var selectedWalletId: String = ""
    @State private var selectedToWalletId: String = ""
    @State private var amountText: String = ""
    @State private var note: String = ""
    @State private var isSaving = false

    private let personalTypes: [TransactionType] = [.expense, .income, .transfer]

    var body: some View {
        NavigationStack {
            Form {
                Picker("Tipe", selection: $selectedType) {
                    ForEach(personalTypes, id: \.self) { type in
                        Text(type.displayName).tag(type)
                    }
                }
                .pickerStyle(.segmented)

                Picker("Dompet Sumber", selection: $selectedWalletId) {
                    ForEach(viewModel.wallets) { wallet in
                        Text("\(wallet.name) (\(IDRFormatter.format(wallet.balanceIdr)))")
                            .tag(wallet.id)
                    }
                }

                if selectedType == .transfer {
                    Picker("Dompet Tujuan", selection: $selectedToWalletId) {
                        ForEach(viewModel.wallets.filter { $0.id != selectedWalletId }) { wallet in
                            Text(wallet.name).tag(wallet.id)
                        }
                    }
                }

                TextField("Nominal (Rp)", text: $amountText)
                    .keyboardType(.numberPad)

                TextField("Catatan (opsional)", text: $note)
            }
            .navigationTitle("Catat Transaksi")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Batal") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Simpan") {
                        Task { await save() }
                    }
                    .disabled(isSaving || Int64(amountText) == nil)
                }
            }
            .onAppear {
                if selectedWalletId.isEmpty {
                    selectedWalletId = viewModel.wallets.first(where: { $0.isDefault })?.id
                        ?? viewModel.wallets.first?.id
                        ?? ""
                }
                if selectedToWalletId.isEmpty {
                    selectedToWalletId = viewModel.wallets.first(where: { $0.id != selectedWalletId })?.id ?? ""
                }
            }
        }
    }

    private func save() async {
        guard let amountIdr = Int64(amountText), amountIdr > 0, !selectedWalletId.isEmpty else {
            return
        }
        isSaving = true
        let ok = await viewModel.createPersonalTransaction(
            type: selectedType,
            walletId: selectedWalletId,
            toWalletId: selectedType == .transfer ? selectedToWalletId : nil,
            amountIdr: amountIdr,
            note: note
        )
        isSaving = false
        if ok { dismiss() }
    }
}
