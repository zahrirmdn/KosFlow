//
// KosFlowTheme.swift
// Simpan di: ios/KosFlow/Core/DesignSystem/KosFlowTheme.swift
// Acuan kode token & komponen dasar dari docs/design.md (Soft Tactile Minimalism)
//

import SwiftUI
import UIKit

// ============================================================================
// 1. Color Tokens (Adaptive Light & Dark Mode)
// ============================================================================

enum KosFlowColors {
    static let bgCanvas = Color(
        light: Color(hex: 0xF4F4F6),
        dark: Color(hex: 0x0C0C0E)
    )
    static let bgCard = Color(
        light: Color(hex: 0xFFFFFF),
        dark: Color(hex: 0x1C1C1E)
    )
    static let bgInset = Color(
        light: Color(hex: 0xF6F6F8),
        dark: Color(hex: 0x26262A)
    )

    static let surfaceDarkStart = Color(hex: 0x1F1F24)
    static let surfaceDarkEnd = Color(hex: 0x141418)

    static let accentPrimary = Color(hex: 0x0A84FF)
    static let semanticSuccess = Color(
        light: Color(hex: 0x10B981),
        dark: Color(hex: 0x34D399)
    )
    static let semanticDanger = Color(
        light: Color(hex: 0xEF4444),
        dark: Color(hex: 0xF87171)
    )
    static let semanticWarning = Color(
        light: Color(hex: 0xF59E0B),
        dark: Color(hex: 0xFBBF24)
    )

    static let textPrimary = Color(
        light: Color(hex: 0x111113),
        dark: Color(hex: 0xF5F5F7)
    )
    static let textSecondary = Color(
        light: Color(hex: 0x6E6E73),
        dark: Color(hex: 0xA1A1A6)
    )
    static let textTertiary = Color(
        light: Color(hex: 0x98989D),
        dark: Color(hex: 0x6E6E73)
    )
    static let borderSubtle = Color(
        light: Color.black.opacity(0.05),
        dark: Color.white.opacity(0.08)
    )
}

extension Color {
    init(hex: UInt, alpha: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }

    init(light: Color, dark: Color) {
        self.init(
            UIColor { traits in
                traits.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light)
            }
        )
    }
}

// ============================================================================
// 2. Spacing & Radius Constants
// ============================================================================

enum KosFlowMetrics {
    static let screenPadding: CGFloat = 20
    static let sectionSpacing: CGFloat = 20
    static let cardRadius: CGFloat = 24
    static let insetRadius: CGFloat = 16
    static let dockBottomClearance: CGFloat = 32
}

// ============================================================================
// 3. Elevated Card Modifier & Format Rupiah Helper
// ============================================================================

struct KosFlowCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var radius: CGFloat = KosFlowMetrics.cardRadius
    var padding: CGFloat = 18

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(KosFlowColors.bgCard)
                    .overlay(
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                    )
                    .shadow(
                        color: colorScheme == .light ? Color.black.opacity(0.04) : .clear,
                        radius: 12,
                        x: 0,
                        y: 4
                    )
            )
    }
}

extension View {
    func kosFlowCard(
        radius: CGFloat = KosFlowMetrics.cardRadius,
        padding: CGFloat = 18
    ) -> some View {
        modifier(KosFlowCardModifier(radius: radius, padding: padding))
    }
}

enum RupiahFormatter {
    private static let formatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = "."
        f.decimalSeparator = ","
        f.maximumFractionDigits = 0
        return f
    }()

    static func decimalString(from amountIdr: Int64) -> String {
        let absVal = abs(amountIdr)
        return formatter.string(from: NSNumber(value: absVal)) ?? "\(absVal)"
    }

    static func string(from amountIdr: Int64, hidden: Bool = false) -> String {
        if hidden { return "Rp ••••••" }
        let formatted = decimalString(from: amountIdr)
        return amountIdr < 0 ? "-Rp\(formatted)" : "Rp\(formatted)"
    }

    static func signedString(from amountIdr: Int64, isPositive: Bool?, hidden: Bool = false) -> String {
        if hidden { return "Rp ••••••" }
        let base = string(from: abs(amountIdr), hidden: false)
        guard let isPositive else { return base }
        return isPositive ? "+\(base)" : "-\(base)"
    }
}

// ============================================================================
// 4. Striped Progress Bar (Adaptasi Komponen "Card Limits" untuk Beban Bulanan)
// ============================================================================

struct StripedProgressBar: View {
    let progress: Double // 0.0 ... 1.0

    var clamped: Double { min(max(progress, 0.0), 1.0) }

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let activeWidth = max(24, width * clamped)

