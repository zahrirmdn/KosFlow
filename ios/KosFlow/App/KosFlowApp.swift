import SwiftData
import SwiftUI

@main
struct KosFlowApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var session = SessionViewModel()
    @StateObject private var biometricLock = BiometricLockManager()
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

                if session.isAuthenticated && biometricLock.isLocked {
                    BiometricLockView(lockManager: biometricLock)
                        .transition(.opacity)
                        .zIndex(99)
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
                biometricLock.lockIfEnabled(isAuthenticated: session.isAuthenticated)
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .background || newPhase == .inactive {
                    biometricLock.lockIfEnabled(isAuthenticated: session.isAuthenticated)
                }
            }
            .onChange(of: session.isAuthenticated) { _, isAuth in
                if !isAuth {
                    biometricLock.isLocked = false
                }
            }
        }
    }
}

struct MainTabView: View {
    let session: SessionViewModel
    @Binding var pendingJoinInviteCode: String?
    @State private var selectedTab: KosFlowTab = .home
    @State private var showQuickScanSheet = false
    @State private var scanWallets: [WalletDTO] = []
    @State private var scanCategories: [CategoryBudgetBreakdownDTO] = []

    var body: some View {
        ZStack(alignment: .bottom) {
            KosFlowColors.bgCanvas
                .ignoresSafeArea()

            Group {
                switch selectedTab {
                case .home:
                    DashboardView(session: session, selectedTab: $selectedTab)
                case .wallets:
                    WalletsView()
                case .groups:
                    GroupsView(session: session, pendingInviteCode: $pendingJoinInviteCode)
                case .profile:
                    ProfileView(session: session)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            FloatingPillTabBar(selectedTab: $selectedTab) {
                showQuickScanSheet = true
            }
            .padding(.horizontal, KosFlowMetrics.screenPadding)
            .padding(.bottom, 12)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .tint(KosFlowColors.accentPrimary)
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
        .onAppear {
            if pendingJoinInviteCode != nil {
                selectedTab = .groups
            }
        }
        .onChange(of: pendingJoinInviteCode) { _, newValue in
            if newValue != nil {
                selectedTab = .groups
            }
        }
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
