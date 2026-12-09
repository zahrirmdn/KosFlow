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
        "service", "biaya layanan", "biaya admin", "admin",
        "qris", "debit", "kredit", "credit", "gopay", "ovo", "dana", "shopeepay",
        "terima kasih", "thank you", "kasir", "cashier",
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
        // Matches right-side Rupiah price tokens like "Rp 25.000", "25.000", "25,000", "15000", "25.000,-"
        let pattern = #"(?:rp\.?\s*)?(\d{1,3}(?:[.,]\d{3})+|\d{4,8})(?:[.,]00)?(?:\s*,-)?\s*$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }

        let nsLine = line as NSString
        let range = NSRange(location: 0, length: nsLine.length)
        guard let match = regex.firstMatch(in: line, range: range),
              match.numberOfRanges >= 2
        else { return nil }

        let digitsRaw = nsLine.substring(with: match.range(at: 1))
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