            ZStack(alignment: .leading) {
                // Track bergaris miring (diagonal hatched)
                Capsule()
                    .fill(KosFlowColors.bgInset)
                    .overlay(
                        Canvas { context, size in
                            let step: CGFloat = 9
                            var x: CGFloat = -size.height
                            while x < size.width + size.height {
                                var path = Path()
                                path.move(to: CGPoint(x: x, y: size.height))
                                path.addLine(to: CGPoint(x: x + size.height, y: 0))
                                context.stroke(
                                    path,
                                    with: .color(KosFlowColors.accentPrimary.opacity(0.28)),
                                    lineWidth: 2
                                )
                                x += step
                            }
                        }
                        .clipShape(Capsule())
                    )

                // Fill biru aktif + knob indikator
                Capsule()
                    .fill(KosFlowColors.accentPrimary)
                    .frame(width: activeWidth)
                    .overlay(alignment: .trailing) {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 14, height: 14)
                            .overlay(
                                Circle()
                                    .fill(KosFlowColors.accentPrimary)
                                    .frame(width: 8, height: 8)
                            )
                            .padding(.trailing, 3)
                    }
            }
        }
        .frame(height: 20)
    }
}

// ============================================================================
// 5. Floating Dark Pill Tab Bar (Adaptasi Dock Bawah Referensi)
// ============================================================================

enum KosFlowTab: String, CaseIterable, Identifiable {
    case home = "Beranda"
    case wallets = "Dompet"
    case groups = "Grup Kos"
    case profile = "Profil"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .home: return "house.fill"
        case .wallets: return "wallet.bifold.fill"
        case .groups: return "person.3.fill"
        case .profile: return "person.crop.circle.fill"
        }
    }
}

struct FloatingPillTabBar: View {
    @Environment(\.colorScheme) private var colorScheme
    @Binding var selectedTab: KosFlowTab
    var onScanTap: () -> Void = {}
    @Namespace private var tabNamespace
    @State private var isScanPressed = false

    var body: some View {
        HStack(spacing: 2) {
            tabSlot(.home)
            tabSlot(.wallets)
            centerSpotlightSlot
            tabSlot(.groups)
            tabSlot(.profile)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [KosFlowColors.surfaceDarkStart, KosFlowColors.surfaceDarkEnd],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    Capsule()
                        .stroke(
                            colorScheme == .dark ? Color.white.opacity(0.10) : Color.clear,
                            lineWidth: 1
                        )
                )
                .shadow(
                    color: colorScheme == .light ? Color.black.opacity(0.22) : .clear,
                    radius: 18,
                    x: 0,
                    y: 8
                )
        )
    }

    private func tabSlot(_ tab: KosFlowTab) -> some View {
        let isSelected = selectedTab == tab
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                selectedTab = tab
            }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: tab.iconName)
                    .font(.system(size: 19, weight: .semibold))
                Text(tab.rawValue)
                    .font(.system(size: 10, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .foregroundStyle(isSelected ? Color.white : Color.white.opacity(0.55))
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background {
                if isSelected {
                    Capsule()
                        .fill(Color.white.opacity(0.16))
                        .padding(.horizontal, 2)
                        .matchedGeometryEffect(id: "ACTIVE_TAB_PILL", in: tabNamespace)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var centerSpotlightSlot: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .overlay(alignment: .center) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.2, dampingFraction: 0.72)) {
                        isScanPressed = true
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.76)) {
                            isScanPressed = false
                        }
                    }
                    onScanTap()
                } label: {
                    ZStack {
                        Circle()
                            .fill(KosFlowColors.accentPrimary)
                            .frame(width: 58, height: 58)

                        Image(systemName: "viewfinder")
                            .font(.system(size: 25, weight: .semibold))
                            .foregroundStyle(Color.white)
                    }
                    .overlay(
                        Circle()
                            .stroke(KosFlowColors.bgCanvas, lineWidth: 3)
                    )
                    .shadow(
                        color: Color(hex: 0x0A84FF).opacity(0.30),
                        radius: 12,
                        x: 0,
                        y: 6
                    )
                    .scaleEffect(isScanPressed ? 0.92 : 1.0)
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .offset(y: -14)
                .accessibilityLabel("Scan struk pengeluaran")
            }
    }
}

// ============================================================================
// 6. Date Formatting & Grouping Helpers
// ============================================================================

@MainActor
enum KosFlowDateHelper {
    private static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoStandard: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "id_ID")
        f.dateFormat = "HH:mm"
        return f
    }()

    private static let shortDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "id_ID")
        f.dateFormat = "d MMM yyyy"
        return f
    }()

    static func parse(_ isoString: String) -> Date? {
        isoFractional.date(from: isoString) ?? isoStandard.date(from: isoString)
    }

    static func sectionTitle(for date: Date, calendar: Calendar = .current) -> String {
        if calendar.isDateInToday(date) { return "Hari Ini" }
        if calendar.isDateInYesterday(date) { return "Kemarin" }
        return shortDateFormatter.string(from: date)
    }

    static func shortDate(from isoString: String) -> String {
        guard let date = parse(isoString) else { return "-" }
        return shortDateFormatter.string(from: date)
    }

    static func timeString(from isoString: String) -> String {
        guard let date = parse(isoString) else { return "--:--" }
        return timeFormatter.string(from: date)
    }
}

// ============================================================================
// 7. Top Bar Controls, Quick Action Tile & Banners
// ============================================================================

