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
    @State private var showingFeedbackAlert = false
    @State private var feedbackAlertMessage = ""
    @State private var exportedICSURL: URL? = nil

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

                    if notifications.isRunningInLiveContainer && notifications.authorizationStatus != .authorized {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("检测到正在 LiveContainer 中运行", systemImage: "exclamationmark.triangle.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.orange)
                            Text("LiveContainer 默认会拦截子 App 通知弹窗。请返回 LiveContainer 长按「订阅」→「设置」→ 开启「Fix File Picker & Local Notification」，并在 iPhone 系统设置中允许 LiveContainer 通知，重启本 App 即可生效。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }

                    if notifications.authorizationStatus == .notDetermined {
                        Button {
                            Task {
                                let granted = await notifications.requestPermission(userInitiated: true)
                                if granted {
                                    store.syncNotifications()
                                }
                                if let msg = notifications.lastFeedbackMessage {
                                    feedbackAlertMessage = msg
                                    showingFeedbackAlert = true
                                }
                            }
                        } label: {
                            HStack {
                                Text(notifications.isRequestingPermission ? "正在请求系统权限..." : "立即开启 iOS 系统通知")
                                    .fontWeight(.semibold)
                                Spacer()
                                if notifications.isRequestingPermission {
                                    ProgressView()
                                }
                            }
                        }
                        .disabled(notifications.isRequestingPermission)
                    } else if notifications.authorizationStatus == .denied {
                        Button("前往系统设置开启通知") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                    }

                    Button {
                        Task {
                            let ok = await notifications.sendTestNotification()
                            if ok {
                                testSentHint = true
                            } else if let msg = notifications.lastFeedbackMessage {
                                feedbackAlertMessage = msg
                                showingFeedbackAlert = true
                            }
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
                    Text("iOS 本地推送")
                } footer: {
                    Text("当前已排程 \(notifications.scheduledCount) 条本地定时提醒。")
                }

                // 100% LiveContainer-proof Apple Calendar Alarm Export
                Section {
                    if let fileURL = exportedICSURL {
                        ShareLink(item: fileURL) {
                            Label("一键导入苹果系统日历提醒 (.ics)", systemImage: "calendar.badge.plus")
                                .fontWeight(.semibold)
                        }
                    } else {
                        Label("暂无开启提醒的订阅可导出", systemImage: "calendar")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("LiveContainer 免配置方案（推荐）")
                } footer: {
                    Text("点击后选择「日历 → 全部添加」，直接由 iPhone 系统日历在提前 3 天、提前 1 天及扣费当天准时锁屏推送，完全不受 LiveContainer 或 7 天续签限制。")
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
                                SubscriptionIconView(
                                    iconURL: item.subscription.useLetterIcon ? nil : item.subscription.iconURL,
                                    fallbackText: item.subscription.displayBadge,
                                    fallbackColorHex: item.subscription.colorHex,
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
            .alert("通知权限提示", isPresented: $showingFeedbackAlert) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text(feedbackAlertMessage)
            }
            .onAppear {
                prefs = store.reminderPrefs
                var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
                comps.hour = prefs.notifyHour
                comps.minute = prefs.notifyMinute
                notifyTime = Calendar.current.date(from: comps) ?? Date()
                refreshExportICS()
                Task { await notifications.refreshAuthorizationStatus() }
            }
            .onChange(of: prefs) { _, _ in
                applyChanges()
                refreshExportICS()
            }
            .onChange(of: notifyTime) { _, _ in
                applyChanges()
                refreshExportICS()
            }
        }
    }

    private func applyChanges() {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: notifyTime)
        prefs.notifyHour = comps.hour ?? 9
        prefs.notifyMinute = comps.minute ?? 0
        store.updatePreferences(prefs)
    }

    private func refreshExportICS() {
        exportedICSURL = notifications.exportCalendarICS(for: store.subscriptions, preferences: prefs)
    }

    private var statusDescription: String {
        switch notifications.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return "已授权，到期前 3 天 / 1 天 / 当天自动推送"
        case .denied:
            return "已被系统关闭，请前往 iPhone 设置中开启"
        default:
            return notifications.isRunningInLiveContainer
                ? "LiveContainer 需开启本地通知修复，或使用下方日历提醒"
                : "尚未授权，点击下方按钮开启推送"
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
