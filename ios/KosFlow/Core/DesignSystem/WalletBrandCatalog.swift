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
        isLightSurface ? Color(hex: 0x111318).opacity(0.66) : Color.white.opacity(0.75)
    }

    var assetImageName: String {
        "brand_\(code)"
    }
}

enum WalletBrandCatalog {
    static let customBankCode = "bank_other"
    static let customEWalletCode = "ewallet_other"
    static let cashCode = "cash"

    // Card surface colors are calibrated specifically so each official transparent logo
    // renders cleanly with strong contrast directly on the card without a white sticker box.
    static let indonesianBanks: [WalletBrand] = [
        WalletBrand(
            code: "bca",
            displayName: "BCA",
            shortMark: "BCA",
            walletType: .bank,
            gradientStartHex: 0xE6F1FC,
            gradientEndHex: 0xC8DFF8,
            accentHex: 0x00529C,
            isLightSurface: true,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "mandiri",
            displayName: "Mandiri",
            shortMark: "MDR",
            walletType: .bank,
            gradientStartHex: 0xECF3FB,
            gradientEndHex: 0xD3E2F4,
            accentHex: 0x003D79,
            isLightSurface: true,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "bri",
            displayName: "BRI",
            shortMark: "BRI",
            walletType: .bank,
            gradientStartHex: 0xEAF3FD,
            gradientEndHex: 0xCEE1F9,
            accentHex: 0x00529B,
            isLightSurface: true,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "bni",
            displayName: "BNI",
            shortMark: "BNI",
            walletType: .bank,
            gradientStartHex: 0xEEF7F8,
            gradientEndHex: 0xD4ECEE,
            accentHex: 0xF15A23,
            isLightSurface: true,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "bsi",
            displayName: "BSI",
            shortMark: "BSI",
            walletType: .bank,
            gradientStartHex: 0xE6F8F7,
            gradientEndHex: 0xC9EEEB,
            accentHex: 0x00A39D,
            isLightSurface: true,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "cimb",
            displayName: "CIMB Niaga",
            shortMark: "CIMB",
            walletType: .bank,
            gradientStartHex: 0xFCEEEF,
            gradientEndHex: 0xF4D5D8,
            accentHex: 0x991B1B,
            isLightSurface: true,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "jago",
            displayName: "Bank Jago",
            shortMark: "JAGO",
            walletType: .bank,
            gradientStartHex: 0xFEF5D1,
            gradientEndHex: 0xFDE696,
            accentHex: 0x111318,
            isLightSurface: true,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "seabank",
            displayName: "SeaBank",
            shortMark: "SEA",
            walletType: .bank,
            gradientStartHex: 0xFFF2E6,
            gradientEndHex: 0xFFE0C7,
            accentHex: 0xFF6B00,
            isLightSurface: true,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "blu",
            displayName: "blu by BCA Digital",
            shortMark: "blu",
            walletType: .bank,
            gradientStartHex: 0xE6FAFC,
            gradientEndHex: 0xC8F0F6,
            accentHex: 0x0284C7,
            isLightSurface: true,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "jenius",
            displayName: "Jenius",
            shortMark: "JNS",
            walletType: .bank,
            gradientStartHex: 0xE7F6FE,
            gradientEndHex: 0xC9EBFC,
            accentHex: 0x0284C7,
            isLightSurface: true,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "permata",
            displayName: "Bank Permata",
            shortMark: "PRM",
            walletType: .bank,
            gradientStartHex: 0xEEF3FB,
            gradientEndHex: 0xD7E3F5,
            accentHex: 0x0060FF,
            isLightSurface: true,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "danamon",
            displayName: "Bank Danamon",
            shortMark: "BDMN",
            walletType: .bank,
            gradientStartHex: 0xFFF9E5,
            gradientEndHex: 0xFCEEC2,
            accentHex: 0x046A38,
            isLightSurface: true,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "ocbc",
            displayName: "OCBC",
            shortMark: "OCBC",
            walletType: .bank,
            gradientStartHex: 0xFDF0F0,
            gradientEndHex: 0xF8D6D8,
            accentHex: 0xDC2626,
            isLightSurface: true,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "mega",
            displayName: "Bank Mega",
            shortMark: "MEGA",
            walletType: .bank,
            gradientStartHex: 0xFFF6EB,
            gradientEndHex: 0xFDE7C8,
            accentHex: 0xEA580C,
            isLightSurface: true,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "neobank",
            displayName: "Bank Neo (BNC)",
            shortMark: "NEO",
            walletType: .bank,
            gradientStartHex: 0xFEFCE8,
            gradientEndHex: 0xFDE98D,
            accentHex: 0x1F2937,
            isLightSurface: true,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "allobank",
            displayName: "Allo Bank",
            shortMark: "ALLO",
            walletType: .bank,
            gradientStartHex: 0xF3EFFD,
            gradientEndHex: 0xE2D7F9,
            accentHex: 0x4F46E5,
            isLightSurface: true,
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
            gradientStartHex: 0xE6F9FD,
            gradientEndHex: 0xC8EFF7,
            accentHex: 0x00AED6,
            isLightSurface: true,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "ovo",
            displayName: "OVO",
            shortMark: "OVO",
            walletType: .ewallet,
            gradientStartHex: 0xF2EDFC,
            gradientEndHex: 0xDFD3F6,
            accentHex: 0x4C3494,
            isLightSurface: true,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "dana",
            displayName: "DANA",
            shortMark: "DANA",
            walletType: .ewallet,
            gradientStartHex: 0xE8F4FE,
            gradientEndHex: 0xCBE6FC,
            accentHex: 0x118EEA,
            isLightSurface: true,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "shopeepay",
            displayName: "ShopeePay",
            shortMark: "SPay",
            walletType: .ewallet,
            gradientStartHex: 0xFEEFEB,
            gradientEndHex: 0xFCD9D0,
            accentHex: 0xEE4D2D,
            isLightSurface: true,
            isCustomFallback: false
        ),
        WalletBrand(
            code: "linkaja",
            displayName: "LinkAja",
            shortMark: "LA",
            walletType: .ewallet,
            gradientStartHex: 0xFEF0F0,
            gradientEndHex: 0xFAD7D7,
            accentHex: 0xE11D48,
            isLightSurface: true,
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

// MARK: - Brand Logo Badge (No White Sticker Background)

struct WalletBrandLogoView: View {
    let brand: WalletBrand
    var size: CGFloat = 32
    var onCardSurface: Bool = false
    var fixedSlotWidth: CGFloat? = nil

    var body: some View {
        let slotWidth = fixedSlotWidth ?? (onCardSurface ? (brand.code == "linkaja" ? size : size * 1.56) : size * 1.48)

        if let uiImage = UIImage(named: brand.assetImageName) {
            let isSquareMark = brand.code == "linkaja"
            let targetWidth = isSquareMark ? size : size * 1.56

            if onCardSurface {
                // Directly on the card gradient surface with zero white sticker background
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: targetWidth, height: size * 0.86)
                    .clipShape(RoundedRectangle(cornerRadius: isSquareMark ? size * 0.24 : 0, style: .continuous))
            } else {
                // Transparent rendering on picker/list surfaces inside a uniform-width slot
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: min(targetWidth, slotWidth), maxHeight: size * 0.84)
                    .clipShape(RoundedRectangle(cornerRadius: isSquareMark ? size * 0.22 : 0, style: .continuous))
                    .frame(width: slotWidth, height: size, alignment: .center)
            }
        } else if brand.code == WalletBrandCatalog.cashCode {
            cashBanknoteEmblem
                .frame(
                    width: onCardSurface ? size * 1.24 : slotWidth,
                    height: size,
                    alignment: .center
                )
        } else {
            vectorEmblem
                .frame(width: size, height: size)
                .frame(width: onCardSurface ? size : slotWidth, height: size, alignment: .center)
        }
    }

    @ViewBuilder
    private var cashBanknoteEmblem: some View {
        let billWidth = size * 1.14
        let billHeight = size * 0.68
        let cornerRadius = size * 0.16

        let backFill: Color = onCardSurface
            ? Color.white.opacity(0.32)
            : Color(hex: 0x22C55E).opacity(0.38)
        let frontGradient: [Color] = onCardSurface
            ? [Color.white, Color.white.opacity(0.88)]
            : [Color(hex: 0x22C55E), Color(hex: 0x15803D)]
        let badgeCircleColor: Color = onCardSurface
            ? Color(hex: 0x15803D).opacity(0.14)
            : Color.white.opacity(0.18)
        let rpColor: Color = onCardSurface
            ? Color(hex: 0x15803D)
            : Color.white

        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(backFill)
                .frame(width: billWidth, height: billHeight)
                .rotationEffect(.degrees(-7))
                .offset(x: size * 0.05, y: -size * 0.06)

            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: frontGradient,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .stroke(
                                onCardSurface ? Color.white.opacity(0.55) : Color(hex: 0x166534).opacity(0.22),
                                lineWidth: 0.75
                            )
                    )

                Circle()
                    .fill(badgeCircleColor)
                    .frame(width: size * 0.44, height: size * 0.44)

                Text("Rp")
                    .font(.system(size: size * 0.25, weight: .heavy, design: .rounded))
                    .foregroundStyle(rpColor)
                    .minimumScaleFactor(0.6)
            }
            .frame(width: billWidth, height: billHeight)
            .offset(x: -size * 0.02, y: size * 0.04)
        }
    }

    @ViewBuilder
    private var vectorEmblem: some View {
        if onCardSurface {
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                    .fill(brand.isLightSurface ? Color.black.opacity(0.08) : Color.white.opacity(0.18))
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                            .stroke(brand.primaryForeground.opacity(0.22), lineWidth: 1)
                    )

                emblemContent(foreground: brand.primaryForeground)
            }
        } else {
            let listForeground: Color = brand.code == WalletBrandCatalog.customEWalletCode
                ? KosFlowColors.accentPrimary
                : KosFlowColors.textSecondary
            emblemContent(foreground: listForeground)
        }
    }

    @ViewBuilder
    private func emblemContent(foreground: Color) -> some View {
        switch brand.code {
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
                .font(.system(size: size * 0.28, weight: .heavy, design: .rounded))
                .foregroundStyle(foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 2)
        }
    }
}