@MainActor
private enum KosFlowAvatarImageCache {
    static let shared: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 64
        return cache
    }()

    static func decodeDataUrl(_ raw: String) -> UIImage? {
        let key = raw as NSString
        if let cached = shared.object(forKey: key) {
            return cached
        }
        guard let commaIndex = raw.firstIndex(of: ",") else { return nil }
        let header = raw[..<commaIndex].lowercased()
        guard header.hasPrefix("data:image/"), header.contains(";base64") else { return nil }
        let base64Part = String(raw[raw.index(after: commaIndex)...])
        guard let data = Data(base64Encoded: base64Part, options: .ignoreUnknownCharacters),
              let image = UIImage(data: data) else {
            return nil
        }
        shared.setObject(image, forKey: key)
        return image
    }
}

struct KosFlowAvatarBadge: View {
    let name: String
    var avatarUrl: String? = nil
    var size: CGFloat = 40

    private var initials: String {
        let parts = name
            .split(separator: " ")
            .prefix(2)
            .compactMap { $0.first }
        let joined = String(parts).uppercased()
        return joined.isEmpty ? "KF" : joined
    }

    private var trimmedAvatarUrl: String? {
        guard let raw = avatarUrl?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return nil
        }
        return raw
    }

    var body: some View {
        ZStack {
            initialsFallback

            if let rawUrl = trimmedAvatarUrl {
                if rawUrl.hasPrefix("data:image/"),
                   let decodedImage = KosFlowAvatarImageCache.decodeDataUrl(rawUrl) {
                    Image(uiImage: decodedImage)
                        .resizable()
                        .scaledToFill()
                } else if rawUrl.hasPrefix("https://"),
                          let url = URL(string: rawUrl) {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .scaledToFill()
                        default:
                            EmptyView()
                        }
                    }
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(
            Circle()
                .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
        )
    }

    private var initialsFallback: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [KosFlowColors.surfaceDarkStart, KosFlowColors.surfaceDarkEnd],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Text(initials)
                .font(.system(size: size * 0.36, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white)
        }
    }
}

struct KosFlowCircleIconButton: View {
    @Environment(\.colorScheme) private var colorScheme
    let systemImage: String
    let accessibilityLabel: String
    var badgeCount: Int = 0
    let action: () -> Void

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            ZStack(alignment: .topTrailing) {
                Circle()
                    .fill(KosFlowColors.bgCard)
                    .frame(width: 40, height: 40)
                    .overlay(
                        Circle()
                            .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                    )
                    .shadow(
                        color: colorScheme == .light ? Color.black.opacity(0.05) : .clear,
                        radius: 8,
                        x: 0,
                        y: 3
                    )
                    .overlay(
                        Image(systemName: systemImage)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(KosFlowColors.textPrimary)
                    )

                if badgeCount > 0 {
                    Text(badgeCount > 99 ? "99+" : "\(badgeCount)")
                        .font(.system(size: 10, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 5)
                        .frame(minWidth: 18, minHeight: 18)
                        .background(KosFlowColors.semanticDanger)
                        .clipShape(Capsule())
                        .offset(x: 4, y: -4)
                }
            }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }
}

struct KosFlowQuickActionButton: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String
    let systemImage: String
    var isDisabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            VStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(isDisabled ? KosFlowColors.textTertiary : KosFlowColors.textPrimary)
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isDisabled ? KosFlowColors.textTertiary : KosFlowColors.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 76)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(KosFlowColors.bgCard)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                    )
                    .shadow(
                        color: colorScheme == .light ? Color.black.opacity(0.04) : .clear,
                        radius: 10,
                        x: 0,
                        y: 3
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.6 : 1)
    }
}

struct KosFlowErrorBanner: View {
    let message: String
    var retryAction: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(KosFlowColors.semanticDanger)

            Text(message)
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(KosFlowColors.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let retryAction {
                Button("Coba Lagi") {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    retryAction()
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(KosFlowColors.accentPrimary)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: KosFlowMetrics.insetRadius, style: .continuous)
                .fill(KosFlowColors.semanticDanger.opacity(0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: KosFlowMetrics.insetRadius, style: .continuous)
                        .stroke(KosFlowColors.semanticDanger.opacity(0.24), lineWidth: 1)
                )
        )
    }
}

struct KosFlowEmptyStateCard: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(KosFlowColors.bgInset)
                    .frame(width: 52, height: 52)
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textSecondary)
            }

            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(KosFlowColors.textPrimary)

            Text(message)
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(KosFlowColors.textSecondary)
                .multilineTextAlignment(.center)

            if let actionTitle, let action {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    action()
                } label: {
                    Text(actionTitle)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 44)
                        .background(KosFlowColors.accentPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .kosFlowCard(radius: KosFlowMetrics.cardRadius, padding: 24)
    }
}

struct KosFlowSkeletonCard: View {
    var height: CGFloat = 120

    var body: some View {
        RoundedRectangle(cornerRadius: KosFlowMetrics.cardRadius, style: .continuous)
            .fill(KosFlowColors.bgCard)
            .frame(height: height)
            .overlay(
                VStack(alignment: .leading, spacing: 12) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(KosFlowColors.bgInset)
                        .frame(width: 120, height: 14)
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(KosFlowColors.bgInset)
                        .frame(width: 200, height: 26)
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(KosFlowColors.bgInset)
                        .frame(maxWidth: .infinity, maxHeight: 16)
                }
                .padding(18)
            )
            .overlay(
                RoundedRectangle(cornerRadius: KosFlowMetrics.cardRadius, style: .continuous)
                    .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
            )
            .redacted(reason: .placeholder)
    }
}

