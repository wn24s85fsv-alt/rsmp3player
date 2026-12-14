import SwiftUI

// MARK: - Content

struct DonerBuilding: Identifiable {
    let id: String
    let name: String
    let emoji: String
    let baseCost: Double
    let baseDps: Double
    let blurb: String
}

struct DonerUpgrade: Identifiable {
    enum Effect {
        case click            // clicks ×2
        case clickPercent     // clicks also earn +1 % of döner per second
        case building(String) // that building ×2
        case luckyOnion       // golden döner twice as often
        case longGold         // golden effects last twice as long
        case ayran            // trophies give 50 % more bonus
        case nightShift       // earn 50 % instead of 10 % while away
    }
    let id: String
    let name: String
    let emoji: String
    let desc: String
    let cost: Double
    let effect: Effect
    let unlock: @MainActor (DonerGame) -> Bool
}

struct DonerAchievement: Identifiable {
    let id: String
    let name: String
    let desc: String
    let emoji: String
    var secret = false
    let check: @MainActor (DonerGame) -> Bool
}

struct DonerSave: Codable {
    var doner: Double = 0
    var run: Double = 0          // baked since the last empire sale
    var allTime: Double = 0      // baked ever
    var clicks = 0
    var clickEarned: Double = 0
    var owned: [String: Int] = [:]
    var upgrades: [String] = []
    var achievements: [String] = []
    var golden = 0
    var spits = 0
    var resets = 0
    var played: Double = 0
    var lastSave = Date()
    var started = Date()
}

enum DonerContent {
    static let buildings: [DonerBuilding] = [
        .init(id: "sauce", name: "Sauce bottle", emoji: "🧴", baseCost: 15, baseDps: 0.1,
              blurb: "Squirts some garlic sauce on a döner every 10 seconds."),
        .init(id: "courier", name: "Wheelchair courier", emoji: "♿", baseCost: 100, baseDps: 1,
              blurb: "Delivers döner at illegal speeds."),
        .init(id: "stand", name: "Imbiss stand", emoji: "🏪", baseCost: 1_100, baseDps: 8,
              blurb: "Open 24/7. Smells like heaven."),
        .init(id: "spit", name: "Döner spit", emoji: "🍖", baseCost: 12_000, baseDps: 47,
              blurb: "Turns and turns and turns. Like your thoughts at 3 am."),
        .init(id: "truck", name: "Kebab truck", emoji: "🚚", baseCost: 130_000, baseDps: 260,
              blurb: "Parks outside every club at exactly the right moment."),
        .init(id: "factory", name: "Döner factory", emoji: "🏭", baseCost: 1.4e6, baseDps: 1_400,
              blurb: "Mass production. Still made with love."),
        .init(id: "bank", name: "Döner bank", emoji: "🏦", baseCost: 2e7, baseDps: 7_800,
              blurb: "Pays interest in meat."),
        .init(id: "tower", name: "Döner tower", emoji: "🗼", baseCost: 3.3e8, baseDps: 44_000,
              blurb: "A skyscraper that is also a spit. Visible from space."),
        .init(id: "lab", name: "Sauce lab", emoji: "🧪", baseCost: 5.1e9, baseDps: 260_000,
              blurb: "Scientists synthesise garlic sauce from pure thought."),
        .init(id: "rocket", name: "Döner rocket", emoji: "🚀", baseCost: 7.5e10, baseDps: 1.6e6,
              blurb: "Brings döner to the moon. The aliens were waiting."),
        .init(id: "portal", name: "Döner portal", emoji: "🌀", baseCost: 1e12, baseDps: 1e7,
              blurb: "Imports döner from a dimension made of döner."),
        .init(id: "time", name: "Time machine", emoji: "⏳", baseCost: 1.4e13, baseDps: 6.5e7,
              blurb: "Brings back döner from before it was eaten.")
    ]

    static let tierOwned = [1, 5, 25, 50, 100]
    static let tierCost: [Double] = [10, 50, 500, 50_000, 5_000_000]
    static let tierNames = ["Fresh", "Spicy", "Golden", "Legendary", "Cosmic"]
    static let tierEmoji = ["🌿", "🌶️", "✨", "👑", "🌌"]

