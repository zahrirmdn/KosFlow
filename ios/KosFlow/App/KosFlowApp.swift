import SwiftData
import SwiftUI

@main
struct KosFlowApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var session = SessionViewModel()
    @StateObject private var biometricLock = BiometricLockManager()
    @StateObject private var feedbackCenter = KosFlowFeedbackCenter()
    @State private var showSplash = true

    var body: some Scene {
        WindowGroup {
            ZStack {
                Group {
                    if session.isAuthenticated {
                        MainTabView(session: session)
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
    @State private var selectedTab: KosFlowTab = .home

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
                    GroupsView(session: session)
                case .profile:
                    ProfileView(session: session)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            FloatingPillTabBar(selectedTab: $selectedTab)
                .padding(.horizontal, KosFlowMetrics.screenPadding)
                .padding(.bottom, 12)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .tint(KosFlowColors.accentPrimary)
    }
}
