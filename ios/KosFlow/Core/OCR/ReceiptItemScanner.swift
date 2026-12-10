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
}

enum ExpenseCategorySuggestion: String, Sendable {
    case foodAndDrink
    case transport
    case shopping
    case bills
    case other
}

struct PersonalReceiptScanResult: Sendable {
    let merchantName: String?
    let detectedTotalIdr: Int64
    let items: [ScannedReceiptItem]
    let suggestedCategory: ExpenseCategorySuggestion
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
        "subtotal", "sub total", "sub-total",
        "grand total", "total", "jml", "jumlah",
        "ppn", "pb1", "pajak", "tax",
        "tunai", "cash", "kembali", "kembalian", "change",
        "diskon", "discount", "potongan", "voucher",
        "service", "biaya layanan", "biaya admin", "biaya transaksi", "admin",
        "qris", "debit", "kredit", "credit", "gopay", "ovo", "dana", "shopeepay",
        "terima kasih", "thank you", "kasir", "cashier",
        "ref.", "ref ", "no. ref", "referensi", "invoice", "struk",
        "member", "poin", "point", "telp", "npwp",
        "wib", "wita", "wit", "tanggal", "tgl", "waktu",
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
        var items: [ScannedReceiptItem] = []
        var explicitTotalIdr: Int64 = 0

        for rawRow in rows {
            let trimmed = rawRow.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.count >= 3 else { continue }
            let lower = trimmed.lowercased()

            // Skip timestamps and date metadata rows
            if lower.range(of: #"\d{1,2}[:.]\d{2}[:.]\d{2}"#, options: .regularExpression) != nil { continue }
            if lower.range(of: #"\d{1,2}[/-]\d{1,2}[/-]\d{2,4}"#, options: .regularExpression) != nil { continue }

            guard let (namePart, priceIdr) = extractTrailingRupiah(from: trimmed),
                  priceIdr >= 500 && priceIdr <= 50_000_000
            else {
                continue
            }

            if lower.contains("grand total") || lower.hasPrefix("total") || lower.contains(" total") {
                if !lower.contains("subtotal") && !lower.contains("sub total") && priceIdr > explicitTotalIdr {
                    explicitTotalIdr = priceIdr
                }
                continue
            }

            if nonItemKeywords.contains(where: { lower.contains($0) }) {
                continue
            }

            let cleanedName = cleanItemName(namePart)
            guard !cleanedName.isEmpty, cleanedName.rangeOfCharacter(from: .letters) != nil else {
                continue
            }

            let (finalName, qty) = extractQuantity(from: cleanedName)
            let unitPrice = qty > 1 ? (priceIdr / Int64(qty)) : priceIdr

            items.append(
                ScannedReceiptItem(
                    name: finalName,
                    quantity: qty,
                    unitPriceIdr: unitPrice,
                    subtotalIdr: priceIdr,
                    assignedMemberId: nil
                )
            )
        }

        let itemsSum = items.reduce(Int64(0)) { $0 + $1.subtotalIdr }
        let resolvedTotal = explicitTotalIdr > 0 ? explicitTotalIdr : itemsSum

        return ScannedReceiptResult(items: items, detectedTotalIdr: resolvedTotal)
    }

    /// Scans a receipt or QRIS / m-banking screenshot for quick personal expense entry:
    /// extracts itemized lines, best total amount, likely merchant name, and category suggestion.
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
            ? ScannedReceiptResult(items: [], detectedTotalIdr: 0)
            : parseClusteredRows(rows)
        let transferFallback = try? TransferOCRParser.parseLines(rows)

        let resolvedTotal: Int64
        if isTransferReceipt {
            let explicit = parseClusteredRows(rows).detectedTotalIdr
            resolvedTotal = transferFallback?.extractedAmountIdr ?? explicit
        } else if itemized.items.isEmpty {
            resolvedTotal = transferFallback?.extractedAmountIdr ?? itemized.detectedTotalIdr
        } else if itemized.detectedTotalIdr > 0 {
            resolvedTotal = itemized.detectedTotalIdr
        } else {
            resolvedTotal = transferFallback?.extractedAmountIdr ?? 0
        }

        let merchant = detectMerchantName(from: rows)
        let suggestion = suggestCategory(merchantName: merchant, rows: rows)

        return PersonalReceiptScanResult(
            merchantName: merchant,
            detectedTotalIdr: resolvedTotal,
            items: itemized.items,
            suggestedCategory: suggestion,
            rawLines: rows
        )
    }

