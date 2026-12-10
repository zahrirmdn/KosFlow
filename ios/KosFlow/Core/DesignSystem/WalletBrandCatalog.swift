import SwiftUI
import UIKit

// MARK: - Card Number Formatting & Masking

enum WalletCardNumberFormatter {
    static func digitsOnly(from raw: String) -> String {
        String(raw.filter(\.isNumber).prefix(19))
    }

    static func formatted(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let digits = digitsOnly(from: raw)
        guard !digits.isEmpty else { return nil }
        return stride(from: 0, to: digits.count, by: 4).map { start -> String in
            let startIdx = digits.index(digits.startIndex, offsetBy: start)
            let endIdx = digits.index(startIdx, offsetBy: min(4, digits.count - start))
            return String(digits[startIdx..<endIdx])
        }
        .joined(separator: " ")
    }

    static func displayText(cardNumber: String?, isHidden: Bool) -> String? {
        guard let cardNumber else { return nil }
        let digits = digitsOnly(from: cardNumber)
        guard !digits.isEmpty else { return nil }
        if isHidden {
            let last4 = String(digits.suffix(4))
            return digits.count > 4 ? "•••• •••• •••• \(last4)" : "••••"
        }
        return formatted(digits)
    }

    static func shortLast4(cardNumber: String?) -> String? {
        guard let cardNumber else { return nil }
        let digits = digitsOnly(from: cardNumber)
        guard digits.count >= 4 else { return nil }
        return "•••• \(String(digits.suffix(4)))"
    }
}

// MARK: - Brand Catalog

struct WalletBrand: Identifiable, Hashable {
    let code: String
    let displayName: String
    let shortMark: String
    let walletType: WalletType
    let gradientStartHex: UInt
    let gradientEndHex: UInt
    let accentHex: UInt
    let isLightSurface: Bool
    let isCustomFallback: Bool

    var id: String { code }

    var gradientColors: [Color] {
        [Color(hex: gradientStartHex), Color(hex: gradientEndHex)]
    }

    var primaryForeground: Color {
        isLightSurface ? Color(hex: 0x111318) : Color.white
    }

    var secondaryForeground: Color {
        isLightSurface ? Color(hex: 0x111318).opacity(0.68) : Color.white.opacity(0.75)
    }

    var assetImageName: String {
        "brand_\(code)"
    }
}

enum WalletBrandCatalog {
    static let customBankCode = "bank_other"
    static let customEWalletCode = "ewallet_other"
    static let cashCode = "cash"

