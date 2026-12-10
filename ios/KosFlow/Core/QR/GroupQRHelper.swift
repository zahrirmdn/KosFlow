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

    /// Generates a crisp, styled QR code UIImage with rounded Matte Obsidian modules,
    /// styled finder eyes, and a center KosFlow mark backed by High ("H") error correction.
    static func generateQRCode(for inviteCode: String) -> UIImage? {
        guard let normalized = normalizeInviteCode(inviteCode) else { return nil }
        let payload = "kosflow://join?code=\(normalized)"
        guard let data = payload.data(using: .utf8) else { return nil }

        let filter = CIFilter.qrCodeGenerator()
        filter.message = data
        filter.correctionLevel = "H"

        guard let outputImage = filter.outputImage else { return nil }
        let extent = outputImage.extent.integral
        let matrixWidth = Int(extent.width)
        let matrixHeight = Int(extent.height)
        guard matrixWidth > 0, matrixHeight > 0 else { return nil }

        let context = CIContext()
        guard let cgImage = context.createCGImage(outputImage, from: extent) else {
            return nil
        }

        guard let matrix = extractDarkModuleMatrix(from: cgImage, width: matrixWidth, height: matrixHeight) else {
            // Safe fallback to sharp raw upscaled QR
            let scaled = outputImage.transformed(by: CGAffineTransform(scaleX: 12, y: 12))
            guard let fallbackCG = context.createCGImage(scaled, from: scaled.extent) else { return nil }
            return UIImage(cgImage: fallbackCG)
        }

        // Locate bounding box of actual dark modules inside CIQRCodeGenerator's padding
        var minX = matrixWidth
        var minY = matrixHeight
        var maxX = -1
        var maxY = -1
        for y in 0..<matrixHeight {
            for x in 0..<matrixWidth where matrix[y][x] {
                minX = min(minX, x)
                minY = min(minY, y)
                maxX = max(maxX, x)
                maxY = max(maxY, y)
            }
        }
        guard maxX > minX, maxY > minY else { return nil }

        let contentCols = maxX - minX + 1
        let contentRows = maxY - minY + 1
        let canvasSide: CGFloat = 660
        let quietModules: CGFloat = 1.5
        let totalSpan = CGFloat(max(contentCols, contentRows)) + quietModules * 2
        let moduleSize = canvasSide / totalSpan
        let originX = (canvasSide - CGFloat(contentCols) * moduleSize) / 2
        let originY = (canvasSide - CGFloat(contentRows) * moduleSize) / 2

        let logoImage = UIImage(named: "SplashLogo")
        let centerClearRadiusCols = logoImage != nil ? Double(contentCols) * 0.115 : 0
        let centerCol = Double(contentCols - 1) / 2.0
        let centerRow = Double(contentRows - 1) / 2.0

        let inkColor = UIColor(red: 0.075, green: 0.082, blue: 0.110, alpha: 1) // Matte Obsidian #13151C
        let accentColor = UIColor(red: 0.039, green: 0.518, blue: 1.0, alpha: 1)  // Cobalt Blue #0A84FF

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: canvasSide, height: canvasSide), format: format)

        return renderer.image { ctx in
            let cg = ctx.cgContext
            UIColor.white.setFill()
            cg.fill(CGRect(x: 0, y: 0, width: canvasSide, height: canvasSide))

            // Draw data modules with rounded geometry, skipping 3 finder patterns & center logo cutout
            inkColor.setFill()
            for r in 0..<contentRows {
                for c in 0..<contentCols {
                    let srcX = minX + c
                    let srcY = minY + r
                    guard matrix[srcY][srcX] else { continue }

                    if isInFinderPattern(row: r, col: c, rows: contentRows, cols: contentCols) {
                        continue
                    }

                    if centerClearRadiusCols > 0,
                       abs(Double(c) - centerCol) <= centerClearRadiusCols,
                       abs(Double(r) - centerRow) <= centerClearRadiusCols {
                        continue
                    }

                    let dotRect = CGRect(
                        x: originX + CGFloat(c) * moduleSize + moduleSize * 0.07,
                        y: originY + CGFloat(r) * moduleSize + moduleSize * 0.07,
                        width: moduleSize * 0.86,
                        height: moduleSize * 0.86
                    )
                    let path = UIBezierPath(roundedRect: dotRect, cornerRadius: moduleSize * 0.34)
                    path.fill()
                }
            }

            // Draw 3 crisp rounded finder eyes
            let finderOrigins = [
                (r: 0, c: 0),
                (r: 0, c: contentCols - 7),
                (r: contentRows - 7, c: 0),
            ]
            for f in finderOrigins {
                let fx = originX + CGFloat(f.c) * moduleSize
                let fy = originY + CGFloat(f.r) * moduleSize
                let eyeSize = 7 * moduleSize

                // Outer ring
                let outerInset = moduleSize * 0.5
                let outerRect = CGRect(
                    x: fx + outerInset,
                    y: fy + outerInset,
                    width: eyeSize - outerInset * 2,
                    height: eyeSize - outerInset * 2
                )
                let outerPath = UIBezierPath(roundedRect: outerRect, cornerRadius: moduleSize * 1.75)
                outerPath.lineWidth = moduleSize
                inkColor.setStroke()
                outerPath.stroke()

                // Inner pupil
                let innerRect = CGRect(
                    x: fx + moduleSize * 2.0,
                    y: fy + moduleSize * 2.0,
                    width: moduleSize * 3.0,
                    height: moduleSize * 3.0
                )
                let innerPath = UIBezierPath(roundedRect: innerRect, cornerRadius: moduleSize * 0.85)
                accentColor.setFill()
                innerPath.fill()
            }

            // Center KosFlow emblem badge (safely within < 5% area for level H recovery)
            if let logoImage {
                let badgeSize = CGFloat(contentCols) * moduleSize * 0.215
                let badgeOriginX = (canvasSide - badgeSize) / 2
                let badgeOriginY = (canvasSide - badgeSize) / 2
                let outerPad = badgeSize + moduleSize * 1.1
                let padRect = CGRect(
                    x: (canvasSide - outerPad) / 2,
                    y: (canvasSide - outerPad) / 2,
                    width: outerPad,
                    height: outerPad
                )

                UIColor.white.setFill()
                UIBezierPath(roundedRect: padRect, cornerRadius: outerPad * 0.28).fill()

                let logoRect = CGRect(x: badgeOriginX, y: badgeOriginY, width: badgeSize, height: badgeSize)
                cg.saveGState()
                UIBezierPath(roundedRect: logoRect, cornerRadius: badgeSize * 0.24).addClip()
                logoImage.draw(in: logoRect)
                cg.restoreGState()
            }
        }
    }

    private static func isInFinderPattern(row: Int, col: Int, rows: Int, cols: Int) -> Bool {
        let topLeft = row < 7 && col < 7
        let topRight = row < 7 && col >= cols - 7
        let bottomLeft = row >= rows - 7 && col < 7
        return topLeft || topRight || bottomLeft
    }

    private static func extractDarkModuleMatrix(from cgImage: CGImage, width: Int, height: Int) -> [[Bool]]? {
        var pixels = [UInt8](repeating: 255, count: width * height)
        let colorSpace = CGColorSpaceCreateDeviceGray()
        guard let bitmapCtx = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else {
            return nil
        }
        bitmapCtx.interpolationQuality = .none
        bitmapCtx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        var matrix = Array(repeating: Array(repeating: false, count: width), count: height)
        for y in 0..<height {
            for x in 0..<width {
                matrix[y][x] = pixels[y * width + x] < 128
            }
        }
        return matrix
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
