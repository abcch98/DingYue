import Foundation
import UserNotifications

@MainActor
final class NotificationManager: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    @Published var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published var scheduledCount: Int = 0

    private let center = UNUserNotificationCenter.current()
    private let idPrefix = "dingyue.billing."

    override init() {
        super.init()
        center.delegate = self
        Task {
            await refreshAuthorizationStatus()
        }
    }

    func refreshAuthorizationStatus() async {
        let settings = await center.notificationSettings()
        authorizationStatus = settings.authorizationStatus
    }

    func requestPermission() async -> Bool {
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            await refreshAuthorizationStatus()
            return granted
        } catch {
            await refreshAuthorizationStatus()
            return false
        }
    }

    /// Rebuilds local system notifications for all active subscriptions (3 days before, 1 day before, and same day).
    /// Works 100% locally with free Apple ID self-signing (no paid APNs certificate required).
    func syncNotifications(for subscriptions: [Subscription], preferences: ReminderPreferences) {
        let center = self.center
        let idPrefix = self.idPrefix
        center.getPendingNotificationRequests { [weak self] existing in
            let toRemove = existing
                .map(\.identifier)
                .filter { $0.hasPrefix(idPrefix) }
            if !toRemove.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: toRemove)
            }

            let calendar = Calendar.current
            let now = Date()

            var stages: [(daysBefore: Int, tag: String)] = []
            if preferences.remind3DaysBefore { stages.append((3, "提前3天")) }
            if preferences.remind1DayBefore { stages.append((1, "提前1天")) }
            if preferences.remindSameDay { stages.append((0, "扣费当天")) }

            guard !stages.isEmpty else {
                Task { @MainActor [weak self] in self?.scheduledCount = 0 }
                return
            }

            struct Candidate {
                let fireDate: Date
                let request: UNNotificationRequest
            }

            var candidates: [Candidate] = []
            let dateFormatter = DateFormatter()
            dateFormatter.locale = Locale(identifier: "zh_CN")
            dateFormatter.dateFormat = "M月d日"

            for sub in subscriptions where sub.isActive && sub.remindEnabled {
                let nextDue = sub.nextBillingDate(reference: now, calendar: calendar)
                let dueStr = dateFormatter.string(from: nextDue)

                for stage in stages {
                    guard let targetDay = calendar.date(byAdding: .day, value: -stage.daysBefore, to: nextDue) else {
                        continue
                    }

                    var comps = calendar.dateComponents([.year, .month, .day], from: targetDay)
                    comps.hour = preferences.notifyHour
                    comps.minute = preferences.notifyMinute
                    comps.second = 0

                    guard var fireDate = calendar.date(from: comps) else { continue }

                    // If same-day reminder time has already passed today, fire 1 minute from now once so the user doesn't miss it.
                    if fireDate <= now {
                        if calendar.isDateInToday(targetDay) {
                            fireDate = now.addingTimeInterval(60)
                            comps = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fireDate)
                        } else {
                            continue
                        }
                    }

                    let content = UNMutableNotificationContent()
                    content.sound = .default
                    switch stage.daysBefore {
                    case 3:
                        content.title = "订阅 · 提前3天扣费提醒"
                        content.body = "\(sub.name) 将在 3 天后（\(dueStr)）扣费 \(sub.formattedNativePrice)，请提前确认是否续费。"
                    case 1:
                        content.title = "订阅 · 明天扣费提醒"
                        content.body = "\(sub.name) 明天（\(dueStr)）将自动扣费 \(sub.formattedNativePrice)。"
                    default:
                        content.title = "订阅 · 今日扣费提醒"
                        content.body = "\(sub.name) 今日（\(dueStr)）将扣费 \(sub.formattedNativePrice)，记得核对账单。"
                    }

                    let identifier = "\(idPrefix)\(sub.id.uuidString).d\(stage.daysBefore)"
                    let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                    let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
                    candidates.append(Candidate(fireDate: fireDate, request: request))
                }
            }

            // Respect iOS 64 local notification limit: keep the soonest 60 alerts.
            candidates.sort { $0.fireDate < $1.fireDate }
            let limited = Array(candidates.prefix(60))

            for item in limited {
                center.add(item.request, withCompletionHandler: nil)
            }

            Task { @MainActor [weak self] in
                self?.scheduledCount = limited.count
            }
        }
    }

    func sendTestNotification() {
        let content = UNMutableNotificationContent()
        content.title = "订阅 · 扣费提醒测试"
        content.body = "通知已就绪！到期前 3 天、前 1 天及扣费当天都会准时推送提醒。"
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
        let req = UNNotificationRequest(identifier: "dingyue.test.\(UUID().uuidString)", content: content, trigger: trigger)
        center.add(req, withCompletionHandler: nil)
    }

    // Show notification banner & sound even when app is in the foreground.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .badge])
    }
}
