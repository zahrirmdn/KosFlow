import SwiftUI

struct DashboardView: View {
    let session: SessionViewModel
    @State private var viewModel = DashboardViewModel()
    @State private var showWalletsSheet = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let errorMessage = viewModel.errorMessage {
                        ErrorBannerView(message: errorMessage)
                    }

                    // Total Saldo Dompet
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Total Saldo Dompet", systemImage: "wallet.pass.fill")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.white.opacity(0.9))
                            Spacer()
                            if let period = viewModel.summary?.periodMonth {
                                Text(period)
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(.white.opacity(0.2))
                                    .clipShape(Capsule())
                                    .foregroundStyle(.white)
                            }
                        }

                        Text(IDRFormatter.format(viewModel.summary?.totalWalletBalanceIdr ?? 0))
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)

                        HStack(spacing: 12) {
                            Text("\(viewModel.wallets.count) dompet aktif")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.85))
                            Spacer()
                            Button {
                                showWalletsSheet = true
                            } label: {
                                Text("Kelola Dompet")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(.white.opacity(0.22))
                                    .clipShape(Capsule())
                                    .foregroundStyle(.white)
                            }
                        }
                    }
                    .padding(18)
                    .background(
                        LinearGradient(
                            colors: [.teal, .cyan.opacity(0.85)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 18))

                    // Pemasukan & Beban Pengeluaran Pribadi
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        SummaryMetricCard(
                            title: "Pemasukan",
                            amountIdr: viewModel.summary?.monthlyIncomeIdr ?? 0,
                            systemImage: "arrow.down.left.circle.fill",
                            tint: .green
                        )

                        SummaryMetricCard(
                            title: "Beban Pengeluaran Pribadi",
                            amountIdr: viewModel.summary?.monthlyExpenseIdr ?? 0,
                            systemImage: "arrow.up.right.circle.fill",
                            tint: .pink
                        )
                    }

                    // Total Piutang & Total Utang Kos
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        SummaryMetricCard(
                            title: "Total Piutang",
                            amountIdr: viewModel.summary?.totalReceivableIdr ?? 0,
                            systemImage: "hand.thumbsup.circle.fill",
                            tint: .blue
                        )

                        SummaryMetricCard(
                            title: "Total Utang",
                            amountIdr: viewModel.summary?.totalPayableIdr ?? 0,
                            systemImage: "exclamationmark.circle.fill",
                            tint: .orange
                        )
                    }

                    // Arus Kas Bersih
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Arus Kas Bersih Bulan Ini")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            let net = viewModel.summary?.netCashflowIdr ?? 0
                            Text(IDRFormatter.format(net))
                                .font(.title3.bold())
                                .foregroundStyle(net >= 0 ? Color.green : Color.red)
                        }
                        Spacer()
                        Image(systemName: "chart.line.uptrend.xyaxis")
                            .font(.title2)
                            .foregroundStyle(.teal)
                    }
                    .padding()
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 14))

                    // Dompet Preview
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Dompet Saya")
                                .font(.headline)
                            Spacer()
                            Button("Lihat Semua") {
                                showWalletsSheet = true
                            }
                            .font(.subheadline)
                        }

                        if viewModel.wallets.isEmpty {
                            Text("Belum ada dompet. Tambahkan dompet untuk mulai mencatat transaksi.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 8)
                        } else {
                            ForEach(viewModel.wallets.prefix(3)) { wallet in
                                HStack {
                                    Image(systemName: wallet.type.systemImage)
                                        .foregroundStyle(.teal)
                                        .frame(width: 28)
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(wallet.name)
                                                .font(.subheadline.weight(.medium))
                                            if wallet.isDefault {
                                                Text("Default")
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
                                .padding(.vertical, 4)
                            }
                        }
                    }
                    .padding()
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Halo, \(session.userName)")
            .refreshable {
                await viewModel.load()
            }
            .task {
                await viewModel.load()
            }
            .sheet(isPresented: $showWalletsSheet, onDismiss: {
                Task { await viewModel.load() }
            }) {
                NavigationStack {
                    WalletsView()
                }
            }
        }
    }
}

struct SummaryMetricCard: View {
    let title: String
    let amountIdr: Int64
    let systemImage: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: systemImage)
                    .foregroundStyle(tint)
                Spacer()
            }
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Text(IDRFormatter.format(amountIdr))
                .font(.headline.bold())
                .minimumScaleFactor(0.75)
                .lineLimit(1)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

struct ErrorBannerView: View {
    let message: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.footnote)
            Spacer()
        }
        .padding(12)
        .background(Color.orange.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
