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
    static let dockBottomClearance: CGFloat = 96
}

// ============================================================================
// 3. Elevated Card Modifier & Format Rupiah Helper
// ============================================================================

struct KosFlowCardModifier: ViewModifier {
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
                    .shadow(color: Color.black.opacity(0.04), radius: 12, x: 0, y: 4)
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

    static func string(from amountIdr: Int64, hidden: Bool = false) -> String {
        if hidden { return "Rp ••••••" }
        let absVal = abs(amountIdr)
        let formatted = formatter.string(from: NSNumber(value: absVal)) ?? "\(absVal)"
        return amountIdr < 0 ? "-Rp\(formatted)" : "Rp\(formatted)"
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
    @Binding var selectedTab: KosFlowTab
    @Namespace private var tabNamespace

    var body: some View {
        HStack(spacing: 6) {
            ForEach(KosFlowTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                        selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.iconName)
                            .font(.system(size: 16, weight: .semibold))
                        if isSelected {
                            Text(tab.rawValue)
                                .font(.system(size: 13, weight: .semibold))
                                .lineLimit(1)
                        }
                    }
                    .foregroundStyle(isSelected ? Color.white : Color.white.opacity(0.55))
                    .padding(.horizontal, isSelected ? 16 : 12)
                    .padding(.vertical, 12)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(Color.white.opacity(0.18))
                                .matchedGeometryEffect(id: "ACTIVE_TAB_PILL", in: tabNamespace)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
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
                .shadow(color: Color.black.opacity(0.24), radius: 18, x: 0, y: 8)
        )
    }
}
