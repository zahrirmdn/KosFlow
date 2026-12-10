import Foundation
import UIKit

enum ImageUploadOutcome: Sendable {
    case uploaded(objectKey: String, publicUrl: String?)
    case storageUnavailable(message: String)
    case skipped(message: String)
}

final class ImageUploadService: Sendable {
    static let shared = ImageUploadService()
    static let maxUploadBytes = 512_000
    static let maxAvatarBytes = 102_400
    static let maxAvatarDataUrlChars = 160_000

    private let apiClient: APIClient

    init(apiClient: APIClient = .shared) {
        self.apiClient = apiClient
    }

    /// Crops/scales a UIImage into a 256x256 square JPEG <= 100 KB (102,400 bytes).
    func compressAvatarToJpeg(_ image: UIImage, maxBytes: Int = ImageUploadService.maxAvatarBytes) -> Data? {
        let square = squareCropAndResize(image, side: 256)
        var quality: CGFloat = 0.85

        while quality >= 0.20 {
            if let data = square.jpegData(compressionQuality: quality), data.count <= maxBytes {
                return data
            }
            quality -= 0.12
        }

        let smaller = squareCropAndResize(image, side: 192)
        return smaller.jpegData(compressionQuality: 0.45)
    }

    /// Uploads compressed 256x256 JPEG avatar to Cloudflare R2 if configured and publicUrl is returned,
    /// otherwise gracefully falls back to a lightweight `data:image/jpeg;base64,...` string (<= 160k chars).
    func prepareAvatarUrl(for image: UIImage) async -> String? {
        guard let jpegData = compressAvatarToJpeg(image) else {
            return nil
        }

        if jpegData.count <= Self.maxUploadBytes,
           let presigned = try? await apiClient.presignUpload(
               contentType: "image/jpeg",
               sizeBytes: jpegData.count,
               filename: "avatar.jpg"
           ),
           let putURL = URL(string: presigned.uploadUrl) {
            var request = URLRequest(url: putURL)
            request.httpMethod = "PUT"
            request.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
            if let (_, response) = try? await URLSession.shared.upload(for: request, from: jpegData),
               let http = response as? HTTPURLResponse,
               (200..<300).contains(http.statusCode),
               let publicUrl = presigned.publicUrl,
               publicUrl.hasPrefix("https://") {
                return publicUrl
            }
        }

        let dataUrl = "data:image/jpeg;base64,\(jpegData.base64EncodedString())"
        guard dataUrl.count <= Self.maxAvatarDataUrlChars else {
            return nil
        }
        return dataUrl
    }

    private func squareCropAndResize(_ image: UIImage, side: CGFloat) -> UIImage {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return image }
        let targetSize = CGSize(width: side, height: side)
        let scale = max(side / size.width, side / size.height)
        let scaledWidth = size.width * scale
        let scaledHeight = size.height * scale
        let drawRect = CGRect(
            x: (side - scaledWidth) / 2.0,
            y: (side - scaledHeight) / 2.0,
            width: scaledWidth,
            height: scaledHeight
        )
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        return renderer.image { _ in
            image.draw(in: drawRect)
        }
    }

    /// Compresses a UIImage into JPEG data <= 500 KB (512,000 bytes).
    func compressToJpeg(_ image: UIImage, maxBytes: Int = ImageUploadService.maxUploadBytes) -> Data? {
        let scaled = downscaleIfNeeded(image, maxDimension: 1600)
        var quality: CGFloat = 0.85

        while quality >= 0.25 {
            if let data = scaled.jpegData(compressionQuality: quality), data.count <= maxBytes {
                return data
            }
            quality -= 0.15
        }

        let smaller = downscaleIfNeeded(scaled, maxDimension: 1024)
        return smaller.jpegData(compressionQuality: 0.45)
    }

    /// Requests a Cloudflare R2 presigned PUT URL and uploads compressed image bytes.
    /// Returns `.storageUnavailable` safely if backend R2 env vars are not configured (HTTP 503).
    func uploadReceiptImage(_ image: UIImage, filename: String = "receipt.jpg") async -> ImageUploadOutcome {
        guard let jpegData = compressToJpeg(image) else {
            return .skipped(message: "Foto tidak dapat dikompresi menjadi JPEG.")
        }

        guard jpegData.count <= Self.maxUploadBytes else {
            return .skipped(message: "Ukuran foto tetap melebihi 500 KB setelah kompresi.")
        }

        do {
            let presigned = try await apiClient.presignUpload(
                contentType: "image/jpeg",
                sizeBytes: jpegData.count,
                filename: filename
            )

            guard let putURL = URL(string: presigned.uploadUrl) else {
                return .skipped(message: "URL unggahan dari server tidak valid.")
            }

            var request = URLRequest(url: putURL)
            request.httpMethod = "PUT"
            request.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")

            let (_, response) = try await URLSession.shared.upload(for: request, from: jpegData)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return .skipped(message: "Gagal mengunggah foto ke penyimpanan cloud.")
            }

            return .uploaded(objectKey: presigned.objectKey, publicUrl: presigned.publicUrl)
        } catch APIClientError.serverError(let statusCode, _, let message) where statusCode == 503 {
            return .storageUnavailable(message: message)
        } catch {
            return .skipped(message: error.localizedDescription)
        }
    }

    private func downscaleIfNeeded(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxDimension, longest > 0 else { return image }

        let scale = maxDimension / longest
        let targetSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }
}