    static let indonesianBanks: [WalletBrand] = [
        WalletBrand(
            code: "bca",
            displayName: "BCA",
            shortMark: "BCA",
            walletType: .bank,
            gradientStartHex: 0x00529C,
            gradientEndHex: 0x003268,
            accentHex: 0x38BDF8,
            isLightSurface: false,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "mandiri",
            displayName: "Mandiri",
            shortMark: "MDR",
            walletType: .bank,
            gradientStartHex: 0x003D79,
            gradientEndHex: 0x00244D,
            accentHex: 0xFBBF24,
            isLightSurface: false,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "bri",
            displayName: "BRI",
            shortMark: "BRI",
            walletType: .bank,
            gradientStartHex: 0x00529B,
            gradientEndHex: 0x013468,
            accentHex: 0xFB923C,
            isLightSurface: false,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "bni",
            displayName: "BNI",
            shortMark: "BNI",
            walletType: .bank,
            gradientStartHex: 0xF15A23,
            gradientEndHex: 0xB8390B,
            accentHex: 0x14B8A6,
            isLightSurface: false,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "bsi",
            displayName: "BSI",
            shortMark: "BSI",
            walletType: .bank,
            gradientStartHex: 0x00A39D,
            gradientEndHex: 0x006E6A,
            accentHex: 0xFACC15,
            isLightSurface: false,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "cimb",
            displayName: "CIMB Niaga",
            shortMark: "CIMB",
            walletType: .bank,
            gradientStartHex: 0xB91C1C,
            gradientEndHex: 0x7F1D1D,
            accentHex: 0xFCA5A5,
            isLightSurface: false,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "jago",
            displayName: "Bank Jago",
            shortMark: "JAGO",
            walletType: .bank,
            gradientStartHex: 0xF59E0B,
            gradientEndHex: 0xD97706,
            accentHex: 0x2563EB,
            isLightSurface: true,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "seabank",
            displayName: "SeaBank",
            shortMark: "SEA",
            walletType: .bank,
            gradientStartHex: 0xFF6B00,
            gradientEndHex: 0xCC4B00,
            accentHex: 0xFDE68A,
            isLightSurface: false,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "blu",
            displayName: "blu by BCA Digital",
            shortMark: "blu",
            walletType: .bank,
            gradientStartHex: 0x06B6D4,
            gradientEndHex: 0x0284C7,
            accentHex: 0xE0F2FE,
            isLightSurface: false,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "jenius",
            displayName: "Jenius",
            shortMark: "JNS",
            walletType: .bank,
            gradientStartHex: 0x0EA5E9,
            gradientEndHex: 0x0369A1,
            accentHex: 0xBAE6FD,
            isLightSurface: false,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "permata",
            displayName: "Bank Permata",
            shortMark: "PRM",
            walletType: .bank,
            gradientStartHex: 0x15803D,
            gradientEndHex: 0x14532D,
            accentHex: 0x86EFAC,
            isLightSurface: false,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "danamon",
            displayName: "Bank Danamon",
            shortMark: "BDMN",
            walletType: .bank,
            gradientStartHex: 0xEAB308,
            gradientEndHex: 0xCA8A04,
            accentHex: 0x166534,
            isLightSurface: true,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "ocbc",
            displayName: "OCBC",
            shortMark: "OCBC",
            walletType: .bank,
            gradientStartHex: 0xDC2626,
            gradientEndHex: 0x991B1B,
            accentHex: 0xFEE2E2,
            isLightSurface: false,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "mega",
            displayName: "Bank Mega",
            shortMark: "MEGA",
            walletType: .bank,
            gradientStartHex: 0xEA580C,
            gradientEndHex: 0x9A3412,
            accentHex: 0xFED7AA,
            isLightSurface: false,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "neobank",
            displayName: "Bank Neo (BNC)",
            shortMark: "NEO",
            walletType: .bank,
            gradientStartHex: 0xFACC15,
            gradientEndHex: 0xEAB308,
            accentHex: 0x1F2937,
            isLightSurface: true,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "allobank",
            displayName: "Allo Bank",
            shortMark: "ALLO",
            walletType: .bank,
            gradientStartHex: 0x4F46E5,
            gradientEndHex: 0x312E81,
            accentHex: 0xC7D2FE,
            isLightSurface: false,
            isCustomFallback: false
        ),
    ]

    static let otherBank = WalletBrand(
        code: customBankCode,
        displayName: "Bank Lainnya",
        shortMark: "BANK",
        walletType: .bank,
        gradientStartHex: 0x334155,
        gradientEndHex: 0x1E293B,
        accentHex: 0x94A3B8,
        isLightSurface: false,
        isCustomFallback: true
    )

    static let indonesianEWallets: [WalletBrand] = [
        WalletBrand(
            code: "gopay",
            displayName: "GoPay",
            shortMark: "GP",
            walletType: .ewallet,
            gradientStartHex: 0x00AED6,
            gradientEndHex: 0x007A99,
            accentHex: 0xCCFBF1,
            isLightSurface: false,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "ovo",
            displayName: "OVO",
            shortMark: "OVO",
            walletType: .ewallet,
            gradientStartHex: 0x4C3494,
            gradientEndHex: 0x2E1C66,
            accentHex: 0xC4B5FD,
            isLightSurface: false,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "dana",
            displayName: "DANA",
            shortMark: "DANA",
            walletType: .ewallet,
            gradientStartHex: 0x118EEA,
            gradientEndHex: 0x0A5CA8,
            accentHex: 0xBAE6FD,
            isLightSurface: false,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "shopeepay",
            displayName: "ShopeePay",
            shortMark: "SPay",
            walletType: .ewallet,
            gradientStartHex: 0xEE4D2D,
            gradientEndHex: 0xB82D12,
            accentHex: 0xFED7AA,
            isLightSurface: false,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "linkaja",
            displayName: "LinkAja",
            shortMark: "LA",
            walletType: .ewallet,
            gradientStartHex: 0xE11D48,
            gradientEndHex: 0x9F1239,
            accentHex: 0xFECDD3,
            isLightSurface: false,
            isCustomFallback: false
        ),
    ]

