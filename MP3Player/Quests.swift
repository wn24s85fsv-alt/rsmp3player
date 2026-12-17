import SwiftUI
import UIKit

// v7.5: Daily / weekly / monthly challenges, a daily missions board and the casino VIP card.
// Everything lives in quests.json (its own store, so economy.json is never touched).
// Economy.swift reports what happens through the `Quests.shared.…` hooks.

// MARK: - What can be tracked

enum QuestMetric: String, Codable {
    case rounds          // any game round (skill games + gambling bets)
    case gambleWins      // gambling rounds that made a profit
    case skillCoins      // coins earned from skill games
    case wagered         // coins bet in gambling games
    case minutes         // minutes of music listened
    case distinctGames   // different games played
    case dropLines       // lines cleared in Döner drop
}

struct QuestDef {
    let id: String
    let metric: QuestMetric
    let goal: Double
    let text: String
    let emoji: String
}

enum QuestPeriod: String, CaseIterable {
    case missions, daily, weekly, monthly

    var title: String {
        switch self {
        case .missions: return "Today's missions"
        case .daily: return "Daily challenge"
        case .weekly: return "Weekly challenge"
        case .monthly: return "Monthly challenge"
        }
    }

    var reward: Int {
        switch self {
        case .missions: return 0          // each mission has its own
        case .daily: return 1_500
        case .weekly: return 10_000
        case .monthly: return 50_000
        }
    }

    var xp: Int {
        switch self {
        case .missions: return 25
        case .daily: return 100
        case .weekly: return 400
        case .monthly: return 1_500
        }
    }
}

enum QuestCatalog {
    /// Small daily missions: (quest, coins).
    static let missions: [(QuestDef, Int)] = [
        (QuestDef(id: "m.win2", metric: .gambleWins, goal: 2, text: "Win 2 gambling rounds", emoji: "🎰"), 200),
        (QuestDef(id: "m.play5", metric: .rounds, goal: 5, text: "Play 5 rounds of anything", emoji: "🎮"), 150),
        (QuestDef(id: "m.listen20", metric: .minutes, goal: 20, text: "Listen to music for 20 minutes", emoji: "🎧"), 200),
        (QuestDef(id: "m.skill300", metric: .skillCoins, goal: 300, text: "Earn 300 coins in skill games", emoji: "🕹️"), 250),
        (QuestDef(id: "m.three", metric: .distinctGames, goal: 3, text: "Play 3 different games", emoji: "🎲"), 200),
        (QuestDef(id: "m.bet500", metric: .wagered, goal: 500, text: "Bet 500 coins in total", emoji: "💸"), 200),
        (QuestDef(id: "m.lines5", metric: .dropLines, goal: 5, text: "Clear 5 lines in Döner drop", emoji: "🧱"), 250),
        (QuestDef(id: "m.play12", metric: .rounds, goal: 12, text: "Play 12 rounds of anything", emoji: "🔁"), 300),
        (QuestDef(id: "m.listen45", metric: .minutes, goal: 45, text: "Listen to music for 45 minutes", emoji: "🎵"), 350)
    ]

    static let daily: [QuestDef] = [
        QuestDef(id: "d.lines20", metric: .dropLines, goal: 20, text: "Clear 20 lines in Döner drop", emoji: "🧱"),
        QuestDef(id: "d.win8", metric: .gambleWins, goal: 8, text: "Win 8 gambling rounds", emoji: "🎰"),
        QuestDef(id: "d.skill2k", metric: .skillCoins, goal: 2_000, text: "Earn 2,000 coins in skill games", emoji: "🕹️"),
        QuestDef(id: "d.listen60", metric: .minutes, goal: 60, text: "Listen to music for 1 hour", emoji: "🎧"),
        QuestDef(id: "d.six", metric: .distinctGames, goal: 6, text: "Play 6 different games", emoji: "🎲"),
        QuestDef(id: "d.play25", metric: .rounds, goal: 25, text: "Play 25 rounds of anything", emoji: "🎮")
    ]

