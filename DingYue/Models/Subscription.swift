import Foundation
import SwiftUI

enum BillingCycle: String, Codable, CaseIterable, Identifiable {
    case monthly
    case yearly
    case quarterly
    case semiannual
    case weekly

    var id: String { rawValue }

    var label: String {
        switch self {
        case .monthly: return "月付"
        case .yearly: return "年付"
        case .quarterly: return "季付"
        case .semiannual: return "半年付"
        case .weekly: return "周付"
        }
    }

    var shortUnit: String {
        switch self {
        case .monthly: return "月"
        case .yearly: return "年"
        case .quarterly: return "季"
        case .semiannual: return "半年"
        case .weekly: return "周"
        }
    }
}

enum SubscriptionCurrency: String, Codable, CaseIterable, Identifiable {
    case cny = "CNY"
    case usd = "USD"
    case hkd = "HKD"
    case eur = "EUR"
    case jpy = "JPY"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .cny: return "¥"
        case .usd: return "$"
        case .hkd: return "HK$"
        case .eur: return "€"
        case .jpy: return "¥"
        }
    }

    var displayName: String {
        switch self {
        case .cny: return "¥ 人民币"
        case .usd: return "$ 美元"
        case .hkd: return "HK$ 港币"
        case .eur: return "€ 欧元"
        case .jpy: return "¥ 日元"
        }
    }

    /// Reference conversion rate to CNY for unified monthly & yearly totals.
    var rateToCNY: Double {
        switch self {
        case .cny: return 1.0
        case .usd: return 7.25
        case .hkd: return 0.93
        case .eur: return 7.85
        case .jpy: return 0.048
        }
    }
}

enum SubscriptionCategory: String, Codable, CaseIterable, Identifiable {
    case media = "影音娱乐"
    case ai = "AI 工具"
    case cloud = "云与效率"
    case music = "音乐阅读"
    case lifestyle = "生活会员"
    case other = "其他"

    var id: String { rawValue }

    var accentHex: String {
        switch self {
        case .media: return "#FF2D55"
        case .ai: return "#007AFF"
        case .cloud: return "#30B0C7"
        case .music: return "#34C759"
        case .lifestyle: return "#FF9500"
        case .other: return "#8E8E93"
        }
    }
}

