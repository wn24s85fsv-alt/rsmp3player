import SwiftUI

// MARK: - Catalogue

struct PropertyType: Identifiable {
    let id: String
    let name: String
    let emoji: String
    let basePrice: Int
    let rent: Double          // per hour at level 1
    let minLevel: Int
    let blurb: String

    /// What it costs now (+15 % since v7.7).
    var price: Int { Prices.up(basePrice) }

    init(id: String, name: String, emoji: String, price: Int, rent: Double, minLevel: Int, blurb: String) {
        self.id = id; self.name = name; self.emoji = emoji; self.basePrice = price
        self.rent = rent; self.minLevel = minLevel; self.blurb = blurb
    }

    static let all: [PropertyType] = [
        .init(id: "stand", name: "Döner stand", emoji: "🛖", price: 2_000, rent: 700, minLevel: 1, blurb: "A tiny stand on the corner. Everyone starts somewhere."),
        .init(id: "truck", name: "Kebab truck", emoji: "🚚", price: 5_000, rent: 1_800, minLevel: 3, blurb: "Parks outside clubs at 3 am. Prints money."),
        .init(id: "imbiss", name: "Imbiss", emoji: "🏪", price: 12_000, rent: 4_500, minLevel: 5, blurb: "A real shop with a real neon sign."),
        .init(id: "flats", name: "Apartment block", emoji: "🏢", price: 35_000, rent: 13_500, minLevel: 8, blurb: "40 tenants. 40 complaints about the smell."),
        .init(id: "hotel", name: "Hotel Habibi Inn", emoji: "🏨", price: 90_000, rent: 36_000, minLevel: 12, blurb: "Free döner for breakfast."),
        .init(id: "villa", name: "Villa", emoji: "🏰", price: 250_000, rent: 100_000, minLevel: 16, blurb: "Rented out for music videos."),
        .init(id: "factory", name: "Döner factory", emoji: "🏭", price: 600_000, rent: 250_000, minLevel: 22, blurb: "Feeds the whole country."),
        .init(id: "island", name: "Private island", emoji: "🏝️", price: 2_000_000, rent: 850_000, minLevel: 30, blurb: "Shaped like a döner. Obviously."),
        .init(id: "arena", name: "Döner Arena", emoji: "🏟️", price: 6_000_000, rent: 2_400_000, minLevel: 30, blurb: "60,000 seats. Halftime show is a man carving meat."),
        .init(id: "tower", name: "Kebab Tower", emoji: "🏙️", price: 18_000_000, rent: 7_000_000, minLevel: 32, blurb: "The tallest skewer in the world. Rotates once a day."),
        .init(id: "airline", name: "Döner Air", emoji: "🛫", price: 50_000_000, rent: 19_000_000, minLevel: 34, blurb: "Every seat is priority. Every meal is döner."),
        .init(id: "cruise", name: "Cruise ship", emoji: "🛳️", price: 150_000_000, rent: 55_000_000, minLevel: 36, blurb: "All you can eat. The buffet is one giant spit."),
        .init(id: "moon", name: "Moon base", emoji: "🌕", price: 500_000_000, rent: 175_000_000, minLevel: 38, blurb: "Low gravity. The onions float."),
        .init(id: "planet", name: "Planet Döner", emoji: "🪐", price: 2_000_000_000, rent: 650_000_000, minLevel: 40, blurb: "A whole planet. The rings are made of onion."),
        .init(id: "sun", name: "Döner Sun", emoji: "☀️", price: 8_000_000_000, rent: 2_600_000_000, minLevel: 40, blurb: "The hottest grill in the solar system. Never goes cold."),
        .init(id: "galaxy", name: "Döner Galaxy", emoji: "🌌", price: 30_000_000_000, rent: 9_500_000_000, minLevel: 42, blurb: "Billions of stars, every one of them a spit."),
        .init(id: "blackhole", name: "Black hole", emoji: "🕳️", price: 120_000_000_000, rent: 37_000_000_000, minLevel: 44, blurb: "Swallows döner forever. Still hungry."),
        .init(id: "timemachine", name: "Döner time machine", emoji: "⏳", price: 500_000_000_000, rent: 150_000_000_000, minLevel: 46, blurb: "Sells tomorrow's döner today."),
        .init(id: "multiverse", name: "Döner multiverse", emoji: "♾️", price: 2_000_000_000_000, rent: 600_000_000_000, minLevel: 48, blurb: "In every universe, you own the stand on the corner."),
        .init(id: "spit", name: "The first spit", emoji: "🔥", price: 10_000_000_000_000, rent: 3_000_000_000_000, minLevel: 50, blurb: "Where every döner ever began. Now it's yours.")
    ]