    static let weekly: [QuestDef] = [
        QuestDef(id: "w.lines120", metric: .dropLines, goal: 120, text: "Clear 120 lines in Döner drop", emoji: "🧱"),
        QuestDef(id: "w.win50", metric: .gambleWins, goal: 50, text: "Win 50 gambling rounds", emoji: "🎰"),
        QuestDef(id: "w.skill15k", metric: .skillCoins, goal: 15_000, text: "Earn 15,000 coins in skill games", emoji: "🕹️"),
        QuestDef(id: "w.listen6h", metric: .minutes, goal: 360, text: "Listen to music for 6 hours", emoji: "🎧"),
        QuestDef(id: "w.fifteen", metric: .distinctGames, goal: 15, text: "Play 15 different games", emoji: "🎲"),
        QuestDef(id: "w.bet25k", metric: .wagered, goal: 25_000, text: "Bet 25,000 coins in total", emoji: "💸")
    ]

    static let monthly: [QuestDef] = [
        QuestDef(id: "mo.lines500", metric: .dropLines, goal: 500, text: "Clear 500 lines in Döner drop", emoji: "🧱"),
        QuestDef(id: "mo.win200", metric: .gambleWins, goal: 200, text: "Win 200 gambling rounds", emoji: "🎰"),
        QuestDef(id: "mo.skill60k", metric: .skillCoins, goal: 60_000, text: "Earn 60,000 coins in skill games", emoji: "🕹️"),
        QuestDef(id: "mo.listen25h", metric: .minutes, goal: 1_500, text: "Listen to music for 25 hours", emoji: "🎧"),
        QuestDef(id: "mo.twentyfive", metric: .distinctGames, goal: 25, text: "Play 25 different games", emoji: "🎲"),
        QuestDef(id: "mo.play600", metric: .rounds, goal: 600, text: "Play 600 rounds of anything", emoji: "🎮")
    ]
}

// MARK: - VIP tiers

struct VIPTier {
    let name: String
    let emoji: String
    let wagered: Int          // lifetime coins bet to reach it
    let cashback: Double      // share of net gambling losses you get back
    let dailyGift: Int
    let colors: [Color]

    static let all: [VIPTier] = [
        VIPTier(name: "Bronze", emoji: "🥉", wagered: 0, cashback: 0.01, dailyGift: 0,
                colors: [Color(red: 0.55, green: 0.33, blue: 0.18), Color(red: 0.85, green: 0.58, blue: 0.36)]),
        VIPTier(name: "Silver", emoji: "🥈", wagered: 5_000, cashback: 0.03, dailyGift: 100,
                colors: [Color(red: 0.45, green: 0.48, blue: 0.53), Color(red: 0.85, green: 0.87, blue: 0.9)]),
        VIPTier(name: "Gold", emoji: "🥇", wagered: 25_000, cashback: 0.05, dailyGift: 300,
                colors: [Color(red: 0.62, green: 0.45, blue: 0.08), Color(red: 1, green: 0.84, blue: 0.35)]),
        VIPTier(name: "Platinum", emoji: "💠", wagered: 100_000, cashback: 0.07, dailyGift: 750,
                colors: [Color(red: 0.25, green: 0.4, blue: 0.48), Color(red: 0.7, green: 0.9, blue: 0.95)]),
        VIPTier(name: "Diamond", emoji: "💎", wagered: 500_000, cashback: 0.10, dailyGift: 2_000,
                colors: [Color(red: 0.3, green: 0.2, blue: 0.65), Color(red: 0.55, green: 0.85, blue: 1)]),
        VIPTier(name: "Ruby", emoji: "❤️‍🔥", wagered: 2_500_000, cashback: 0.12, dailyGift: 25_000,
                colors: [Color(red: 0.5, green: 0.05, blue: 0.12), Color(red: 1, green: 0.3, blue: 0.4)]),
        VIPTier(name: "Emerald", emoji: "🟢", wagered: 10_000_000, cashback: 0.15, dailyGift: 100_000,
                colors: [Color(red: 0.04, green: 0.35, blue: 0.2), Color(red: 0.35, green: 0.95, blue: 0.6)]),
        VIPTier(name: "Black card", emoji: "🖤", wagered: 50_000_000, cashback: 0.18, dailyGift: 500_000,
                colors: [Color(red: 0.05, green: 0.05, blue: 0.07), Color(red: 0.35, green: 0.35, blue: 0.4)]),
        VIPTier(name: "Royal döner", emoji: "👑", wagered: 250_000_000, cashback: 0.22, dailyGift: 2_500_000,
                colors: [Color(red: 0.45, green: 0.1, blue: 0.5), Color(red: 1, green: 0.8, blue: 0.3)]),
        VIPTier(name: "♿ Legend", emoji: "♿", wagered: 1_000_000_000, cashback: 0.25, dailyGift: 10_000_000,
                colors: [Color(red: 0.75, green: 0.55, blue: 0.05), Color(red: 1, green: 0.95, blue: 0.6)])
    ]
}