struct Subscription: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var price: Double
    var currency: SubscriptionCurrency = .cny
    var cycle: BillingCycle = .monthly
    var billingDate: Date
    var category: SubscriptionCategory = .media
    var customCategoryName: String = ""
    var colorHex: String = "#007AFF"
    var badge: String = ""
    var iconURL: String? = nil
    var useLetterIcon: Bool = false
    var note: String = ""
    var isActive: Bool = true
    var remindEnabled: Bool = true

    enum CodingKeys: String, CodingKey {
        case id, name, price, currency, cycle, billingDate, category, customCategoryName
        case colorHex, badge, iconURL, useLetterIcon, note, isActive, remindEnabled
    }

    init(
        id: UUID = UUID(),
        name: String,
        price: Double,
        currency: SubscriptionCurrency = .cny,
        cycle: BillingCycle = .monthly,
        billingDate: Date,
        category: SubscriptionCategory = .media,
        customCategoryName: String = "",
        colorHex: String = "#007AFF",
        badge: String = "",
        iconURL: String? = nil,
        useLetterIcon: Bool = false,
        note: String = "",
        isActive: Bool = true,
        remindEnabled: Bool = true
    ) {
        self.id = id
        self.name = name
        self.price = price
        self.currency = currency
        self.cycle = cycle
        self.billingDate = billingDate
        self.category = category
        self.customCategoryName = customCategoryName
        self.colorHex = colorHex
        self.badge = badge
        self.iconURL = iconURL
        self.useLetterIcon = useLetterIcon
        self.note = note
        self.isActive = isActive
        self.remindEnabled = remindEnabled
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        price = try c.decode(Double.self, forKey: .price)
        currency = try c.decodeIfPresent(SubscriptionCurrency.self, forKey: .currency) ?? .cny
        cycle = try c.decodeIfPresent(BillingCycle.self, forKey: .cycle) ?? .monthly
        billingDate = try c.decode(Date.self, forKey: .billingDate)
        category = try c.decodeIfPresent(SubscriptionCategory.self, forKey: .category) ?? .other
        customCategoryName = try c.decodeIfPresent(String.self, forKey: .customCategoryName) ?? ""
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? "#007AFF"
        badge = try c.decodeIfPresent(String.self, forKey: .badge) ?? ""
        iconURL = try c.decodeIfPresent(String.self, forKey: .iconURL)
        useLetterIcon = try c.decodeIfPresent(Bool.self, forKey: .useLetterIcon) ?? false
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        isActive = try c.decodeIfPresent(Bool.self, forKey: .isActive) ?? true
        remindEnabled = try c.decodeIfPresent(Bool.self, forKey: .remindEnabled) ?? true
    }

    var displayCategory: String {
        if category == .other {
            let trimmed = customCategoryName.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? SubscriptionCategory.other.rawValue : trimmed
        }
        return category.rawValue
    }

    var amountCNY: Double {
        price * currency.rateToCNY
    }

    var monthlyEquivalentCNY: Double {
        switch cycle {
        case .monthly: return amountCNY
        case .yearly: return amountCNY / 12.0
        case .quarterly: return amountCNY / 3.0
        case .semiannual: return amountCNY / 6.0
        case .weekly: return (amountCNY * 52.0) / 12.0
        }
    }

    var yearlyEquivalentCNY: Double {
        monthlyEquivalentCNY * 12.0
    }

    var displayBadge: String {
        let trimmed = badge.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return String(trimmed.prefix(2))
        }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleanName.isEmpty ? "订" : String(cleanName.prefix(1)).uppercased()
    }

    var formattedNativePrice: String {
        if price.truncatingRemainder(dividingBy: 1) == 0 {
            return "\(currency.symbol)\(Int(price))"
        }
        return "\(currency.symbol)\(String(format: "%.2f", price))"
    }

    /// Computes the next upcoming billing date on or after today.
    func nextBillingDate(reference: Date = Date(), calendar: Calendar = .current) -> Date {
        let today = calendar.startOfDay(for: reference)
        var current = calendar.startOfDay(for: billingDate)
        let anchorDay = calendar.component(.day, from: billingDate)

        var guardCount = 0
        while current < today && guardCount < 240 {
            guardCount += 1
            switch cycle {
            case .monthly:
                current = Self.addMonths(1, anchorDay: anchorDay, to: current, calendar: calendar)
            case .quarterly:
                current = Self.addMonths(3, anchorDay: anchorDay, to: current, calendar: calendar)
            case .semiannual:
                current = Self.addMonths(6, anchorDay: anchorDay, to: current, calendar: calendar)
            case .yearly:
                current = Self.addMonths(12, anchorDay: anchorDay, to: current, calendar: calendar)
            case .weekly:
                current = calendar.date(byAdding: .day, value: 7, to: current) ?? current
            }
        }
        return current
    }

    func daysUntilNextBilling(reference: Date = Date(), calendar: Calendar = .current) -> Int {
        let today = calendar.startOfDay(for: reference)
        let next = nextBillingDate(reference: reference, calendar: calendar)
        return calendar.dateComponents([.day], from: today, to: next).day ?? 0
    }

    /// Actual cash outflow billed in a specific calendar month (1...12) of the current year.
    func actualBillInMonthCNY(month: Int, year: Int, calendar: Calendar = .current) -> Double {
        guard isActive else { return 0 }
        let anchorMonth = calendar.component(.month, from: billingDate)

        switch cycle {
        case .monthly:
            return amountCNY
        case .yearly:
            return anchorMonth == month ? amountCNY : 0
        case .quarterly:
            return ((month - anchorMonth + 12) % 3 == 0) ? amountCNY : 0
        case .semiannual:
            return ((month - anchorMonth + 12) % 6 == 0) ? amountCNY : 0
        case .weekly:
            let weekday = calendar.component(.weekday, from: billingDate)
            var comps = DateComponents(year: year, month: month, day: 1)
            guard let start = calendar.date(from: comps),
                  let range = calendar.range(of: .day, in: .month, for: start) else {
                return amountCNY * 4
            }
            var occurrences = 0
            for day in range {
                comps.day = day
                if let d = calendar.date(from: comps),
                   calendar.component(.weekday, from: d) == weekday {
                    occurrences += 1
                }
            }
            return amountCNY * Double(occurrences)
        }
    }

    private static func addMonths(_ count: Int, anchorDay: Int, to date: Date, calendar: Calendar) -> Date {
        guard let firstOfTarget = calendar.date(byAdding: .month, value: count, to: date) else {
            return date
        }
        var comps = calendar.dateComponents([.year, .month], from: firstOfTarget)
        comps.day = 1
        guard let monthStart = calendar.date(from: comps),
              let dayRange = calendar.range(of: .day, in: .month, for: monthStart) else {
            return firstOfTarget
        }
        comps.day = min(anchorDay, dayRange.count)
        return calendar.date(from: comps) ?? firstOfTarget
    }
}

