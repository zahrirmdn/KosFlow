import SwiftUI

@main
struct KosFlowApp: App {
    @State private var session = SessionViewModel()

    var body: some Scene {
        WindowGroup {
            if session.isAuthenticated {
                MainTabView(session: session)
            } else {
                AuthView(session: session)
            }
        }
    }
}

struct MainTabView: View {
    let session: SessionViewModel

    var body: some View {
        TabView {
            DashboardView(session: session)
                .tabItem {
                    Label("Beranda", systemImage: "house.fill")
                }

            TransactionsView()
                .tabItem {
                    Label("Transaksi", systemImage: "arrow.left.arrow.right.circle.fill")
                }

            GroupsView(session: session)
                .tabItem {
                    Label("Grup Kos", systemImage: "person.3.fill")
                }

            ProfileView(session: session)
                .tabItem {
                    Label("Profil", systemImage: "person.crop.circle.fill")
                }
        }
        .tint(.teal)
    }
}
