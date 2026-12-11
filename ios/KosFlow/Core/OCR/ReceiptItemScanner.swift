import Foundation
import ImageIO
import Vision

struct ScannedReceiptItem: Identifiable, Hashable, Sendable {
    let id: UUID
    var name: String
    var quantity: Int
    var unitPriceIdr: Int64
    var subtotalIdr: Int64
    var assignedMemberId: String?

    init(
        id: UUID = UUID(),
        name: String,
        quantity: Int = 1,
        unitPriceIdr: Int64,
        subtotalIdr: Int64,
        assignedMemberId: String? = nil
    ) {
        self.id = id
        self.name = name
        self.quantity = max(1, quantity)
        self.unitPriceIdr = max(0, unitPriceIdr)
        self.subtotalIdr = max(0, subtotalIdr)
        self.assignedMemberId = assignedMemberId
    }
}

struct ScannedReceiptResult: Sendable {
    let items: [ScannedReceiptItem]
    let detectedTotalIdr: Int64
    let rawItemsSumIdr: Int64
    let adjustmentSummary: String?
    let detectedDate: Date?

    init(
        items: [ScannedReceiptItem],
        detectedTotalIdr: Int64,
        rawItemsSumIdr: Int64 = 0,
        adjustmentSummary: String? = nil,
        detectedDate: Date? = nil
    ) {
        self.items = items
        self.detectedTotalIdr = detectedTotalIdr
        self.rawItemsSumIdr = rawItemsSumIdr
        self.adjustmentSummary = adjustmentSummary
        self.detectedDate = detectedDate
    }
}

enum ExpenseCategorySuggestion: String, Sendable {
    case foodAndDrink
    case transport
    case shopping
    case bills
    case other
}

struct PersonalReceiptScanResult: Sendable {
    let detectedTotalIdr: Int64
    let items: [ScannedReceiptItem]
    let suggestedCategory: ExpenseCategorySuggestion
    let detectedDate: Date?
    let rawLines: [String]
}

enum ReceiptItemScanError: LocalizedError, Sendable {
    case invalidImageData
    case noItemsDetected

    var errorDescription: String? {
        switch self {
        case .invalidImageData:
            return "Gambar struk tidak dapat dibaca."
        case .noItemsDetected:
            return "Tidak ada baris item barang yang terdeteksi. Anda dapat menambahkannya secara manual."
        }
    }
}

/// On-device itemized receipt scanner powered by Apple Vision (`VNRecognizeTextRequest`).
/// Groups text boxes by normalized Y-coordinate rows so left-aligned item names and right-aligned
/// Rupiah prices on the same printed line are merged cleanly.
enum ReceiptItemScanner {
    private struct BoxObservation: Sendable {
        let text: String
        let minX: CGFloat
        let midY: CGFloat
        let height: CGFloat
    }

    private static let nonItemKeywords: [String] = [
        "paid", "lunas",
        "subtotal", "sub total", "sub-total", "total sum",
        "total harus dibayar", "grand total", "total bayar", "total pembayaran",
        "total tagihan", "jumlah dibayar", "net total", "nett total",
        "total item", "total qty", "total menu", "total belanja", "total",
        "voucher", "diskon", "discount", "trunc", "potongan", "hemat",
        "biaya pengiriman", "pengiriman", "ongkir", "biaya layanan", "layanan", "service",
        "pajak", "ppn", "pb1", "tax", "sudah termasuk pajak", "termasuk pajak",
        "cash", "tunai", "jml", "jumlah", "kembalian", "kembali", "change",
        "pembayaran", "spaylater", "gopay", "ovo", "dana", "qris", "shopeepay",
        "debit", "kredit", "credit", "admin", "biaya admin", "biaya transaksi",
        "no. pesanan", "no pesanan", "order id", "waktu", "catatan", "note",
        "terima kasih", "thank you", "kasir", "cashier",
        "ref.", "ref ", "no. ref", "referensi", "invoice", "struk",
        "member", "poin", "point", "telp", "no. telp", "whatsapp", "npwp", "barcode",
        "wib", "wita", "wit", "tanggal", "tgl",
        "mandiri", "livin", "bca", "bri", "bni", "brimo", "seabank", "jago",
        "rekening", "sumber dana", "penerima", "pengirim", "nns", "rrn", "mid", "tid",
    ]

