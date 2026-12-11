import SwiftData
import SwiftUI

@main
struct KosFlowApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var session = SessionViewModel()
    @ObservedObject private var biometricLock = BiometricLockManager.shared
    @StateObject private var lockWindowPresenter = BiometricLockWindowPresenter()
    @StateObject private var feedbackCenter = KosFlowFeedbackCenter()
    @State private var showSplash = true
    @State private var pendingJoinInviteCode: String?

    var body: some Scene {
        WindowGroup {
            ZStack {
                Group {
                    if session.isAuthenticated {
                        MainTabView(
                            session: session,
                            pendingJoinInviteCode: $pendingJoinInviteCode
                        )
                    } else {
                        AuthView(session: session)
                    }
                }

                if showSplash {
                    KosFlowSplashView(isSessionReady: true) {
                        showSplash = false
                    }
                    .allowsHitTesting(showSplash)
                    .zIndex(100)
                }
            }
            .tint(KosFlowColors.accentPrimary)
            .environmentObject(feedbackCenter)
            .kosFlowFeedbackOverlay(feedbackCenter)
            .modelContainer(OfflineCacheStore.shared.container)
            .onOpenURL { url in
                if let inviteCode = GroupQRHelper.parseInviteCode(from: url.absoluteString) {
                    pendingJoinInviteCode = inviteCode
                }
            }
            .onAppear {
                biometricLock.lockIfEnabled(isAuthenticated: session.isAuthenticated, force: true)
                syncBiometricLockWindow()
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .background {
                    biometricLock.lockIfEnabled(isAuthenticated: session.isAuthenticated, force: false)
                }
            }
            .onChange(of: session.isAuthenticated) { _, isAuth in
                if !isAuth {
                    biometricLock.isLocked = false
                }
                syncBiometricLockWindow()
            }
            .onChange(of: biometricLock.isLocked) { _, _ in
                syncBiometricLockWindow()
            }
            .onChange(of: showSplash) { _, _ in
                syncBiometricLockWindow()
            }
        }
    }

    private func syncBiometricLockWindow() {
        let shouldShow = session.isAuthenticated && biometricLock.isLocked && !showSplash
        lockWindowPresenter.update(
            isPresented: shouldShow,
            lockManager: biometricLock,
            userName: session.userName,
            canAutoPrompt: !showSplash
        )
    }
}

private enum MainTabSelection: Hashable {
    case home
    case wallets
    case scanPlaceholder
    case groups
    case profile

    var asKosFlowTab: KosFlowTab? {
        switch self {
        case .home: return .home
        case .wallets: return .wallets
        case .scanPlaceholder: return nil
        case .groups: return .groups
        case .profile: return .profile
        }
    }

    init(from tab: KosFlowTab) {
        switch tab {
        case .home: self = .home
        case .wallets: self = .wallets
        case .groups: self = .groups
        case .profile: self = .profile
        }
    }
}

struct MainTabView: View {
    @Environment(\.colorScheme) private var colorScheme
    let session: SessionViewModel
    @Binding var pendingJoinInviteCode: String?

    @State private var activeTab: MainTabSelection = .home
    @State private var lastContentTab: MainTabSelection = .home
    @State private var selectedKosFlowTab: KosFlowTab = .home
    @State private var showQuickScanSheet = false
    @State private var isScanPressed = false
    @State private var scanWallets: [WalletDTO] = []
    @State private var scanCategories: [CategoryBudgetBreakdownDTO] = []

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $activeTab) {
                DashboardView(session: session, selectedTab: $selectedKosFlowTab)
                    .tabItem {
                        Label("Beranda", systemImage: "house.fill")
                    }
                    .tag(MainTabSelection.home)

                WalletsView()
                    .tabItem {
                        Label("Dompet", systemImage: "wallet.bifold.fill")
                    }
                    .tag(MainTabSelection.wallets)

                Color.clear
                    .tabItem {
                        Text("")
                    }
                    .tag(MainTabSelection.scanPlaceholder)

                GroupsView(session: session, pendingInviteCode: $pendingJoinInviteCode)
                    .tabItem {
                        Label("Grup Kos", systemImage: "person.3.fill")
                    }
                    .tag(MainTabSelection.groups)

                ProfileView(session: session)
                    .tabItem {
                        Label("Profil", systemImage: "person.crop.circle.fill")
                    }
                    .tag(MainTabSelection.profile)
            }
            .tint(KosFlowColors.accentPrimary)

            centerQRSpotlightButton
                .padding(.bottom, 6)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .task {
            await preloadScanContext()
        }
        .onReceive(NotificationCenter.default.publisher(for: .kosFlowTransactionsDidChange)) { _ in
            Task { await preloadScanContext() }
        }
        .fullScreenCover(isPresented: $showQuickScanSheet) {
            QuickScanExpenseSheet(
                wallets: scanWallets,
                initialCategories: scanCategories
            ) {
                Task { await preloadScanContext() }
            }
        }
        .onChange(of: activeTab) { _, newValue in
            if newValue == .scanPlaceholder {
                activeTab = lastContentTab
                triggerQuickScan()
            } else {
                lastContentTab = newValue
                if let mapped = newValue.asKosFlowTab, selectedKosFlowTab != mapped {
                    selectedKosFlowTab = mapped
                }
            }
        }
        .onChange(of: selectedKosFlowTab) { _, newTab in
            let mapped = MainTabSelection(from: newTab)
            if activeTab != mapped {
                activeTab = mapped
                lastContentTab = mapped
            }
        }
        .onAppear {
            if pendingJoinInviteCode != nil {
                activeTab = .groups
                lastContentTab = .groups
                selectedKosFlowTab = .groups
            }
        }
        .onChange(of: pendingJoinInviteCode) { _, newValue in
            if newValue != nil {
                activeTab = .groups
                lastContentTab = .groups
                selectedKosFlowTab = .groups
            }
        }
    }

    private var centerQRSpotlightButton: some View {
        Button {
            triggerQuickScan()
        } label: {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [KosFlowColors.surfaceDarkStart, KosFlowColors.surfaceDarkEnd],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 58, height: 58)
                    .overlay(
                        Circle()
                            .stroke(
                                colorScheme == .dark ? Color.white.opacity(0.16) : Color.clear,
                                lineWidth: 1
                            )
                    )

                Image(systemName: "qrcode.viewfinder")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Color.white)
            }
            .overlay(
                Circle()
                    .stroke(KosFlowColors.bgCanvas, lineWidth: 3)
            )
            .shadow(
                color: colorScheme == .light ? Color.black.opacity(0.24) : .clear,
                radius: 12,
                x: 0,
                y: 6
            )
            .scaleEffect(isScanPressed ? 0.92 : 1.0)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Scan pengeluaran")
    }

    private func triggerQuickScan() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.spring(response: 0.2, dampingFraction: 0.72)) {
            isScanPressed = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            withAnimation(.spring(response: 0.24, dampingFraction: 0.76)) {
                isScanPressed = false
            }
        }
        showQuickScanSheet = true
    }

    private func preloadScanContext() async {
        async let walletsTask = APIClient.shared.fetchWallets()
        async let budgetsTask = APIClient.shared.fetchBudgets()
        if let fetchedWallets = try? await walletsTask {
            scanWallets = fetchedWallets
        }
        if let fetchedBudgets = try? await budgetsTask {
            scanCategories = fetchedBudgets.categories
        }
    }
}