// ============================================================================
// 8. Tactile Hero Wallet Card (Saku Dompet + Garis Jahitan)
// ============================================================================

struct WalletPocketShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let dipDepth: CGFloat = 24
        let dipHalfWidth: CGFloat = min(rect.width * 0.24, 72)
        let midX = rect.midX

        path.move(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: midX - dipHalfWidth, y: 0))
        path.addCurve(
            to: CGPoint(x: midX, y: dipDepth),
            control1: CGPoint(x: midX - dipHalfWidth * 0.48, y: 0),
            control2: CGPoint(x: midX - dipHalfWidth * 0.38, y: dipDepth)
        )
        path.addCurve(
            to: CGPoint(x: midX + dipHalfWidth, y: 0),
            control1: CGPoint(x: midX + dipHalfWidth * 0.38, y: dipDepth),
            control2: CGPoint(x: midX + dipHalfWidth * 0.48, y: 0)
        )
        path.addLine(to: CGPoint(x: rect.width, y: 0))
        path.addLine(to: CGPoint(x: rect.width, y: rect.height))
        path.addLine(to: CGPoint(x: 0, y: rect.height))
        path.closeSubpath()
        return path
    }
}

struct WalletPocketCard: View {
    let wallet: WalletDTO
    @Binding var isBalanceHidden: Bool
    var onSetDefault: (() -> Void)? = nil

    var body: some View {
        ZStack(alignment: .bottom) {
            // Base matte obsidian card
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [KosFlowColors.surfaceDarkStart, KosFlowColors.surfaceDarkEnd],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            // Top card header inside card behind pocket
            VStack {
                HStack(alignment: .center, spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(Color.white.opacity(0.12))
                            .frame(width: 34, height: 34)
                        Image(systemName: wallet.type.systemImage)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Color.white)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(wallet.name)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color.white)
                            .lineLimit(1)
                        Text(wallet.type.displayName)
                            .font(.system(size: 12, weight: .regular))
                            .foregroundStyle(Color.white.opacity(0.62))
                    }

                    Spacer()

                    if wallet.isDefault {
                        Text("Default")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(KosFlowColors.accentPrimary)
                            .clipShape(Capsule())
                    } else if let onSetDefault {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            onSetDefault()
                        } label: {
                            Text("Jadikan Default")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.88))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color.white.opacity(0.14))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)

                Spacer()
            }

            // Tactile leather-like wallet pocket silhouette with dashed stitching
            WalletPocketShape()
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.08), Color.black.opacity(0.24)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    WalletPocketShape()
                        .stroke(
                            Color.white.opacity(0.14),
                            style: StrokeStyle(lineWidth: 1, dash: [4, 4])
                        )
                        .padding(6)
                )
                .frame(height: 126)
                .clipShape(
                    UnevenRoundedRectangle(
                        topLeadingRadius: 0,
                        bottomLeadingRadius: 26,
                        bottomTrailingRadius: 26,
                        topTrailingRadius: 0,
                        style: .continuous
                    )
                )

            // Bottom pocket content: label, hero balance, eye toggle
            VStack(alignment: .leading, spacing: 6) {
                Text("Saldo Dompet")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.66))

                HStack(alignment: .center, spacing: 10) {
                    Text(RupiahFormatter.string(from: wallet.balanceIdr, hidden: isBalanceHidden))
                        .font(.system(size: 26, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)

                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.easeInOut(duration: 0.18)) {
                            isBalanceHidden.toggle()
                        }
                    } label: {
                        Image(systemName: isBalanceHidden ? "eye.slash" : "eye")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.85))
                            .frame(width: 30, height: 30)
                            .background(Color.white.opacity(0.14))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isBalanceHidden ? "Tampilkan saldo" : "Sembunyikan saldo")

                    Spacer()
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .frame(height: 212)
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.14), radius: 16, x: 0, y: 8)
    }
}

// ============================================================================
// 9. Grouped Transaction Row (Gaya 1: Beranda & Dompet)
// ============================================================================

struct GroupedTransactionSectionHeader: View {
    let title: String

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(KosFlowColors.textSecondary)
            Rectangle()
                .fill(KosFlowColors.borderSubtle)
                .frame(height: 1)
        }
    }
}

struct KosFlowTransactionRow: View {
    let transaction: TransactionDTO
    var walletName: String? = nil

    private var iconName: String {
        switch transaction.type {
        case .income: return "arrow.down.left"
        case .expense: return "bag.fill"
        case .transfer: return "arrow.left.arrow.right"
        case .groupSplit: return "person.2.fill"
        }
    }

    private var iconTint: Color {
        switch transaction.type {
        case .income: return KosFlowColors.semanticSuccess
        case .expense: return KosFlowColors.textPrimary
        case .transfer: return KosFlowColors.accentPrimary
        case .groupSplit: return KosFlowColors.semanticWarning
        }
    }

