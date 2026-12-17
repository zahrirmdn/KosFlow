import Foundation
import UIKit

/// Hybrid receipt scanner orchestrating Multimodal Gemini Flash (`POST /api/v1/ocr/parse-receipt`)
/// with deterministic server-side sanity checks and automatic fallback to on-device Apple Vision
/// (`ReceiptItemScanner`) when offline, timed out, rate-limited (`429`), or unconfigured (`503`).
final class ReceiptScanService: Sendable {
    static let shared = ReceiptScanService()
    static let maxLongestSidePx: CGFloat = 1280
    static let defaultCompressionQuality: CGFloat = 0.72
    static let targetMaxBytes: Int = 350 * 1024
    static let hardMaxBytes: Int = 500 * 1024

    private let apiClient: APIClient

    init(apiClient: APIClient = .shared) {
        self.apiClient = apiClient
    }

    // MARK: - Public Scan Entry Points

    func scanPersonalExpense(
        image: UIImage,
        rawData: Data? = nil,
        categoryNames: [String]
    ) async throws -> PersonalReceiptScanResult {
        let preparedData = prepareJpegData(from: image)
        let localFallbackData = preparedData ?? rawData ?? image.jpegData(compressionQuality: 0.9)

        if let aiData = preparedData, aiData.count <= Self.hardMaxBytes {
            do {
                let response = try await apiClient.parseReceipt(
                    imageData: aiData,
                    mimeType: "image/jpeg",
                    categories: categoryNames.isEmpty ? nil : categoryNames
                )

                let mappedItems = response.items.map {
                    ScannedReceiptItem(
                        name: $0.name,
                        quantity: max(1, $0.quantity),
                        unitPriceIdr: $0.unitPriceIdr,
                        subtotalIdr: $0.subtotalIdr,
                        assignedMemberId: nil
                    )
                }
                let parsedDate = Self.parseTransactionDate(response.transactionDate)

                if response.totalAmountIdr > 0 || !mappedItems.isEmpty || parsedDate != nil {
                    return PersonalReceiptScanResult(
                        detectedTotalIdr: response.totalAmountIdr,
                        itemsSubtotalIdr: response.itemsSubtotalIdr,
                        adjustmentIdr: response.adjustmentIdr,
                        items: mappedItems,
                        suggestedCategory: Self.mapSuggestionEnum(from: response.suggestedCategoryName),
                        suggestedCategoryName: response.suggestedCategoryName,
                        detectedDate: parsedDate,
                        rawLines: [],
                        parserSource: .ai
                    )
                }
            } catch {
                // Graceful fallback to on-device Vision OCR on offline, timeout, 429, or 503.
            }
        }

        guard let localData = localFallbackData else {
            throw ReceiptItemScanError.invalidImageData
        }
        return try await ReceiptItemScanner.scanPersonalExpense(imageData: localData)
    }

    func scanReceiptItems(
        image: UIImage,
        rawData: Data? = nil
    ) async throws -> ScannedReceiptResult {
        let preparedData = prepareJpegData(from: image)
        let localFallbackData = preparedData ?? rawData ?? image.jpegData(compressionQuality: 0.9)

        if let aiData = preparedData, aiData.count <= Self.hardMaxBytes {
            do {
                let response = try await apiClient.parseReceipt(
                    imageData: aiData,
                    mimeType: "image/jpeg",
                    categories: nil
                )

                let mappedItems = response.items.map {
                    ScannedReceiptItem(
                        name: $0.name,
                        quantity: max(1, $0.quantity),
                        unitPriceIdr: $0.unitPriceIdr,
                        subtotalIdr: $0.subtotalIdr,
                        assignedMemberId: nil
                    )
                }
                let parsedDate = Self.parseTransactionDate(response.transactionDate)

                if response.totalAmountIdr > 0 || !mappedItems.isEmpty || parsedDate != nil {
                    return ScannedReceiptResult(
                        items: mappedItems,
                        detectedTotalIdr: response.totalAmountIdr,
                        itemsSubtotalIdr: response.itemsSubtotalIdr,
                        detectedDate: parsedDate,
                        parserSource: .ai
                    )
                }
            } catch {
                // Graceful fallback to on-device Vision OCR on offline, timeout, 429, or 503.
            }
        }

        guard let localData = localFallbackData else {
            throw ReceiptItemScanError.invalidImageData
        }
        return try await ReceiptItemScanner.scan(imageData: localData)
    }

    // MARK: - Image Orientation Normalization & JPEG Compression

    /// Normalizes EXIF `imageOrientation` into upright pixels, downscales longest side to <= 1280px,
    /// and compresses to JPEG (quality 0.72, target <= 350 KB).
    func prepareJpegData(from image: UIImage) -> Data? {
        let normalized = normalizeAndResize(image, maxLongestSide: Self.maxLongestSidePx)

        if let firstPass = normalized.jpegData(compressionQuality: Self.defaultCompressionQuality),
           firstPass.count <= Self.targetMaxBytes {
            return firstPass
        }

        for quality in [CGFloat(0.58), 0.45, 0.34] {
            if let data = normalized.jpegData(compressionQuality: quality),
               data.count <= Self.targetMaxBytes {
                return data
            }
        }

        let compact = normalizeAndResize(normalized, maxLongestSide: 960)
        for quality in [CGFloat(0.60), 0.45, 0.32] {
            if let data = compact.jpegData(compressionQuality: quality),
               data.count <= Self.targetMaxBytes {
                return data
            }
        }

        return compact.jpegData(compressionQuality: 0.28)
    }

    private func normalizeAndResize(_ image: UIImage, maxLongestSide: CGFloat) -> UIImage {
        let pixelWidth = image.size.width * image.scale
        let pixelHeight = image.size.height * image.scale
        guard pixelWidth > 0, pixelHeight > 0 else { return image }

        let longest = max(pixelWidth, pixelHeight)
        let scaleFactor = longest > maxLongestSide ? (maxLongestSide / longest) : 1.0
        let targetSize = CGSize(
            width: max(1, floor(pixelWidth * scaleFactor)),
            height: max(1, floor(pixelHeight * scaleFactor))
        )

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }

    // MARK: - Helpers

    static func parseTransactionDate(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]),
              (2000...2100).contains(year),
              (1...12).contains(month),
              (1...31).contains(day)
        else {
            return nil
        }

        var wibCalendar = Calendar(identifier: .gregorian)
        wibCalendar.timeZone = TimeZone(identifier: "Asia/Jakarta") ?? .current

        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = 12
        comps.minute = 0
        comps.second = 0

        guard let date = wibCalendar.date(from: comps) else { return nil }
        let verified = wibCalendar.dateComponents([.year, .month, .day], from: date)
        guard verified.year == year, verified.month == month, verified.day == day else {
            return nil
        }
        return date
    }

    private static func mapSuggestionEnum(from name: String?) -> ExpenseCategorySuggestion {
        guard let lower = name?.lowercased() else { return .other }
        if lower.contains("makan") || lower.contains("minum") || lower.contains("food") {
            return .foodAndDrink
        }
        if lower.contains("transport") || lower.contains("ojek") || lower.contains("bensin") {
            return .transport
        }
        if lower.contains("belanja") || lower.contains("shopping") || lower.contains("kebutuhan") {
            return .shopping
        }
        if lower.contains("tagihan") || lower.contains("utilitas") || lower.contains("listrik") || lower.contains("kos") {
            return .bills
        }
        return .other
    }
}
