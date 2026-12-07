import Foundation
import ImageIO
import Vision

struct TransferOCRResult: Sendable {
    let extractedAmountIdr: Int64
    let rawSnippet: String
    let allCandidateAmountsIdr: [Int64]
}

enum TransferOCRError: LocalizedError, Sendable {
    case invalidImageData
    case noTextDetected
    case noAmountFound

    var errorDescription: String? {
        switch self {
        case .invalidImageData:
            return "Gambar bukti transfer tidak dapat dibaca."
        case .noTextDetected:
            return "Tidak ada teks yang terdeteksi pada gambar."
        case .noAmountFound:
            return "Nominal transfer Rupiah tidak ditemukan pada bukti transfer."
        }
    }
}

/// On-device OCR parser powered by Apple Vision (`VNRecognizeTextRequest`)
/// supporting Indonesian (`id-ID`) and English (`en-US`) transfer receipts
/// such as BCA, Mandiri, BRI, BNI, GoPay, OVO, DANA, and QRIS.
enum TransferOCRParser {
    private static let priorityKeywords: [String] = [
        "nominal", "total", "jumlah", "transfer", "bayar", "pembayaran",
        "berhasil", "rp", "idr", "qris", "amount", "paid", "bca", "mandiri",
        "bri", "bni", "gopay", "ovo", "dana", "shopeepay",
    ]

    static func parse(imageData: Data) async throws -> TransferOCRResult {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else {
            throw TransferOCRError.invalidImageData
        }

        let lines = try await recognizeLines(from: cgImage)
        guard !lines.isEmpty else {
            throw TransferOCRError.noTextDetected
        }

        return try parseLines(lines)
    }

    static func parseLines(_ lines: [String]) throws -> TransferOCRResult {
        var scoredCandidates: [(amount: Int64, score: Int, line: String)] = []

        for (index, line) in lines.enumerated() {
            let lowerLine = line.lowercased()
            let prevLine = index > 0 ? lines[index - 1].lowercased() : ""
            let context = "\(prevLine) \(lowerLine)"

            // Skip obvious phone numbers, timestamps, or reference IDs without currency cue
            let hasCurrencyCue = lowerLine.contains("rp") || lowerLine.contains("idr")

            let extracted = extractAmounts(in: line, requireSeparatorsIfNoCurrency: !hasCurrencyCue)
            for amount in extracted {
                var score = 0
                if hasCurrencyCue { score += 5 }
                for keyword in priorityKeywords where context.contains(keyword) {
                    score += 2
                }
                // Favor typical kos/transfer amounts (Rp1.000 - Rp100.000.000)
                if amount >= 1_000 && amount <= 100_000_000 {
                    score += 2
                }
                if lowerLine.contains("admin") || lowerLine.contains("biaya") {
                    score -= 4
                }
                scoredCandidates.append((amount: amount, score: score, line: line))
            }
        }

        guard !scoredCandidates.isEmpty else {
            throw TransferOCRError.noAmountFound
        }

        scoredCandidates.sort { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            return lhs.amount > rhs.amount
        }

        let best = scoredCandidates[0]
        var uniqueAmounts: [Int64] = []
        for candidate in scoredCandidates where !uniqueAmounts.contains(candidate.amount) {
            uniqueAmounts.append(candidate.amount)
        }

        let snippet = lines.prefix(6).joined(separator: " | ")
        return TransferOCRResult(
            extractedAmountIdr: best.amount,
            rawSnippet: String(snippet.prefix(480)),
            allCandidateAmountsIdr: uniqueAmounts
        )
    }

    private static func recognizeLines(from cgImage: CGImage) async throws -> [String] {
        try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                let lines = observations.compactMap { observation in
                    observation.topCandidates(1).first?.string
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                }.filter { !$0.isEmpty }
                continuation.resume(returning: lines)
            }

            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.recognitionLanguages = ["id-ID", "en-US"]

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }

    private static func extractAmounts(
        in text: String,
        requireSeparatorsIfNoCurrency: Bool
    ) -> [Int64] {
        // Matches e.g. "Rp 150.000", "Rp150.000,00", "IDR 1,250,000.00", "150.000,-"
        let pattern = #"(?i)(?:(?:rp|idr)\.?\s*)?([0-9]{1,3}(?:[.,][0-9]{3})+|[0-9]{4,9})(?:([.,][0-9]{2})(?!\d))?(?:\s*,-)?"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }

        let nsText = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
        var results: [Int64] = []

        for match in matches {
            let fullMatch = nsText.substring(with: match.range)
            let integerRange = match.range(at: 1)
            guard integerRange.location != NSNotFound else { continue }

            let rawDigits = nsText.substring(with: integerRange)
            let hasSeparator = rawDigits.contains(".") || rawDigits.contains(",")
            let hasCurrency = fullMatch.lowercased().contains("rp") || fullMatch.lowercased().contains("idr")

            if requireSeparatorsIfNoCurrency && !hasSeparator && !hasCurrency {
                continue
            }

            let cleanedDigits = rawDigits
                .replacingOccurrences(of: ".", with: "")
                .replacingOccurrences(of: ",", with: "")

            guard let amount = Int64(cleanedDigits), amount >= 500 else { continue }
            results.append(amount)
        }

        return results
    }
}