// MARK: - Store

@MainActor
final class Quests: ObservableObject {
    static let shared = Quests()

    struct Period: Codable {
        var key = ""
        var progress: [String: Double] = [:]      // QuestMetric.rawValue → amount
        var games: [String] = []                  // different games played
        var claimed: [String] = []                // quest ids already paid
    }

    struct Saved: Codable {
        var day = Period()
        var week = Period()
        var month = Period()
        var vipWagered = 0
        var vipLossPool = 0                       // net gambling loss since the last cashback
        var vipGiftDay: String?
    }

    @Published private(set) var s: Saved

    private static let url: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("quests.json")
    }()

    init() {
        if let data = try? Data(contentsOf: Self.url), let saved = try? JSONDecoder().decode(Saved.self, from: data) {
            s = saved
        } else {
            s = Saved()
        }
        roll()
    }

    private func save() {
        CloudSync.shared.touch("quests")
        if let data = try? JSONEncoder().encode(s) { try? data.write(to: Self.url, options: .atomic) }
    }

    // MARK: Period keys

    private static var cal: Calendar {
        var c = Calendar(identifier: .iso8601)
        c.timeZone = .current
        return c
    }

    static func dayKey(_ d: Date = Date()) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func weekKey(_ d: Date = Date()) -> String {
        let c = cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: d)
        return String(format: "%04d-W%02d", c.yearForWeekOfYear ?? 0, c.weekOfYear ?? 0)
    }

    static func monthKey(_ d: Date = Date()) -> String {
        let c = cal.dateComponents([.year, .month], from: d)
        return String(format: "%04d-%02d", c.year ?? 0, c.month ?? 0)
    }

    /// When the current period of this kind ends.
    static func ends(_ period: QuestPeriod) -> Date {
        let now = Date()
        switch period {
        case .missions, .daily:
            return cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) ?? now
        case .weekly:
            let start = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? now
            return cal.date(byAdding: .day, value: 7, to: start) ?? now
        case .monthly:
            let start = cal.dateInterval(of: .month, for: now)?.start ?? now
            return cal.date(byAdding: .month, value: 1, to: start) ?? now
        }
    }

    /// Starts fresh periods when a day, week or month has passed.
    private func roll() {
        let d = Self.dayKey(), w = Self.weekKey(), m = Self.monthKey()
        var changed = false
        if s.day.key != d { s.day = Period(key: d); changed = true }
        if s.week.key != w { s.week = Period(key: w); changed = true }
        if s.month.key != m { s.month = Period(key: m); changed = true }
        if changed { save() }
    }

    // MARK: Which quests are live

    private static func pick<T>(_ list: [T], key: String, count: Int) -> [T] {
        var rng = SeededRandom(seed: "quests." + key)
        return Array(list.shuffled(using: &rng).prefix(count))
    }

    var missions: [(QuestDef, Int)] { Self.pick(QuestCatalog.missions, key: "m." + s.day.key, count: 3) }
    var daily: QuestDef { Self.pick(QuestCatalog.daily, key: "d." + s.day.key, count: 1)[0] }
    var weekly: QuestDef { Self.pick(QuestCatalog.weekly, key: s.week.key, count: 1)[0] }
    var monthly: QuestDef { Self.pick(QuestCatalog.monthly, key: s.month.key, count: 1)[0] }

    private func period(_ p: QuestPeriod) -> Period {
        switch p {
        case .missions, .daily: return s.day
        case .weekly: return s.week
        case .monthly: return s.month
        }
    }

    func progress(_ q: QuestDef, _ p: QuestPeriod) -> Double {
        let per = period(p)
        if q.metric == .distinctGames { return Double(per.games.count) }
        return per.progress[q.metric.rawValue] ?? 0
    }

    /// Today's total for a metric (used by Bet on yourself).
    func today(_ metric: QuestMetric) -> Double {
        guard s.day.key == Self.dayKey() else { return 0 }
        if metric == .distinctGames { return Double(s.day.games.count) }
        return s.day.progress[metric.rawValue] ?? 0
    }

    func done(_ q: QuestDef, _ p: QuestPeriod) -> Bool { progress(q, p) >= q.goal }
    func claimed(_ q: QuestDef, _ p: QuestPeriod) -> Bool { period(p).claimed.contains(q.id) }

    /// Something finished and waiting to be claimed (badge on the hub tile).
    var anyClaimable: Bool {
        let all: [(QuestDef, QuestPeriod)] = missions.map { ($0.0, .missions) } + [(daily, .daily), (weekly, .weekly), (monthly, .monthly)]
        return all.contains { done($0.0, $0.1) && !claimed($0.0, $0.1) } || vipClaimable
    }

    // MARK: Claiming

    func claim(_ q: QuestDef, _ p: QuestPeriod, coins: Int) {
        roll()
        guard done(q, p), !claimed(q, p) else { return }
        switch p {
        case .missions, .daily: s.day.claimed.append(q.id)
        case .weekly: s.week.claimed.append(q.id)
        case .monthly: s.month.claimed.append(q.id)
        }
        save()
        Economy.shared.earn(coins, .bonus, "\(p.title): \(q.text)")
        Economy.shared.addXP(p.xp, "Challenges")
        Economy.shared.count("questsDone")
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    // MARK: Tracking (called from Economy)

    private func add(_ metric: QuestMetric, _ amount: Double) {
        guard amount > 0 else { return }
        roll()
        s.day.progress[metric.rawValue, default: 0] += amount
        s.week.progress[metric.rawValue, default: 0] += amount
        s.month.progress[metric.rawValue, default: 0] += amount
        save()
        SelfBetStore.shared.check()
    }

    private func playedGame(_ name: String) {
        roll()
        let game = name.replacingOccurrences(of: " JACKPOT", with: "")
        for kp in [\Saved.day, \Saved.week, \Saved.month] where !s[keyPath: kp].games.contains(game) {
            s[keyPath: kp].games.append(game)
        }
        add(.rounds, 1)
    }

    /// A skill game round ended.
    func round(_ game: String) { playedGame(game) }

    /// A gambling stake was taken.
    func betPlaced(_ amount: Int, game: String) {
        s.vipWagered += amount
        s.vipLossPool += amount
        add(.wagered, Double(amount))
        playedGame(game)
    }

    /// A gambling round paid out (total includes the stake).
    func paidOut(_ total: Int, bet: Int) {
        s.vipLossPool -= total
        if total > bet { add(.gambleWins, 1) } else { save() }
    }

    func skillCoins(_ amount: Int) { add(.skillCoins, Double(amount)) }
    func listenedMinutes(_ minutes: Int) { add(.minutes, Double(minutes)) }

    func counter(_ key: String, _ amount: Double) {
        if key == "dropLines" { add(.dropLines, amount) }
    }

    // MARK: VIP

    var tierIndex: Int { VIPTier.all.lastIndex { s.vipWagered >= $0.wagered } ?? 0 }
    var tier: VIPTier { VIPTier.all[tierIndex] }
    var nextTier: VIPTier? { tierIndex + 1 < VIPTier.all.count ? VIPTier.all[tierIndex + 1] : nil }
    var wagered: Int { s.vipWagered }
    var cashbackReady: Int { Int(Double(max(0, s.vipLossPool)) * tier.cashback) }
    var giftReady: Bool { tier.dailyGift > 0 && s.vipGiftDay != Self.dayKey() }
    var vipClaimable: Bool { cashbackReady >= 10 || giftReady }

    func claimCashback() {
        let n = cashbackReady
        guard n > 0 else { return }
        s.vipLossPool = 0
        save()
        Economy.shared.earn(n, .bonus, "VIP cashback (\(tier.name))")
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    func claimGift() {
        guard giftReady else { return }
        s.vipGiftDay = Self.dayKey()
        save()
        Economy.shared.earn(tier.dailyGift, .bonus, "VIP daily gift (\(tier.name))")
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

// MARK: - Missions & challenges screen

struct QuestsView: View {
    let onBack: () -> Void
    @ObservedObject private var quests = Quests.shared
    @ObservedObject private var eco = Economy.shared

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        BackArrow(action: onBack)
                        Spacer()
                        CoinAmount(amount: eco.balance).padding(.horizontal, 12).frame(height: 40).themedSurface(cornerRadius: 20)
                    }
                    Text("missions").font(.system(size: 34, weight: .light, design: .serif)).italic()

                    section(.missions) {
                        ForEach(quests.missions, id: \.0.id) { pair in
                            QuestRow(quest: pair.0, period: .missions, coins: pair.1)
                        }
                    }
                    section(.daily) { QuestRow(quest: quests.daily, period: .daily, coins: QuestPeriod.daily.reward, big: true) }
                    section(.weekly) { QuestRow(quest: quests.weekly, period: .weekly, coins: QuestPeriod.weekly.reward, big: true) }
                    section(.monthly) { QuestRow(quest: quests.monthly, period: .monthly, coins: QuestPeriod.monthly.reward, big: true) }

                    Text("missions and challenges change by themselves. finish one, then tap claim.")
                        .font(.system(size: 14, weight: .light, design: .serif)).italic()
                        .foregroundStyle(.secondary)
                        .padding(.bottom, 30)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
        }
    }

    private func section<C: View>(_ p: QuestPeriod, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(p.title.lowercased()).font(.system(size: 17, weight: .light, design: .serif)).italic()
                Spacer()
                TimelineView(.periodic(from: .now, by: 60)) { _ in
                    Text("new in " + Self.left(until: Quests.ends(p)))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            content()
        }
    }

    static func left(until end: Date) -> String {
        let secs = max(0, Int(end.timeIntervalSinceNow))
        let d = secs / 86_400, h = secs % 86_400 / 3600, m = secs % 3600 / 60
        if d > 0 { return "\(d)d \(h)h" }
        if h > 0 { return "\(h)h \(m)m" }
        return "\(m)m"
    }
}

