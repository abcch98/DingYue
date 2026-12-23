import Foundation
import SwiftUI
import UIKit
import CryptoKit

struct AppStoreIconMatch: Equatable {
    let iconURL: String
    let matchedName: String
    let region: String
}

/// Searches App Store across CN, HK, TW, and US simultaneously to fetch genuine official app icons
/// while avoiding regional knockoffs when an app (e.g. Spotify, ChatGPT, Claude) is absent in CN.
actor AppIconMatcher {
    static let shared = AppIconMatcher()

    private let storefronts = ["cn", "hk", "tw", "us"]
    private var queryCache: [String: AppStoreIconMatch?] = [:]

    /// System / non-App-Store subscription names that should keep their clean letter/symbol badge.
    private let nonAppStoreKeywords: Set<String> = [
        "icloud", "icloud+", "apple one", "applecare", "applecare+",
        "apple tv+", "icloud云盘", "家庭共享"
    ]

    /// Plan / tier suffixes commonly appended to subscription names.
    private let removableSuffixes: [String] = [
        "超级影视vip", "豪华绿钻", "黑胶vip", "黄金vip", "白金vip", "星钻vip",
        "大会员", "超级会员", "年度会员", "付费会员", "连续包月", "连续包年",
        "标准套餐", "高级套餐", "个人订阅", "个人版", "家庭版", "家庭组",
        "88vip", "svip", "vip", "plus", "pro", "premium", "max", "ultra",
        "family", "individual", "student", "黑胶", "绿钻", "黄钻", "红钻", "会员"
    ]

    /// High-confidence aliases where common Chinese or shorthand names map cleanly to official store terms.
    private let aliasMap: [String: String] = [
        "b站": "哔哩哔哩",
        "bilibili": "哔哩哔哩",
        "网易云": "网易云音乐",
        "qq音乐": "QQ音乐",
        "chatgpt": "ChatGPT",
        "openai": "ChatGPT",
        "claude": "Claude",
        "youtube": "YouTube",
        "ytb": "YouTube",
        "netflix": "Netflix",
        "奈飞": "Netflix",
        "spotify": "Spotify",
        "apple music": "Apple Music",
        "1password": "1Password",
        "microsoft 365": "Microsoft 365",
        "office 365": "Microsoft 365",
        "淘宝": "淘宝",
        "京东": "京东",
        "爱奇艺": "爱奇艺",
        "腾讯视频": "腾讯视频",
        "优酷": "优酷",
        "百度网盘": "百度网盘",
        "微信读书": "微信读书",
        "夸克": "夸克",
        "夸克网盘": "夸克",
        "阿里云盘": "阿里云盘",
        "小红书": "小红书",
        "抖音": "抖音",
        "美团": "美团",
        "饿了么": "饿了么",
        "wps": "WPS Office",
        "notion": "Notion",
        "figma": "Figma",
        "cursor": "Cursor",
        "telegram": "Telegram",
        "discord": "Discord",
        "x": "X",
        "twitter": "X",
        "duolingo": "Duolingo",
        "多邻国": "多邻国"
    ]

    func matchIcon(for rawName: String) async -> AppStoreIconMatch? {
        let cleaned = cleanSearchTerm(from: rawName)
        guard cleaned.count >= 1 else { return nil }

        let loweredRaw = rawName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let loweredClean = cleaned.lowercased()

        if nonAppStoreKeywords.contains(loweredRaw) || nonAppStoreKeywords.contains(loweredClean) {
            return nil
        }

        if let cached = queryCache[loweredClean] {
            return cached
        }

        let queryTerm = aliasMap[loweredClean] ?? cleaned

        // Query CN, HK, TW, and US simultaneously.
        let regionResults: [(region: String, items: [ITunesAppResult])] = await withTaskGroup(
            of: (String, [ITunesAppResult]).self
        ) { group in
            for region in storefronts {
                group.addTask {
                    let items = await Self.fetchStorefront(term: queryTerm, country: region)
                    return (region, items)
                }
            }
            var collected: [(String, [ITunesAppResult])] = []
            for await entry in group {
                collected.append(entry)
            }
            return collected
        }

        let best = pickBestMatch(query: queryTerm, rawName: rawName, regionResults: regionResults)
        queryCache[loweredClean] = best
        return best
    }

    private func cleanSearchTerm(from raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return "" }

        // Remove parenthetical notes like "(家庭组)" or "（连续包年）"
        text = text.replacingOccurrences(of: #"\s*[\(（][^)）]*[\)）]"#, with: "", options: .regularExpression)

        // Iteratively strip trailing plan/VIP suffixes while keeping a meaningful root name.
        var changed = true
        while changed {
            changed = false
            let lower = text.lowercased()
            for suffix in removableSuffixes {
                if lower.hasSuffix(suffix) && text.count > suffix.count {
                    let prefixEnd = text.index(text.endIndex, offsetBy: -suffix.count)
                    let candidate = String(text[..<prefixEnd]).trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
                    if candidate.count >= 2 || (candidate.count == 1 && Self.containsCJK(candidate)) {
                        text = candidate
                        changed = true
                        break
                    }
                }
            }
        }

        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func fetchStorefront(term: String, country: String) async -> [ITunesAppResult] {
        var components = URLComponents(string: "https://itunes.apple.com/search")
        components?.queryItems = [
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "country", value: country),
            URLQueryItem(name: "entity", value: "software"),
            URLQueryItem(name: "limit", value: "8")
        ]
        guard let url = components?.url else { return [] }

        var request = URLRequest(url: url)
        request.timeoutInterval = 7

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return []
            }
            let decoded = try JSONDecoder().decode(ITunesSearchResponse.self, from: data)
            return decoded.results
        } catch {
            return []
        }
    }

    private func pickBestMatch(
        query: String,
        rawName: String,
        regionResults: [(region: String, items: [ITunesAppResult])]
    ) -> AppStoreIconMatch? {
        struct AggregatedCandidate {
            var trackId: Int
            var bestName: String
            var bestArtworkURL: String
            var maxRatings: Int
            var regions: Set<String>
            var bestTitleScore: Double
            var bestRegion: String
        }

        let normQuery = Self.normalize(query)
        let normRaw = Self.normalize(rawName)
        let queryHasCJK = Self.containsCJK(query)

        var map: [Int: AggregatedCandidate] = [:]

        for (region, items) in regionResults {
            for (rank, item) in items.enumerated() {
                guard let artwork = item.highResArtworkURL else { continue }
                let titleScore = Self.scoreTitle(trackName: item.trackName, normQuery: normQuery, normRaw: normRaw)
                guard titleScore > 0 else { continue }

                let ratings = item.userRatingCount ?? 0
                let rankBonus = max(0.0, Double(5 - rank) * 2.5)
                let adjustedTitle = titleScore + rankBonus

                if var existing = map[item.trackId] {
                    existing.regions.insert(region)
                    if ratings > existing.maxRatings {
                        existing.maxRatings = ratings
                    }
                    if adjustedTitle > existing.bestTitleScore {
                        existing.bestTitleScore = adjustedTitle
                        existing.bestName = item.trackName
                        existing.bestArtworkURL = artwork
                        existing.bestRegion = region
                    }
                    // Prefer CN/HK/TW icon artwork for CJK queries when available.
                    if queryHasCJK && region == "cn" {
                        existing.bestArtworkURL = artwork
                        existing.bestRegion = "cn"
                    }
                    map[item.trackId] = existing
                } else {
                    map[item.trackId] = AggregatedCandidate(
                        trackId: item.trackId,
                        bestName: item.trackName,
                        bestArtworkURL: artwork,
                        maxRatings: ratings,
                        regions: [region],
                        bestTitleScore: adjustedTitle,
                        bestRegion: region
                    )
                }
            }
        }

        var winner: (candidate: AggregatedCandidate, totalScore: Double)? = nil

        for candidate in map.values {
            // Popularity / authenticity score: real Spotify/ChatGPT/etc. with 100k-30M ratings crush CN clones.
            let ratingScore = candidate.maxRatings > 0 ? log10(Double(candidate.maxRatings)) * 24.0 : 0.0
            let multiRegionBonus = Double(max(0, candidate.regions.count - 1)) * 16.0
            let cjkRegionBonus: Double = (queryHasCJK && (candidate.regions.contains("cn") || candidate.regions.contains("hk") || candidate.regions.contains("tw"))) ? 18.0 : 0.0

            // Reject obscure knockoffs unless title is an exact match with some ratings.
            if candidate.maxRatings < 20 && candidate.bestTitleScore < 115 {
                continue
            }

            let total = candidate.bestTitleScore + ratingScore + multiRegionBonus + cjkRegionBonus
            if total < 105 {
                continue
            }

            if winner == nil || total > winner!.totalScore {
                winner = (candidate, total)
            }
        }

        guard let best = winner?.candidate else { return nil }
        let regionLabel: String = {
            switch best.bestRegion {
            case "cn": return "国区"
            case "hk": return "港区"
            case "tw": return "台区"
            default: return "美区"
            }
        }()
        return AppStoreIconMatch(
            iconURL: best.bestArtworkURL,
            matchedName: best.bestName,
            region: regionLabel
        )
    }

    private static func scoreTitle(trackName: String, normQuery: String, normRaw: String) -> Double {
        let normTitle = normalize(trackName)
        guard !normTitle.isEmpty, !normQuery.isEmpty else { return 0 }

        // Split primary brand name before common App Store subtitle delimiters (-, :, —, ：, |, ·, –)
        let primaryPartRaw = trackName
            .components(separatedBy: CharacterSet(charactersIn: "-:—：|·–"))
            .first ?? trackName
        let normPrimary = normalize(primaryPartRaw)

        if normTitle == normQuery || normTitle == normRaw {
            return 130
        }
        if normPrimary == normQuery || normPrimary == normRaw {
            return 118
        }
        if normPrimary.hasPrefix(normQuery) {
            let ratio = Double(normQuery.count) / Double(max(1, normPrimary.count))
            return ratio >= 0.55 ? 88 : 55
        }
        if normTitle.hasPrefix(normQuery) {
            return 72
        }
        if normPrimary.contains(normQuery) && normQuery.count >= 2 {
            let ratio = Double(normQuery.count) / Double(max(1, normPrimary.count))
            return ratio >= 0.45 ? 58 : 30
        }
        if normQuery.contains(normPrimary) && normPrimary.count >= 2 {
            return 64
        }
        return 0
    }

    private static func normalize(_ text: String) -> String {
        text
            .lowercased()
            .replacingOccurrences(of: #"[\s\-_:：·•—–|/.,!！?？'\"`]+"#, with: "", options: .regularExpression)
    }

    private static func containsCJK(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            (0x4E00...0x9FFF).contains(scalar.value) || (0x3400...0x4DBF).contains(scalar.value)
        }
    }
}

