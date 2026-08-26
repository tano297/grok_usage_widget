import Foundation
import UserNotifications

@MainActor
final class NotificationPoster: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationPoster()
    private var didRequestAuthorization = false

    func prepare() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        guard !didRequestAuthorization else { return }
        didRequestAuthorization = true
        center.requestAuthorization(options: [.alert, .sound]) { _, error in
            if error != nil { NSLog("GrokUsage: notification authorization failed") }
        }
    }

    nonisolated func authorizationDenied() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    func post(_ alerts: [ThresholdAlert]) {
        let center = UNUserNotificationCenter.current()
        for alert in alerts {
            let content = UNMutableNotificationContent()
            content.title = alert.title
            content.body = alert.body
            content.threadIdentifier = alert.key
            center.add(UNNotificationRequest(
                identifier: "\(alert.key)-\(alert.bucket)",
                content: content,
                trigger: nil
            ))
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner])
    }
}