    private var iconBackground: Color {
        switch transaction.type {
        case .income: return KosFlowColors.semanticSuccess.opacity(0.12)
        case .expense: return KosFlowColors.bgInset
        case .transfer: return KosFlowColors.accentPrimary.opacity(0.12)
        case .groupSplit: return KosFlowColors.semanticWarning.opacity(0.14)
        }
    }

    private var formattedAmount: String {
        switch transaction.type {
        case .income:
            return RupiahFormatter.signedString(
                from: transaction.totalAmountIdr,
                isPositive: true
            )
        case .expense, .groupSplit:
            return RupiahFormatter.signedString(
                from: transaction.totalAmountIdr,
                isPositive: false
            )
        case .transfer:
            return RupiahFormatter.string(from: transaction.totalAmountIdr)
        }
    }

    private var amountColor: Color {
        switch transaction.type {
        case .income: return KosFlowColors.semanticSuccess
        case .transfer: return KosFlowColors.accentPrimary
        case .expense, .groupSplit: return KosFlowColors.textPrimary
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(iconBackground)
                    .frame(width: 40, height: 40)
                Image(systemName: iconName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(iconTint)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(transaction.note?.isEmpty == false ? transaction.note! : transaction.type.displayName)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textPrimary)
                        .lineLimit(1)

                    if transaction.source == .shortcut {
                        Text("Shortcut")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(KosFlowColors.accentPrimary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(KosFlowColors.accentPrimary.opacity(0.12))
                            .clipShape(Capsule())
                    }
                }

                HStack(spacing: 4) {
                    Text(KosFlowDateHelper.shortDate(from: transaction.occurredAt))
                    if let walletName, !walletName.isEmpty {
                        Text("• \(walletName)")
                    } else if transaction.type == .groupSplit {
                        Text("• Porsi \(RupiahFormatter.string(from: transaction.personalShareIdr))")
                            .monospacedDigit()
                    }
                }
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(KosFlowColors.textSecondary)
                .lineLimit(1)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 3) {
                Text(formattedAmount)
                    .font(.system(size: 15, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(amountColor)
                    .lineLimit(1)

                Text(KosFlowDateHelper.timeString(from: transaction.occurredAt))
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(KosFlowColors.textTertiary)
            }
        }
        .padding(.vertical, 6)
    }
}

struct KosFlowTransactionCardRow: View {
    let transaction: TransactionDTO
    var walletName: String? = nil
    let isFirst: Bool
    let isLast: Bool
    let onTap: () -> Void

