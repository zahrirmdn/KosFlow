import SwiftUI

struct WalletsView: View {
    @State private var viewModel = WalletsViewModel()
    @State private var showAddSheet = false

    var body: some View {
        List {
            if let errorMessage = viewModel.errorMessage {
                Section {
                    ErrorBannerView(message: errorMessage)
                }
            }

            if viewModel.wallets.isEmpty && !viewModel.isLoading {
                ContentUnavailableView(
                    "Belum Ada Dompet",
                    systemImage: "wallet.pass",
                    description: Text("Tambahkan dompet Tunai, Bank, atau E-Wallet untuk mencatat saldo Anda.")
                )
            } else {
                ForEach(viewModel.wallets) { wallet in
                    HStack(spacing: 12) {
                        Image(systemName: wallet.type.systemImage)
                            .font(.title3)
                            .foregroundStyle(.teal)
                            .frame(width: 30)

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(wallet.name)
                                    .font(.headline)
                                if wallet.isDefault {
                                    Text("Default Shortcut")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.teal.opacity(0.15))
                                        .foregroundStyle(.teal)
                                        .clipShape(Capsule())
                                }
                            }
                            Text(wallet.type.displayName)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Text(IDRFormatter.format(wallet.balanceIdr))
                            .font(.subheadline.weight(.semibold))
                    }
                    .swipeActions(edge: .trailing) {
                        if !wallet.isDefault {
                            Button("Jadikan Default") {
                                Task { await viewModel.setDefaultWallet(wallet) }
                            }
                            .tint(.teal)
                        }
                    }
                }
            }
        }
        .navigationTitle("Dompet Saya")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showAddSheet = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .refreshable {
            await viewModel.load()
        }
        .task {
            await viewModel.load()
        }
        .sheet(isPresented: $showAddSheet) {
            AddWalletSheet(viewModel: viewModel)
        }
    }
}

struct AddWalletSheet: View {
    @Environment(\.dismiss) private var dismiss
    let viewModel: WalletsViewModel

    @State private var name: String = ""
    @State private var type: WalletType = .bank
    @State private var initialBalanceText: String = "0"
    @State private var isDefault: Bool = false
    @State private var isSaving: Bool = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Detail Dompet") {
                    TextField("Nama Dompet (mis. BCA, GoPay, Cash)", text: $name)

                    Picker("Jenis Dompet", selection: $type) {
                        ForEach(WalletType.allCases) { walletType in
                            Text(walletType.displayName).tag(walletType)
                        }
                    }

                    TextField("Saldo Awal (Rp)", text: $initialBalanceText)
                        .keyboardType(.numberPad)
                }

                Section {
                    Toggle("Jadikan Dompet Default (Apple Shortcuts)", isOn: $isDefault)
                } footer: {
                    Text("Dompet default digunakan otomatis saat Anda mencatat transaksi lewat Apple Shortcuts.")
                }
            }
            .navigationTitle("Tambah Dompet")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Batal") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Simpan") {
                        Task { await save() }
                    }
                    .disabled(isSaving || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func save() async {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let initialBalance = Int64(initialBalanceText) ?? 0
        isSaving = true
        let ok = await viewModel.createWallet(
            name: trimmed,
            type: type,
            initialBalanceIdr: initialBalance,
            isDefault: isDefault
        )
        isSaving = false
        if ok { dismiss() }
    }
}
