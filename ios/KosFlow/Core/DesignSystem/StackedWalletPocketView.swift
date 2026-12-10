import SwiftUI

struct StackedWalletPocketView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let wallets: [WalletDTO]
    @Binding var selectedWalletId: String?
    @Binding var isBalanceHidden: Bool
    let onSetDefault: (WalletDTO) -> Void
    let onSelectFromAllSheet: () -> Void

    /// Two-step selection state:
    /// 1st tap on a back card -> card slides/pops up slightly (`peekingCardId = wallet.id`)
    /// 2nd tap on that raised card -> switches active card into the front pocket
    @State private var peekingCardId: String?

    private let maxVisibleCards = 4
    private let peekStepY: CGFloat = 40
    private let peekRaiseLiftY: CGFloat = 26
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

    private var extraHeadroomForPeekLift: CGFloat {
        orderedVisibleCards.count > 1 ? peekRaiseLiftY : 0
    }

    private var containerHeight: CGFloat {
        cardHeight + 34 + stackExtraTopHeight + extraHeadroomForPeekLift
    }

    var body: some View {
        VStack(spacing: 12) {
            ZStack(alignment: .bottom) {
                ForEach(Array(orderedVisibleCards.enumerated()), id: \.element.id) { depthIndex, wallet in
                    let brand = WalletBrandCatalog.resolve(for: wallet)
                    let isFront = depthIndex == 0
                    let isPeeking = !isFront && peekingCardId == wallet.id
                    let bottomPadding = CGFloat(depthIndex) * peekStepY + 34 + (isPeeking ? peekRaiseLiftY : 0)
                    let horizontalInset = isPeeking ? max(0, CGFloat(depthIndex) * 7 - 4) : CGFloat(depthIndex) * 7

                    Button {
                        handleCardTap(wallet: wallet, isFront: isFront)
                    } label: {
                        stackedCardLayer(
                            wallet: wallet,
                            brand: brand,
                            isFront: isFront,
                            isPeeking: isPeeking
                        )
                    }
                    .buttonStyle(WalletCardButtonStyle(isInteractive: !isFront || peekingCardId != nil))
                    .padding(.horizontal, horizontalInset)
                    .padding(.bottom, bottomPadding)
                    .zIndex(Double(orderedVisibleCards.count - depthIndex))
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits((!isFront || peekingCardId != nil) ? .isButton : [])
                    .accessibilityLabel(
                        isFront
                            ? (peekingCardId != nil ? "Tutup pratinjau kartu, kembali ke \(wallet.name)" : "\(wallet.name), kartu aktif")
                            : (isPeeking ? "Ketuk lagi untuk membuka kartu \(wallet.name)" : "Tarik kartu \(wallet.name)")
                    )
                }

                // Foreground matte black leather wallet pocket
                if let activeWallet {
                    foregroundLeatherPocket(activeWallet: activeWallet)
                        .zIndex(Double(orderedVisibleCards.count + 5))
                        .contentShape(WalletPocketShape())
                        .onTapGesture {
                            if peekingCardId != nil {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                                    peekingCardId = nil
                                }
                            }
                        }
                }
            }
            .frame(height: containerHeight, alignment: .bottom)
            .animation(
                reduceMotion ? .none : .spring(response: 0.38, dampingFraction: 0.76),
                value: peekingCardId
            )
            .animation(
                reduceMotion ? .none : .spring(response: 0.44, dampingFraction: 0.78),
                value: activeWallet?.id
            )
            .onChange(of: selectedWalletId) { _, _ in
                peekingCardId = nil
            }

            if wallets.count >= 2 {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    peekingCardId = nil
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
                .buttonStyle(.borderless)
            }
        }
    }

    // MARK: - Individual Stacked Card Layer

    private func stackedCardLayer(
        wallet: WalletDTO,
        brand: WalletBrand,
        isFront: Bool,
        isPeeking: Bool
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
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(brand.isLightSurface ? 0.42 : 0.16),
                                    Color.clear,
                                ],
                                startPoint: .top,
                                endPoint: .center
                            )
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(
                            isPeeking
                                ? KosFlowColors.accentPrimary.opacity(0.65)
                                : (brand.isLightSurface ? Color.black.opacity(0.08) : Color.white.opacity(isFront ? 0.24 : 0.16)),
                            lineWidth: isPeeking ? 1.5 : 1
                        )
                )
                .shadow(
                    color: Color.black.opacity(isFront ? 0.18 : (isPeeking ? 0.22 : 0.10)),
                    radius: isFront ? 10 : (isPeeking ? 12 : 6),
                    x: 0,
                    y: isPeeking ? 6 : 4
                )

            HStack(alignment: .center, spacing: 10) {
                WalletBrandLogoView(brand: brand, size: isFront ? 28 : 22, onCardSurface: true)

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
                } else if isPeeking {
                    HStack(spacing: 4) {
                        Text("Pilih")
                            .font(.system(size: 11, weight: .semibold))
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(KosFlowColors.accentPrimary))
                } else {
                    Text(peekingHint)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(brand.secondaryForeground)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, isFront ? 15 : 9)
        }
        .frame(height: cardHeight)
        .contentShape(Rectangle())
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
                        .buttonStyle(.borderless)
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
                    .buttonStyle(.borderless)
                    .accessibilityLabel(isBalanceHidden ? "Tampilkan saldo" : "Sembunyikan saldo")

                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 18)
        }
    }

    // MARK: - Two-Step Card Swap Handler

    private func handleCardTap(wallet: WalletDTO, isFront: Bool) {
        if isFront {
            guard peekingCardId != nil else { return }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            if reduceMotion {
                peekingCardId = nil
            } else {
                withAnimation(.spring(response: 0.36, dampingFraction: 0.78)) {
                    peekingCardId = nil
                }
            }
            return
        }

        if peekingCardId == wallet.id {
            // Second tap on raised card: swap card into front slot
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            if reduceMotion {
                peekingCardId = nil
                selectedWalletId = wallet.id
            } else {
                withAnimation(.spring(response: 0.44, dampingFraction: 0.78)) {
                    peekingCardId = nil
                    selectedWalletId = wallet.id
                }
            }
        } else {
            // First tap: raise back card slightly to preview/confirm
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            if reduceMotion {
                peekingCardId = wallet.id
            } else {
                withAnimation(.spring(response: 0.36, dampingFraction: 0.72)) {
                    peekingCardId = wallet.id
                }
            }
        }
    }
}

private struct WalletCardButtonStyle: ButtonStyle {
    let isInteractive: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(isInteractive && configuration.isPressed ? 0.99 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}
