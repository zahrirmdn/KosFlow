import SwiftUI

struct ProfileView: View {
    let session: SessionViewModel
    @State private var serverURL: String = APIClient.shared.baseURLString
    @State private var savedBanner = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Akun") {
                    HStack(spacing: 12) {
                        Image(systemName: "person.crop.circle.fill")
                            .font(.system(size: 40))
                            .foregroundStyle(.teal)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(session.userName)
                                .font(.headline)
                            if let email = session.userEmail {
                                Text(email)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Keuangan") {
                    NavigationLink {
                        WalletsView()
                    } label: {
                        Label("Kelola Dompet Pribadi", systemImage: "wallet.pass.fill")
                    }
                }

                Section {
                    TextField("Base URL Backend", text: $serverURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Button("Simpan URL Server") {
                        APIClient.shared.updateBaseURL(serverURL)
                        savedBanner = true
                    }
                    .tint(.teal)

                    if savedBanner {
                        Text("URL server diperbarui: \(APIClient.shared.baseURLString)")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                } header: {
                    Text("Koneksi Backend")
                } footer: {
                    Text("Default produksi: \(AppConfig.apiBaseURL). Dapat diganti ke http://localhost:3000/api/v1 untuk pengujian lokal.")
                }

                Section("Apple Shortcuts & Siri") {
                    Label("Catat Transaksi KosFlow", systemImage: "plus.circle")
                    Label("Verifikasi Bukti Transfer KosFlow", systemImage: "checkmark.shield")
                }

                Section {
                    Button(role: .destructive) {
                        session.signOut()
                    } label: {
                        Text("Keluar")
                    }
                }
            }
            .navigationTitle("Profil")
        }
    }
}
