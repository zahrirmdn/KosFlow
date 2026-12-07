import AppIntents
import Foundation

enum ShortcutTransactionKind: String, AppEnum {
    case expense
    case income

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Tipe Transaksi"

    static let caseDisplayRepresentations: [ShortcutTransactionKind: DisplayRepresentation] = [
        .expense: "Pengeluaran",
        .income: "Pemasukan",
    ]
}

enum ShortcutIntentError: LocalizedError {
    case notLoggedIn
    case invalidAmount
    case noMatchingSettlement(Int64)
    case notCreditor(String)

    var errorDescription: String? {
        switch self {
        case .notLoggedIn:
            return "Anda belum masuk ke akun KosFlow. Buka aplikasi KosFlow untuk login terlebih dahulu."
        case .invalidAmount:
            return "Nominal harus lebih besar dari Rp0."
        case .noMatchingSettlement(let amount):
            return "Tidak ditemukan tagihan pelunasan pending yang cocok dengan nominal \(IDRFormatter.format(amount))."
        case .notCreditor(let toName):
            return "Hanya \(toName) (penerima transfer) yang berhak mengonfirmasi pelunasan ini."
        }
    }
}

struct LogTransactionIntent: AppIntent {
    static let title: LocalizedStringResource = "Catat Transaksi KosFlow"
    static let description = IntentDescription(
        "Catat pemasukan atau pengeluaran cepat ke dompet default KosFlow tanpa membuka aplikasi."
    )
    static let openAppWhenRun: Bool = false

    @Parameter(title: "Tipe Transaksi", default: .expense)
    var type: ShortcutTransactionKind

    @Parameter(title: "Nominal (Rp)")
    var amountIdr: Int

    @Parameter(title: "Catatan")
    var note: String?

    init() {}

    init(type: ShortcutTransactionKind, amountIdr: Int, note: String? = nil) {
        self.type = type
        self.amountIdr = amountIdr
        self.note = note
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard KeychainManager.shared.getAccessToken() != nil else {
            throw ShortcutIntentError.notLoggedIn
        }
        guard amountIdr > 0 else {
            throw ShortcutIntentError.invalidAmount
        }

        let amount = Int64(amountIdr)
        let txType: TransactionType = (type == .income) ? .income : .expense

        let request = CreateTransactionRequest(
            type: txType,
            walletId: nil,
            useDefaultWallet: true,
            toWalletId: nil,
            categoryId: nil,
            groupId: nil,
            totalAmountIdr: amount,
            note: note?.trimmingCharacters(in: .whitespacesAndNewlines),
            source: .shortcut,
            idempotencyKey: UUID().uuidString,
            occurredAt: nil,
            splitMethod: nil,
            participantMemberIds: nil,
            exactAllocations: nil
        )

        let response = try await APIClient.shared.createTransaction(request)
        let label = (type == .income) ? "Pemasukan" : "Pengeluaran"
        let formattedAmount = IDRFormatter.format(amount)
        let formattedBalance = IDRFormatter.format(response.walletBalanceIdr)

        return .result(
            dialog: "\(label) \(formattedAmount) tercatat ke dompet default. Saldo sekarang: \(formattedBalance)."
        )
    }
}