    var body: some View {
        let topRadius: CGFloat = isFirst ? 20 : 0
        let bottomRadius: CGFloat = isLast ? 20 : 0
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: topRadius,
            bottomLeadingRadius: bottomRadius,
            bottomTrailingRadius: bottomRadius,
            topTrailingRadius: topRadius,
            style: .continuous
        )

        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            onTap()
        } label: {
            VStack(spacing: 0) {
                KosFlowTransactionRow(
                    transaction: transaction,
                    walletName: walletName
                )
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                if !isLast {
                    Rectangle()
                        .fill(KosFlowColors.borderSubtle)
                        .frame(height: 1)
                        .padding(.leading, 68)
                }
            }
            .background(shape.fill(KosFlowColors.bgCard))
            .clipShape(shape)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

@MainActor
struct TransactionDateGroup: Identifiable {
    let id: String
    let title: String
    let items: [TransactionDTO]

    static func group(_ transactions: [TransactionDTO]) -> [TransactionDateGroup] {
        let calendar = Calendar.current
        var buckets: [(key: String, title: String, items: [TransactionDTO])] = []
        var indexByKey: [String: Int] = [:]

        for tx in transactions {
            let parsed = KosFlowDateHelper.parse(tx.occurredAt)
            let key: String
            let title: String
            if let date = parsed {
                let comps = calendar.dateComponents([.year, .month, .day], from: date)
                key = "\(comps.year ?? 0)-\(comps.month ?? 0)-\(comps.day ?? 0)"
                title = KosFlowDateHelper.sectionTitle(for: date, calendar: calendar)
            } else {
                key = "unknown"
                title = "Lainnya"
            }

            if let existingIdx = indexByKey[key] {
                buckets[existingIdx].items.append(tx)
            } else {
                indexByKey[key] = buckets.count
                buckets.append((key: key, title: title, items: [tx]))
            }
        }

        return buckets.map { TransactionDateGroup(id: $0.key, title: $0.title, items: $0.items) }
    }
}

// ============================================================================
// 10. Rich Status Card (Gaya 2: Riwayat Patungan & Pelunasan)
// ============================================================================

struct KosFlowRichStatusCard<FooterRight: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    let icon: String
    let iconTint: Color
    let iconBackground: Color
    let title: String
    let subtitle: String
    let amountText: String
    let dateText: String
    let footerLeftText: String
    @ViewBuilder let footerRight: () -> FooterRight

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    Circle()
                        .fill(iconBackground)
                        .frame(width: 40, height: 40)
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(iconTint)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(KosFlowColors.textPrimary)
                        .lineLimit(1)

                    Text(subtitle)
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(KosFlowColors.textSecondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 3) {
                    Text(amountText)
                        .font(.system(size: 15, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(KosFlowColors.textPrimary)
                        .lineLimit(1)

                    Text(dateText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(KosFlowColors.textTertiary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(KosFlowColors.bgCard)

            Rectangle()
                .fill(KosFlowColors.borderSubtle)
                .frame(height: 1)

            HStack(spacing: 8) {
                Text(footerLeftText)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(KosFlowColors.textSecondary)
                    .lineLimit(1)

                Spacer(minLength: 8)

                footerRight()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(KosFlowColors.bgInset)
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
        )
        .shadow(
            color: colorScheme == .light ? Color.black.opacity(0.04) : .clear,
            radius: 10,
            x: 0,
            y: 4
        )
    }
}

// ============================================================================
// 11. Tactile Modal Sheet Components (Soft Tactile Minimalism)
// ============================================================================

extension View {
    func kosFlowSheetChrome() -> some View {
        self
            .presentationCornerRadius(28)
            .presentationDragIndicator(.visible)
    }
}

struct KosFlowFieldDivider: View {
    var body: some View {
        Rectangle()
            .fill(KosFlowColors.borderSubtle)
            .frame(height: 1)
    }
}

struct KosFlowSheetHeader: View {
    let title: String
    let onClose: () -> Void

    var body: some View {
        HStack {
            KosFlowCircleIconButton(
                systemImage: "xmark",
                accessibilityLabel: "Tutup"
            ) {
                onClose()
            }

            Spacer()

            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(KosFlowColors.textPrimary)
                .lineLimit(1)

            Spacer()

            Color.clear
                .frame(width: 44, height: 44)
        }
        .padding(.horizontal, KosFlowMetrics.screenPadding)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }
}

enum KosFlowPrimaryButtonStyle {
    case dark
    case accent
    case danger
}

struct KosFlowPrimaryCapsuleButton: View {
    let title: String
    var isLoading: Bool = false
    var isDisabled: Bool = false
    var style: KosFlowPrimaryButtonStyle = .dark
    let action: () -> Void

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView()
                        .tint(Color.white)
                }
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(isDisabled ? 0.85 : 1.0))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background {
                switch style {
                case .dark:
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: isDisabled
                                    ? [Color(hex: 0x7A808D), Color(hex: 0x676D79)]
                                    : [KosFlowColors.surfaceDarkStart, KosFlowColors.surfaceDarkEnd],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .overlay(
                            Capsule()
                                .stroke(Color.white.opacity(isDisabled ? 0.08 : 0.10), lineWidth: 1)
                        )
                case .accent:
                    Capsule()
                        .fill(KosFlowColors.accentPrimary.opacity(isDisabled ? 0.50 : 1.0))
                case .danger:
                    Capsule()
                        .fill(KosFlowColors.semanticDanger.opacity(isDisabled ? 0.50 : 1.0))
                }
            }
            .shadow(color: Color.black.opacity(isDisabled ? 0.03 : 0.14), radius: 12, x: 0, y: 5)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled || isLoading)
    }
}

struct KosFlowSheetScaffold<Content: View, FooterAccessory: View>: View {
    let title: String
    let onClose: () -> Void
    var errorMessage: String? = nil
    var primaryTitle: String? = nil
    var primaryStyle: KosFlowPrimaryButtonStyle = .dark
    var isPrimaryLoading: Bool = false
    var isPrimaryDisabled: Bool = false
    var onPrimaryTap: (() -> Void)? = nil
    @ViewBuilder let content: () -> Content
    @ViewBuilder let footerAccessory: () -> FooterAccessory

