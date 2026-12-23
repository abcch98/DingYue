import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: SubscriptionStore
    @EnvironmentObject private var notifications: NotificationManager

    @State private var selectedFilter: SubscriptionFilter = .all
    @State private var selectedMonth: Int? = nil
    @State private var sortMode: SubscriptionSort = .dueDate
    @State private var showingAddSheet = false
    @State private var editingSubscription: Subscription? = nil
    @State private var showingReminderSheet = false

    private let currentMonth = Calendar.current.component(.month, from: Date())
    private let currentYear = Calendar.current.component(.year, from: Date())

    var body: some View {
        ZStack {
            AmbientLiquidBackground()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    headerBar

                    heroTotalsGrid

                    upcomingSevenDaysCard

                    monthlyDistributionCard

                    listSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 36)
            }
        }
        .sheet(isPresented: $showingAddSheet) {
            AddEditSubscriptionView(editing: nil)
        }
        .sheet(item: $editingSubscription) { sub in
            AddEditSubscriptionView(editing: sub)
        }
        .sheet(isPresented: $showingReminderSheet) {
            ReminderSettingsView()
        }
    }

    // MARK: - Header Bar
    private var headerBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color(hex: "#007AFF").gradient)
                    Image(systemName: "creditcard.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 38, height: 38)
                .shadow(color: Color(hex: "#007AFF").opacity(0.28), radius: 8, x: 0, y: 4)

                VStack(alignment: .leading, spacing: 1) {
                    Text("订阅")
                        .font(.system(size: 26, weight: .bold))
                    Text("\(store.activeSubscriptions.count) 项生效")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            // Notification Bell Button
            Button {
                showingReminderSheet = true
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "bell.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 40, height: 40)
                        .liquidGlassCapsule()

                    if !upcomingSevenDaysAll.isEmpty {
                        Text("\(upcomingSevenDaysAll.count)")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .frame(minWidth: 18, minHeight: 18)
                            .background(Color.red, in: Capsule())
                            .offset(x: 4, y: -3)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("扣费提醒设置")

            // Add Subscription Primary Glass Pill
            Button {
                showingAddSheet = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .bold))
                    Text("添加")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 15)
                .frame(height: 40)
                .liquidGlassCapsule(tint: Color(hex: "#007AFF"))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - First-Screen Next 7 Days Billing Card
    private var upcomingSevenDaysAll: [(subscription: Subscription, daysLeft: Int)] {
        store.activeSubscriptions.compactMap { sub in
            let days = sub.daysUntilNextBilling()
            return (days >= 0 && days <= 7) ? (sub, days) : nil
        }
        .sorted { lhs, rhs in
            if lhs.daysLeft != rhs.daysLeft { return lhs.daysLeft < rhs.daysLeft }
            return lhs.subscription.amountCNY > rhs.subscription.amountCNY
        }
    }

    private var upcomingSevenDaysCard: some View {
        let items = upcomingSevenDaysAll
        let total7dCNY = items.reduce(0.0) { $0 + $1.subscription.amountCNY }
        let cal = Calendar.current

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(items.isEmpty ? Color.green : (items.contains(where: { $0.daysLeft == 0 }) ? Color.red : Color.orange))
                        .frame(width: 8, height: 8)
                    Text("未来 7 天内扣费")
                        .font(.subheadline.weight(.semibold))
                    if !items.isEmpty {
                        Text("\(items.count) 个 App")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if !items.isEmpty {
                    Text("合计 ¥\(String(format: "%.2f", total7dCNY))")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color(hex: "#007AFF"))
                } else {
                    Button("提醒设置") {
                        showingReminderSheet = true
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color(hex: "#007AFF"))
                }
            }

            if items.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text("未来 7 天内没有即将扣费的订阅")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.subscription.id) { index, item in
                        let nextDate = item.subscription.nextBillingDate(calendar: cal)
                        let dateStr = "\(cal.component(.month, from: nextDate))月\(cal.component(.day, from: nextDate))日"
                        let tagText = item.daysLeft == 0 ? "今天扣费" : (item.daysLeft == 1 ? "明天扣费" : "\(item.daysLeft)天后")

                        Button {
                            editingSubscription = item.subscription
                        } label: {
                            HStack(spacing: 11) {
                                SubscriptionIconView(
                                    iconURL: item.subscription.useLetterIcon ? nil : item.subscription.iconURL,
                                    fallbackText: item.subscription.displayBadge,
                                    fallbackColorHex: item.subscription.colorHex,
                                    size: 38
                                )

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.subscription.name)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    HStack(spacing: 6) {
                                        Text(tagText)
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(countdownColor(item.daysLeft))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(countdownColor(item.daysLeft).opacity(0.14), in: Capsule())
                                        Text(dateStr)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }

                                Spacer(minLength: 6)

                                Text(item.subscription.formattedNativePrice)
                                    .font(.system(size: 15, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(.primary)
                            }
                            .padding(.vertical, 9)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if index < items.count - 1 {
                            Divider()
                                .opacity(0.28)
                                .padding(.leading, 49)
                        }
                    }
                }
            }
        }
        .padding(16)
        .liquidGlassCard(cornerRadius: 26)
    }

    // MARK: - Hero Totals (Monthly & Annual)
    private var heroTotalsGrid: some View {
        let thisMonthActual = store.actualTotalInMonthCNY(currentMonth, year: currentYear)
        let thisMonthCount = store.subscriptionsBilledInMonth(currentMonth, year: currentYear).count
        let monthlyCount = store.activeSubscriptions.filter { $0.cycle == .monthly }.count
        let yearlyCount = store.activeSubscriptions.filter { $0.cycle == .yearly }.count

        return HStack(spacing: 12) {
            // Monthly Total Card
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("每月扣费")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("月均")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color(hex: "#007AFF"))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color(hex: "#007AFF").opacity(0.14), in: Capsule())
                }

                moneyDisplay(store.monthlyTotalCNY)

                Divider().opacity(0.35)

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(currentMonth)月实扣 ¥\(String(format: "%.2f", thisMonthActual))")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                    Text("本月 \(thisMonthCount) 个 App 扣费")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .liquidGlassCard(cornerRadius: 26)

            // Annual Total Card
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("每年扣费")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("全年")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.primary.opacity(0.07), in: Capsule())
                }

                moneyDisplay(store.yearlyTotalCNY)

                Divider().opacity(0.35)

                VStack(alignment: .leading, spacing: 2) {
                    Text("日均 ¥\(String(format: "%.2f", store.dailyCostCNY))")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                    Text("月付 \(monthlyCount) · 年付 \(yearlyCount)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .liquidGlassCard(cornerRadius: 26)
        }
    }

    private func moneyDisplay(_ amount: Double) -> some View {
        let formatted = String(format: "%.2f", max(0, amount))
        let parts = formatted.split(separator: ".")
        let intPart = parts.first.map(String.init) ?? "0"
        let decPart = parts.count > 1 ? ".\(parts[1])" : ".00"

        return HStack(alignment: .firstTextBaseline, spacing: 1) {
            Text("¥")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.secondary)
            Text(intPart)
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.65)
                .lineLimit(1)
            Text(decPart)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - 12-Month Billing Distribution
    private var monthlyDistributionCard: some View {
        let monthTotals = (1...12).map { store.actualTotalInMonthCNY($0, year: currentYear) }
        let maxVal = max(monthTotals.max() ?? 1, 1)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("各月扣费分布")
                        .font(.subheadline.weight(.semibold))
                    if let m = selectedMonth {
                        let count = store.subscriptionsBilledInMonth(m, year: currentYear).count
                        Text("\(m)月共 \(count) 个 App 扣费 · 合计 ¥\(String(format: "%.2f", monthTotals[m - 1]))")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(Color(hex: "#007AFF"))
                    } else {
                        Text("点击月份查看当月扣费总额与具体 App")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if selectedMonth != nil {
                    Button("全部") {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                            selectedMonth = nil
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color(hex: "#007AFF"))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .liquidGlassCapsule()
                }
            }

            HStack(alignment: .bottom, spacing: 4) {
                ForEach(1...12, id: \.self) { m in
                    let val = monthTotals[m - 1]
                    let ratio = val > 0 ? max(0.14, val / maxVal) : 0.06
                    let isSelected = selectedMonth == m
                    let isCurrent = currentMonth == m

                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                            selectedMonth = (selectedMonth == m) ? nil : m
                        }
                    } label: {
                        VStack(spacing: 5) {
                            ZStack(alignment: .bottom) {
                                Capsule()
                                    .fill(Color.primary.opacity(0.06))
                                    .frame(width: 12, height: 56)
                                Capsule()
                                    .fill(
                                        isSelected
                                            ? AnyShapeStyle(Color(hex: "#007AFF").gradient)
                                            : (isCurrent ? AnyShapeStyle(Color(hex: "#007AFF").opacity(0.48)) : AnyShapeStyle(Color.primary.opacity(0.22)))
                                    )
                                    .frame(width: 12, height: 56 * ratio)
                            }
                            Text("\(m)")
                                .font(.system(size: 11, weight: (isSelected || isCurrent) ? .semibold : .regular))
                                .monospacedDigit()
                                .foregroundStyle(isSelected ? Color(hex: "#007AFF") : (isCurrent ? .primary : .secondary))
                        }
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(isSelected ? Color(hex: "#007AFF").opacity(0.14) : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .liquidGlassCard(cornerRadius: 26)
    }

    // MARK: - Subscription List
    private var filteredSubscriptions: [Subscription] {
        var list = store.subscriptions

        if let m = selectedMonth {
            list = list.filter { $0.isActive && $0.actualBillInMonthCNY(month: m, year: currentYear) > 0 }
        }

        switch selectedFilter {
        case .all: break
        case .monthly: list = list.filter { $0.isActive && $0.cycle == .monthly }
        case .yearly: list = list.filter { $0.isActive && $0.cycle == .yearly }
        case .other: list = list.filter { $0.isActive && $0.cycle != .monthly && $0.cycle != .yearly }
        case .paused: list = list.filter { !$0.isActive }
        }

        return list.sorted { a, b in
            if a.isActive != b.isActive { return a.isActive }
            switch sortMode {
            case .dueDate:
                return a.nextBillingDate() < b.nextBillingDate()
            case .amount:
                return a.monthlyEquivalentCNY > b.monthlyEquivalentCNY
            }
        }
    }

    private var listSection: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(SubscriptionFilter.allCases) { filter in
                            let isSelected = selectedFilter == filter
                            Button {
                                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                    selectedFilter = filter
                                }
                            } label: {
                                Text(filter.rawValue)
                                    .font(.caption.weight(isSelected ? .semibold : .medium))
                                    .foregroundStyle(isSelected ? .primary : .secondary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background {
                                        if isSelected {
                                            Capsule().fill(.regularMaterial)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(3)
                    .background(Color.primary.opacity(0.06), in: Capsule())
                }

                Button {
                    withAnimation {
                        sortMode = (sortMode == .dueDate) ? .amount : .dueDate
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.system(size: 11, weight: .semibold))
                        Text(sortMode.rawValue)
                            .font(.caption.weight(.medium))
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .liquidGlassCapsule()
                }
                .buttonStyle(.plain)
            }

            if filteredSubscriptions.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray")
                        .font(.system(size: 26))
                        .foregroundStyle(.secondary)
                    Text("暂无符合条件的订阅")
                        .font(.subheadline.weight(.medium))
                    Text("点击右上角「添加」记录你的各平台自动续费")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 42)
                .liquidGlassCard(cornerRadius: 26)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(filteredSubscriptions.enumerated()), id: \.element.id) { index, sub in
                        Button {
                            editingSubscription = sub
                        } label: {
                            subscriptionRow(sub)
                        }
                        .buttonStyle(.plain)

                        if index < filteredSubscriptions.count - 1 {
                            Divider()
                                .opacity(0.32)
                                .padding(.leading, 68)
                        }
                    }
                }
                .liquidGlassCard(cornerRadius: 26)
            }
        }
    }

    private func subscriptionRow(_ sub: Subscription) -> some View {
        let nextDate = sub.nextBillingDate()
        let daysLeft = sub.daysUntilNextBilling()
        let dueText: String = {
            if !sub.isActive { return "已暂停" }
            if daysLeft == 0 { return "今天扣费" }
            if daysLeft == 1 { return "明天扣费" }
            return "\(daysLeft)天后"
        }()

        let cal = Calendar.current
        let dateStr = "\(cal.component(.month, from: nextDate))月\(cal.component(.day, from: nextDate))日"

        return HStack(spacing: 12) {
            SubscriptionIconView(
                iconURL: sub.useLetterIcon ? nil : sub.iconURL,
                fallbackText: sub.displayBadge,
                fallbackColorHex: sub.colorHex,
                size: 44
            )

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(sub.name)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                    if !sub.note.isEmpty {
                        Text(sub.note)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                HStack(spacing: 6) {
                    Text(sub.cycle.label)
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    Text(sub.displayCategory)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text(dateStr)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 2) {
                        if sub.isActive && sub.remindEnabled {
                            Image(systemName: "bell.fill")
                                .font(.system(size: 9))
                        }
                        Text(dueText)
                            .font(.caption.weight(sub.isActive && daysLeft <= 3 ? .semibold : .regular))
                    }
                    .foregroundStyle(sub.isActive ? countdownColor(daysLeft) : .secondary)
                }
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text(sub.formattedNativePrice)
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text("/\(sub.cycle.shortUnit)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if sub.currency != .cny {
                    Text("约 ¥\(String(format: "%.1f", sub.monthlyEquivalentCNY))/月")
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                } else if sub.cycle != .monthly {
                    Text("月均 ¥\(String(format: "%.1f", sub.monthlyEquivalentCNY))")
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                } else {
                    Text("每年 ¥\(String(format: "%.0f", sub.yearlyEquivalentCNY))")
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .opacity(sub.isActive ? 1.0 : 0.55)
        .contentShape(Rectangle())
    }

    private func countdownColor(_ daysLeft: Int) -> Color {
        if daysLeft == 0 { return .red }
        if daysLeft == 1 { return .orange }
        if daysLeft <= 3 { return Color(hex: "#007AFF") }
        return .secondary
    }
}
