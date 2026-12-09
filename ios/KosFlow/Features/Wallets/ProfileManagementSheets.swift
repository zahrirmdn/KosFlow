import SwiftUI
import UIKit

// MARK: - Native Share Sheet Wrapper

struct ActivityShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - CSV Parser Helper

enum CSVImportParser {
    static func parse(csvText: String) -> [ImportTransactionRowRequest] {
        let lines = csvText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard !lines.isEmpty else { return [] }

        let firstCols = splitCsvLine(lines[0]).map { $0.lowercased() }
        let hasHeader = firstCols.contains(where: { $0.contains("date") || $0.contains("tanggal") || $0.contains("amount") || $0.contains("type") })

        let colMap = buildColumnMap(headerCols: hasHeader ? firstCols : nil)
        let dataLines = hasHeader ? Array(lines.dropFirst()) : lines

        var parsedRows: [ImportTransactionRowRequest] = []
        for (idx, line) in dataLines.enumerated() {
            if parsedRows.count >= 500 { break }
            let cols = splitCsvLine(line)
            guard cols.count >= 3 else { continue }

            let rawDate = stripFormulaEscape(value(in: cols, at: colMap.dateIndex) ?? todayIsoDate())
            let rawType = stripFormulaEscape(value(in: cols, at: colMap.typeIndex) ?? "expense").lowercased()
            let mappedType = (rawType == "income" || rawType == "pemasukan") ? "income" : "expense"

            let rawAmount = stripFormulaEscape(value(in: cols, at: colMap.amountIndex) ?? "0")
            let digitsOnly = rawAmount.filter(\.isNumber)
            guard let amount = Int64(digitsOnly), amount > 0 else { continue }

            let categoryName = colMap.categoryIndex.flatMap { value(in: cols, at: $0) }.map(stripFormulaEscape)
            let walletName = colMap.walletIndex.flatMap { value(in: cols, at: $0) }.map(stripFormulaEscape)
            let note = colMap.noteIndex.flatMap { value(in: cols, at: $0) }.map(stripFormulaEscape)

            parsedRows.append(
                ImportTransactionRowRequest(
                    rowIndex: idx + 1,
                    occurredAt: rawDate,
                    type: mappedType,
                    amountIdr: amount,
                    walletId: nil,
                    walletName: walletName?.isEmpty == true ? nil : walletName,
                    categoryId: nil,
                    categoryName: categoryName?.isEmpty == true ? nil : categoryName,
                    note: note?.isEmpty == true ? nil : note
                )
            )
        }

        return parsedRows
    }

    private struct ColumnMap {
        let dateIndex: Int
        let typeIndex: Int
        let categoryIndex: Int?
        let walletIndex: Int?
        let amountIndex: Int
        let noteIndex: Int?
    }

    private static func buildColumnMap(headerCols: [String]?) -> ColumnMap {
        guard let headerCols else {
            // Default positional format: date,type,category,wallet,total_amount_idr,personal_share_idr,note
            return ColumnMap(
                dateIndex: 0,
                typeIndex: 1,
                categoryIndex: 2,
                walletIndex: 3,
                amountIndex: 4,
                noteIndex: 6
            )
        }

        let dateIdx = headerCols.firstIndex(where: { $0 == "date" || $0 == "tanggal" }) ?? 0
        let typeIdx = headerCols.firstIndex(where: { $0 == "type" || $0 == "tipe" }) ?? 1
        let categoryIdx = headerCols.firstIndex(where: { $0 == "category" || $0 == "kategori" })
        let walletIdx = headerCols.firstIndex(where: { $0 == "wallet" || $0 == "dompet" })
        let amountIdx =
            headerCols.firstIndex(where: { $0 == "total_amount_idr" || $0 == "amount_idr" || $0 == "amount" || $0 == "nominal" })
            ?? min(4, max(headerCols.count - 1, 0))
        let noteIdx = headerCols.firstIndex(where: { $0 == "note" || $0 == "catatan" })

        return ColumnMap(
            dateIndex: dateIdx,
            typeIndex: typeIdx,
            categoryIndex: categoryIdx,
            walletIndex: walletIdx,
            amountIndex: amountIdx,
            noteIndex: noteIdx
        )
    }

