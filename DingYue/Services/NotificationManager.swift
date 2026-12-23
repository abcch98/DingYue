import Foundation
import UserNotifications

@MainActor
final class NotificationManager: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    @Published var authorizationStatus: UNAuthorizationStatus = .notDetermined
    @Published var scheduledCount: Int = 0
    @Published var isRequestingPermission: Bool = false
    @Published var lastFeedbackMessage: String? = nil

    private let center = UNUserNotificationCenter.current()
    private let idPrefix = "dingyue.billing."

    /// Detects whether the app is running inside LiveContainer (where guest Bundle IDs
    /// require enabling "Fix File Picker & Local Notification" for UNUserNotificationCenter).
    var isRunningInLiveContainer: Bool {
        let env = ProcessInfo.processInfo.environment
        if env["LC_HOME_PATH"] != nil || env["LC_GLOBAL_TWEAKS_FOLDER"] != nil {
            return true
        }
        let bundlePath = Bundle.main.bundlePath.lowercased()
        let execPath = (Bundle.main.executablePath ?? "").lowercased()
        return bundlePath.contains("livecontainer") || execPath.contains("livecontainer")
    }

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

    /// Requests iOS notification authorization with explicit feedback so tapping the button never fails silently,
    /// especially inside LiveContainer where iOS silently ignores un-hooked guest Bundle IDs.
    @discardableResult
    func requestPermission(userInitiated: Bool = false) async -> Bool {
        guard !isRequestingPermission else { return false }
        isRequestingPermission = true
        defer { isRequestingPermission = false }

        let center = self.center

        let outcome: (granted: Bool, error: String?) = await withCheckedContinuation { continuation in
            var resumed = false
            let finish: (Bool, String?) -> Void = { granted, err in
                DispatchQueue.main.async {
                    guard !resumed else { return }
                    resumed = true
                    continuation.resume(returning: (granted, err))
                }
            }

            // Safeguard timeout in case a container/hook swallows the callback without calling completionHandler.
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) {
                finish(false, "系统未返回通知权限结果")
            }

            center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
                finish(granted, error?.localizedDescription)
            }
        }

        await refreshAuthorizationStatus()

        if outcome.granted || authorizationStatus == .authorized || authorizationStatus == .provisional {
            lastFeedbackMessage = userInitiated ? "已开启 iOS 系统通知，到期前 3 天、1 天及当天将准时提醒。" : nil
            return true
        }

        if userInitiated {
            if isRunningInLiveContainer || authorizationStatus == .notDetermined {
                lastFeedbackMessage = """
                检测到系统未弹出通知授权窗口（LiveContainer 默认会拦截子 App 的通知权限）。

                开启方法：
                1. 返回 LiveContainer，长按「订阅」→「设置 (Settings)」
                2. 打开「Fix File Picker & Local Notification」（修复本地通知）
                3. 在 iPhone「设置 → 通知 → LiveContainer」中允许通知
                4. 重新打开「订阅」即可正常授权推送

                或者直接使用下方的「导入苹果系统日历提醒」，无需 LiveContainer 设置也能 100% 锁屏推送。
                """
            } else if authorizationStatus == .denied {
                lastFeedbackMessage = "通知权限已被系统关闭，请前往 iPhone「设置 → 通知」中手动允许。"
            } else if let err = outcome.error {
                lastFeedbackMessage = "开启通知失败：\(err)"
            }
        }

        return false
    }

    /// Rebuilds local system notifications for all active subscriptions (3 days before, 1 day before, and same day).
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

    func sendTestNotification() async -> Bool {
        await refreshAuthorizationStatus()
        if authorizationStatus == .notDetermined {
            let granted = await requestPermission(userInitiated: true)
            if !granted { return false }
        }
        guard authorizationStatus == .authorized || authorizationStatus == .provisional else {
            lastFeedbackMessage = isRunningInLiveContainer
                ? "当前未获得通知权限，请先在 LiveContainer 长按「订阅」→ 设置 → 开启「Fix File Picker & Local Notification」，或使用下方的苹果日历提醒导出。"
                : "请先开启系统通知权限后再发送测试通知。"
            return false
        }

        let content = UNMutableNotificationContent()
        content.title = "订阅 · 扣费提醒测试"
        content.body = "通知已就绪！到期前 3 天、前 1 天及扣费当天都会准时推送提醒。"
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
        let req = UNNotificationRequest(identifier: "dingyue.test.\(UUID().uuidString)", content: content, trigger: trigger)
        center.add(req, withCompletionHandler: nil)
        return true
    }

    /// Exports an iCalendar (.ics) file with recurring rules and 3 native VALARM triggers
    /// (-3 days, -1 day, and same day). Works 100% natively in iOS Calendar even inside LiveContainer.
    func exportCalendarICS(for subscriptions: [Subscription], preferences: ReminderPreferences) -> URL? {
        let active = subscriptions.filter { $0.isActive && $0.remindEnabled }
        guard !active.isEmpty else { return nil }

        let cal = Calendar.current
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyyMMdd"
        let hh = String(format: "%02d", preferences.notifyHour)
        let mm = String(format: "%02d", preferences.notifyMinute)
        let endHour = min(23, preferences.notifyHour)
        let endMinute = min(59, preferences.notifyMinute + 15)
        let ehh = String(format: "%02d", endHour)
        let emm = String(format: "%02d", endMinute)

        let stampFmt = DateFormatter()
        stampFmt.timeZone = TimeZone(secondsFromGMT: 0)
        stampFmt.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        let stamp = stampFmt.string(from: Date())

        var lines: [String] = [
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "PRODID:-//DingYue//Apple Liquid Glass Subscriptions//ZH",
            "CALSCALE:GREGORIAN",
            "X-WR-CALNAME:订阅扣费提醒"
        ]

        for sub in active {
            let nextDue = sub.nextBillingDate(calendar: cal)
            let dayStr = fmt.string(from: nextDue)
            let rrule: String = {
                switch sub.cycle {
                case .monthly: return "FREQ=MONTHLY"
                case .yearly: return "FREQ=YEARLY"
                case .quarterly: return "FREQ=MONTHLY;INTERVAL=3"
                case .semiannual: return "FREQ=MONTHLY;INTERVAL=6"
                case .weekly: return "FREQ=WEEKLY"
                }
            }()

            let cleanName = sub.name.replacingOccurrences(of: "\n", with: " ")
            let summary = "扣费提醒：\(cleanName) (\(sub.formattedNativePrice))"
            let desc = "周期：\(sub.cycle.label)\(sub.note.isEmpty ? "" : " · \(sub.note)")"

            lines.append("BEGIN:VEVENT")
            lines.append("UID:\(sub.id.uuidString)@dingyue.local")
            lines.append("DTSTAMP:\(stamp)")
            lines.append("DTSTART:\(dayStr)T\(hh)\(mm)00")
            lines.append("DTEND:\(dayStr)T\(ehh)\(emm)00")
            lines.append("RRULE:\(rrule)")
            lines.append("SUMMARY:\(summary)")
            lines.append("DESCRIPTION:\(desc)")

            if preferences.remind3DaysBefore {
                lines.append("BEGIN:VALARM")
                lines.append("TRIGGER:-P3D")
                lines.append("ACTION:DISPLAY")
                lines.append("DESCRIPTION:提前3天提醒：\(cleanName) 将扣费 \(sub.formattedNativePrice)")
                lines.append("END:VALARM")
            }
            if preferences.remind1DayBefore {
                lines.append("BEGIN:VALARM")
                lines.append("TRIGGER:-P1D")
                lines.append("ACTION:DISPLAY")
                lines.append("DESCRIPTION:提前1天提醒：\(cleanName) 明天将扣费 \(sub.formattedNativePrice)")
                lines.append("END:VALARM")
            }
            if preferences.remindSameDay {
                lines.append("BEGIN:VALARM")
                lines.append("TRIGGER:PT0S")
                lines.append("ACTION:DISPLAY")
                lines.append("DESCRIPTION:今日扣费：\(cleanName) \(sub.formattedNativePrice)")
                lines.append("END:VALARM")
            }

            lines.append("END:VEVENT")
        }

        lines.append("END:VCALENDAR")

        let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent("订阅扣费提醒.ics")
        do {
            try lines.joined(separator: "\r\n").write(to: fileURL, atomically: true, encoding: .utf8)
            return fileURL
        } catch {
            return nil
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .badge])
    }
}