    private static let transferReceiptIndicators: [String] = [
        "livin", "mandiri", "mybca", "m-banking", "mobile banking", "brimo", "bni mobile",
        "seabank", "bank jago", "transaksi berhasil", "transfer berhasil",
        "pembayaran berhasil", "pembelian berhasil", "ref. no", "no. ref",
        "no. referensi", "nomor referensi", "sumber dana", "rekening tujuan",
        "rekening asal", "detail transaksi", "biaya transaksi",
    ]

    private static let priorityOneTotalLabels: [String] = [
        "total harus dibayar",
        "grand total",
        "total pembayaran",
        "total bayar",
        "total tagihan",
        "jumlah dibayar",
        "nett total",
        "net total",
        "lunas",
    ]

    private static let ignoredTotalLines: [String] = [
        "total sum",
        "subtotal",
        "sub total",
        "sub-total",
        "total item",
        "total qty",
        "total menu",
        "total diskon",
        "total hemat",
        "total potongan",
    ]

    private static let blockedNoiseRowTerms: [String] = [
        "no. pesanan",
        "no pesanan",
        "order id",
        "npwp",
        "barcode",
        "telp",
        "no. telp",
        "whatsapp",
        "wa:",
        "wa ",
    ]

    private static let blockedAmountRows: [String] = [
        "kembalian",
        "kembali",
        "change",
        "tunai",
        "cash",
        "diskon",
        "discount",
        "voucher",
        "potongan",
        "hemat",
    ]

    static func scan(imageData: Data) async throws -> ScannedReceiptResult {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else {
            throw ReceiptItemScanError.invalidImageData
        }

        let boxes = try await recognizeBoxes(from: cgImage)
        let rows = clusterObservationsIntoRows(boxes)
        return parseClusteredRows(rows)
    }

