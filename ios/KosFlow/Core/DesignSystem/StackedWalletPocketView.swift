import SwiftUI

struct StackedWalletPocketView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let wallets: [WalletDTO]
    @Binding var selectedWalletId: String?
    @Binding var isBalanceHidden: Bool
    let onSetDefault: (WalletDTO) -> Void
    let onSelectFromAllSheet: () -> Void

    private let maxVisibleCards = 4
    private let peekStepY: CGFloat = 34
    private let cardHeight: CGFloat = 178
    private let pocketHeight: CGFloat = 122

    private var activeWallet: WalletDTO? {
        if let selectedWalletId, let match = wallets.first(where: { $0.id == selectedWalletId }) {
            return match
        }
        return wallets.first(where: { $0.isDefault }) ?? wallets.first
    }

    /// Cards ordered from front (`index == 0`, active card) to back (`index == N - 1`)
    private var orderedVisibleCards: [WalletDTO] {
        guard !wallets.isEmpty else { return [] }
        let active = activeWallet ?? wallets[0]
        var others = wallets.filter { $0.id != active.id }
        if others.count > maxVisibleCards - 1 {
            others = Array(others.prefix(maxVisibleCards - 1))
        }
        return [active] + others
    }

    private var stackExtraTopHeight: CGFloat {
        CGFloat(max(0, orderedVisibleCards.count - 1)) * peekStepY
    }

    private var containerHeight: CGFloat {
        cardHeight + 34 + stackExtraTopHeight
    }

    var body: some View {
        VStack(spacing: 12) {
            ZStack(alignment: .bottom) {
                // Layered cards tucked behind the leather pocket
                ForEach(Array(orderedVisibleCards.enumerated()), id: \.element.id) { depthIndex, wallet in
                    let brand = WalletBrandCatalog.resolve(for: wallet)
                    let isFront = depthIndex == 0
                    let offsetY = -CGFloat(depthIndex) * peekStepY - 34
                    let scale = 1.0 - CGFloat(depthIndex) * 0.045

                    stackedCardLayer(
                        wallet: wallet,
                        brand: brand,
                        isFront: isFront
                    )
                    .scaleEffect(scale, anchor: .top)
                    .offset(y: offsetY)
                    .zIndex(Double(orderedVisibleCards.count - depthIndex))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard !isFront else { return }
                        selectWallet(wallet)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(isFront ? [] : .isButton)
                    .accessibilityLabel(
                        isFront
                            ? "\(wallet.name), kartu aktif"
                            : "Pilih kartu \(wallet.name)"
                    )
                }

                // Foreground matte black leather wallet pocket
                if let activeWallet {
                    foregroundLeatherPocket(activeWallet: activeWallet)
                        .zIndex(Double(orderedVisibleCards.count + 5))
                }
            }
            .frame(height: containerHeight, alignment: .bottom)
            .gesture(
                DragGesture(minimumDistance: 24)
                    .onEnded { value in
                        guard wallets.count > 1 else { return }
                        if value.translation.height > 28 || value.translation.width < -36 {
                            cycleCard(step: 1)
                        } else if value.translation.height < -28 || value.translation.width > 36 {
                            cycleCard(step: -1)
                        }
                    }
            )
            .animation(
                reduceMotion ? .none : .spring(response: 0.44, dampingFraction: 0.78),
                value: activeWallet?.id
            )

            if wallets.count >= 2 {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    onSelectFromAllSheet()
                } label: {
                    HStack(spacing: 5) {
                        Text("Lihat semua kartu (\(wallets.count))")
                            .font(.system(size: 13, weight: .medium))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(KosFlowColors.textSecondary)
                    .frame(minHeight: 30)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Individual Stacked Card Layer

    private func stackedCardLayer(
        wallet: WalletDTO,
        brand: WalletBrand,
        isFront: Bool
    ) -> some View {
        let cardNumberDisplay = WalletCardNumberFormatter.displayText(
            cardNumber: wallet.cardNumber,
            isHidden: isBalanceHidden
        )
        let peekingHint = WalletCardNumberFormatter.shortLast4(cardNumber: wallet.cardNumber)
            ?? wallet.type.displayName

        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: brand.gradientColors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    // Subtle metallic top sheen
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(brand.isLightSurface ? 0.30 : 0.16),
                                    Color.clear,
                                ],
                                startPoint: .top,
                                endPoint: .center
                            )
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Color.white.opacity(isFront ? 0.24 : 0.16), lineWidth: 1)
                )
                .shadow(
                    color: Color.black.opacity(isFront ? 0.18 : 0.12),
                    radius: isFront ? 10 : 6,
                    x: 0,
                    y: 4
                )

            HStack(alignment: .center, spacing: 10) {
                WalletBrandLogoView(brand: brand, size: isFront ? 30 : 24, onCardSurface: true)

                VStack(alignment: .leading, spacing: 1) {
                    Text(wallet.name)
                        .font(.system(size: isFront ? 15 : 13, weight: .semibold))
                        .foregroundStyle(brand.primaryForeground)
                        .lineLimit(1)

                    if isFront {
                        Text(wallet.type.displayName)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(brand.secondaryForeground)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                if isFront {
                    if let cardNumberDisplay {
                        Text(cardNumberDisplay)
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(brand.primaryForeground.opacity(0.92))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                } else {
                    Text(peekingHint)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(brand.secondaryForeground)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, isFront ? 16 : 9)
        }
        .frame(height: cardHeight)
    }

    // MARK: - Matte Black Leather Pocket Overlay

    private func foregroundLeatherPocket(activeWallet: WalletDTO) -> some View {
        ZStack(alignment: .bottom) {
            WalletPocketShape()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(hex: 0x262932),
                            KosFlowColors.surfaceDarkStart,
                            KosFlowColors.surfaceDarkEnd,
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    WalletPocketShape()
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                )
                .overlay(
                    WalletPocketShape()
                        .stroke(
                            Color.white.opacity(0.18),
                            style: StrokeStyle(lineWidth: 1, dash: [4, 4])
                        )
                        .padding(6)
                )
                .frame(height: pocketHeight)
                .clipShape(
                    UnevenRoundedRectangle(
                        topLeadingRadius: 4,
                        bottomLeadingRadius: 26,
                        bottomTrailingRadius: 26,
                        topTrailingRadius: 4,
                        style: .continuous
                    )
                )
                .shadow(color: Color.black.opacity(0.24), radius: 14, x: 0, y: 8)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .center) {
                    Text("Saldo \(activeWallet.name)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.68))
                        .lineLimit(1)

                    Spacer()

                    if activeWallet.isDefault {
                        Text("Default")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(KosFlowColors.accentPrimary)
                            .clipShape(Capsule())
                    } else {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            onSetDefault(activeWallet)
                        } label: {
                            Text("Jadikan Default")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.90))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.14))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(alignment: .center, spacing: 10) {
                    Text(RupiahFormatter.string(from: activeWallet.balanceIdr, hidden: isBalanceHidden))
                        .font(.system(size: 26, weight: .bold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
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
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.86))
                            .frame(width: 30, height: 30)
                            .background(Color.white.opacity(0.14))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isBalanceHidden ? "Tampilkan saldo" : "Sembunyikan saldo")

                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 18)
        }
    }

    // MARK: - Selection Helpers

    private func selectWallet(_ wallet: WalletDTO) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if reduceMotion {
            selectedWalletId = wallet.id
        } else {
            withAnimation(.spring(response: 0.44, dampingFraction: 0.78)) {
                selectedWalletId = wallet.id
            }
        }
    }

    private func cycleCard(step: Int) {
        guard let active = activeWallet,
              let idx = wallets.firstIndex(where: { $0.id == active.id }),
              wallets.count > 1 else {
            return
        }
        let nextIdx = (idx + step + wallets.count) % wallets.count
        selectWallet(wallets[nextIdx])
    }
}