    static func find(_ id: String) -> PropertyType? { all.first { $0.id == id } }
}

struct CryptoInfo: Identifiable {
    let id: String
    let name: String
    let emoji: String
    let base: Double
    let volatility: Double
    let rugChance: Double     // per 10-second step

    static let all: [CryptoInfo] = [
        .init(id: "WHC", name: "♿COIN", emoji: "♿", base: 40, volatility: 0.012, rugChance: 0.000_02),
        .init(id: "DDOGE", name: "DönerDoge", emoji: "🐕", base: 2.5, volatility: 0.02, rugChance: 0.000_08),
        .init(id: "ZINU", name: "Zwiebel Inu", emoji: "🧅", base: 0.08, volatility: 0.032, rugChance: 0.000_3)
    ]

    static func find(_ id: String) -> CryptoInfo? { all.first { $0.id == id } }
}

struct Rival: Identifiable {
    let id: String
    let name: String
    let emoji: String
    let factor: ClosedRange<Double>

    static let zoran = Rival(id: "zoran", name: "Zwiebel Zoran", emoji: "😈", factor: 0.9...1.35)
    static let others: [Rival] = [
        .init(id: "gabi", name: "Garlic Gabi", emoji: "🧄", factor: 0.4...1.6),
        .init(id: "ali", name: "Ayran Ali", emoji: "🥛", factor: 0.2...0.9),
        .init(id: "selin", name: "Sauce Selin", emoji: "🧴", factor: 0.6...2.2),
        .init(id: "kevin", name: "Kebab Kevin", emoji: "🍖", factor: 0.1...0.6)
    ]
}

struct HeistTarget: Identifiable {
    let id: String
    let name: String
    let emoji: String
    let minLevel: Int
    let codeLength: Int
    let lasers: Int
    let loot: ClosedRange<Int>   // per bag
    let fine: Int
    let cooldownHours: Double

    static let all: [HeistTarget] = [
        .init(id: "bank", name: "Döner Bank", emoji: "🏦", minLevel: 5, codeLength: 4, lasers: 2, loot: 150...350, fine: 800, cooldownHours: 8),
        .init(id: "villa", name: "Zoran's Villa", emoji: "🏰", minLevel: 12, codeLength: 6, lasers: 3, loot: 450...900, fine: 3_000, cooldownHours: 16),
        .init(id: "reserve", name: "Federal Ayran Reserve", emoji: "🏛️", minLevel: 20, codeLength: 8, lasers: 4, loot: 1_500...3_200, fine: 12_000, cooldownHours: 24)
    ]
}

// MARK: - Saved state

struct OwnedProperty: Codable { var level = 1; var invested: Int; var lastCollect: Date }

struct CryptoState: Codable {
    var price: Double
    var history: [Double] = []         // one point a minute, last 24 h
    var holdings: Double = 0
    var avgCost: Double = 0
    var trend = 0.0
    var trendSteps = 0
    var deadUntil: Date?
}

struct NewsItem: Codable, Identifiable {
    var id = UUID()
    var date: Date
    var emoji: String
    var text: String
}

struct EmpireState: Codable {
    var properties: [String: OwnedProperty] = [:]
    var crypto: [String: CryptoState] = [:]
    var lastCryptoStep = Date()
    var stepsSinceSample = 0
    var news: [NewsItem] = []
    var zoran: Double = 6_000
    var npcs: [String: Double] = [:]
    var youHistory: [Int] = []
    var zoranHistory: [Int] = []
    var lastRivalDay: String?
    var duelWeek: String?
    var duelStartIncome = 0
    var duelTarget = 0
    var duelsWon = 0
    var lastEvent = Date().addingTimeInterval(-3600)
    var karma = 0
    var heistReady: [String: Date] = [:]
    var heistsDone = 0
    var heistsFailed = 0
    var biggestHeist = 0
    var boomDay: String?
}

// MARK: - Store

@MainActor
final class EmpireStore: ObservableObject {
    static let shared = EmpireStore()
    @Published private(set) var e: EmpireState
    @Published var event: RandomEvent?

