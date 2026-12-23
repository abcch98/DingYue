import Foundation
import SwiftUI

enum SubscriptionFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case monthly = "月付"
    case yearly = "年付"
    case other = "季/其他"
    case paused = "已暂停"

    var id: String { rawValue }
}

enum SubscriptionSort: String {
    case dueDate = "按扣费日"
    case amount = "按金额"
}

@MainActor
final class SubscriptionStore: ObservableObject {
    @Published var subscriptions: [Subscription] = []
    @Published var reminderPrefs: ReminderPreferences = ReminderPreferences()

    private let subsKey = "dingyue_ios_subscriptions_v1"
    private let prefsKey = "dingyue_ios_reminder_prefs_v1"

    init() {
        load()
        if subscriptions.isEmpty {
            subscriptions = Self.sampleSubscriptions()
            saveSubscriptions()
        }
        syncNotifications()
        Task {
            await refreshMissingIcons()
        }
    }

    var activeSubscriptions: [Subscription] {
        subscriptions.filter(\.isActive)
    }

    var monthlyTotalCNY: Double {
        activeSubscriptions.reduce(0) { $0 + $1.monthlyEquivalentCNY }
    }

    var yearlyTotalCNY: Double {
        activeSubscriptions.reduce(0) { $0 + $1.yearlyEquivalentCNY }
    }

    var dailyCostCNY: Double {
        yearlyTotalCNY / 365.0
    }

    func actualTotalInMonthCNY(_ month: Int, year: Int = Calendar.current.component(.year, from: Date())) -> Double {
        activeSubscriptions.reduce(0) { $0 + $1.actualBillInMonthCNY(month: month, year: year) }
    }

    func subscriptionsBilledInMonth(_ month: Int, year: Int = Calendar.current.component(.year, from: Date())) -> [Subscription] {
        activeSubscriptions.filter { $0.actualBillInMonthCNY(month: month, year: year) > 0 }
    }

    /// Subscriptions hitting the active 3-day, 1-day, or same-day reminder milestones.
    var dueSoonAlerts: [(subscription: Subscription, daysLeft: Int)] {
        activeSubscriptions.compactMap { sub in
            guard sub.remindEnabled else { return nil }
            let days = sub.daysUntilNextBilling()
            let hit = (days == 0 && reminderPrefs.remindSameDay)
                || (days == 1 && reminderPrefs.remind1DayBefore)
                || (days == 3 && reminderPrefs.remind3DaysBefore)
            return hit ? (sub, days) : nil
        }
        .sorted { $0.daysLeft < $1.daysLeft }
    }

    var upcomingWithinWeek: [(subscription: Subscription, daysLeft: Int)] {
        activeSubscriptions.compactMap { sub in
            guard sub.remindEnabled else { return nil }
            let days = sub.daysUntilNextBilling()
            return (days >= 0 && days <= 7) ? (sub, days) : nil
        }
        .sorted { $0.daysLeft < $1.daysLeft }
    }

    func add(_ sub: Subscription) {
        subscriptions.insert(sub, at: 0)
        saveSubscriptions()
        syncNotifications()

        if !sub.useLetterIcon && (sub.iconURL == nil || sub.iconURL?.isEmpty == true) {
            Task {
                await resolveIcon(for: sub.id, expectedName: sub.name)
            }
        }
    }

    func update(_ sub: Subscription) {
        guard let idx = subscriptions.firstIndex(where: { $0.id == sub.id }) else { return }
        let oldName = subscriptions[idx].name
        let renamed = oldName.trimmingCharacters(in: .whitespacesAndNewlines)
            .caseInsensitiveCompare(sub.name.trimmingCharacters(in: .whitespacesAndNewlines)) != .orderedSame

        var updated = sub
        if updated.useLetterIcon {
            updated.iconURL = nil
        } else if renamed && updated.iconURL == subscriptions[idx].iconURL {
            // Name changed before live preview updated icon; clear stale icon and re-match automatically.
            updated.iconURL = nil
        }

        subscriptions[idx] = updated
        saveSubscriptions()
        syncNotifications()

        if !updated.useLetterIcon && (updated.iconURL == nil || updated.iconURL?.isEmpty == true) {
            Task {
                await resolveIcon(for: updated.id, expectedName: updated.name)
            }
        }
    }