    private static func value(in cols: [String], at index: Int) -> String? {
        guard index >= 0 && index < cols.count else { return nil }
        return cols[index].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func stripFormulaEscape(_ text: String) -> String {
        if text.hasPrefix("'") && text.count > 1 {
            let next = text[text.index(after: text.startIndex)]
            if ["=", "+", "-", "@"].contains(next) {
                return String(text.dropFirst())
            }
        }
        return text
    }

    private static func todayIsoDate() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    private static func splitCsvLine(_ line: String) -> [String] {
        var result: [String] = []
        var current = ""
        var inQuotes = false
        var iterator = line.makeIterator()

        while let ch = iterator.next() {
            if ch == "\"" {
                inQuotes.toggle()
            } else if ch == "," && !inQuotes {
                result.append(current)
                current = ""
            } else {
                current.append(ch)
            }
        }
        result.append(current)
        return result
    }
}

// MARK: - Sheet 1: Payday Day Picker (1..28)

struct PaydayDayPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let session: SessionViewModel

    @State private var selectedDay: Int
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(session: SessionViewModel) {
        self.session = session
        self._selectedDay = State(initialValue: session.paydayDay)
    }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 7)

    var body: some View {
        KosFlowSheetScaffold(
            title: "Awal Siklus Gajian",
            onClose: { dismiss() },
            errorMessage: errorMessage,
            primaryTitle: "Simpan Tanggal \(selectedDay)",
            primaryStyle: .accent,
            isPrimaryLoading: isSaving,
            isPrimaryDisabled: false,
            onPrimaryTap: {
                Task { await savePayday() }
            }
        ) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Siklus Anggaran Custom")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)

                Text("Pilih tanggal mulai periode keuangan setiap bulan (1 sampai 28). Beranda, anggaran 5-bucket, dan analitik akan otomatis menyesuaikan rentang tanggal ini.")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)

                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(1...28, id: \.self) { day in
                        let isSelected = selectedDay == day
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                                selectedDay = day
                            }
                        } label: {
                            Text("\(day)")
                                .font(.system(size: 15, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(isSelected ? Color.white : KosFlowColors.textPrimary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(isSelected ? KosFlowColors.accentPrimary : KosFlowColors.bgInset)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .stroke(isSelected ? KosFlowColors.accentPrimary : KosFlowColors.borderSubtle, lineWidth: 1)
                                        )
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 4)
            }
            .kosFlowCard(radius: 20, padding: 18)
        }
    }

    private func savePayday() async {
        errorMessage = nil
        isSaving = true
        defer { isSaving = false }

        do {
            let updated = try await APIClient.shared.updateMe(
                UpdateMeRequest(
                    displayName: nil,
                    paymentAccountInfo: nil,
                    paydayDay: selectedDay
                )
            )
            session.applyUserProfile(updated)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Sheet 2: CSV Import Preview Sheet

struct CSVImportPreviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    let rows: [ImportTransactionRowRequest]
    let wallets: [WalletDTO]
    let onImported: (Int) -> Void

    @State private var selectedWalletId: String = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    private var totalVolumeIdr: Int64 {
        rows.reduce(0) { $0 + $1.amountIdr }
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: "Pratinjau Impor CSV",
            onClose: { dismiss() },
            errorMessage: errorMessage,
            primaryTitle: "Impor \(rows.count) Transaksi",
            primaryStyle: .accent,
            isPrimaryLoading: isSubmitting,
            isPrimaryDisabled: rows.isEmpty || wallets.isEmpty,
            onPrimaryTap: {
                Task { await performImport() }
            }
        ) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(rows.count) baris siap diimpor")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(KosFlowColors.textPrimary)
                        Text("Total volume: \(RupiahFormatter.string(from: totalVolumeIdr))")
                            .font(.system(size: 13, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(KosFlowColors.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "tablecells.badge.ellipsis")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(KosFlowColors.accentPrimary)
                }
            }
            .kosFlowCard(radius: 20, padding: 18)

            if !wallets.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    KosFlowWalletChipSelector(
                        title: "Dompet Default Baris Impor",
                        wallets: wallets,
                        selectedWalletId: $selectedWalletId
                    )
                    Text("Digunakan jika kolom dompet di CSV kosong atau tidak cocok.")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(KosFlowColors.textSecondary)
                }
                .kosFlowCard(radius: 20, padding: 18)
            }

            if rows.isEmpty {
                KosFlowEmptyStateCard(
                    icon: "doc.text.magnifyingglass",
                    title: "Tidak Ada Baris Valid",
                    message: "Pastikan file CSV memiliki kolom tanggal, tipe (income/expense), dan nominal angka."
                )
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Sampel Data (\(min(rows.count, 30)) teratas)")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textSecondary)

                    ForEach(Array(rows.prefix(30))) { row in
                        HStack(spacing: 12) {
                            let isIncome = row.type == "income"
                            ZStack {
                                Circle()
                                    .fill((isIncome ? KosFlowColors.semanticSuccess : KosFlowColors.accentPrimary).opacity(0.12))
                                    .frame(width: 36, height: 36)
                                Image(systemName: isIncome ? "arrow.down.left" : "arrow.up.right")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(isIncome ? KosFlowColors.semanticSuccess : KosFlowColors.accentPrimary)
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.note ?? row.categoryName ?? (isIncome ? "Pemasukan" : "Pengeluaran"))
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(KosFlowColors.textPrimary)
                                    .lineLimit(1)

                                Text("\(row.occurredAt) • \(row.walletName ?? "Default")")
                                    .font(.system(size: 12, weight: .regular))
                                    .foregroundStyle(KosFlowColors.textSecondary)
                                    .lineLimit(1)
                            }

                            Spacer()

                            Text((isIncome ? "+" : "-") + RupiahFormatter.string(from: row.amountIdr))
                                .font(.system(size: 14, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(isIncome ? KosFlowColors.semanticSuccess : KosFlowColors.textPrimary)
                        }
                        .padding(.vertical, 4)

                        if row.id != rows.prefix(30).last?.id {
                            Rectangle()
                                .fill(KosFlowColors.borderSubtle)
                                .frame(height: 1)
                        }
                    }
                }
                .kosFlowCard(radius: 20, padding: 18)
            }
        }
        .onAppear {
            if selectedWalletId.isEmpty {
                selectedWalletId = wallets.first(where: { $0.isDefault })?.id ?? wallets.first?.id ?? ""
            }
        }
    }

    private func performImport() async {
        errorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }

        do {
            let response = try await APIClient.shared.importTransactions(
                ImportTransactionsRequest(
                    defaultWalletId: selectedWalletId.isEmpty ? nil : selectedWalletId,
                    rows: rows
                )
            )
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            onImported(response.importedCount)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Sheet 3: Delete Account (2-Step Permanent Deletion)

struct DeleteAccountSheet: View {
    @Environment(\.dismiss) private var dismiss
    let session: SessionViewModel

    @State private var confirmationText: String = ""
    @State private var isDeleting = false
    @State private var errorMessage: String?

    private var canSubmit: Bool {
        confirmationText.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "HAPUS"
    }

    var body: some View {
        KosFlowSheetScaffold(
            title: "Hapus Akun Permanen",
            onClose: { dismiss() },
            errorMessage: errorMessage,
            primaryTitle: "Hapus Akun Secara Permanen",
            primaryStyle: .dark,
            isPrimaryLoading: isDeleting,
            isPrimaryDisabled: !canSubmit,
            onPrimaryTap: {
                Task { await executeDelete() }
            }
        ) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(KosFlowColors.semanticDanger.opacity(0.14))
                            .frame(width: 42, height: 42)
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(KosFlowColors.semanticDanger)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tindakan Tidak Dapat Dibatalkan")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(KosFlowColors.semanticDanger)
                        Text("Pastikan semua saldo grup kos sudah lunas (Rp0).")
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(KosFlowColors.textSecondary)
                    }
                }

                Rectangle()
                    .fill(KosFlowColors.borderSubtle)
                    .frame(height: 1)

                bulletRow("Seluruh dompet, transaksi pribadi, anggaran, tagihan, dan target tabungan Anda akan dihapus permanen.")
                bulletRow("Catatan patungan historis pada grup kos bersama teman akan dianonimkan menjadi \"Mantan Anggota\".")
                bulletRow("Jika masih ada utang atau piutang grup yang belum Rp0, penghapusan akun akan ditolak otomatis.")
            }
            .kosFlowCard(radius: 20, padding: 18)

            VStack(alignment: .leading, spacing: 10) {
                Text("Konfirmasi Keamanan")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textPrimary)

                Text("Ketik HAPUS di bawah ini untuk mengonfirmasi penghapusan akun \(session.userName).")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)

                TextField("Ketik HAPUS", text: $confirmationText)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .font(.system(size: 16, weight: .semibold))
                    .padding(14)
                    .background(KosFlowColors.bgInset)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                    )
            }
            .kosFlowCard(radius: 20, padding: 18)
        }
    }

    private func bulletRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "circle.fill")
                .font(.system(size: 5))
                .foregroundStyle(KosFlowColors.textSecondary)
                .padding(.top, 6)
            Text(text)
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(KosFlowColors.textSecondary)
        }
    }

    private func executeDelete() async {
        errorMessage = nil
        isDeleting = true
        defer { isDeleting = false }

        do {
            _ = try await APIClient.shared.deleteAccount()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            session.signOut()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