    private static let url: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("empire.json")
    }()

    private var eco: Economy { Economy.shared }

    init() {
        if let data = try? Data(contentsOf: Self.url), let saved = try? JSONDecoder().decode(EmpireState.self, from: data) {
            e = saved
        } else {
            e = EmpireState()
        }
        for c in CryptoInfo.all where e.crypto[c.id] == nil {
            e.crypto[c.id] = CryptoState(price: c.base, history: [c.base])
        }
    }

    func update() {
        payHourlyRent()
        stepCrypto()
        updateRivals()
        save()
    }

    func news(_ emoji: String, _ text: String, at date: Date = Date()) {
        e.news.insert(NewsItem(date: date, emoji: emoji, text: text), at: 0)
        if e.news.count > 80 { e.news.removeLast(e.news.count - 80) }
    }

    // MARK: Net worth

    var propertyValue: Double {
        e.properties.reduce(0) { sum, kv in sum + sellValue(kv.key) }
    }

    var cryptoValue: Double {
        e.crypto.reduce(0) { $0 + $1.value.holdings * $1.value.price }
    }

    var netWorth: Int {
        let fin = FinanceStore.shared
        let w = Double(eco.balance) + fin.portfolioValue + fin.f.savings
            + Double(fin.f.deposits.reduce(0) { $0 + $1.amount }) - fin.f.loan
            + propertyValue + cryptoValue
        return Int(w)
    }

    // MARK: Real estate

    func rentPerHour(_ id: String) -> Double {
        guard let t = PropertyType.find(id), let p = e.properties[id] else { return 0 }
        return t.rent * (1 + 0.6 * Double(p.level - 1))
    }

    var totalRentPerHour: Double { e.properties.keys.reduce(0) { $0 + rentPerHour($1) } }

    /// Rent piles up for at most 72 hours.
    static let maxRentHours = 72.0

    func pendingRent(_ id: String, now: Date = Date()) -> Double {
        guard let p = e.properties[id] else { return 0 }
        let hours = min(Self.maxRentHours, max(0, now.timeIntervalSince(p.lastCollect) / 3600))
        return rentPerHour(id) * hours
    }

    var totalPendingRent: Double { e.properties.keys.reduce(0) { $0 + pendingRent($1) } }

    /// Pays every full hour of rent straight into the wallet (the part of an hour that's not done yet keeps waiting).
    func payHourlyRent() {
        let now = Date()
        var total = 0
        for id in e.properties.keys {
            guard var p = e.properties[id], let t = PropertyType.find(id) else { continue }
            let elapsed = now.timeIntervalSince(p.lastCollect) / 3600
            guard elapsed >= 1 else { continue }
            let hours = Double(Int(min(Self.maxRentHours, elapsed)))
            let amount = Int(rentPerHour(id) * hours)
            p.lastCollect = elapsed > Self.maxRentHours ? now : p.lastCollect.addingTimeInterval(hours * 3600)
            e.properties[id] = p
            if amount > 0 {
                eco.earn(amount, .realEstate, "Rent: \(t.name) (\(Int(hours)) h)")
                total += amount
            }
        }
        if total > 0 {
            eco.addXP(max(2, total / 3000), "Empire")
            eco.show("🏠 Rent paid: +\(total.formatted()) ♿")
            save()
        }
    }

    /// The property market moves every day; booms add 15 %.
    func marketFactor(_ id: String, date: Date = Date()) -> Double {
        let day = Double(Int(date.timeIntervalSince1970 / 86400))
        let seed = Double(id.unicodeScalars.reduce(0) { $0 + Int($1.value) })
        var f = 1 + 0.18 * sin(day * 0.9 + seed) + 0.07 * sin(day * 2.3 + seed * 0.5)
        if e.boomDay == StatsStore.dayKey(date) { f += 0.15 }
        return f
    }

    func sellValue(_ id: String) -> Double {
        guard let p = e.properties[id] else { return 0 }
        return Double(p.invested) * marketFactor(id) * 0.85
    }

    func upgradeCost(_ id: String) -> Int? {
        guard let t = PropertyType.find(id), let p = e.properties[id], p.level < 5 else { return nil }
        return Int(Double(t.price) * 0.5 * Double(p.level))
    }

    func buyProperty(_ t: PropertyType) {
        guard e.properties[t.id] == nil else { return }
        guard eco.level >= t.minLevel else { eco.show("Unlocks at level \(t.minLevel)"); return }
        guard eco.spend(t.price, .realEstate, "Bought \(t.name)") else { return }
        e.properties[t.id] = OwnedProperty(invested: t.price, lastCollect: Date())
        eco.addXP(20 + t.price / 2000, "Empire")
        eco.count("propertiesBought")
        news(t.emoji, "You bought a \(t.name).")
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        save()
    }

    func upgrade(_ id: String) {
        guard let cost = upgradeCost(id), var p = e.properties[id], let t = PropertyType.find(id) else { return }
        collect(id)
        guard eco.spend(cost, .realEstate, "Upgraded \(t.name)") else { return }
        p = e.properties[id] ?? p
        p.level += 1
        p.invested += cost
        e.properties[id] = p
        eco.addXP(10 + cost / 2000, "Empire")
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        save()
    }

    func sellProperty(_ id: String) {
        guard let t = PropertyType.find(id), e.properties[id] != nil else { return }
        collect(id)
        let value = Int(sellValue(id))
        e.properties[id] = nil
        eco.earn(value, .realEstate, "Sold \(t.name)")
        news(t.emoji, "You sold your \(t.name) for \(value.formatted()).")
        save()
    }

    func collect(_ id: String) {
        guard var p = e.properties[id] else { return }
        let amount = Int(pendingRent(id))
        let now = Date()
        if p.lastCollect < now { p.lastCollect = now }
        e.properties[id] = p
        if amount > 0 {
            eco.earn(amount, .realEstate, "Rent: \(PropertyType.find(id)?.name ?? id)")
        }
    }

    func collectAll() {
        let total = Int(totalPendingRent)
        for id in e.properties.keys { collect(id) }
        if total > 0 {
            eco.addXP(max(2, total / 300), "Empire")
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        save()
    }

    /// Stops rent for a while (repairs, outages).
    func pauseRent(_ id: String, hours: Double) {
        collect(id)
        guard var p = e.properties[id] else { return }
        p.lastCollect = max(p.lastCollect, Date()).addingTimeInterval(hours * 3600)
        e.properties[id] = p
    }

    // MARK: Crypto

    private static func gaussian() -> Double {
        let u1 = max(1e-9, Double.random(in: 0..<1)), u2 = Double.random(in: 0..<1)
        return sqrt(-2 * log(u1)) * cos(2 * .pi * u2)
    }

    private func stepCrypto() {
        let now = Date()
        let total = Int(now.timeIntervalSince(e.lastCryptoStep) / 10)
        guard total > 0 else { return }
        let steps = min(total, 8640)
        let startDate = now.addingTimeInterval(-Double(steps) * 10)
        e.lastCryptoStep = e.lastCryptoStep.addingTimeInterval(Double(total) * 10)
        for k in 0..<steps {
            let date = startDate.addingTimeInterval(Double(k) * 10)
            for c in CryptoInfo.all { step(c, at: date) }
            e.stepsSinceSample += 1
            if e.stepsSinceSample >= 6 {
                e.stepsSinceSample = 0
                for c in CryptoInfo.all {
                    guard var s = e.crypto[c.id] else { continue }
                    s.history.append(s.price)
                    if s.history.count > 1440 { s.history.removeFirst(s.history.count - 1440) }
                    e.crypto[c.id] = s
                }
            }
        }
    }

    private func step(_ c: CryptoInfo, at date: Date) {
        guard var s = e.crypto[c.id] else { return }
        if let dead = s.deadUntil {
            if date < dead { e.crypto[c.id] = s; return }
            s.deadUntil = nil
            s.price = c.base
            news(c.emoji, "\(c.name) relaunched. \"This time it's different.\"", at: date)
        }
        var r = Self.gaussian() * c.volatility
        r += 0.003 * (log(c.base) - log(s.price))       // pulled back towards its usual price
        if s.trendSteps > 0 { r += s.trend; s.trendSteps -= 1 }

        let roll = Double.random(in: 0..<1)
        if roll < c.rugChance {
            s.price = 0.0001
            s.holdings = 0
            s.avgCost = 0
            s.trendSteps = 0
            s.deadUntil = date.addingTimeInterval(3600)
            news("🧶", "RUG PULL! The \(c.name) devs ran away with everything. Holders lost it all.", at: date)
            e.crypto[c.id] = s
            return
        } else if roll < c.rugChance + 0.0007 {
            s.trend = Double.random(in: 0.015...0.04); s.trendSteps = Int.random(in: 8...18)
            news("🚀", "\(c.name) is pumping! Everyone is buying.", at: date)
        } else if roll < c.rugChance + 0.0014 {
            s.trend = -Double.random(in: 0.02...0.05); s.trendSteps = Int.random(in: 6...14)
            news("📉", "\(c.name) is crashing. Panic selling everywhere.", at: date)
        } else if roll < c.rugChance + 0.0017 {
            r += log(Double.random(in: 1.4...2.0))
            news("🐦", "A famous billionaire tweeted \"\(c.name) 🚀\". Price jumps.", at: date)
        } else if roll < c.rugChance + 0.002 {
            r += log(Double.random(in: 0.55...0.8))
            news("🕵️", "An exchange holding \(c.name) got hacked.", at: date)
        } else if roll < c.rugChance + 0.0023 {
            r += log(Double.random(in: 1.15...1.35))
            news("🐋", "A whale just bought a huge amount of \(c.name).", at: date)
        }
        s.price = max(c.base * 0.001, s.price * exp(r))
        e.crypto[c.id] = s
    }

    /// Kick off a pump (used by random events).
    func pump(_ id: String) {
        guard var s = e.crypto[id] else { return }
        s.trend = 0.03; s.trendSteps = 15
        e.crypto[id] = s
    }

    func buyCrypto(_ c: CryptoInfo, coins: Int) {
        guard var s = e.crypto[c.id], s.deadUntil == nil, coins > 0 else { return }
        guard eco.spend(coins, .crypto, "Bought \(c.name)") else { return }
        let units = Double(coins) * 0.98 / s.price
        s.avgCost = (s.avgCost * s.holdings + Double(coins)) / (s.holdings + units)
        s.holdings += units
        e.crypto[c.id] = s
        eco.addXP(2, "Empire")
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        save()
    }

    func sellCrypto(_ c: CryptoInfo, fraction: Double) {
        guard var s = e.crypto[c.id], s.holdings > 0, s.deadUntil == nil else { return }
        let units = s.holdings * min(1, fraction)
        let value = Int(units * s.price * 0.98)
        let profit = Double(value) - units * s.avgCost
        s.holdings -= units
        if s.holdings < 1e-9 { s.holdings = 0; s.avgCost = 0 }
        e.crypto[c.id] = s
        if value > 0 { eco.earn(value, .crypto, "Sold \(c.name)") }
        if profit > 0 {
            eco.setMax("cryptoBest", profit)
            eco.addXP(3 + min(60, Int(profit) / 250), "Empire")
        }
        UINotificationFeedbackGenerator().notificationOccurred(profit >= 0 ? .success : .warning)
        save()
    }

    // MARK: Rivals

    static func weekKey(_ date: Date = Date()) -> String {
        let c = Calendar(identifier: .iso8601).dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return "\(c.yearForWeekOfYear ?? 0)-W\(c.weekOfYear ?? 0)"
    }

    private func incomeTotal() -> Int {
        eco.history.filter { $0.amount > 0 }.reduce(0) { $0 + $1.amount }
    }

    private func updateRivals() {
        let today = StatsStore.dayKey(Date())
        let you = Double(netWorth)
        if e.lastRivalDay != today {
            do {
                let f = Double.random(in: Rival.zoran.factor)
                e.zoran = max(e.zoran * Double.random(in: 1.01...1.06) + 400, 0.55 * e.zoran + 0.45 * you * f)
                for r in Rival.others {
                    let base = e.npcs[r.id] ?? 3_000
                    e.npcs[r.id] = max(base * Double.random(in: 1.0...1.05) + 150, 0.5 * base + 0.5 * you * Double.random(in: r.factor))
                }
            }
            e.youHistory.append(Int(you))
            e.zoranHistory.append(Int(e.zoran))
            if e.youHistory.count > 14 { e.youHistory.removeFirst() }
            if e.zoranHistory.count > 14 { e.zoranHistory.removeFirst() }
            e.lastRivalDay = today
        }
        // weekly duel: earn more than Zoran this week
        let week = Self.weekKey()
        if e.duelWeek != week {
            if e.duelWeek != nil {
                let earned = incomeTotal() - e.duelStartIncome
                if earned > e.duelTarget {
                    e.duelsWon += 1
                    eco.count("duelsWon")
                    eco.earn(3_000 + eco.level * 100, .bonus, "Beat Zoran in the weekly duel")
                    eco.addXP(150, "Empire")
                    news("🥊", "You beat Zwiebel Zoran in last week's duel!")
                } else {
                    news("😈", "Zoran won last week's duel. \"Better luck next time, loser.\"")
                }
            }
            e.duelWeek = week
            e.duelStartIncome = incomeTotal()
            let lastWeek = eco.income(since: Date().addingTimeInterval(-7 * 86400))
            e.duelTarget = max(2_000, Int(Double(lastWeek) * Double.random(in: 1.0...1.3)))
        }
    }

    var duelYou: Int { incomeTotal() - e.duelStartIncome }

    /// How much Zoran has earned so far this week (he catches up during the week).
    var duelZoran: Int {
        let cal = Calendar(identifier: .iso8601)
        let start = cal.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        let frac = min(1, Date().timeIntervalSince(start) / (7 * 86400))
        return Int(Double(e.duelTarget) * frac)
    }

    var leaderboard: [(name: String, emoji: String, worth: Int, you: Bool)] {
        var rows: [(String, String, Int, Bool)] = [("You", "🫵", netWorth, true), (Rival.zoran.name, Rival.zoran.emoji, Int(e.zoran), false)]
        for r in Rival.others { rows.append((r.name, r.emoji, Int(e.npcs[r.id] ?? 3_000), false)) }
        return rows.sorted { $0.2 > $1.2 }.map { ($0.0, $0.1, $0.2, $0.3) }
    }

    var zoranTaunt: String {
        let you = netWorth, z = Int(e.zoran)
        if you > z * 2 { return "This isn't over. I'm buying more onions." }
        if you > z { return "Enjoy it while it lasts. I'm coming for you." }
        if z > you * 3 { return "Hahaha. Are you even trying?" }
        return ["Nice wallet. Mine's bigger.", "I ate your döner. It was mid.", "See you on the leaderboard… below me.",
                "My villa has two pools. Yours has none."].randomElement()!
    }

    func zoranRobbed(_ amount: Int) {
        e.zoran = max(1_000, e.zoran - Double(amount))
        save()
    }

    // MARK: Heists

    func heistReady(_ t: HeistTarget) -> Date? {
        guard let d = e.heistReady[t.id], d > Date() else { return nil }
        return d
    }

    func heistFinished(_ t: HeistTarget, success: Bool, loot: Int) {
        e.heistReady[t.id] = Date().addingTimeInterval(t.cooldownHours * 3600)
        if success {
            e.heistsDone += 1
            e.biggestHeist = max(e.biggestHeist, loot)
            eco.earn(loot, .heist, "Heist: \(t.name)")
            eco.count("heists")
            eco.setMax("biggestHeist", Double(loot))
            eco.addXP(60 + loot / 100, "Empire")
            if t.id == "villa" { zoranRobbed(loot) }
            news("🦹", "Someone robbed the \(t.name)! Police have no leads.")
        } else {
            e.heistsFailed += 1
            let fine = min(eco.balance, t.fine)
            if fine > 0 { _ = eco.spend(fine, .heist, "Busted at \(t.name) (fine)") }
            news("🚓", "A robber was caught at the \(t.name). Embarrassing.")
        }
        save()
    }

    // MARK: Random events

    func maybeEvent() {
        guard event == nil, Date().timeIntervalSince(e.lastEvent) > 75 * 60, Double.random(in: 0..<1) < 0.45 else { return }
        let options = RandomEvent.Kind.allCases.filter { kind in
            switch kind {
            case .pipeBurst, .powerOutage, .estateBoom: return !e.properties.isEmpty
            case .foxAteTrash: return !PetStore.shared.p.ranAway
            case .zoranBet: return eco.balance >= 500
            default: return true
            }
        }
        guard let kind = options.randomElement() else { return }
        e.lastEvent = Date()
        withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) { event = RandomEvent.make(kind, store: self) }
        save()
    }

    func resolve(_ choice: Int) {
        guard let ev = event else { return }
        let text = ev.apply(choice, store: self)
        news(ev.emoji, text)
        eco.show(text)
        withAnimation(.easeInOut(duration: 0.3)) { event = nil }
        save()
    }

    fileprivate func addKarma(_ n: Int) { e.karma = max(-10, min(10, e.karma + n)) }
    fileprivate func setBoomToday() { e.boomDay = StatsStore.dayKey(Date()) }

    func save() {
        CloudSync.shared.touch("empire")
        if let data = try? JSONEncoder().encode(e) { try? data.write(to: Self.url, options: .atomic) }
    }
}