    static func parseClusteredRows(_ rows: [String]) -> ScannedReceiptResult {
        var rawItems: [ScannedReceiptItem] = []

        for rawRow in rows {
            let trimmed = rawRow.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.count >= 3 else { continue }
            let lower = trimmed.lowercased()

            // Skip metadata, timestamps, dates, barcodes, phone/order numbers
            if isNoiseMetadataRow(lower) { continue }
            if lower.range(of: #"\d{1,2}[:.]\d{2}[:.]\d{2}"#, options: .regularExpression) != nil { continue }
            if lower.range(of: #"\d{1,2}[/-]\d{1,2}[/-]\d{2,4}"#, options: .regularExpression) != nil { continue }

            guard let (namePart, priceIdr, isNegativeOrCrossed) = extractTrailingRupiahDetailed(from: trimmed),
                  !isNegativeOrCrossed,
                  priceIdr >= 500 && priceIdr <= 50_000_000
            else {
                continue
            }

            if containsWordKeyword(in: lower, keywords: nonItemKeywords) {
                continue
            }

            let cleanedName = cleanItemName(namePart)
            guard !cleanedName.isEmpty, cleanedName.rangeOfCharacter(from: .letters) != nil else {
                continue
            }

            let (finalName, qty) = extractQuantity(from: cleanedName)
            let unitPrice = qty > 1 ? (priceIdr / Int64(qty)) : priceIdr

            rawItems.append(
                ScannedReceiptItem(
                    name: finalName,
                    quantity: qty,
                    unitPriceIdr: unitPrice,
                    subtotalIdr: priceIdr,
                    assignedMemberId: nil
                )
            )
        }

        let rawItemsSum = rawItems.reduce(Int64(0)) { $0 + $1.subtotalIdr }
        let finalPaymentTotal = extractFinalPaymentTotal(from: rows)
        let resolvedTotal = finalPaymentTotal > 0 ? finalPaymentTotal : rawItemsSum

        let reconciled: (items: [ScannedReceiptItem], summary: String?)
        if resolvedTotal > 0 && !rawItems.isEmpty && rawItemsSum != resolvedTotal {
            reconciled = reconcileItems(rawItems, targetTotalIdr: resolvedTotal)
        } else {
            reconciled = (rawItems, nil)
        }

        let detectedDate = detectDate(from: rows)

        return ScannedReceiptResult(
            items: reconciled.items,
            detectedTotalIdr: resolvedTotal,
            rawItemsSumIdr: rawItemsSum,
            adjustmentSummary: reconciled.summary,
            detectedDate: detectedDate
        )
    }

    /// Scans a receipt or QRIS / m-banking screenshot for quick personal expense entry:
    /// extracts itemized lines, best final total amount, detected date, and category suggestion.
    /// Does NOT synthesize notes from noisy OCR lines.
    static func scanPersonalExpense(imageData: Data) async throws -> PersonalReceiptScanResult {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else {
            throw ReceiptItemScanError.invalidImageData
        }

        let boxes = try await recognizeBoxes(from: cgImage)
        let rows = clusterObservationsIntoRows(boxes)
        let isTransferReceipt = isBankOrWalletTransferReceipt(rows: rows)
        let itemized = isTransferReceipt
            ? ScannedReceiptResult(items: [], detectedTotalIdr: 0, detectedDate: detectDate(from: rows))
            : parseClusteredRows(rows)

        let priorityTotal = extractFinalPaymentTotal(from: rows)
        let safeRowsForTransfer = rows.filter { row in
            let lower = row.lowercased()
            return !isNoiseMetadataRow(lower) && !isBlockedTotalRow(lower)
        }
        let transferFallback = try? TransferOCRParser.parseLines(
            safeRowsForTransfer.isEmpty ? rows : safeRowsForTransfer
        )

        let resolvedTotal: Int64
        if priorityTotal > 0 {
            resolvedTotal = priorityTotal
        } else if isTransferReceipt || itemized.items.isEmpty {
            resolvedTotal = transferFallback?.extractedAmountIdr ?? itemized.detectedTotalIdr
        } else if itemized.detectedTotalIdr > 0 {
            resolvedTotal = itemized.detectedTotalIdr
        } else {
            resolvedTotal = transferFallback?.extractedAmountIdr ?? 0
        }

        let suggestion = suggestCategory(rows: rows)
        let detectedDate = itemized.detectedDate ?? detectDate(from: rows)

        return PersonalReceiptScanResult(
            detectedTotalIdr: resolvedTotal,
            items: itemized.items,
            suggestedCategory: suggestion,
            detectedDate: detectedDate,
            rawLines: rows
        )
    }

    // MARK: - Priority Final Payment Total Extraction

    static func extractFinalPaymentTotal(from rows: [String]) -> Int64 {
        var priority1Candidates: [(specificity: Int, index: Int, amount: Int64)] = []
        var priority2Candidates: [(index: Int, amount: Int64)] = []

        for idx in rows.indices {
            let trimmed = rows[idx].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let lower = trimmed.lowercased()

            if isNoiseMetadataRow(lower) { continue }

            // Check Priority 1: "sudah termasuk pajak" (same line or preceding line)
            if lower.contains("sudah termasuk pajak") || lower.contains("termasuk pajak") || lower.contains("incl. tax") {
                if let sameLineAmt = extractValidPositiveAmount(in: trimmed), sameLineAmt >= 500 {
                    priority1Candidates.append((specificity: 2, index: idx, amount: sameLineAmt))
                } else if idx > 0 {
                    let prev = rows[idx - 1]
                    let prevLower = prev.lowercased()
                    if !isNoiseMetadataRow(prevLower),
                       !isBlockedTotalRow(prevLower),
                       let prevAmt = extractValidPositiveAmount(in: prev),
                       prevAmt >= 500 {
                        priority1Candidates.append((specificity: 2, index: idx - 1, amount: prevAmt))
                    }
                }
                continue
            }

            if isBlockedTotalRow(lower) { continue }

            // Priority 1 labels
            if let specificity = matchedPriorityOneSpecificity(in: lower) {
                if let amount = extractAmountOnRowOrNext(rows: rows, index: idx), amount >= 500 {
                    priority1Candidates.append((specificity: specificity, index: idx, amount: amount))
                }
                continue
            }

            // Priority 2: "TOTAL" excluding false totals ("TOTAL SUM", "SUBTOTAL", "TOTAL ITEM", etc.)
            if isPriorityTwoTotalLine(lower) {
                if let amount = extractAmountOnRowOrNext(rows: rows, index: idx), amount >= 500 {
                    priority2Candidates.append((index: idx, amount: amount))
                }
            }
        }

        if let bestP1 = priority1Candidates.sorted(by: { lhs, rhs in
            if lhs.specificity != rhs.specificity { return lhs.specificity > rhs.specificity }
            return lhs.index > rhs.index
        }).first {
            return bestP1.amount
        }

        if let bestP2 = priority2Candidates.last {
            return bestP2.amount
        }

        return 0
    }

    private static func matchedPriorityOneSpecificity(in lower: String) -> Int? {
        for (idx, label) in priorityOneTotalLabels.enumerated() {
            if lower.contains(label) {
                return priorityOneTotalLabels.count - idx + 2
            }
        }
        // Match standalone word "paid" (avoid matching "unpaid")
        if lower.range(of: #"\bpaid\b"#, options: .regularExpression) != nil {
            return 3
        }
        return nil
    }

    private static func isPriorityTwoTotalLine(_ lower: String) -> Bool {
        if ignoredTotalLines.contains(where: { lower.contains($0) }) {
            return false
        }
        return lower.range(of: #"\btotal\b"#, options: .regularExpression) != nil
    }

    private static func isBlockedTotalRow(_ lower: String) -> Bool {
        if blockedAmountRows.contains(where: { containsWordKeyword(in: lower, keywords: [$0]) }) {
            return true
        }
        // Reject standalone "JUMLAH" (cash tendered), unless it says "JUMLAH DIBAYAR" or "JUMLAH TAGIHAN"
        if containsWordKeyword(in: lower, keywords: ["jumlah"]),
           !lower.contains("jumlah dibayar"),
           !lower.contains("jumlah tagihan") {
            return true
        }
        return false
    }

    private static func isNoiseMetadataRow(_ lower: String) -> Bool {
        blockedNoiseRowTerms.contains(where: { lower.contains($0) })
    }

    private static func extractAmountOnRowOrNext(rows: [String], index: Int) -> Int64? {
        if let amt = extractValidPositiveAmount(in: rows[index]) {
            return amt
        }
        if index + 1 < rows.count {
            let next = rows[index + 1].trimmingCharacters(in: .whitespacesAndNewlines)
            let nextLower = next.lowercased()
            if !isNoiseMetadataRow(nextLower),
               !isBlockedTotalRow(nextLower),
               let amt = extractValidPositiveAmount(in: next) {
                return amt
            }
        }
        return nil
    }

    private static func extractValidPositiveAmount(in line: String) -> Int64? {
        if let (_, value, isNegative) = extractTrailingRupiahDetailed(from: line),
           !isNegative,
           value <= 999_999_999 {
            return value
        }
        return nil
    }

    // MARK: - Item vs Final Total Reconciliation

    static func reconcileItems(
        _ rawItems: [ScannedReceiptItem],
        targetTotalIdr: Int64
    ) -> (items: [ScannedReceiptItem], summary: String?) {
        guard targetTotalIdr > 0, !rawItems.isEmpty else {
            return (rawItems, nil)
        }

        let rawSum = rawItems.reduce(Int64(0)) { $0 + $1.subtotalIdr }
        if rawSum == targetTotalIdr {
            return (rawItems, nil)
        }

        if rawSum < targetTotalIdr {
            let diff = targetTotalIdr - rawSum
            var adjusted = rawItems
            adjusted.append(
                ScannedReceiptItem(
                    name: "Ongkir / Biaya Tambahan",
                    quantity: 1,
                    unitPriceIdr: diff,
                    subtotalIdr: diff,
                    assignedMemberId: nil
                )
            )
            let summary = "Total akhir \(RupiahFormatter.string(from: targetTotalIdr)) (termasuk biaya/ongkir \(RupiahFormatter.string(from: diff)))."
            return (adjusted, summary)
        }

        // rawSum > targetTotalIdr (e.g. voucher / discount applied on ShopeeFood/minimarket)
        // Proportionally distribute targetTotalIdr across items in integer IDR so sum == targetTotalIdr exactly.
        let discountIdr = rawSum - targetTotalIdr
        var adjusted: [ScannedReceiptItem] = []
        var allocatedSum: Int64 = 0
        var largestIndex = 0
        var largestValue: Int64 = -1

        for (index, item) in rawItems.enumerated() {
            let scaled = max(Int64(1), (item.subtotalIdr * targetTotalIdr) / rawSum)
            allocatedSum += scaled
            if scaled > largestValue {
                largestValue = scaled
                largestIndex = index
            }
            let qty = max(1, item.quantity)
            adjusted.append(
                ScannedReceiptItem(
                    id: item.id,
                    name: item.name,
                    quantity: qty,
                    unitPriceIdr: scaled / Int64(qty),
                    subtotalIdr: scaled,
                    assignedMemberId: item.assignedMemberId
                )
            )
        }

        let remainder = targetTotalIdr - allocatedSum
        if remainder != 0, adjusted.indices.contains(largestIndex) {
            let updatedSubtotal = max(Int64(1), adjusted[largestIndex].subtotalIdr + remainder)
            let qty = max(1, adjusted[largestIndex].quantity)
            adjusted[largestIndex].subtotalIdr = updatedSubtotal
            adjusted[largestIndex].unitPriceIdr = updatedSubtotal / Int64(qty)
        }

        let summary = "Total akhir \(RupiahFormatter.string(from: targetTotalIdr)) (setelah diskon -\(RupiahFormatter.string(from: discountIdr)) dari subtotal \(RupiahFormatter.string(from: rawSum)))."
        return (adjusted, summary)
    }

    // MARK: - Indonesian & ISO Date Extraction

    static func detectDate(from rows: [String]) -> Date? {
        var wibCalendar = Calendar(identifier: .gregorian)
        wibCalendar.timeZone = TimeZone(identifier: "Asia/Jakarta") ?? .current

        let monthMap: [String: Int] = [
            "jan": 1, "januari": 1, "january": 1,
            "feb": 2, "februari": 2, "february": 2,
            "mar": 3, "maret": 3, "march": 3,
            "apr": 4, "april": 4,
            "mei": 5, "may": 5,
            "jun": 6, "juni": 6, "june": 6,
            "jul": 7, "juli": 7, "july": 7,
            "agu": 8, "agt": 8, "agustus": 8, "aug": 8, "august": 8,
            "sep": 9, "sept": 9, "september": 9,
            "okt": 10, "oktober": 10, "oct": 10, "october": 10,
            "nov": 11, "november": 11,
            "des": 12, "desember": 12, "dec": 12, "december": 12,
        ]

        func makeDate(year: Int, month: Int, day: Int) -> Date? {
            guard (2020...2035).contains(year),
                  (1...12).contains(month),
                  (1...31).contains(day)
            else { return nil }
            var comps = DateComponents()
            comps.year = year
            comps.month = month
            comps.day = day
            comps.hour = 12
            comps.minute = 0
            comps.second = 0
            guard let candidate = wibCalendar.date(from: comps) else { return nil }
            let verified = wibCalendar.dateComponents([.year, .month, .day], from: candidate)
            guard verified.year == year, verified.month == month, verified.day == day else {
                return nil
            }
            return candidate
        }

        let isoRegex = try? NSRegularExpression(pattern: #"\b(20\d{2})[-/](\d{1,2})[-/](\d{1,2})\b"#)
        let dmyRegex = try? NSRegularExpression(pattern: #"\b(\d{1,2})[-/.](\d{1,2})[-/.](\d{2,4})\b"#)
        let namedMonthRegex = try? NSRegularExpression(
            pattern: #"\b(\d{1,2})\s+([A-Za-z]{3,10})\s+(20\d{2})\b"#,
            options: [.caseInsensitive]
        )

        for rawLine in rows {
            let nsLine = rawLine as NSString
            let fullRange = NSRange(location: 0, length: nsLine.length)

            if let match = isoRegex?.firstMatch(in: rawLine, range: fullRange),
               match.numberOfRanges >= 4,
               let y = Int(nsLine.substring(with: match.range(at: 1))),
               let m = Int(nsLine.substring(with: match.range(at: 2))),
               let d = Int(nsLine.substring(with: match.range(at: 3))),
               let date = makeDate(year: y, month: m, day: d) {
                return date
            }

            if let match = namedMonthRegex?.firstMatch(in: rawLine, range: fullRange),
               match.numberOfRanges >= 4,
               let d = Int(nsLine.substring(with: match.range(at: 1))),
               let m = monthMap[nsLine.substring(with: match.range(at: 2)).lowercased()],
               let y = Int(nsLine.substring(with: match.range(at: 3))),
               let date = makeDate(year: y, month: m, day: d) {
                return date
            }

            if let match = dmyRegex?.firstMatch(in: rawLine, range: fullRange),
               match.numberOfRanges >= 4,
               let first = Int(nsLine.substring(with: match.range(at: 1))),
               let second = Int(nsLine.substring(with: match.range(at: 2))),
               var year = Int(nsLine.substring(with: match.range(at: 3))) {
                if year < 100 { year += 2000 }
                // Handle both DD-MM-YYYY and rare MM-DD-YYYY if second > 12
                let day: Int
                let month: Int
                if second <= 12 {
                    day = first
                    month = second
                } else {
                    day = second
                    month = first
                }
                if let date = makeDate(year: year, month: month, day: day) {
                    return date
                }
            }
        }
        return nil
    }

    static func isBankOrWalletTransferReceipt(rows: [String]) -> Bool {
        let corpus = rows.joined(separator: " ").lowercased()
        let hits = transferReceiptIndicators.filter { corpus.contains($0) }.count
        return hits >= 1
    }

    static func suggestCategory(rows: [String]) -> ExpenseCategorySuggestion {
        let corpus = rows.prefix(24)
            .joined(separator: " ")
            .lowercased()

        let foodKeywords = [
            "kopi", "coffee", "cafe", "kafe", "resto", "restoran", "warung", "warteg",
            "rumah makan", "bakso", "mie", "ayam", "nasi", "soto", "sate", "boba",
            "tea", "minum", "makan", "food", "kitchen", "bakery", "roti", "kenangan",
            "janji jiwa", "fore", "starbucks", "kfc", "mcd", "hokben", "solaria",
            "mixue", "geprek", "gofood", "grabfood", "shopeefood", "es teh", "snack",
        ]
        if foodKeywords.contains(where: { corpus.contains($0) }) {
            return .foodAndDrink
        }

        let transportKeywords = [
            "grab", "gojek", "goride", "gocar", "maxim", "indrive", "pertamina", "spbu",
            "bensin", "bbm", "shell", "parkir", "parking", "tol", "toll", "kai",
            "commuter", "krl", "mrt", "lrt", "transjakarta", "bluebird", "mypertamina",
        ]
        if transportKeywords.contains(where: { corpus.contains($0) }) {
            return .transport
        }

        let shoppingKeywords = [
            "indomaret", "alfamart", "alfamidi", "superindo", "hypermart", "carrefour",
            "transmart", "lotte", "familymart", "lawson", "circle k", "apotek",
            "kimia farma", "guardian", "watson", "tokopedia", "shopee", "lazada",
            "blibli", "uniqlo", "miniso", "mr diy", "mr.diy", "belanja",
        ]
        if shoppingKeywords.contains(where: { corpus.contains($0) }) {
            return .shopping
        }

        let billKeywords = [
            "pln", "listrik", "token", "pdam", "wifi", "indihome", "biznet",
            "myrepublic", "firstmedia", "pulsa", "paket data", "kuota", "telkomsel",
            "indosat", "xl axiata", "smartfren", "bpjs", "tagihan", "cicilan", "iuran",
        ]
        if billKeywords.contains(where: { corpus.contains($0) }) {
            return .bills
        }

        return .other
    }

    static func matchCategory(
        suggestion: ExpenseCategorySuggestion,
        in categories: [CategoryBudgetBreakdownDTO]
    ) -> CategoryBudgetBreakdownDTO? {
        guard !categories.isEmpty else { return nil }
        let searchTerms: [String]
        switch suggestion {
        case .foodAndDrink:
            searchTerms = ["makan", "minum", "food", "kuliner"]
        case .transport:
            searchTerms = ["transport", "ojek", "bensin"]
        case .shopping:
            searchTerms = ["belanja", "shopping", "kebutuhan"]
        case .bills:
            if let billBucketMatch = categories.first(where: { $0.bucket == .bill }) {
                return billBucketMatch
            }
            searchTerms = ["tagihan", "utilitas", "listrik", "sewa", "kos"]
        case .other:
            return categories.first(where: { $0.categoryName.lowercased().contains("lain") }) ?? categories.first
        }

        if let matched = categories.first(where: { cat in
            let lower = cat.categoryName.lowercased()
            return searchTerms.contains(where: { lower.contains($0) })
        }) {
            return matched
        }

        return categories.first
    }

    // MARK: - Vision Bounding Box Row Clustering

    private static func recognizeBoxes(from cgImage: CGImage) async throws -> [BoxObservation] {
        try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                let mapped: [BoxObservation] = observations.compactMap { obs in
                    guard let top = obs.topCandidates(1).first?.string
                        .trimmingCharacters(in: .whitespacesAndNewlines),
                        !top.isEmpty
                    else { return nil }
                    let box = obs.boundingBox
                    return BoxObservation(
                        text: top,
                        minX: box.minX,
                        midY: box.midY,
                        height: box.height
                    )
                }
                continuation.resume(returning: mapped)
            }

            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["id-ID", "en-US"]
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }

    private static func clusterObservationsIntoRows(_ boxes: [BoxObservation]) -> [String] {
        guard !boxes.isEmpty else { return [] }

        // Vision coordinates put origin at bottom-left, so sort top-to-bottom by midY descending.
        let sorted = boxes.sorted { $0.midY > $1.midY }
        var clusters: [(anchorY: CGFloat, maxHeight: CGFloat, items: [BoxObservation])] = []

        for box in sorted {
            let tolerance = max(0.015, box.height * 0.65)
            if let matchIndex = clusters.firstIndex(where: {
                abs($0.anchorY - box.midY) <= max(tolerance, $0.maxHeight * 0.65)
            }) {
                clusters[matchIndex].items.append(box)
                clusters[matchIndex].maxHeight = max(clusters[matchIndex].maxHeight, box.height)
            } else {
                clusters.append((anchorY: box.midY, maxHeight: box.height, items: [box]))
            }
        }

        return clusters.map { cluster in
            cluster.items
                .sorted { $0.minX < $1.minX }
                .map(\.text)
                .joined(separator: " ")
        }
    }

    // MARK: - Line Parsers (Rupiah, Negative Guard & Quantity)

    private static func containsWordKeyword(in lowerLine: String, keywords: [String]) -> Bool {
        for keyword in keywords {
            if keyword.contains(" ") || keyword.contains(".") || keyword.contains("-") {
                if lowerLine.contains(keyword) {
                    return true
                }
            } else {
                let escaped = NSRegularExpression.escapedPattern(for: keyword)
                if lowerLine.range(of: "\\b\(escaped)\\b", options: .regularExpression) != nil {
                    return true
                }
            }
        }
        return false
    }

    private static func extractTrailingRupiahDetailed(
        from line: String
    ) -> (prefix: String, value: Int64, isNegativeOrCrossed: Bool)? {
        // Ignore combining strikethrough Unicode characters
        if line.unicodeScalars.contains(where: { $0.value == 0x0336 || $0.value == 0x0335 }) {
            return nil
        }

        // Require either an explicit "Rp" prefix OR a formatted thousands separator (e.g. "25.000", "25,000")
        let pattern = #"(?:rp\.?\s*(\d{1,3}(?:[.,]\d{3})+|\d{3,9})|(\d{1,3}(?:[.,]\d{3})+))(?:[.,]00)?(?:\s*,-)?\s*$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }

        let nsLine = line as NSString
        let range = NSRange(location: 0, length: nsLine.length)
        guard let match = regex.firstMatch(in: line, range: range) else { return nil }

        let groupRange: NSRange
        if match.range(at: 1).location != NSNotFound {
            groupRange = match.range(at: 1)
        } else if match.range(at: 2).location != NSNotFound {
            groupRange = match.range(at: 2)
        } else {
            return nil
        }

        let digitsRaw = nsLine.substring(with: groupRange)
        let digitsOnly = digitsRaw.filter(\.isNumber)
        guard digitsOnly.count <= 9, let value = Int64(digitsOnly), value > 0 else {
            return nil
        }

        let prefix = nsLine.substring(to: match.range(at: 0).location)
        let trimmedPrefix = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        let isNegative = trimmedPrefix.hasSuffix("-") || trimmedPrefix.hasSuffix("–") || trimmedPrefix.hasSuffix("(")
        return (prefix, value, isNegative)
    }

    private static func cleanItemName(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let rpRange = text.range(of: #"(?i)\s*rp\.?\s*$"#, options: .regularExpression) {
            text.removeSubrange(rpRange)
        }
        return text.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
    }

    private static func extractQuantity(from name: String) -> (String, Int) {
        if let leadRegex = try? NSRegularExpression(pattern: #"^(\d{1,2})\s*[xX*]\s+(.+)$"#),
           let match = leadRegex.firstMatch(in: name, range: NSRange(location: 0, length: (name as NSString).length)),
           match.numberOfRanges >= 3 {
            let ns = name as NSString
            let qty = Int(ns.substring(with: match.range(at: 1))) ?? 1
            let itemTitle = ns.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespaces)
            if qty >= 1 && qty <= 99 && !itemTitle.isEmpty {
                return (itemTitle, qty)
            }
        }

        if let trailRegex = try? NSRegularExpression(pattern: #"^(.+?)\s+[xX*]?\s*(\d{1,2})\s*(?:pcs|x)?$"#),
           let match = trailRegex.firstMatch(in: name, range: NSRange(location: 0, length: (name as NSString).length)),
           match.numberOfRanges >= 3 {
            let ns = name as NSString
            let itemTitle = ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespaces)
            let qty = Int(ns.substring(with: match.range(at: 2))) ?? 1
            if qty >= 2 && qty <= 99 && itemTitle.count >= 3 {
                return (itemTitle, qty)
            }
        }

        return (name, 1)
    }
}
