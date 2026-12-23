import SwiftUI

struct AddEditSubscriptionView: View {
    @EnvironmentObject private var store: SubscriptionStore
    @Environment(\.dismiss) private var dismiss

    let editing: Subscription?

    @State private var name: String = ""
    @State private var priceText: String = ""
    @State private var currency: SubscriptionCurrency = .cny
    @State private var cycle: BillingCycle = .monthly
    @State private var billingDate: Date = Date()
    @State private var category: SubscriptionCategory = .media
    @State private var customCategoryName: String = ""
    @FocusState private var isCustomCategoryFocused: Bool
    @State private var colorHex: String = "#007AFF"
    @State private var badge: String = ""
    @State private var note: String = ""
    @State private var isActive: Bool = true
    @State private var remindEnabled: Bool = true
    @State private var confirmDelete: Bool = false

    // Live 4-region App Store icon matching state
    @State private var matchedIconURL: String? = nil
    @State private var matchedRegionLabel: String? = nil
    @State private var matchedAppTitle: String? = nil
    @State private var useLetterIcon: Bool = false
    @State private var isMatchingIcon: Bool = false
    @State private var lastSearchedName: String = ""
    @State private var matchTask: Task<Void, Never>? = nil

    private let palette = [
        "#007AFF", "#30B0C7", "#34C759", "#FF9500",
        "#FF2D55", "#EC4899", "#1D4ED8", "#111827",
        "#E11D48", "#0D9488"
    ]