// MARK: - Random events

struct RandomEvent: Identifiable {
    enum Kind: CaseIterable {
        case freeFood, oldJacket, taxRefund, foxFind, pipeBurst, zoranSabotage, luckyHour, powerOutage,
             estateBoom, mysteryBox, streetMusician, cryptoRumor, lottoTicket, foxAteTrash, zoranBet
    }

    let id = UUID()
    let kind: Kind
    let emoji: String
    let title: String
    let text: String
    let choices: [String]
    var target: String?
    var amount = 0

    @MainActor
    static func make(_ kind: Kind, store: EmpireStore) -> RandomEvent {
        let eco = Economy.shared
        switch kind {
        case .freeFood:
            return .init(kind: kind, emoji: "🚚", title: "Döner truck crash!", text: "A döner truck tipped over outside. Free food for your fox!", choices: ["Grab 3 döner"])
        case .oldJacket:
            let n = 100 + eco.level * 25
            return .init(kind: kind, emoji: "🧥", title: "Old jacket", text: "You found \(n) coins in your old jacket.", choices: ["Nice"], amount: n)
        case .taxRefund:
            let n = min(2_500, max(100, eco.balance / 20))
            return .init(kind: kind, emoji: "🧾", title: "Tax refund", text: "The Döner state owes you \(n) coins.", choices: ["Take it"], amount: n)
        case .foxFind:
            return .init(kind: kind, emoji: "🦊", title: "Something shiny", text: "\(PetStore.shared.p.name) dug up something in the park.", choices: ["Let's see"])
        case .pipeBurst:
            let id = store.e.properties.keys.randomElement() ?? "stand"
            let t = PropertyType.find(id)
            let cost = Int(Double(t?.price ?? 2000) * 0.06)
            return .init(kind: kind, emoji: "🚰", title: "Pipe burst!", text: "A pipe burst in your \(t?.name ?? "property"). Repair for \(cost) coins, or no rent there for 12 hours.",
                         choices: ["Repair (\(cost))", "Ignore"], target: id, amount: cost)
        case .zoranSabotage:
            let n = min(1_500, max(50, eco.balance * 3 / 100))
            return .init(kind: kind, emoji: "😈", title: "Sabotage", text: "Zwiebel Zoran threw onions at your stuff. Clean-up costs \(n) coins.", choices: ["Ugh, fine"], amount: n)
        case .luckyHour:
            return .init(kind: kind, emoji: "🍀", title: "Lucky hour", text: "You feel lucky. Your next 5 gambling wins pay 10 % more.", choices: ["Let's go"])
        case .powerOutage:
            return .init(kind: kind, emoji: "⚡", title: "Power outage", text: "The whole block lost power. Your properties make no rent for 2 hours.", choices: ["Okay"])
        case .estateBoom:
            return .init(kind: kind, emoji: "📈", title: "Housing boom", text: "Everyone wants to live near a döner shop. Property values +15 % today.", choices: ["Nice"])
        case .mysteryBox:
            return .init(kind: kind, emoji: "🎁", title: "Mystery box", text: "A stranger hands you a box. Open it, or sell it unopened for 300 coins?", choices: ["Open it", "Sell (300)"])
        case .streetMusician:
            return .init(kind: kind, emoji: "🎸", title: "Street musician", text: "A street musician plays your favourite song. Tip 50 coins?", choices: ["Tip 50", "Walk away"])
        case .cryptoRumor:
            let c = CryptoInfo.all.randomElement()!
            return .init(kind: kind, emoji: "📣", title: "Crypto rumour", text: "Everyone online is talking about \(c.name). It might pump soon…", choices: ["Interesting"], target: c.id)
        case .lottoTicket:
            return .init(kind: kind, emoji: "🎟️", title: "Lucky find", text: "There's a lotto ticket on the floor. It's yours now.", choices: ["Pick it up"])
        case .foxAteTrash:
            return .init(kind: kind, emoji: "🗑️", title: "Uh oh", text: "\(PetStore.shared.p.name) ate something from the trash.", choices: ["Oh no"])
        case .zoranBet:
            return .init(kind: kind, emoji: "😈", title: "Zoran's bet", text: "Zoran bets you 500 coins you can't win a coin flip.", choices: ["Accept", "Decline"], amount: 500)
        }
    }

