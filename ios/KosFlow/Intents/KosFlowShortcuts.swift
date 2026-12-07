import AppIntents

struct KosFlowShortcuts: AppShortcutsProvider {
    static let shortcutTileColor: ShortcutTileColor = .teal

    @AppShortcutsBuilder
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogTransactionIntent(),
            phrases: [
                "Catat transaksi di \(.applicationName)",
                "Catat pengeluaran di \(.applicationName)",
                "Catat pemasukan di \(.applicationName)",
            ],
            shortTitle: "Catat Transaksi",
            systemImageName: "plus.circle.fill"
        )

        AppShortcut(
            intent: VerifyTransferIntent(),
            phrases: [
                "Verifikasi transfer di \(.applicationName)",
                "Cek bukti transfer di \(.applicationName)",
            ],
            shortTitle: "Verifikasi Transfer",
            systemImageName: "checkmark.shield.fill"
        )
    }
}
