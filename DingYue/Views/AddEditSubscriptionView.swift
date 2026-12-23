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
    @State private var colorHex: String = "#007AFF"
    @State private var badge: String = ""
    @State private var note: String = ""
    @State private var isActive: Bool = true
    @State private var remindEnabled: Bool = true
    @State private var confirmDelete: Bool = false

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

                Section("基本信息") {
                    TextField("App / 平台名称（如 iCloud+、ChatGPT）", text: $name)
                        .onChange(of: name) { _, _ in
                            if editing == nil && !badge.isEmpty {
                                // Keep custom preset badge if name matches; otherwise clear
                                if !PlatformPreset.all.contains(where: { $0.name == name }) {
                                    badge = ""
                                }
                            }
                        }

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

                    TextField("备注（可选，如 200GB / App Store）", text: $note)
                }

                Section("图标色调") {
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
                    colorHex = sub.colorHex
                    badge = sub.badge
                    note = sub.note
                    isActive = sub.isActive
                    remindEnabled = sub.remindEnabled
                }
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
        colorHex = preset.colorHex
        badge = preset.badge
        note = preset.note
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, parsedPrice > 0 else { return }

        var sub = Subscription(
            id: editing?.id ?? UUID(),
            name: trimmed,
            price: parsedPrice,
            currency: currency,
            cycle: cycle,
            billingDate: billingDate,
            category: category,
            colorHex: colorHex,
            badge: badge,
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