    static let otherEWallet = WalletBrand(
        code: customEWalletCode,
        displayName: "E-Wallet Lainnya",
        shortMark: "EW",
        walletType: .ewallet,
        gradientStartHex: 0x2563EB,
        gradientEndHex: 0x1E3A8A,
        accentHex: 0x93C5FD,
        isLightSurface: false,
        isCustomFallback: true
    )

    static let cashBrand = WalletBrand(
        code: cashCode,
        displayName: "Tunai",
        shortMark: "CASH",
        walletType: .cash,
        gradientStartHex: 0x15803D,
        gradientEndHex: 0x0F5132,
        accentHex: 0x86EFAC,
        isLightSurface: false,
        isCustomFallback: false
    )

    static var allKnownBrands: [WalletBrand] {
        indonesianBanks + [otherBank] + indonesianEWallets + [otherEWallet, cashBrand]
    }

    static func brands(for walletType: WalletType) -> [WalletBrand] {
        switch walletType {
        case .bank:
            return indonesianBanks + [otherBank]
        case .ewallet:
            return indonesianEWallets + [otherEWallet]
        case .cash:
            return [cashBrand]
        }
    }

    static func find(code: String?) -> WalletBrand? {
        guard let code = code?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !code.isEmpty else {
            return nil
        }
        return allKnownBrands.first(where: { $0.code == code })
    }

    static func resolve(for wallet: WalletDTO) -> WalletBrand {
        if let byCode = find(code: wallet.institutionCode) {
            return byCode
        }
        return infer(fromName: wallet.name, type: wallet.type)
    }

    static func infer(fromName name: String, type: WalletType) -> WalletBrand {
        let lower = name.lowercased()
        switch type {
        case .cash:
            return cashBrand
        case .bank:
            if lower.contains("bca digital") || lower.contains("blu") { return find(code: "blu") ?? otherBank }
            if lower.contains("bca") { return find(code: "bca") ?? otherBank }
            if lower.contains("mandiri") { return find(code: "mandiri") ?? otherBank }
            if lower.contains("bri") { return find(code: "bri") ?? otherBank }
            if lower.contains("bni") { return find(code: "bni") ?? otherBank }
            if lower.contains("bsi") || lower.contains("syariah") { return find(code: "bsi") ?? otherBank }
            if lower.contains("cimb") || lower.contains("niaga") { return find(code: "cimb") ?? otherBank }
            if lower.contains("jago") { return find(code: "jago") ?? otherBank }
            if lower.contains("seabank") || lower.contains("sea bank") { return find(code: "seabank") ?? otherBank }
            if lower.contains("jenius") || lower.contains("btpn") { return find(code: "jenius") ?? otherBank }
            if lower.contains("permata") { return find(code: "permata") ?? otherBank }
            if lower.contains("danamon") { return find(code: "danamon") ?? otherBank }
            if lower.contains("ocbc") || lower.contains("nisp") { return find(code: "ocbc") ?? otherBank }
            if lower.contains("mega") { return find(code: "mega") ?? otherBank }
            if lower.contains("neo") || lower.contains("bnc") { return find(code: "neobank") ?? otherBank }
            if lower.contains("allo") { return find(code: "allobank") ?? otherBank }
            return otherBank
        case .ewallet:
            if lower.contains("gopay") { return find(code: "gopay") ?? otherEWallet }
            if lower.contains("ovo") { return find(code: "ovo") ?? otherEWallet }
            if lower.contains("dana") { return find(code: "dana") ?? otherEWallet }
            if lower.contains("shopee") { return find(code: "shopeepay") ?? otherEWallet }
            if lower.contains("linkaja") { return find(code: "linkaja") ?? otherEWallet }
            return otherEWallet
        }
    }
}

