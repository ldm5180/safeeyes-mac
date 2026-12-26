// SPDX-License-Identifier: GPL-3.0-or-later
import SafeEyesCore
import UserNotifications

@MainActor final class UserNotifier: NSObject, Notifier, UNUserNotificationCenterDelegate {
    private static let id = "break"
    private let center = UNUserNotificationCenter.current()

    override init() {
        super.init()
        center.delegate = self
        // Asks only the first time.
        center.requestAuthorization(options: [.alert]) { allowed, error in
            log.notice("Notifications allowed: \(allowed) \(error?.localizedDescription ?? "", privacy: .public)")
        }
    }

    func show(_ text: String) {
        let content = UNMutableNotificationContent()
        content.title = "Safe Eyes"
        content.body = text
        center.add(UNNotificationRequest(identifier: Self.id, content: content, trigger: nil)) { error in
            if let error { log.error("Can't notify: \(error.localizedDescription, privacy: .public)") }
        }
    }

    func remove() {
        center.removePendingNotificationRequests(withIdentifiers: [Self.id])
        center.removeDeliveredNotifications(withIdentifiers: [Self.id])
    }

    /// Show it even when this app is in front.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions { [.banner, .list] }
}