    @MainActor static let upgrades: [DonerUpgrade] = {
        var list: [DonerUpgrade] = [
            .init(id: "click1", name: "Extra sauce", emoji: "🥫", desc: "Tapping makes twice as much döner.",
                  cost: 100, effect: .click, unlock: { $0.owned("sauce") >= 1 }),
            .init(id: "click2", name: "Sharper knife", emoji: "🔪", desc: "Tapping makes twice as much döner.",
                  cost: 500, effect: .click, unlock: { $0.owned("sauce") >= 1 }),
            .init(id: "click3", name: "Garlic overload", emoji: "🧄", desc: "Tapping makes twice as much döner.",
                  cost: 10_000, effect: .click, unlock: { $0.owned("sauce") >= 10 }),
            .init(id: "click4", name: "Two-handed carving", emoji: "🙌", desc: "Tapping makes twice as much döner.",
                  cost: 500_000, effect: .click, unlock: { $0.owned("sauce") >= 25 }),
            .init(id: "pct1", name: "Mit alles", emoji: "🥙", desc: "Each tap also gives 1 % of your döner per second.",
                  cost: 50_000, effect: .clickPercent, unlock: { $0.s.clickEarned >= 1_000 }),
            .init(id: "pct2", name: "Scharf!", emoji: "🔥", desc: "Each tap gives another 1 % of your döner per second.",
                  cost: 5e6, effect: .clickPercent, unlock: { $0.s.clickEarned >= 100_000 }),
            .init(id: "pct3", name: "Golden knife", emoji: "🗡️", desc: "Each tap gives another 1 % of your döner per second.",
                  cost: 5e8, effect: .clickPercent, unlock: { $0.s.clickEarned >= 1e7 }),
            .init(id: "pct4", name: "Hands of a master", emoji: "👨‍🍳", desc: "Each tap gives another 1 % of your döner per second.",
                  cost: 5e10, effect: .clickPercent, unlock: { $0.s.clickEarned >= 1e9 }),
            .init(id: "lucky", name: "Lucky onion", emoji: "🧅", desc: "Golden döner show up twice as often.",
                  cost: 777_777, effect: .luckyOnion, unlock: { $0.s.golden >= 3 }),
            .init(id: "longgold", name: "Long-lasting gold", emoji: "⌛", desc: "Golden döner effects last twice as long.",
                  cost: 7_777_777, effect: .longGold, unlock: { $0.s.golden >= 7 }),
            .init(id: "ayran1", name: "Ayran", emoji: "🥛", desc: "Trophies give 50 % more bonus.",
                  cost: 9e6, effect: .ayran, unlock: { $0.achieved.count >= 15 }),
            .init(id: "ayran2", name: "Salted ayran", emoji: "🧂", desc: "Trophies give 50 % more bonus.",
                  cost: 9e8, effect: .ayran, unlock: { $0.achieved.count >= 30 }),
            .init(id: "ayran3", name: "Cosmic ayran", emoji: "🪐", desc: "Trophies give 50 % more bonus.",
                  cost: 9e10, effect: .ayran, unlock: { $0.achieved.count >= 50 }),
            .init(id: "night", name: "Night shift", emoji: "🌙", desc: "Earn 50 % (instead of 10 %) while you're away.",
                  cost: 1e6, effect: .nightShift, unlock: { $0.s.run >= 250_000 })
        ]
        for b in buildings {
            for t in 0..<tierOwned.count {
                let need = tierOwned[t]
                list.append(.init(id: "tier.\(b.id).\(t)",
                                  name: "\(tierNames[t]) \(b.name.lowercased())",
                                  emoji: tierEmoji[t] + b.emoji,
                                  desc: "\(b.name)s make twice as much.",
                                  cost: b.baseCost * tierCost[t],
                                  effect: .building(b.id),
                                  unlock: { $0.owned(b.id) >= need }))
            }
        }
        return list
    }()

