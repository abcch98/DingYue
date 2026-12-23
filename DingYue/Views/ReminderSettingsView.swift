import SwiftUI
import UIKit
import UserNotifications

struct ReminderSettingsView: View {
    @EnvironmentObject private var store: SubscriptionStore
    @EnvironmentObject private var notifications: NotificationManager
    @Environment(\.dismiss) private var dismiss

    @State private var prefs: ReminderPreferences = ReminderPreferences()
    @State private var notifyTime: Date = Date()
    @State private var testSentHint = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("系统通知权限")
                                .font(.body.weight(.medium))
                            Text(statusDescription)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        statusBadge
                    }

                    if notifications.authorizationStatus == .notDetermined {
                        Button("立即开启 iOS 系统通知") {
                            Task {
                                let granted = await notifications.requestPermission()
                                if granted {
                                    store.syncNotifications()
                                }
                            }
                        }
                        .fontWeight(.semibold)
                    } else if notifications.authorizationStatus == .denied {
                        Button("前往系统设置开启通知") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                    }

                    Button {
                        Task {
                            if notifications.authorizationStatus == .notDetermined {
                                _ = await notifications.requestPermission()
                            }
                            notifications.sendTestNotification()
                            testSentHint = true
                        }
                    } label: {
                        HStack {
                            Text("发送一条测试通知（2秒后弹出）")
                            Spacer()
                            if testSentHint {
                                Text("已发送")
                                    .font(.caption)
                                    .foregroundStyle(.green)
                            }
                        }
                    }
                } header: {
                    Text("iOS 本地推送（支持免费 Apple ID 自签）")
                } footer: {
                    Text("使用系统本地定时通知，无需联网或付费开发者账号，关闭 App 后依然会在锁屏准时推送。当前已排程 \(notifications.scheduledCount) 条提醒。")
                }

                Section("提醒时间节点") {
                    Toggle("提前 3 天通知", isOn: $prefs.remind3DaysBefore)
                    Toggle("提前 1 天通知", isOn: $prefs.remind1DayBefore)
                    Toggle("扣费当天通知", isOn: $prefs.remindSameDay)

                    DatePicker("每日推送时间", selection: $notifyTime, displayedComponents: .hourAndMinute)
                        .environment(\.locale, Locale(identifier: "zh_CN"))
                }

                Section("未来 7 天即将扣费") {
                    let upcoming = store.upcomingWithinWeek
                    if upcoming.isEmpty {
                        Text("未来 7 天内暂无扣费提醒")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(upcoming, id: \.subscription.id) { item in
                            HStack(spacing: 12) {
                                AppSquircleBadge(
                                    text: item.subscription.displayBadge,
                                    colorHex: item.subscription.colorHex,
                                    size: 36
                                )
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.subscription.name)
                                        .font(.subheadline.weight(.semibold))
                                    Text(item.daysLeft == 0 ? "今天扣费" : (item.daysLeft == 1 ? "明天扣费（提前1天）" : (item.daysLeft == 3 ? "3天后扣费（提前3天）" : "\(item.daysLeft)天后扣费")))
                                        .font(.caption)
                                        .foregroundStyle(item.daysLeft == 0 ? .red : (item.daysLeft == 1 ? .orange : Color(hex: "#007AFF")))
                                }
                                Spacer()
                                Text(item.subscription.formattedNativePrice)
                                    .font(.subheadline.weight(.bold))
                                    .monospacedDigit()
                            }
                        }
                    }
                }
            }
            .navigationTitle("扣费提醒")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        applyChanges()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                prefs = store.reminderPrefs
                var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
                comps.hour = prefs.notifyHour
                comps.minute = prefs.notifyMinute
                notifyTime = Calendar.current.date(from: comps) ?? Date()
                Task { await notifications.refreshAuthorizationStatus() }
            }
            .onChange(of: prefs) { _, _ in applyChanges() }
            .onChange(of: notifyTime) { _, _ in applyChanges() }
        }
    }

    private func applyChanges() {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: notifyTime)
        prefs.notifyHour = comps.hour ?? 9
        prefs.notifyMinute = comps.minute ?? 0
        store.updatePreferences(prefs)
    }

    private var statusDescription: String {
        switch notifications.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return "已授权，到期前 3 天 / 1 天 / 当天自动推送"
        case .denied:
            return "已被系统关闭，请前往 iPhone 设置中开启"
        default:
            return "尚未授权，点击下方按钮开启推送"
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        switch notifications.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            Text("已开启")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.green)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Color.green.opacity(0.14), in: Capsule())
        case .denied:
            Text("已关闭")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.red)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Color.red.opacity(0.14), in: Capsule())
        default:
            Text("未开启")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Color.primary.opacity(0.08), in: Capsule())
        }
    }
}
