import Foundation
import UserNotifications

@MainActor
final class BillNotificationManager {
    static let shared = BillNotificationManager()

    private let center = UNUserNotificationCenter.current()
    private let identifierPrefix = "kosflow-bill-"

    private init() {}

    func requestAuthorizationIfNeeded() async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            do {
                return try await center.requestAuthorization(options: [.alert, .sound, .badge])
            } catch {
                return false
            }
        case .denied:
            return false
        @unknown default:
            return false
        }
    }

    func syncNotifications(for bills: [RecurringBillDTO], monthKey: String) async {
        let unpaidActiveBills = bills.filter { $0.isActive && $0.monthStatus != .paid }

        // Always cancel paid or inactive bills first so reminders stop immediately on payment
        let idsToCancel = bills
            .filter { !$0.isActive || $0.monthStatus == .paid }
            .map { notificationIdentifier(billId: $0.id, monthKey: monthKey) }

        if !idsToCancel.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: idsToCancel)
        }

        guard !unpaidActiveBills.isEmpty else { return }

        let granted = await requestAuthorizationIfNeeded()
        guard granted else { return }

        let now = Date()
        for bill in unpaidActiveBills {
            let identifier = notificationIdentifier(billId: bill.id, monthKey: monthKey)
            guard let fireDate = reminderDateHMinusOne(dueDay: bill.dueDay, monthKey: monthKey),
                  fireDate > now
            else {
                center.removePendingNotificationRequests(withIdentifiers: [identifier])
                continue
            }

            let components = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute],
                from: fireDate
            )
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)

            let content = UNMutableNotificationContent()
            content.title = "Pengingat Tagihan Besok"
            content.body = "\(bill.title) sebesar \(RupiahFormatter.string(from: bill.amountIdr)) jatuh tempo besok."
            content.sound = .default

            let request = UNNotificationRequest(
                identifier: identifier,
                content: content,
                trigger: trigger
            )
            try? await center.add(request)
        }
    }

    func cancelNotification(billId: String, monthKey: String) {
        let identifier = notificationIdentifier(billId: billId, monthKey: monthKey)
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
    }

    private func notificationIdentifier(billId: String, monthKey: String) -> String {
        "\(identifierPrefix)\(billId)-\(monthKey)"
    }

    private func reminderDateHMinusOne(dueDay: Int, monthKey: String) -> Date? {
        let parts = monthKey.split(separator: "-")
        guard parts.count == 2,
              let year = Int(parts[0]),
              let month = Int(parts[1])
        else { return nil }

        let calendar = Calendar.current
        var firstComps = DateComponents()
        firstComps.year = year
        firstComps.month = month
        firstComps.day = 1
        firstComps.hour = 9
        firstComps.minute = 0
        firstComps.second = 0

        guard let firstOfMonth = calendar.date(from: firstComps),
              let dayRange = calendar.range(of: .day, in: .month, for: firstOfMonth)
        else { return nil }

        let clampedDay = min(max(dueDay, 1), dayRange.count)
        var dueComps = firstComps
        dueComps.day = clampedDay

        guard let dueDate = calendar.date(from: dueComps) else { return nil }
        return calendar.date(byAdding: .day, value: -1, to: dueDate)
    }
}