private struct QuestRow: View {
    let quest: QuestDef
    let period: QuestPeriod
    let coins: Int
    var big = false
    @ObservedObject private var quests = Quests.shared

    var body: some View {
        let have = quests.progress(quest, period)
        let done = have >= quest.goal
        let claimed = quests.claimed(quest, period)
        HStack(spacing: 12) {
            Text(quest.emoji).font(.system(size: big ? 34 : 26))
            VStack(alignment: .leading, spacing: 6) {
                Text(quest.text).font(big ? .headline : .subheadline.weight(.semibold))
                ProgressView(value: min(have, quest.goal), total: quest.goal)
                    .tint(done ? .green : .yellow)
                HStack(spacing: 6) {
                    Text("\(Self.short(min(have, quest.goal))) / \(Self.short(quest.goal))")
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    Spacer()
                    CoinAmount(amount: coins, size: 12)
                    Text("· \(period.xp) XP").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
            }
            if claimed {
                Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(.green)
            } else if done {
                Button { quests.claim(quest, period, coins: coins) } label: {
                    Text("Claim").font(.subheadline.weight(.heavy))
                        .padding(.horizontal, 14).frame(height: 36)
                        .background { LiquidGlassBackground(cornerRadius: 18, tint: .yellow, strong: true) }
                }
                .buttonStyle(PlopButtonStyle())
            }
        }
        .padding(big ? 16 : 12)
        .themedSurface(cornerRadius: big ? 22 : 18)
        .opacity(claimed ? 0.6 : 1)
    }

    static func short(_ v: Double) -> String {
        let n = Int(v)
        return n >= 10_000 ? "\(n / 1000)k" : n.formatted()
    }
}

// MARK: - VIP screen

struct VIPView: View {
    let onBack: () -> Void
    @ObservedObject private var quests = Quests.shared
    @ObservedObject private var eco = Economy.shared

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        BackArrow(action: onBack)
                        Spacer()
                        CoinAmount(amount: eco.balance).padding(.horizontal, 12).frame(height: 40).themedSurface(cornerRadius: 20)
                    }
                    Text("casino vip").font(.system(size: 34, weight: .light, design: .serif)).italic()