    @MainActor static let achievements: [DonerAchievement] = {
        var list: [DonerAchievement] = []
        let baked: [(Double, String, String)] = [
            (1, "First bite", "🥙"), (1_000, "Snack time", "😋"), (100_000, "Hungry", "🍽️"),
            (1e6, "Döner lord", "🤴"), (1e8, "Meat mountain", "⛰️"), (1e9, "Billionaire", "💰"),
            (1e11, "Sauce tsunami", "🌊"), (1e12, "Trillion bites", "🦷"), (1e14, "Planet döner", "🌍"),
            (1e15, "Galactic snack", "🌌"), (1e18, "The döner is you", "🫵")
        ]
        for (n, name, e) in baked {
            list.append(.init(id: "baked.\(n)", name: name, desc: "Make \(DonerGame.format(n)) döner in total.", emoji: e,
                              check: { $0.s.allTime >= n }))
        }
        let speeds: [(Double, String, String)] = [
            (1, "Warming up", "🔥"), (10, "Rolling", "🛞"), (100, "Rush hour", "🚦"),
            (1_000, "Assembly line", "⚙️"), (10_000, "Industrial", "🏗️"), (100_000, "Unstoppable", "🚄"),
            (1e6, "Speed of sauce", "⚡"), (1e8, "Warp döner", "🛸"), (1e10, "Infinite spit", "♾️")
        ]
        for (n, name, e) in speeds {
            list.append(.init(id: "dps.\(n)", name: name, desc: "Make \(DonerGame.format(n)) döner per second.", emoji: e,
                              check: { $0.baseDps * $0.globalMultiplier >= n }))
        }
        let taps: [(Int, String, String)] = [
            (100, "Tapper", "👆"), (1_000, "Finger of steel", "🦾"), (10_000, "Carpal tunnel", "🩹"),
            (50_000, "Tap god", "🙏")
        ]
        for (n, name, e) in taps {
            list.append(.init(id: "taps.\(n)", name: name, desc: "Tap the döner \(n.formatted()) times.", emoji: e,
                              check: { $0.s.clicks >= n }))
        }
        for b in buildings {
            for (n, word) in [(1, "first"), (50, "50"), (100, "100")] {
                let name = n == 1 ? "My first \(b.name.lowercased())" : "\(n) \(b.name.lowercased())s"
                list.append(.init(id: "own.\(b.id).\(n)", name: name, desc: "Own \(word == "first" ? "a" : word) \(b.name.lowercased())\(n > 1 ? "s" : "").",
                                  emoji: b.emoji, check: { $0.owned(b.id) >= n }))
            }
        }
        for (n, name) in [(1, "Shiny!"), (7, "Lucky seven"), (27, "Gold digger"), (77, "Midas touch")] {
            list.append(.init(id: "gold.\(n)", name: name, desc: "Tap \(n) golden döner.", emoji: "🌟",
                              check: { $0.s.golden >= n }))
        }
        list.append(.init(id: "reset.1", name: "Fresh start", desc: "Sell your empire once.", emoji: "🔁",
                          check: { $0.s.resets >= 1 }))
        list.append(.init(id: "reset.10", name: "Serial entrepreneur", desc: "Sell your empire 10 times.", emoji: "📈",
                          check: { $0.s.resets >= 10 }))
        list.append(.init(id: "upg.25", name: "Shopaholic", desc: "Buy 25 upgrades.", emoji: "🛍️",
                          check: { $0.bought.count >= 25 }))
        // secret ones
        list.append(.init(id: "secret.speed", name: "Speed eater", desc: "Tap 15 times in one second.", emoji: "💨",
                          secret: true, check: { $0.speedEater }))
        list.append(.init(id: "secret.night", name: "Midnight munchies", desc: "Play between midnight and 4 am.", emoji: "🌙",
                          secret: true, check: { _ in (0..<4).contains(Calendar.current.component(.hour, from: Date())) }))
        list.append(.init(id: "secret.broke", name: "Broke", desc: "Spend everything down to less than 1 döner.", emoji: "🪫",
                          secret: true, check: { $0.s.run > 1_000 && $0.s.doner < 1 }))
        list.append(.init(id: "secret.couriers", name: "Wheelchair army", desc: "Own more couriers than sauce bottles, with at least 30.", emoji: "🦽",
                          secret: true, check: { $0.owned("courier") >= 30 && $0.owned("courier") > $0.owned("sauce") }))
        return list
    }()

    @MainActor static func headlines(_ g: DonerGame) -> [String] {
        let dps = g.dps
        var h = [
            "Scientists confirm: garlic sauce counts as a vegetable.",
            "Local man asks for \"everything but onions\", is banned from the imbiss.",
            "Wheelchair courier breaks the sound barrier. Döner still warm.",
            "Study: 9 out of 10 people say \"mit alles\" without thinking.",
            "Habibi of the year award goes to you.",
            "Your mom wants to know why there's döner in every room.",
            "Breaking: man finishes döner without dropping anything. Experts baffled."
        ]
        if g.s.allTime > 1e6 { h.append("Döner price hits €\(String(format: "%.2f", 3.5 + log10(g.s.allTime) * 0.6)). Nation in shock.") }
        if g.owned("courier") >= 10 { h.append("Police give up chasing wheelchair couriers: \"they're too fast\".") }
        if g.owned("truck") >= 1 { h.append("Kebab trucks now outnumber taxis in Berlin.") }
        if g.owned("tower") >= 1 { h.append("Döner tower blocks the sun. Nobody complains.") }
        if g.owned("rocket") >= 1 { h.append("NASA confirms: the moon now smells like garlic sauce.") }
        if g.owned("portal") >= 1 { h.append("Portal döner tastes \"slightly purple\", say customers.") }
        if g.owned("time") >= 1 { h.append("Time traveller warns: \"don't eat the 2009 döner\".") }
        if dps > 1e6 { h.append("Economists: your döner empire is now bigger than Lidl.") }
        if g.s.golden > 0 { h.append("Golden döner sighted again. Onions involved?") }
        if g.s.resets > 0 { h.append("Mysterious tycoon sells empire, starts again with a single sauce bottle.") }
        return h
    }
}

// MARK: - Game

@MainActor
final class DonerGame: ObservableObject {
    @Published private(set) var s: DonerSave
    @Published private(set) var bought: Set<String>
    @Published private(set) var achieved: Set<String>
    @Published var buyAmount = 1
    @Published private(set) var frenzyUntil: Date?
    @Published private(set) var clickFrenzyUntil: Date?
    @Published private(set) var golden: (x: CGFloat, y: CGFloat, until: Date)?
    @Published var toast: String?
    @Published var offlineGain: Double?