    static func isBankOrWalletTransferReceipt(rows: [String]) -> Bool {
        let corpus = rows.joined(separator: " ").lowercased()
        let hits = transferReceiptIndicators.filter { corpus.contains($0) }.count
        return hits >= 1
    }

    static func detectMerchantName(from rows: [String]) -> String? {
        let ignoredHeaders: [String] = [
            "pembayaran berhasil", "transaksi berhasil", "transfer berhasil", "berhasil",
            "sukses", "receipt", "struk", "nota", "invoice", "salinan", "copy",
            "selamat datang", "welcome", "terima kasih", "thank you", "qris",
            "rincian transaksi", "detail transaksi", "bukti transaksi", "bukti bayar",
            "nominal", "total bayar", "total", "subtotal", "jumlah", "tanggal", "waktu",
        ]

        for rawLine in rows.prefix(8) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.count >= 3 else { continue }
            let lower = trimmed.lowercased()

            // Check explicit merchant labels like "Merchant: Kopi Kenangan" or "Bayar ke Warung Mba Yanti"
            for prefix in ["merchant:", "merchant ", "kepada:", "kepada ", "penerima:", "bayar ke ", "toko "] {
                if lower.hasPrefix(prefix) {
                    let rest = String(trimmed.dropFirst(prefix.count))
                        .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
                    if rest.count >= 2 && rest.rangeOfCharacter(from: .letters) != nil {
                        return String(rest.prefix(42))
                    }
                }
            }

            if ignoredHeaders.contains(where: { lower == $0 || lower.hasPrefix($0 + " ") }) {
                continue
            }

            // Skip currency amounts, timestamps, dates, status bars, phone numbers
            if lower.hasPrefix("rp") || lower.hasPrefix("idr") { continue }
            if lower.range(of: #"^\d{1,2}[:.]\d{2}"#, options: .regularExpression) != nil { continue }
            if lower.range(of: #"\d{1,2}[/-]\d{1,2}[/-]\d{2,4}"#, options: .regularExpression) != nil { continue }
            if lower.contains("telp") || lower.contains("npwp") || lower.hasPrefix("+62") || lower.hasPrefix("08") {
                continue
            }
            if trimmed.rangeOfCharacter(from: .letters) == nil { continue }

            // Strip any trailing price if the top line accidentally merged with a number
            let candidate: String
            if let (nameOnly, _) = extractTrailingRupiah(from: trimmed) {
                candidate = cleanItemName(nameOnly)
            } else {
                candidate = trimmed.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
            }

            if candidate.count >= 3 && candidate.rangeOfCharacter(from: .letters) != nil {
                return String(candidate.prefix(42))
            }
        }
        return nil
    }

    static func suggestCategory(merchantName: String?, rows: [String]) -> ExpenseCategorySuggestion {
        let corpus = ([merchantName ?? ""] + rows.prefix(24))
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

    // MARK: - Line Parsers (Rupiah & Quantity)

    private static func extractTrailingRupiah(from line: String) -> (String, Int64)? {
        // Require either an explicit "Rp" prefix OR a formatted thousands separator (e.g. "25.000", "25,000")
        // so bare reference IDs, masked bank account digits, or years are never treated as prices.
        let pattern = #"(?:rp\.?\s*(\d{1,3}(?:[.,]\d{3})+|\d{3,8})|(\d{1,3}(?:[.,]\d{3})+))(?:[.,]00)?(?:\s*,-)?\s*$"#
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
        guard let value = Int64(digitsOnly), value > 0 else { return nil }

        let prefix = nsLine.substring(to: match.range(at: 0).location)
        return (prefix, value)
    }

    private static func cleanItemName(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // Remove trailing currency cues or unit price fragments left after price extraction
        if let rpRange = text.range(of: #"(?i)\s*rp\.?\s*$"#, options: .regularExpression) {
            text.removeSubrange(rpRange)
        }
        return text.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
    }

    private static func extractQuantity(from name: String) -> (String, Int) {
        // Matches "2x Ayam Bakar", "Ayam Bakar x2", or "2 pcs Ayam"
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