    /// Applies the choice. Returns a short result line.
    @MainActor
    func apply(_ choice: Int, store: EmpireStore) -> String {
        let eco = Economy.shared
        switch kind {
        case .freeFood:
            eco.grant("food.doner", 3)
            return "🥙 +3 döner for your fox"
        case .oldJacket, .taxRefund:
            eco.earn(amount, .bonus, title)
            return "\(emoji) +\(amount) coins"
        case .foxFind:
            let pool = ["food.sushi", "food.cake", "food.medicine", "food.chicken", "food.golden"]
            let pick = Double.random(in: 0..<1) < 0.1 ? "food.golden" : pool.randomElement()!
            eco.grant(pick, 1)
            return "🦊 found: \(Shop.item(pick)?.emoji ?? "") \(Shop.item(pick)?.name ?? "")"
        case .pipeBurst:
            if choice == 0, eco.spend(amount, .realEstate, "Pipe repair") {
                store.addKarma(1)
                return "🔧 Repaired."
            }
            if let t = target { store.pauseRent(t, hours: 12) }
            return "💧 No rent there for 12 hours."
        case .zoranSabotage:
            if store.e.karma >= 4 {
                store.addKarma(-2)
                return "😇 Ayran Ali warned you in time. Nothing happened."
            }
            let n = min(amount, eco.balance)
            if n > 0 { _ = eco.spend(n, .bonus, "Zoran's sabotage") }
            return "😈 -\(n) coins"
        case .luckyHour:
            eco.addLuckyWins(5)
            return "🍀 5 lucky wins"
        case .powerOutage:
            for id in store.e.properties.keys { store.pauseRent(id, hours: 2) }
            return "⚡ Rent paused for 2 hours"
        case .estateBoom:
            store.setBoomToday()
            return "📈 Property values +15 % today"
        case .mysteryBox:
            if choice == 1 {
                eco.earn(300, .bonus, "Sold a mystery box")
                return "🎁 +300 coins"
            }
            let roll = Double.random(in: 0..<1) - Double(store.e.karma) * 0.02
            if roll < 0.55 {
                let n = Int.random(in: 200...1_500)
                eco.earn(n, .bonus, "Mystery box")
                return "🎁 +\(n) coins!"
            } else if roll < 0.8 {
                let pick = ["boost.xp", "boost.coins", "boss.potion", "food.golden"].randomElement()!
                eco.grant(pick, 1)
                return "🎁 \(Shop.item(pick)?.emoji ?? "") \(Shop.item(pick)?.name ?? "")!"
            }
            return "🧅 It was just an onion."
        case .streetMusician:
            if choice == 0, eco.spend(50, .bonus, "Tipped a musician") {
                store.addKarma(2)
                eco.addXP(15, "Empire")
                return "🎸 Good karma +2"
            }
            store.addKarma(-1)
            return "🚶 You walked away."
        case .cryptoRumor:
            if let t = target { store.pump(t) }
            return "📣 Keep an eye on \(CryptoInfo.find(target ?? "")?.name ?? "crypto")"
        case .lottoTicket:
            var pool = Array(FinanceStore.lottoRange)
            pool.shuffle()
            FinanceStore.shared.freeTicket(Array(pool.prefix(FinanceStore.lottoPick)))
            return "🎟️ Free lotto ticket added"
        case .foxAteTrash:
            PetStore.shared.sicken(20)
            return "🤢 \(PetStore.shared.p.name) feels a bit sick"
        case .zoranBet:
            guard choice == 0 else { return "😈 \"Coward.\"" }
            if Bool.random() {
                eco.earn(amount, .gambling, "Won Zoran's bet")
                store.zoranRobbed(amount)
                return "🎉 You won! +\(amount)"
            }
            let n = min(amount, eco.balance)
            _ = eco.spend(n, .gambling, "Lost Zoran's bet")
            return "😈 Zoran won. -\(n)"
        }
    }
}

// MARK: - Cloud sync (CloudSync.swift)

extension EmpireStore {
    func syncData() -> Data? { try? JSONEncoder().encode(e) }

    /// Takes over the save from another device. Returns it re-encoded, or nil if it doesn't decode.
    func applySynced(_ data: Data) -> Data? {
        guard let new = try? JSONDecoder().decode(EmpireState.self, from: data) else { return nil }
        e = new
        save()
        return try? JSONEncoder().encode(new)
    }
}