    private var nextGolden = Date().addingTimeInterval(.random(in: 60...150))
    private var recentTaps: [Date] = []
    private(set) var speedEater = false
    private var achievementTimer = 0.0
    private var saveTimer = 0.0
    private var toastTask: Task<Void, Never>?

    private static let key = "doner.save"

    init() {
        let loaded = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(DonerSave.self, from: $0) }
        let save = loaded ?? DonerSave()
        s = save
        bought = Set(save.upgrades)
        achieved = Set(save.achievements)
        // earnings while the game was closed
        let away = Date().timeIntervalSince(save.lastSave)
        if loaded != nil, away > 60 {
            let rate = bought.contains("night") ? 0.5 : 0.1
            let gain = baseDps * globalMultiplier * min(away, 14 * 24 * 3600) * rate
            if gain >= 1 {
                earn(gain)
                offlineGain = gain
            }
        }
        s.lastSave = Date()
        if Economy.shared.takePendingFrenzy() {
            frenzyUntil = Date().addingTimeInterval(77)
        }
    }

    // MARK: Numbers

    func owned(_ id: String) -> Int { s.owned[id] ?? 0 }

    func tiers(_ id: String) -> Int {
        (0..<DonerContent.tierOwned.count).filter { bought.contains("tier.\(id).\($0)") }.count
    }

    func buildingDps(_ b: DonerBuilding) -> Double {
        Double(owned(b.id)) * b.baseDps * pow(2, Double(tiers(b.id)))
    }

    var baseDps: Double { DonerContent.buildings.reduce(0) { $0 + buildingDps($1) } }

    var trophyBonus: Double {
        let ayran = ["ayran1", "ayran2", "ayran3"].filter { bought.contains($0) }.count
        return Double(achieved.count) * 0.01 * pow(1.5, Double(ayran))
    }

    var globalMultiplier: Double { (1 + 0.01 * Double(s.spits)) * (1 + trophyBonus) }

    var frenzy: Bool { (frenzyUntil ?? .distantPast) > Date() }
    var clickFrenzy: Bool { (clickFrenzyUntil ?? .distantPast) > Date() }

    var dps: Double { baseDps * globalMultiplier * (frenzy ? 7 : 1) }

    var perTap: Double {
        let doubles = ["click1", "click2", "click3", "click4"].filter { bought.contains($0) }.count
        let pct = ["pct1", "pct2", "pct3", "pct4"].filter { bought.contains($0) }.count
        let base = pow(2, Double(doubles)) * (1 + 0.01 * Double(s.spits)) + dps * 0.01 * Double(pct)
        return base * (clickFrenzy ? 777 : 1)
    }

    func cost(_ b: DonerBuilding, amount: Int) -> Double {
        let start = b.baseCost * pow(1.15, Double(owned(b.id)))
        return start * (pow(1.15, Double(amount)) - 1) / 0.15
    }

    func isVisible(_ b: DonerBuilding) -> Bool {
        owned(b.id) > 0 || s.allTime >= b.baseCost * 0.4
    }

    var availableUpgrades: [DonerUpgrade] {
        DonerContent.upgrades.filter { !bought.contains($0.id) && $0.unlock(self) }.sorted { $0.cost < $1.cost }
    }

    var pendingSpits: Int {
        max(0, Int(cbrt(s.allTime / 1e12)) - s.spits)
    }

    // MARK: Actions

    private func earn(_ amount: Double) {
        s.doner += amount
        s.run += amount
        s.allTime += amount
    }

    @discardableResult
    func tap() -> Double {
        let value = perTap
        earn(value)
        s.clicks += 1
        s.clickEarned += value
        let now = Date()
        recentTaps.append(now)
        recentTaps.removeAll { now.timeIntervalSince($0) > 1 }
        if recentTaps.count >= 15 { speedEater = true }
        if s.clicks % 100 == 0 { Economy.shared.addXP(4, "Games") }
        return value
    }

    func buy(_ b: DonerBuilding) {
        let price = cost(b, amount: buyAmount)
        guard s.doner >= price else { return }
        s.doner -= price
        s.owned[b.id, default: 0] += buyAmount
        Economy.shared.addXP(buyAmount, "Games")
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        checkAchievements()
    }

    func buy(_ u: DonerUpgrade) {
        guard s.doner >= u.cost, !bought.contains(u.id) else { return }
        s.doner -= u.cost
        bought.insert(u.id)
        Economy.shared.addXP(3, "Games")
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        checkAchievements()
    }

    func tapGolden() {
        guard golden != nil else { return }
        golden = nil
        s.golden += 1
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        let long = bought.contains("longgold") ? 2.0 : 1.0
        let roll = Double.random(in: 0..<1)
        if roll < 0.45 {
            let gain = min(s.doner * 0.15, baseDps * globalMultiplier * 900) + 13
            earn(gain)
            show("Lucky! +\(Self.format(gain)) döner")
        } else if roll < 0.9 {
            frenzyUntil = Date().addingTimeInterval(77 * long)
            show("Frenzy! Döner ×7 for \(Int(77 * long)) seconds")
        } else {
            clickFrenzyUntil = Date().addingTimeInterval(13 * long)
            show("Tap frenzy! Taps ×777 for \(Int(13 * long)) seconds")
        }
        checkAchievements()
    }

    /// How many döner one ♿ coin costs: one minute of your production (at least 1,000).
    var exchangeRate: Double { max(1_000, baseDps * globalMultiplier * 60) }

    var exchangeableCoins: Int { Int(s.doner / exchangeRate) }

    func exchange() {
        let coins = exchangeableCoins
        guard coins > 0 else { return }
        s.doner -= Double(coins) * exchangeRate
        Economy.shared.earn(coins, .exchange, "Sold \(Self.format(Double(coins) * exchangeRate)) döner")
        Economy.shared.count("exchanged", by: Double(coins))
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        show("+\(coins) ♿ coins")
        save()
    }

    func sellEmpire() {
        let gained = pendingSpits
        guard gained > 0 else { return }
        s.spits += gained
        s.resets += 1
        s.doner = 0
        s.run = 0
        s.owned = [:]
        bought = []
        frenzyUntil = nil
        clickFrenzyUntil = nil
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        show("+\(gained) golden spits. Everything makes \(s.spits)% more now.")
        checkAchievements()
        save()
    }

    func tick(_ dt: Double) {
        earn(dps * dt)
        s.played += dt
        let now = Date()
        if let g = golden, g.until < now { golden = nil }
        if golden == nil, now >= nextGolden {
            golden = (CGFloat.random(in: 0.12...0.88), CGFloat.random(in: 0.14...0.5), now.addingTimeInterval(13))
            let factor = bought.contains("lucky") ? 0.5 : 1
            nextGolden = now.addingTimeInterval(.random(in: 60...180) * factor)
        }
        achievementTimer += dt
        if achievementTimer >= 1 { achievementTimer = 0; checkAchievements() }
        saveTimer += dt
        if saveTimer >= 5 { saveTimer = 0; save() }
    }

    func checkAchievements() {
        var newOnes: [DonerAchievement] = []
        for a in DonerContent.achievements where !achieved.contains(a.id) && a.check(self) {
            achieved.insert(a.id)
            newOnes.append(a)
        }
        if let first = newOnes.first {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            show(newOnes.count == 1 ? "\(first.emoji) Trophy: \(first.name)" : "\(first.emoji) \(newOnes.count) new trophies!")
        }
    }

    func show(_ message: String) {
        toastTask?.cancel()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { toast = message }
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.3)) { toast = nil }
        }
    }

    func save() {
        s.upgrades = Array(bought)
        s.achievements = Array(achieved)
        s.lastSave = Date()
        if let data = try? JSONEncoder().encode(s) { UserDefaults.standard.set(data, forKey: Self.key) }
    }

    // MARK: Formatting

    nonisolated static let bigNames = ["million", "billion", "trillion", "quadrillion", "quintillion", "sextillion",
                           "septillion", "octillion", "nonillion", "decillion"]

    nonisolated static func format(_ x: Double, decimals: Bool = false) -> String {
        guard x.isFinite else { return "∞" }
        if x < 1_000_000 {
            if decimals && x < 100 && x != x.rounded() { return String(format: "%.1f", x) }
            return Int(x.rounded(.down)).formatted()
        }
        let exp = Int(log10(x) / 3) - 2   // 0 = million
        let i = min(exp, bigNames.count - 1)
        let value = x / pow(10, Double((i + 2) * 3))
        return String(format: "%.3f", value) + " " + bigNames[i]
    }
}