private struct ITunesSearchResponse: Decodable {
    let results: [ITunesAppResult]
}

private struct ITunesAppResult: Decodable {
    let trackId: Int
    let trackName: String
    let artworkUrl100: String?
    let artworkUrl512: String?
    let userRatingCount: Int?

    var highResArtworkURL: String? {
        if let u512 = artworkUrl512, !u512.isEmpty {
            return u512.replacingOccurrences(of: "512x512bb", with: "256x256bb")
        }
        if let u100 = artworkUrl100, !u100.isEmpty {
            return u100.replacingOccurrences(of: "100x100bb", with: "256x256bb")
        }
        return nil
    }
}

/// Lightweight in-memory + disk image cache for App Store icons.
@MainActor
final class AppIconImageCache {
    static let shared = AppIconImageCache()

    private let memory = NSCache<NSString, UIImage>()
    private let cacheDir: URL

    private init() {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        cacheDir = base.appendingPathComponent("DingYueAppIcons", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
    }

    func cachedImage(for urlString: String) -> UIImage? {
        let key = NSString(string: urlString)
        if let img = memory.object(forKey: key) {
            return img
        }
        let fileURL = diskURL(for: urlString)
        if let data = try? Data(contentsOf: fileURL), let img = UIImage(data: data) {
            memory.setObject(img, forKey: key)
            return img
        }
        return nil
    }

    func loadImage(for urlString: String) async -> UIImage? {
        if let cached = cachedImage(for: urlString) {
            return cached
        }
        guard let url = URL(string: urlString) else { return nil }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  let image = UIImage(data: data) else {
                return nil
            }
            memory.setObject(image, forKey: NSString(string: urlString))
            try? data.write(to: diskURL(for: urlString), options: .atomic)
            return image
        } catch {
            return nil
        }
    }

    private func diskURL(for urlString: String) -> URL {
        let digest = SHA256.hash(data: Data(urlString.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return cacheDir.appendingPathComponent("\(hex).png")
    }
}
