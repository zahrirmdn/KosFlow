import AppIntents
import Foundation
import UniformTypeIdentifiers

struct VerifyTransferIntent: AppIntent {
    static let title: LocalizedStringResource = "Verifikasi Bukti Transfer KosFlow"
    static let description = IntentDescription(
        "Ekstrak nominal bukti transfer dengan Apple Vision OCR, cocokkan tagihan pending, lalu konfirmasi pelunasan dengan 1-tap."
    )
    static let openAppWhenRun: Bool = false

    @Parameter(
        title: "Gambar Bukti Transfer",
        supportedTypeIdentifiers: ["public.image"]
    )
    var receiptImage: IntentFile

    init() {}

    init(receiptImage: IntentFile) {
        self.receiptImage = receiptImage
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard KeychainManager.shared.getAccessToken() != nil else {
            throw ShortcutIntentError.notLoggedIn
        }

        // 1. On-device Vision OCR extraction
        let ocrResult = try await TransferOCRParser.parse(imageData: receiptImage.data)

        // 2. Match extracted amount against pending group settlements
        let candidates = try await APIClient.shared.matchSettlementCandidates(
            amountIdr: ocrResult.extractedAmountIdr
        )

        let bestCandidate =
            candidates.exactMatches.first(where: { $0.viewerRole == .creditor })
            ?? candidates.exactMatches.first
            ?? candidates.nearMatches.first(where: { $0.viewerRole == .creditor })
            ?? candidates.nearMatches.first

        guard let candidate = bestCandidate else {
            throw ShortcutIntentError.noMatchingSettlement(ocrResult.extractedAmountIdr)
        }

        guard candidate.viewerRole == .creditor else {
            throw ShortcutIntentError.notCreditor(candidate.toDisplayName)
        }

        let formattedOcr = IDRFormatter.format(ocrResult.extractedAmountIdr)
        let formattedSettlement = IDRFormatter.format(candidate.settlement.amountIdr)

        // 3. Mandatory 1-tap human-in-the-loop confirmation before mutating balance
        try await requestConfirmation(
            result: .result(
                dialog: "Terdeteksi transfer \(formattedOcr). Konfirmasi pelunasan \(formattedSettlement) dari \(candidate.fromDisplayName) di grup \(candidate.groupName)?"
            )
        )

        // 4. Execute atomic settlement confirmation on backend
        let confirmed = try await APIClient.shared.confirmSettlement(
            settlementId: candidate.settlement.id
        )

        return .result(
            dialog: "Pelunasan \(IDRFormatter.format(confirmed.settlement.amountIdr)) dari \(candidate.fromDisplayName) berhasil dikonfirmasi."
        )
    }
}
