import Foundation
import UserNotifications

/// Optional local notifications service. Requests permission only when the user explicitly enables it.
@MainActor @Observable final class NotificationService {
    static let shared = NotificationService()

    static let enabledKey = "focusdeck.notifications.enabled"

    var isEnabled: Bool {
        didSet { UserDefaults.standard.set(isEnabled, forKey: Self.enabledKey) }
    }
    var authorizationStatus: UNAuthorizationStatus = .notDetermined
    var lastError: String?

    private init() {
        self.isEnabled = UserDefaults.standard.bool(forKey: Self.enabledKey)
    }

    /// Guard against calling UNUserNotificationCenter when unbundled (e.g. `swift run`) to prevent crashes/hangs.
    private var isBundledApp: Bool {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    }

    func refreshStatus() async {
        guard isBundledApp else {
            authorizationStatus = .notDetermined
            return
        }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        authorizationStatus = settings.authorizationStatus
        if authorizationStatus == .denied && isEnabled {
            isEnabled = false
        }
    }

    func setEnabled(_ enabled: Bool) async {
        lastError = nil
        guard enabled else {
            isEnabled = false
            cancelAllScheduledReminders()
            return
        }
        guard isBundledApp else {
            isEnabled = false
            lastError = "Notifications require running the packaged macOS app from Xcode."
            return
        }

        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        authorizationStatus = settings.authorizationStatus

        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            isEnabled = true
        case .notDetermined:
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound])
                await refreshStatus()
                isEnabled = granted
                if !granted {
                    lastError = "Notifications permission was declined. You can enable it later in System Settings."
                }
            } catch {
                isEnabled = false
                lastError = error.localizedDescription
            }
        case .denied:
            isEnabled = false
            lastError = "Notifications are blocked in System Settings → Notifications."
        @unknown default:
            isEnabled = false
        }
    }

    func scheduleReminder(id: String, title: String, body: String, at date: Date) {
        guard isEnabled, authorizationStatus == .authorized else { return }
        guard date > .now else { return }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        let request = UNNotificationRequest(identifier: "focusdeck.\(id)", content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    func cancelAllScheduledReminders() {
        guard isBundledApp else { return }
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }
}