                    card
                    perks
                    tiers

                    Text("every coin you bet counts toward your tier. tiers never go down.")
                        .font(.system(size: 14, weight: .light, design: .serif)).italic()
                        .foregroundStyle(.secondary)
                        .padding(.bottom, 30)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
        }
    }

    private var card: some View {
        let t = quests.tier
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("♿ CASINO").font(.system(size: 15, weight: .heavy, design: .rounded)).tracking(3)
                Spacer()
                Text(t.emoji).font(.system(size: 30))
            }
            Spacer(minLength: 0)
            Text(t.name.uppercased()).font(.system(size: 30, weight: .black, design: .serif)).tracking(4)
            if let next = quests.nextTier {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: Double(quests.wagered - t.wagered), total: Double(next.wagered - t.wagered))
                        .tint(.white)
                    Text("\((next.wagered - quests.wagered).formatted()) more to bet for \(next.name)")
                        .font(.caption.weight(.semibold))
                }
            } else {
                Text("top tier. habibi, you own this casino.").font(.caption.weight(.semibold))
            }
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.35), radius: 2)
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 200, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(LinearGradient(colors: t.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.white.opacity(0.35), lineWidth: 1)
        )
    }

    private var perks: some View {
        let t = quests.tier
        return VStack(spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Cashback · \(Int(t.cashback * 100)) %").font(.headline)
                    Text("back on your net gambling losses").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                claimButton(amount: quests.cashbackReady, enabled: quests.cashbackReady > 0) { quests.claimCashback() }
            }
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Daily gift").font(.headline)
                    Text(t.dailyGift > 0 ? "once a day" : "unlocks at Silver").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                claimButton(amount: t.dailyGift, enabled: quests.giftReady) { quests.claimGift() }
            }
        }
        .padding(16)
        .themedSurface(cornerRadius: 22)
    }

    private func claimButton(amount: Int, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                CoinAmount(amount: amount, size: 14)
                if enabled { Text("Claim").font(.subheadline.weight(.heavy)) }
            }
            .padding(.horizontal, 12).frame(height: 38)
            .background { LiquidGlassBackground(cornerRadius: 19, tint: enabled ? .yellow : nil, strong: enabled) }
        }
        .buttonStyle(PlopButtonStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
    }

    private var tiers: some View {
        VStack(spacing: 0) {
            ForEach(Array(VIPTier.all.enumerated()), id: \.offset) { i, t in
                HStack(spacing: 10) {
                    Text(t.emoji).font(.system(size: 22))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(t.name).font(.subheadline.weight(.bold))
                        Text(t.wagered == 0 ? "start" : "bet \(t.wagered.formatted())").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("\(Int(t.cashback * 100)) % cashback").font(.caption.weight(.semibold))
                        Text(t.dailyGift > 0 ? "gift \(t.dailyGift.formatted())/day" : "no gift").font(.caption).foregroundStyle(.secondary)
                    }
                    if i == quests.tierIndex {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                }
                .padding(.vertical, 10)
                .opacity(i <= quests.tierIndex ? 1 : 0.55)
                if i < VIPTier.all.count - 1 { Divider() }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .themedSurface(cornerRadius: 22)
    }
}

// MARK: - Cloud sync (CloudSync.swift)

extension Quests {
    func syncData() -> Data? { try? JSONEncoder().encode(s) }

    /// Takes over the save from another device. Returns it re-encoded, or nil if it doesn't decode.
    func applySynced(_ data: Data) -> Data? {
        guard let new = try? JSONDecoder().decode(Saved.self, from: data) else { return nil }
        s = new
        save()
        return try? JSONEncoder().encode(new)
    }
}