    var body: some View {
        VStack(spacing: 0) {
            KosFlowSheetHeader(title: title, onClose: onClose)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    content()
                }
                .padding(.horizontal, KosFlowMetrics.screenPadding)
                .padding(.top, 6)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(KosFlowColors.bgCanvas.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            if errorMessage != nil || primaryTitle != nil {
                VStack(spacing: 10) {
                    footerAccessory()

                    if let errorMessage {
                        KosFlowErrorBanner(message: errorMessage)
                    }

                    if let primaryTitle, let onPrimaryTap {
                        KosFlowPrimaryCapsuleButton(
                            title: primaryTitle,
                            isLoading: isPrimaryLoading,
                            isDisabled: isPrimaryDisabled,
                            style: primaryStyle,
                            action: onPrimaryTap
                        )
                    }
                }
                .padding(.horizontal, KosFlowMetrics.screenPadding)
                .padding(.top, 10)
                .padding(.bottom, 12)
                .background(
                    LinearGradient(
                        colors: [
                            KosFlowColors.bgCanvas.opacity(0.0),
                            KosFlowColors.bgCanvas.opacity(0.95),
                            KosFlowColors.bgCanvas,
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
        }
        .kosFlowSheetChrome()
    }
}

extension KosFlowSheetScaffold where FooterAccessory == EmptyView {
    init(
        title: String,
        onClose: @escaping () -> Void,
        errorMessage: String? = nil,
        primaryTitle: String? = nil,
        primaryStyle: KosFlowPrimaryButtonStyle = .dark,
        isPrimaryLoading: Bool = false,
        isPrimaryDisabled: Bool = false,
        onPrimaryTap: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.onClose = onClose
        self.errorMessage = errorMessage
        self.primaryTitle = primaryTitle
        self.primaryStyle = primaryStyle
        self.isPrimaryLoading = isPrimaryLoading
        self.isPrimaryDisabled = isPrimaryDisabled
        self.onPrimaryTap = onPrimaryTap
        self.footerAccessory = { EmptyView() }
        self.content = content
    }
}

private struct KosFlowFormattedNumberField: UIViewRepresentable {
    @Binding var amountText: String

    static func formatDigits(_ raw: String) -> String {
        let digits = raw.filter(\.isNumber)
        guard !digits.isEmpty else { return "" }
        if let value = Int64(digits) {
            return RupiahFormatter.decimalString(from: value)
        }
        return digits
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(amountText: $amountText)
    }

    func makeUIView(context: Context) -> UITextField {
        let textField = UITextField()
        textField.delegate = context.coordinator
        textField.keyboardType = .numberPad
        textField.font = UIFont.monospacedDigitSystemFont(ofSize: 32, weight: .bold)
        textField.textColor = UIColor(KosFlowColors.textPrimary)
        textField.tintColor = UIColor(KosFlowColors.accentPrimary)
        textField.attributedPlaceholder = NSAttributedString(
            string: "0",
            attributes: [
                .foregroundColor: UIColor(KosFlowColors.textTertiary),
                .font: UIFont.monospacedDigitSystemFont(ofSize: 32, weight: .bold),
            ]
        )
        textField.adjustsFontSizeToFitWidth = true
        textField.minimumFontSize = 20
        textField.setContentHuggingPriority(.defaultLow, for: .horizontal)
        textField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textField.text = Self.formatDigits(amountText)
        return textField
    }

    func updateUIView(_ uiView: UITextField, context: Context) {
        context.coordinator.amountText = $amountText
        uiView.textColor = UIColor(KosFlowColors.textPrimary)
        let desired = Self.formatDigits(amountText)
        if uiView.text != desired {
            uiView.text = desired
        }
    }

    @MainActor
    final class Coordinator: NSObject, UITextFieldDelegate {
        var amountText: Binding<String>

        init(amountText: Binding<String>) {
            self.amountText = amountText
        }

        func textField(
            _ textField: UITextField,
            shouldChangeCharactersIn range: NSRange,
            replacementString string: String
        ) -> Bool {
            let current = (textField.text ?? "") as NSString
            var effectiveRange = range

            // If user hits backspace directly on a grouping dot, delete the preceding digit cleanly
            if string.isEmpty,
               range.length == 1,
               range.location < current.length,
               current.substring(with: range) == ".",
               range.location > 0 {
                effectiveRange = NSRange(location: range.location - 1, length: 2)
            }

            let prefixBeforeEdit = current.substring(to: effectiveRange.location)
            let digitsBeforeEdit = prefixBeforeEdit.filter(\.isNumber).count
            let insertedDigits = string.filter(\.isNumber).count
            let targetDigitOffset = digitsBeforeEdit + insertedDigits

            let proposed = current.replacingCharacters(in: effectiveRange, with: string)
            let rawDigits = String(proposed.filter(\.isNumber).prefix(12))

            let normalizedDigits: String
            if rawDigits.isEmpty {
                normalizedDigits = ""
            } else if let value = Int64(rawDigits) {
                normalizedDigits = String(value)
            } else {
                normalizedDigits = rawDigits
            }

            let formatted = KosFlowFormattedNumberField.formatDigits(normalizedDigits)
            textField.text = formatted
            amountText.wrappedValue = normalizedDigits

            // Position cursor after `targetDigitOffset` digits in formatted string
            let clampedTargetDigits = min(targetDigitOffset, normalizedDigits.count)
            var charOffset = 0
            var digitsSeen = 0
            for ch in formatted {
                if digitsSeen >= clampedTargetDigits { break }
                charOffset += 1
                if ch.isNumber {
                    digitsSeen += 1
                }
            }
            if let cursorPos = textField.position(from: textField.beginningOfDocument, offset: charOffset) {
                textField.selectedTextRange = textField.textRange(from: cursorPos, to: cursorPos)
            }

            return false
        }
    }
}

struct KosFlowHeroAmountCard: View {
    let label: String
    @Binding var amountText: String
    var quickChips: [(label: String, amount: Int64)] = [
        ("10rb", 10_000),
        ("25rb", 25_000),
        ("50rb", 50_000),
        ("100rb", 100_000),
    ]

    private var currentNumericAmount: Int64 {
        Int64(amountText.filter(\.isNumber)) ?? 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(label)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(KosFlowColors.textSecondary)

            HStack(alignment: .center, spacing: 8) {
                Text("Rp")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(KosFlowColors.textSecondary)

                KosFlowFormattedNumberField(amountText: $amountText)
                    .frame(height: 40)

                if !amountText.isEmpty {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        amountText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(KosFlowColors.textTertiary)
                            .frame(minWidth: 32, minHeight: 32)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Hapus nominal")
                }
            }

            HStack(spacing: 8) {
                ForEach(quickChips, id: \.amount) { chip in
                    let isSelected = currentNumericAmount == chip.amount
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.easeInOut(duration: 0.16)) {
                            amountText = String(chip.amount)
                        }
                    } label: {
                        Text(chip.label)
                            .font(.system(size: 12, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? Color.white : KosFlowColors.textPrimary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 34)
                            .background(
                                Capsule()
                                    .fill(isSelected ? KosFlowColors.accentPrimary : KosFlowColors.bgInset)
                                    .overlay(
                                        Capsule()
                                            .stroke(
                                                isSelected ? KosFlowColors.accentPrimary : KosFlowColors.borderSubtle,
                                                lineWidth: 1
                                            )
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .kosFlowCard(radius: 24, padding: 20)
    }
}

struct KosFlowPillSwitcher<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let label: (Option) -> String
    @Namespace private var pillNamespace

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.self) { option in
                let isSelected = selection == option
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        selection = option
                    }
                } label: {
                    Text(label(option))
                        .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? KosFlowColors.textPrimary : KosFlowColors.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(KosFlowColors.bgCard)
                                    .shadow(color: Color.black.opacity(0.06), radius: 6, x: 0, y: 2)
                                    .matchedGeometryEffect(id: "PILL_SWITCHER_ACTIVE", in: pillNamespace)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(
            Capsule()
                .fill(KosFlowColors.bgInset)
                .overlay(
                    Capsule()
                        .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                )
        )
    }
}

struct KosFlowWalletChipSelector: View {
    let title: String
    let wallets: [WalletDTO]
    @Binding var selectedWalletId: String
    var includeNoneOption: String? = nil
    var showBalance: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(KosFlowColors.textSecondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if let includeNoneOption {
                        walletChip(
                            id: "",
                            name: includeNoneOption,
                            icon: "slash.circle",
                            balanceText: nil
                        )
                    }

                    ForEach(wallets) { wallet in
                        walletChip(
                            id: wallet.id,
                            name: wallet.name,
                            icon: wallet.type.systemImage,
                            balanceText: showBalance ? RupiahFormatter.string(from: wallet.balanceIdr) : nil
                        )
                    }
                }
            }
        }
    }

    private func walletChip(id: String, name: String, icon: String, balanceText: String?) -> some View {
        let isSelected = selectedWalletId == id
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                selectedWalletId = id
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isSelected ? Color.white : KosFlowColors.textPrimary)

                VStack(alignment: .leading, spacing: 1) {
                    Text(name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isSelected ? Color.white : KosFlowColors.textPrimary)
                        .lineLimit(1)

                    if let balanceText {
                        Text(balanceText)
                            .font(.system(size: 11, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? Color.white.opacity(0.8) : KosFlowColors.textSecondary)
                            .lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isSelected ? KosFlowColors.accentPrimary : KosFlowColors.bgInset)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(isSelected ? KosFlowColors.accentPrimary : KosFlowColors.borderSubtle, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

struct KosFlowOfflineBanner: View {
    var message: String = "Mode Offline: Menampilkan data terakhir"

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(KosFlowColors.semanticWarning.opacity(0.16))
                    .frame(width: 28, height: 28)

                Image(systemName: "wifi.slash")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(KosFlowColors.semanticWarning)
            }

            Text(message)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(KosFlowColors.textPrimary)
                .lineLimit(2)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(KosFlowColors.semanticWarning.opacity(0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(KosFlowColors.semanticWarning.opacity(0.32), lineWidth: 1)
                )
        )
    }
}

struct KosFlowReceiptSummaryBlock: View {
    let itemsSubtotalIdr: Int64
    let finalTotalIdr: Int64

    private var effectiveFinalTotalIdr: Int64 {
        finalTotalIdr > 0 ? finalTotalIdr : itemsSubtotalIdr
    }

    private var adjustmentIdr: Int64 {
        guard finalTotalIdr > 0 else { return 0 }
        return finalTotalIdr - itemsSubtotalIdr
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Ringkasan Struk")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(KosFlowColors.textSecondary)
                Spacer()
            }

            HStack {
                Text("Subtotal Barang")
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(KosFlowColors.textSecondary)

                Spacer()

                Text(RupiahFormatter.string(from: itemsSubtotalIdr))
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(KosFlowColors.textPrimary)
            }

            if adjustmentIdr != 0 {
                HStack {
                    Text(adjustmentIdr < 0 ? "Diskon / Voucher" : "Biaya Tambahan / Ongkir")
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(KosFlowColors.textSecondary)

                    Spacer()

                    Text(
                        adjustmentIdr < 0
                            ? "-Rp\(RupiahFormatter.decimalString(from: abs(adjustmentIdr)))"
                            : "+Rp\(RupiahFormatter.decimalString(from: adjustmentIdr))"
                    )
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(adjustmentIdr < 0 ? KosFlowColors.semanticSuccess : KosFlowColors.textSecondary)
                }
            }

            KosFlowFieldDivider()

            HStack {
                Text("Total Dibayar")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(KosFlowColors.textPrimary)

                Spacer()

                Text(RupiahFormatter.string(from: effectiveFinalTotalIdr))
                    .font(.system(size: 16, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(KosFlowColors.textPrimary)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(KosFlowColors.bgInset)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(KosFlowColors.borderSubtle, lineWidth: 1)
                )
        )
    }
}