    func delete(_ sub: Subscription) {
        subscriptions.removeAll { $0.id == sub.id }
        saveSubscriptions()
        syncNotifications()
    }

    func updatePreferences(_ prefs: ReminderPreferences) {
        reminderPrefs = prefs
        savePreferences()
        syncNotifications()
    }

    func resetToSample() {
        subscriptions = Self.sampleSubscriptions()
        saveSubscriptions()
        syncNotifications()
        Task {
            await refreshMissingIcons()
        }
    }

    func refreshMissingIcons() async {
        let targets = subscriptions.filter { !$0.useLetterIcon && ($0.iconURL == nil || $0.iconURL?.isEmpty == true) }
        for sub in targets {
            await resolveIcon(for: sub.id, expectedName: sub.name)
        }
    }

    private func resolveIcon(for id: UUID, expectedName: String) async {
        let matched = await AppIconMatcher.shared.matchIcon(for: expectedName)
        guard let idx = subscriptions.firstIndex(where: { $0.id == id }),
              subscriptions[idx].name == expectedName,
              !subscriptions[idx].useLetterIcon else {
            return
        }
        let newURL = matched?.iconURL
        if subscriptions[idx].iconURL != newURL {
            subscriptions[idx].iconURL = newURL
            saveSubscriptions()
        }
    }

    func syncNotifications() {
        NotificationManager.shared.syncNotifications(for: subscriptions, preferences: reminderPrefs)
    }

    private func load() {
        let decoder = JSONDecoder()
        if let data = UserDefaults.standard.data(forKey: subsKey),
           let decoded = try? decoder.decode([Subscription].self, from: data) {
            subscriptions = decoded
        }
        if let data = UserDefaults.standard.data(forKey: prefsKey),
           let decoded = try? decoder.decode(ReminderPreferences.self, from: data) {
            reminderPrefs = decoded
        }
    }

    private func saveSubscriptions() {
        if let data = try? JSONEncoder().encode(subscriptions) {
            UserDefaults.standard.set(data, forKey: subsKey)
        }
    }

    private func savePreferences() {
        if let data = try? JSONEncoder().encode(reminderPrefs) {
            UserDefaults.standard.set(data, forKey: prefsKey)
        }
    }

    static func sampleSubscriptions() -> [Subscription] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let offset: (Int) -> Date = { days in
            cal.date(byAdding: .day, value: days, to: today) ?? today
        }
        let addMonths: (Int) -> Date = { months in
            cal.date(byAdding: .month, value: months, to: today) ?? today
        }

        return [
            Subscription(name: "iCloud+", price: 21, currency: .cny, cycle: .monthly, billingDate: offset(0), category: .cloud, colorHex: "#007AFF", badge: "☁", note: "200GB · App Store"),
            Subscription(name: "Apple Music", price: 11, currency: .cny, cycle: .monthly, billingDate: offset(1), category: .music, colorHex: "#FF2D55", badge: "♫", note: "个人订阅"),
            Subscription(name: "ChatGPT Plus", price: 20, currency: .usd, cycle: .monthly, billingDate: offset(3), category: .ai, colorHex: "#111827", badge: "AI", note: "信用卡自动扣费"),
            Subscription(name: "网易云音乐黑胶", price: 15, currency: .cny, cycle: .monthly, billingDate: offset(10), category: .music, colorHex: "#E11D48", badge: "云", note: "微信免密支付"),
            Subscription(name: "爱奇艺黄金VIP", price: 25, currency: .cny, cycle: .monthly, billingDate: offset(16), category: .media, colorHex: "#16A34A", badge: "奇", note: "连续包月"),
            Subscription(name: "哔哩哔哩大会员", price: 148, currency: .cny, cycle: .yearly, billingDate: addMonths(2), category: .media, colorHex: "#EC4899", badge: "B", note: "连续包年"),
            Subscription(name: "京东 PLUS", price: 99, currency: .cny, cycle: .yearly, billingDate: addMonths(5), category: .lifestyle, colorHex: "#DC2626", badge: "京", note: "年度会员")
        ]
    }
}
