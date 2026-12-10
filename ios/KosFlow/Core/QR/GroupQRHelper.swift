import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import UIKit

enum GroupQRHelper {
    /// Normalizes a 6-character alphanumeric invite code, or returns nil if invalid.
    static func normalizeInviteCode(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count == 6 else { return nil }
        let upper = trimmed.uppercased()
        let isValid = upper.unicodeScalars.allSatisfy { scalar in
            (scalar.value >= 48 && scalar.value <= 57) || // 0-9
            (scalar.value >= 65 && scalar.value <= 90)    // A-Z
        }
        return isValid ? upper : nil
    }

    static func deepLinkString(for inviteCode: String) -> String {
        let code = normalizeInviteCode(inviteCode) ?? inviteCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return "kosflow://join?code=\(code)"
    }

    /// Generates a sharp, non-blurred QR code UIImage for `kosflow://join?code=<6_CHAR>`.
    static func generateQRCode(for inviteCode: String) -> UIImage? {
        guard let normalized = normalizeInviteCode(inviteCode) else { return nil }
        let payload = "kosflow://join?code=\(normalized)"
        guard let data = payload.data(using: .utf8) else { return nil }

        let filter = CIFilter.qrCodeGenerator()
        filter.message = data
        filter.correctionLevel = "H"

        guard let outputImage = filter.outputImage else { return nil }
        let scaledImage = outputImage.transformed(by: CGAffineTransform(scaleX: 12, y: 12))
        let context = CIContext()
        guard let cgImage = context.createCGImage(scaledImage, from: scaledImage.extent) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }

    /// Parses invite codes from:
    /// 1. `kosflow://join?code=XXXXXX` (case-insensitive)
    /// 2. Web URL containing `?code=XXXXXX`
    /// 3. Raw 6-character alphanumeric string (`^[A-Za-z0-9]{6}$`)
    /// Returns `nil` for foreign QR codes (QRIS, random URLs, invalid codes).
    static func parseInviteCode(from payload: String) -> String? {
        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let rawCode = normalizeInviteCode(trimmed) {
            return rawCode
        }

        guard let components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased()
        else {
            return nil
        }

        switch scheme {
        case "kosflow":
            let host = components.host?.lowercased() ?? ""
            let path = components.path.lowercased()
            let isJoinRoute = host == "join" || (host.isEmpty && (path == "/join" || path == "join"))
            guard isJoinRoute else { return nil }
            guard let rawCode = components.queryItems?.first(where: { $0.name.lowercased() == "code" })?.value else {
                return nil
            }
            return normalizeInviteCode(rawCode)

        case "http", "https":
            guard let rawCode = components.queryItems?.first(where: { $0.name.lowercased() == "code" })?.value else {
                return nil
            }
            return normalizeInviteCode(rawCode)

        default:
            return nil
        }
    }

    /// Detects and validates a KosFlow group invite QR code from a gallery/rendered UIImage.
    static func detectInviteCode(in image: UIImage) -> String? {
        let ciImage: CIImage?
        if let existing = image.ciImage {
            ciImage = existing
        } else if let cgImage = image.cgImage {
            ciImage = CIImage(cgImage: cgImage)
        } else {
            ciImage = nil
        }

        guard let sourceImage = ciImage else { return nil }

        let detector = CIDetector(
            ofType: CIDetectorTypeQRCode,
            context: nil,
            options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]
        )

        guard let features = detector?.features(in: sourceImage) as? [CIQRCodeFeature] else {
            return nil
        }

        for feature in features {
            if let message = feature.messageString,
               let inviteCode = parseInviteCode(from: message) {
                return inviteCode
            }
        }
        return nil
    }
}