// MARK: - UI

struct DonerClickerGame: View {
    let onBack: () -> Void
    @StateObject private var game = DonerGame()
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab = Tab.shop
    @State private var pops: [Pop] = []
    @State private var squish = false
    @State private var headline = 0
    @State private var confirmSell = false
    private let ticker = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()
    private let newsTicker = Timer.publish(every: 7, on: .main, in: .common).autoconnect()

    enum Tab: String, CaseIterable { case shop = "Shop", upgrades = "Upgrades", trophies = "Trophies", stats = "Stats" }

    struct Pop: Identifiable {
        let id = UUID()
        let point: CGPoint
        let text: String
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                ThemeBackground()
                DonerRain(count: rainCount).allowsHitTesting(false)
                if game.frenzy {
                    Color.yellow.opacity(0.10).ignoresSafeArea().allowsHitTesting(false)
                }

                VStack(spacing: 0) {
                    header
                    bigDoner
                        .frame(height: min(260, geo.size.height * 0.3))
                    tabBar
                    ScrollView {
                        tabContent
                            .padding(.horizontal, 16)
                            .padding(.bottom, 30)
                    }
                }

                if let g = game.golden {
                    GoldenDonerView { game.tapGolden() }
                        .position(x: g.x * geo.size.width, y: g.y * geo.size.height)
                        .transition(.scale.combined(with: .opacity))
                }