// MARK: - Brand Logo Badge

struct WalletBrandLogoView: View {
    let brand: WalletBrand
    var size: CGFloat = 32
    var onCardSurface: Bool = false

    var body: some View {
        if let uiImage = UIImage(named: brand.assetImageName) {
            let isSquareMark = brand.code == "linkaja"
            let badgeWidth = isSquareMark ? size : size * 1.56
            let corner = size * 0.28

            Image(uiImage: uiImage)
                .resizable()
                .scaledToFit()
                .padding(.horizontal, isSquareMark ? size * 0.14 : size * 0.18)
                .padding(.vertical, size * 0.14)
                .frame(width: badgeWidth, height: size)
                .background(
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .fill(Color.white)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .stroke(
                            onCardSurface ? Color.white.opacity(0.35) : Color.black.opacity(0.08),
                            lineWidth: 1
                        )
                )
                .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        } else {
            vectorEmblem
                .frame(width: size, height: size)
        }
    }

    @ViewBuilder
    private var vectorEmblem: some View {
        let badgeBg: Color = onCardSurface
            ? (brand.isLightSurface ? Color.black.opacity(0.10) : Color.white.opacity(0.18))
            : Color(hex: brand.gradientStartHex)
        let glyphFg: Color = onCardSurface
            ? brand.primaryForeground
            : brand.primaryForeground

        ZStack {
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .fill(badgeBg)
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                        .stroke(
                            onCardSurface
                                ? brand.primaryForeground.opacity(0.22)
                                : Color.white.opacity(0.14),
                            lineWidth: 1
                        )
                )

            emblemContent(foreground: glyphFg)
        }
    }

    @ViewBuilder
    private func emblemContent(foreground: Color) -> some View {
        switch brand.code {
        case "bca":
            ZStack {
                Circle()
                    .trim(from: 0.08, to: 0.92)
                    .stroke(foreground, style: StrokeStyle(lineWidth: size * 0.09, lineCap: .round))
                    .frame(width: size * 0.62, height: size * 0.62)
                Text("BCA")
                    .font(.system(size: size * 0.24, weight: .heavy, design: .rounded))
                    .foregroundStyle(foreground)
            }
        case "mandiri":
            VStack(spacing: size * 0.05) {
                Capsule()
                    .fill(Color(hex: brand.accentHex))
                    .frame(width: size * 0.56, height: size * 0.11)
                    .rotationEffect(.degrees(-8))
                Text("mdr")
                    .font(.system(size: size * 0.27, weight: .bold, design: .rounded))
                    .foregroundStyle(foreground)
            }
        case "ovo":
            Circle()
                .stroke(foreground, lineWidth: size * 0.16)
                .frame(width: size * 0.46, height: size * 0.46)
        case "dana":
            VStack(spacing: size * 0.06) {
                Capsule()
                    .fill(foreground)
                    .frame(width: size * 0.54, height: size * 0.14)
                Capsule()
                    .fill(foreground.opacity(0.75))
                    .frame(width: size * 0.38, height: size * 0.12)
            }
        case "jago", "blu":
            Text(brand.shortMark)
                .font(.system(size: size * 0.29, weight: .heavy, design: .rounded))
                .foregroundStyle(foreground)
        case WalletBrandCatalog.cashCode:
            Image(systemName: "banknote.fill")
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundStyle(foreground)
        case WalletBrandCatalog.customBankCode:
            Image(systemName: "building.columns.fill")
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(foreground)
        case WalletBrandCatalog.customEWalletCode:
            Image(systemName: "wallet.bifold.fill")
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(foreground)
        default:
            Text(brand.shortMark)
                .font(.system(size: monogramSize, weight: .heavy, design: .rounded))
                .foregroundStyle(foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 2)
        }
    }

    private var monogramSize: CGFloat {
        switch brand.shortMark.count {
        case 1...2: return size * 0.38
        case 3: return size * 0.30
        default: return size * 0.24
        }
    }
}