    private var parsedPrice: Double {
        Double(priceText.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    private var previewSub: Subscription {
        Subscription(
            name: name,
            price: parsedPrice,
            currency: currency,
            cycle: cycle,
            billingDate: billingDate,
            category: category,
            colorHex: colorHex,
            badge: badge,
            iconURL: useLetterIcon ? nil : matchedIconURL,
            useLetterIcon: useLetterIcon,
            note: note,
            isActive: isActive,
            remindEnabled: remindEnabled
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                if editing == nil {
                    Section("常用平台快选") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(PlatformPreset.all) { preset in
                                    Button {
                                        applyPreset(preset)
                                    } label: {
                                        HStack(spacing: 6) {
                                            AppSquircleBadge(text: preset.badge, colorHex: preset.colorHex, size: 24)
                                            Text(preset.name)
                                                .font(.caption.weight(.medium))
                                                .foregroundStyle(.primary)
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(Color.primary.opacity(0.06), in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                    }
                }

                Section {
                    // Live App Store Icon Preview Row
                    HStack(spacing: 14) {
                        ZStack {
                            SubscriptionIconView(
                                iconURL: useLetterIcon ? nil : matchedIconURL,
                                fallbackText: previewSub.displayBadge,
                                fallbackColorHex: colorHex,
                                size: 52
                            )
                            if isMatchingIcon {
                                RoundedRectangle(cornerRadius: 52 * 0.26, style: .continuous)
                                    .fill(.ultraThinMaterial)
                                    .frame(width: 52, height: 52)
                                ProgressView()
                                    .scaleEffect(0.85)
                            }
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            TextField("输入 App 名称（如 Spotify、ChatGPT）", text: $name)
                                .font(.body.weight(.medium))
                                .onChange(of: name) { _, newValue in
                                    if editing == nil && !badge.isEmpty {
                                        if !PlatformPreset.all.contains(where: { $0.name == newValue }) {
                                            badge = ""
                                        }
                                    }
                                    scheduleLiveIconLookup(for: newValue)
                                }

                            HStack(spacing: 6) {
                                Text(iconMatchStatusText)
                                    .font(.caption)
                                    .foregroundStyle(matchedIconURL != nil && !useLetterIcon ? Color(hex: "#007AFF") : .secondary)
                                    .lineLimit(1)

                                if matchedIconURL != nil {
                                    Button(useLetterIcon ? "用商店图标" : "改用字母") {
                                        useLetterIcon.toggle()
                                    }
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Color(hex: "#007AFF"))
                                    .buttonStyle(.borderless)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)

                    HStack {
                        Text("扣费金额")
                        Spacer()
                        TextField("0.00", text: $priceText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                            .frame(maxWidth: 140)
                    }

                    Picker("币种", selection: $currency) {
                        ForEach(SubscriptionCurrency.allCases) { item in
                            Text(item.displayName).tag(item)
                        }
                    }

                    Picker("扣费周期", selection: $cycle) {
                        ForEach(BillingCycle.allCases) { item in
                            Text(item.label).tag(item)
                        }
                    }

                    DatePicker("下次扣费日期", selection: $billingDate, displayedComponents: .date)
                        .environment(\.locale, Locale(identifier: "zh_CN"))

                    Picker("分类", selection: $category) {
                        ForEach(SubscriptionCategory.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    .onChange(of: category) { _, newCategory in
                        if newCategory == .other {
                            isCustomCategoryFocused = true
                        }
                    }

                    if category == .other {
                        HStack {
                            Text("自定义分类")
                            Spacer()
                            TextField("输入分类名（如 游戏、学习）", text: $customCategoryName)
                                .multilineTextAlignment(.trailing)
                                .focused($isCustomCategoryFocused)
                                .frame(maxWidth: 190)
                        }
                    }

                    TextField("备注（可选，如 200GB / App Store）", text: $note)
                } header: {
                    Text("基本信息")
                } footer: {
                    Text("输入或修改名称时，会自动在 App Store 国区 / 港区 / 台区 / 美区同时匹配官方图标；未匹配到的服务（如 iCloud+）自动使用字母图标。")
                }

                Section("字母图标色调（未匹配时使用）") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(palette, id: \.self) { hex in
                                Button {
                                    colorHex = hex
                                } label: {
                                    Circle()
                                        .fill(Color(hex: hex))
                                        .frame(width: 28, height: 28)
                                        .overlay {
                                            if colorHex.caseInsensitiveCompare(hex) == .orderedSame {
                                                Circle()
                                                    .strokeBorder(.white, lineWidth: 2.5)
                                                    .padding(2)
                                            }
                                        }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section {
                    Toggle("计入总额统计（启用中）", isOn: $isActive)
                    Toggle("开启扣费通知（提前3天 · 1天 · 当天）", isOn: $remindEnabled)

                    if parsedPrice > 0 {
                        HStack {
                            Text("折合人民币")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("¥\(String(format: "%.2f", previewSub.monthlyEquivalentCNY))/月 · ¥\(String(format: "%.2f", previewSub.yearlyEquivalentCNY))/年")
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(Color(hex: "#007AFF"))
                        }
                    }
                }

                if let existing = editing {
                    Section {
                        Button(role: .destructive) {
                            if confirmDelete {
                                store.delete(existing)
                                dismiss()
                            } else {
                                confirmDelete = true
                            }
                        } label: {
                            HStack {
                                Spacer()
                                Text(confirmDelete ? "再次点击确认删除" : "删除该订阅")
                                    .fontWeight(.semibold)
                                Spacer()
                            }
                        }
                    }
                }
            }
            .navigationTitle(editing == nil ? "添加订阅" : "编辑订阅")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .fontWeight(.semibold)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || parsedPrice <= 0)
                }
            }
            .onAppear {
                if let sub = editing {
                    name = sub.name
                    priceText = sub.price.truncatingRemainder(dividingBy: 1) == 0
                        ? String(Int(sub.price))
                        : String(format: "%.2f", sub.price)
                    currency = sub.currency
                    cycle = sub.cycle
                    billingDate = sub.billingDate
                    category = sub.category
                    customCategoryName = sub.customCategoryName
                    colorHex = sub.colorHex
                    badge = sub.badge
                    note = sub.note
                    isActive = sub.isActive
                    remindEnabled = sub.remindEnabled
                    matchedIconURL = sub.iconURL
                    useLetterIcon = sub.useLetterIcon
                    lastSearchedName = sub.name

                    if sub.iconURL == nil && !sub.useLetterIcon {
                        scheduleLiveIconLookup(for: sub.name, immediate: true)
                    }
                }
            }
            .onDisappear {
                matchTask?.cancel()
            }
        }
    }

    private var iconMatchStatusText: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return "填写名称后自动匹配四区官方图标"
        }
        if isMatchingIcon {
            return "正在国/港/台/美四区匹配图标..."
        }
        if useLetterIcon {
            return "已切换为字母图标"
        }
        if matchedIconURL != nil {
            if let region = matchedRegionLabel {
                return "已匹配 App Store 官方图标（\(region)）"
            }
            return "已匹配 App Store 官方图标"
        }
        return "未匹配到商店图标，使用字母图标"
    }

    private func scheduleLiveIconLookup(for query: String, immediate: Bool = false) {
        matchTask?.cancel()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            matchedIconURL = nil
            matchedRegionLabel = nil
            matchedAppTitle = nil
            isMatchingIcon = false
            lastSearchedName = ""
            return
        }

        // If the user renamed an existing item, re-enable automatic App Store matching.
        if trimmed != lastSearchedName {
            useLetterIcon = false
        }

        matchTask = Task {
            if !immediate {
                try? await Task.sleep(nanoseconds: 420_000_000)
            }
            if Task.isCancelled { return }

            await MainActor.run {
                isMatchingIcon = true
            }

            let match = await AppIconMatcher.shared.matchIcon(for: trimmed)
            if Task.isCancelled { return }

            if let url = match?.iconURL {
                _ = await AppIconImageCache.shared.loadImage(for: url)
            }
            if Task.isCancelled { return }

            await MainActor.run {
                isMatchingIcon = false
                lastSearchedName = trimmed
                matchedIconURL = match?.iconURL
                matchedRegionLabel = match?.region
                matchedAppTitle = match?.matchedName
            }
        }
    }

    private func applyPreset(_ preset: PlatformPreset) {
        name = preset.name
        priceText = preset.price.truncatingRemainder(dividingBy: 1) == 0
            ? String(Int(preset.price))
            : String(format: "%.2f", preset.price)
        currency = preset.currency
        cycle = preset.cycle
        category = preset.category
        customCategoryName = ""
        colorHex = preset.colorHex
        badge = preset.badge
        note = preset.note
        useLetterIcon = false
        scheduleLiveIconLookup(for: preset.name, immediate: true)
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, parsedPrice > 0 else { return }

        // If user saved before live debounce completed for the new name, leave iconURL nil
        // so SubscriptionStore immediately fetches & saves the 4-region match in background.
        let resolvedIconURL: String? = {
            if useLetterIcon { return nil }
            if trimmed == lastSearchedName { return matchedIconURL }
            return nil
        }()

        let savedCustomCategory = category == .other
            ? customCategoryName.trimmingCharacters(in: .whitespacesAndNewlines)
            : ""

        var sub = Subscription(
            id: editing?.id ?? UUID(),
            name: trimmed,
            price: parsedPrice,
            currency: currency,
            cycle: cycle,
            billingDate: billingDate,
            category: category,
            customCategoryName: savedCustomCategory,
            colorHex: colorHex,
            badge: badge,
            iconURL: resolvedIconURL,
            useLetterIcon: useLetterIcon,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            isActive: isActive,
            remindEnabled: remindEnabled
        )

        if editing != nil {
            store.update(sub)
        } else {
            sub.id = UUID()
            store.add(sub)
        }
        dismiss()
    }
}