struct ReminderPreferences: Codable, Equatable {
    var remind3DaysBefore: Bool = true
    var remind1DayBefore: Bool = true
    var remindSameDay: Bool = true
    var notifyHour: Int = 9
    var notifyMinute: Int = 0
}

struct PlatformPreset: Identifiable {
    let id = UUID()
    let name: String
    let price: Double
    let currency: SubscriptionCurrency
    let cycle: BillingCycle
    let category: SubscriptionCategory
    let colorHex: String
    let badge: String
    let note: String

    static let all: [PlatformPreset] = [
        PlatformPreset(name: "iCloud+", price: 21, currency: .cny, cycle: .monthly, category: .cloud, colorHex: "#007AFF", badge: "☁", note: "200GB 云存储"),
        PlatformPreset(name: "Apple Music", price: 11, currency: .cny, cycle: .monthly, category: .music, colorHex: "#FF2D55", badge: "♫", note: "个人订阅"),
        PlatformPreset(name: "ChatGPT Plus", price: 20, currency: .usd, cycle: .monthly, category: .ai, colorHex: "#111827", badge: "AI", note: "OpenAI"),
        PlatformPreset(name: "Claude Pro", price: 20, currency: .usd, cycle: .monthly, category: .ai, colorHex: "#D97706", badge: "C", note: "Anthropic"),
        PlatformPreset(name: "哔哩哔哩大会员", price: 148, currency: .cny, cycle: .yearly, category: .media, colorHex: "#EC4899", badge: "B", note: "连续包年"),
        PlatformPreset(name: "腾讯视频 VIP", price: 25, currency: .cny, cycle: .monthly, category: .media, colorHex: "#FF9500", badge: "腾", note: "连续包月"),
        PlatformPreset(name: "爱奇艺黄金VIP", price: 25, currency: .cny, cycle: .monthly, category: .media, colorHex: "#16A34A", badge: "奇", note: "连续包月"),
        PlatformPreset(name: "网易云音乐黑胶", price: 15, currency: .cny, cycle: .monthly, category: .music, colorHex: "#E11D48", badge: "云", note: "黑胶VIP"),
        PlatformPreset(name: "QQ音乐绿钻", price: 15, currency: .cny, cycle: .monthly, category: .music, colorHex: "#34C759", badge: "Q", note: "豪华绿钻"),
        PlatformPreset(name: "Netflix", price: 15.49, currency: .usd, cycle: .monthly, category: .media, colorHex: "#DC2626", badge: "N", note: "标准套餐"),
        PlatformPreset(name: "Spotify", price: 11.99, currency: .usd, cycle: .monthly, category: .music, colorHex: "#16A34A", badge: "S", note: "Individual"),
        PlatformPreset(name: "YouTube Premium", price: 13.99, currency: .usd, cycle: .monthly, category: .media, colorHex: "#EF4444", badge: "▶", note: "去广告+Music"),
        PlatformPreset(name: "京东 PLUS", price: 99, currency: .cny, cycle: .yearly, category: .lifestyle, colorHex: "#E11D48", badge: "京", note: "年度会员"),
        PlatformPreset(name: "淘宝 88VIP", price: 88, currency: .cny, cycle: .yearly, category: .lifestyle, colorHex: "#1F2937", badge: "88", note: "年度会员"),
        PlatformPreset(name: "百度网盘 SVIP", price: 25, currency: .cny, cycle: .monthly, category: .cloud, colorHex: "#2563EB", badge: "盘", note: "超级会员"),
        PlatformPreset(name: "微信读书", price: 19, currency: .cny, cycle: .monthly, category: .music, colorHex: "#0EA5E9", badge: "读", note: "付费会员"),
        PlatformPreset(name: "1Password", price: 35.88, currency: .usd, cycle: .yearly, category: .cloud, colorHex: "#1D4ED8", badge: "1P", note: "密码管理"),
        PlatformPreset(name: "Microsoft 365", price: 398, currency: .cny, cycle: .yearly, category: .cloud, colorHex: "#0284C7", badge: "M", note: "个人版")
    ]
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var intVal: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&intVal)
        let r, g, b: Double
        if cleaned.count == 6 {
            r = Double((intVal >> 16) & 0xFF) / 255.0
            g = Double((intVal >> 8) & 0xFF) / 255.0
            b = Double(intVal & 0xFF) / 255.0
        } else {
            r = 0.0; g = 0.48; b = 1.0
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
    }
}