                if let toast = game.toast {
                    Text(toast)
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .themedSurface(cornerRadius: 20)
                        .padding(.top, 60)
                        .padding(.horizontal, 24)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .allowsHitTesting(false)
                }
            }
        }
        .onReceive(ticker) { _ in game.tick(0.1) }
        .onReceive(newsTicker) { _ in withAnimation(.easeInOut(duration: 0.5)) { headline += 1 } }
        .onDisappear { game.save() }
        .onChange(of: scenePhase) { _, phase in if phase != .active { game.save() } }
        .alert("While you were away", isPresented: Binding(get: { game.offlineGain != nil },
                                                           set: { if !$0 { game.offlineGain = nil } })) {
            Button("Nice") { game.offlineGain = nil }
        } message: {
            Text("Your empire made \(DonerGame.format(game.offlineGain ?? 0)) döner.")
        }
        .confirmationDialog("Sell your empire?", isPresented: $confirmSell, titleVisibility: .visible) {
            Button("Sell for \(game.pendingSpits) golden spits", role: .destructive) { game.sellEmpire() }
        } message: {
            Text("You lose all döner, buildings and upgrades. Trophies stay. Every golden spit makes everything 1 % faster, forever.")
        }
    }

    private var rainCount: Int {
        let d = game.dps
        guard d >= 1 else { return 0 }
        return min(28, Int(log10(d) * 4) + 2)
    }

    // MARK: Header

    private var header: some View {
        VStack(spacing: 6) {
            HStack {
                BackArrow { game.save(); onBack() }
                Spacer()
                if game.frenzy || game.clickFrenzy {
                    Text(game.clickFrenzy ? "TAP FRENZY ×777" : "FRENZY ×7")
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.yellow, in: Capsule())
                }
            }
            let news = DonerContent.headlines(game)
            Text(news[headline % news.count])
                .font(.caption)
                .italic()
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .id(headline)
                .transition(.opacity)
            Text(DonerGame.format(game.s.doner) + " döner")
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
            Text("per second: " + DonerGame.format(game.dps, decimals: true))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(game.frenzy ? Color.yellow : Color.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    // MARK: Big döner

    private var bigDoner: some View {
        GeometryReader { g in
            ZStack {
                ShineRays()
                    .frame(width: g.size.height * 1.1, height: g.size.height * 1.1)
                    .allowsHitTesting(false)
                Text(Economy.shared.skin(.clicker, default: "🥙"))
                    .font(.system(size: g.size.height * 0.55))
                    .shadow(color: .black.opacity(0.4), radius: 14, y: 8)
                    .scaleEffect(squish ? 0.9 : 1)
                    .contentShape(Circle())
                    .onTapGesture { location in tap(at: location, in: g.size) }
                ForEach(pops) { pop in
                    FloatingNumber(text: pop.text)
                        .position(pop.point)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: g.size.width, height: g.size.height)
        }
    }

    private func tap(at location: CGPoint, in size: CGSize) {
        let value = game.tap()
        UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.7)
        withAnimation(.spring(response: 0.12, dampingFraction: 0.5)) { squish = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.45)) { squish = false }
        }
        // the döner text is centred; convert its local tap point into the stack
        let fontSize = size.height * 0.55
        let point = CGPoint(x: size.width / 2 - fontSize * 0.6 + location.x,
                            y: size.height / 2 - fontSize * 0.6 + location.y)
        let pop = Pop(point: point, text: "+" + DonerGame.format(value, decimals: true))
        pops.append(pop)
        if pops.count > 25 { pops.removeFirst(pops.count - 25) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { pops.removeAll { $0.id == pop.id } }
    }

    // MARK: Tabs

    private var tabBar: some View {
        HStack(spacing: 8) {
            ForEach(Tab.allCases, id: \.self) { t in
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { tab = t }
                } label: {
                    HStack(spacing: 4) {
                        Text(t.rawValue)
                        if t == .upgrades, !game.availableUpgrades.isEmpty {
                            Circle().fill(Color.green).frame(width: 7, height: 7)
                        }
                    }
                    .font(.subheadline.weight(tab == t ? .bold : .regular))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .themedSurface(cornerRadius: 16)
                    .overlay {
                        if tab == t {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(Color.primary.opacity(0.8), lineWidth: 1.5)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private var tabContent: some View {
        switch tab {
        case .shop: shop
        case .upgrades: upgrades
        case .trophies: trophies
        case .stats: stats
        }
    }

    private var shop: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Text("Buy").font(.subheadline).foregroundStyle(.secondary)
                ForEach([1, 10, 100], id: \.self) { n in
                    Button("×\(n)") { game.buyAmount = n }
                        .font(.subheadline.weight(game.buyAmount == n ? .bold : .regular))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(game.buyAmount == n ? 0.2 : 0.06), in: Capsule())
                        .buttonStyle(.plain)
                }
                Spacer()
            }
            let visible = DonerContent.buildings.filter(game.isVisible)
            ForEach(visible) { b in
                BuildingRow(game: game, building: b)
            }
            if let next = DonerContent.buildings.first(where: { !game.isVisible($0) }) {
                HStack(spacing: 12) {
                    Text("❓").font(.system(size: 30)).frame(width: 50).opacity(0.5)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("???").font(.headline)
                        Text(DonerGame.format(next.baseCost) + " döner").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(12)
                .themedSurface(cornerRadius: 18)
                .opacity(0.6)
            }
        }
    }

    private var upgrades: some View {
        VStack(alignment: .leading, spacing: 10) {
            let list = game.availableUpgrades
            if list.isEmpty {
                Text("No upgrades right now. Buy more buildings and tap more döner.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 20)
            }
            ForEach(list) { u in
                UpgradeRow(game: game, upgrade: u)
            }
            Text("\(game.bought.count) of \(DonerContent.upgrades.count) upgrades bought")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.top, 6)
        }
    }

    private var trophies: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(game.achieved.count) of \(DonerContent.achievements.count) trophies · +\(Int((game.trophyBonus * 100).rounded())) % döner")
                .font(.subheadline.weight(.semibold))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 10)], spacing: 10) {
                ForEach(DonerContent.achievements) { a in
                    TrophyCell(achievement: a, unlocked: game.achieved.contains(a.id)) { text in game.show(text) }
                }
            }
        }
    }

    private var stats: some View {
        VStack(spacing: 10) {
            statRow("Döner in the bank", DonerGame.format(game.s.doner))
            statRow("Made this empire", DonerGame.format(game.s.run))
            statRow("Made all time", DonerGame.format(game.s.allTime))
            statRow("Per second", DonerGame.format(game.dps, decimals: true))
            statRow("Per tap", DonerGame.format(game.perTap, decimals: true))
            statRow("Taps", game.s.clicks.formatted())
            statRow("Made by tapping", DonerGame.format(game.s.clickEarned))
            statRow("Golden döner tapped", game.s.golden.formatted())
            statRow("Buildings", DonerContent.buildings.reduce(0) { $0 + game.owned($1.id) }.formatted())
            statRow("Time played", StatsView.duration(game.s.played))
            statRow("Golden spits", "\(game.s.spits) (+\(game.s.spits) %)")

            VStack(spacing: 8) {
                Text("🔁 Döner exchange").font(.headline)
                Text("1 ♿ coin = \(DonerGame.format(game.exchangeRate)) döner (one minute of your production)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button { game.exchange() } label: {
                    HStack(spacing: 6) {
                        Text("Sell döner for")
                        CoinAmount(amount: game.exchangeableCoins, size: 15)
                    }
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background { LiquidGlassBackground(cornerRadius: 16, tint: .yellow, strong: false) }
                }
                .buttonStyle(PlopButtonStyle())
                .disabled(game.exchangeableCoins == 0)
                .opacity(game.exchangeableCoins == 0 ? 0.4 : 1)
            }
            .padding(16)
            .themedSurface(cornerRadius: 20)
            .padding(.top, 6)

            VStack(spacing: 8) {
                Text("🍢 Sell your empire").font(.headline)
                Text(game.pendingSpits > 0
                     ? "You'd get \(game.pendingSpits) golden spits (+\(game.pendingSpits) % döner forever)."
                     : "Make \(DonerGame.format(pow(Double(game.s.spits + 1), 3) * 1e12)) döner in total for your next golden spit.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button { confirmSell = true } label: {
                    Text("Sell empire")
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background { LiquidGlassBackground(cornerRadius: 16, tint: .orange, strong: true) }
                }
                .buttonStyle(PlopButtonStyle())
                .disabled(game.pendingSpits == 0)
                .opacity(game.pendingSpits == 0 ? 0.4 : 1)
            }
            .padding(16)
            .themedSurface(cornerRadius: 20)
            .padding(.top, 6)
        }
    }

    private func statRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value).fontWeight(.semibold).monospacedDigit()
        }
        .font(.subheadline)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .themedSurface(cornerRadius: 14)
    }
}

// MARK: - Pieces

private struct BuildingRow: View {
    @ObservedObject var game: DonerGame
    let building: DonerBuilding

    var body: some View {
        let price = game.cost(building, amount: game.buyAmount)
        let affordable = game.s.doner >= price
        let count = game.owned(building.id)
        Button { game.buy(building) } label: {
            HStack(spacing: 12) {
                Text(building.emoji).font(.system(size: 32)).frame(width: 50)
                VStack(alignment: .leading, spacing: 3) {
                    Text(building.name).font(.headline).lineLimit(1)
                    Text(DonerGame.format(price) + " döner" + (game.buyAmount > 1 ? " (×\(game.buyAmount))" : ""))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(affordable ? Color.green : Color.red.opacity(0.85))
                    if count > 0 {
                        Text(String(repeating: building.emoji, count: min(count, 12)) + (count > 12 ? " …" : ""))
                            .font(.system(size: 11))
                            .lineLimit(1)
                        Text("each makes \(DonerGame.format(game.buildingDps(building) / Double(count) * game.globalMultiplier, decimals: true))/s")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    } else {
                        Text(building.blurb).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                Spacer(minLength: 4)
                Text("\(count)")
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .foregroundStyle(.primary.opacity(0.55))
            }
            .padding(12)
            .themedSurface(cornerRadius: 18)
            .opacity(affordable ? 1 : 0.65)
            .contentShape(Rectangle())
        }
        .buttonStyle(PlopButtonStyle())
    }
}

private struct UpgradeRow: View {
    @ObservedObject var game: DonerGame
    let upgrade: DonerUpgrade

    var body: some View {
        let affordable = game.s.doner >= upgrade.cost
        Button { game.buy(upgrade) } label: {
            HStack(spacing: 12) {
                Text(upgrade.emoji).font(.system(size: 26)).frame(width: 56)
                VStack(alignment: .leading, spacing: 3) {
                    Text(upgrade.name).font(.headline).lineLimit(1)
                    Text(upgrade.desc).font(.caption).foregroundStyle(.secondary)
                    Text(DonerGame.format(upgrade.cost) + " döner")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(affordable ? Color.green : Color.red.opacity(0.85))
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .themedSurface(cornerRadius: 18)
            .opacity(affordable ? 1 : 0.65)
            .contentShape(Rectangle())
        }
        .buttonStyle(PlopButtonStyle())
    }
}

private struct TrophyCell: View {
    let achievement: DonerAchievement
    let unlocked: Bool
    let onTap: (String) -> Void

    var body: some View {
        Button {
            if unlocked {
                onTap("\(achievement.emoji) \(achievement.name): \(achievement.desc)")
            } else {
                onTap(achievement.secret ? "🔒 Secret trophy" : "🔒 \(achievement.desc)")
            }
        } label: {
            Text(unlocked ? achievement.emoji : (achievement.secret ? "❔" : "🔒"))
                .font(.system(size: 28))
                .frame(width: 64, height: 64)
                .themedSurface(cornerRadius: 16)
                .opacity(unlocked ? 1 : 0.4)
        }
        .buttonStyle(PlopButtonStyle())
    }
}

private struct FloatingNumber: View {
    let text: String
    @State private var go = false

    var body: some View {
        Text(text)
            .font(.system(size: 20, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.6), radius: 3)
            .offset(y: go ? -90 : 0)
            .opacity(go ? 0 : 1)
            .onAppear { withAnimation(.easeOut(duration: 0.95)) { go = true } }
    }
}

private struct GoldenDonerView: View {
    let action: () -> Void
    @State private var pulse = false

    var body: some View {
        Button(action: action) {
            Text("🥙")
                .font(.system(size: 54))
                .colorMultiply(Color(red: 1, green: 0.85, blue: 0.25))
                .shadow(color: .yellow.opacity(0.9), radius: pulse ? 22 : 10)
                .scaleEffect(pulse ? 1.12 : 0.95)
                .rotationEffect(.degrees(pulse ? 8 : -8))
                .frame(width: 80, height: 80)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

/// Slowly turning light rays behind the big döner.
private struct ShineRays: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
            Canvas { ctx, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                let r = min(size.width, size.height) / 2
                let rays = 14
                for i in 0..<rays {
                    let a = Double(i) / Double(rays) * 2 * .pi + t * 0.25
                    var p = Path()
                    p.move(to: c)
                    p.addArc(center: c, radius: r, startAngle: .radians(a), endAngle: .radians(a + .pi / Double(rays)), clockwise: false)
                    p.closeSubpath()
                    ctx.fill(p, with: .radialGradient(Gradient(colors: [.white.opacity(0.16), .clear]),
                                                      center: c, startRadius: 0, endRadius: r))
                }
            }
        }
    }
}

/// Döner falling in the background, more the faster you make them.
private struct DonerRain: View {
    let count: Int

    var body: some View {
        if count > 0 {
            TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
                Canvas { ctx, size in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    let symbol = ctx.resolve(Text("🥙").font(.system(size: 20)))
                    for i in 0..<count {
                        let seed = Double(i) * 12.9898
                        let x = (sin(seed) * 43758.5453).truncatingRemainder(dividingBy: 1)
                        let speed = 40 + abs(cos(seed * 3.1)) * 60
                        let phase = abs(sin(seed * 7.7)) * 1000
                        let span = size.height + 60
                        let y = (t * speed + phase).truncatingRemainder(dividingBy: span) - 30
                        ctx.opacity = 0.28
                        ctx.draw(symbol, at: CGPoint(x: abs(x) * size.width, y: y))
                    }
                }
            }
            .ignoresSafeArea()
        }
    }
}
