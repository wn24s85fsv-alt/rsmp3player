import SwiftUI

// MARK: - Money

enum CoinCategory: String, Codable, CaseIterable, Identifiable {
    case gambling, games, listening, shop, pet, bonus, boss, levels, exchange, achievements, stocks, bank, lottery, realEstate, crypto, heist
    var id: String { rawValue }

    var label: String {
        switch self {
        case .gambling: return "Gambling"
        case .games: return "Games"
        case .listening: return "Listening"
        case .shop: return "Shop"
        case .pet: return "Pet"
        case .bonus: return "Bonuses"
        case .boss: return "Boss fights"
        case .levels: return "Level ups"
        case .exchange: return "Döner exchange (old)"
        case .achievements: return "Achievements"
        case .stocks: return "Stocks"
        case .bank: return "Bank"
        case .lottery: return "Lottery"
        case .realEstate: return "Real estate"
        case .crypto: return "Crypto"
        case .heist: return "Heists"
        }
    }

    var emoji: String {
        switch self {
        case .gambling: return "🎰"
        case .games: return "🎮"
        case .listening: return "🎧"
        case .shop: return "🛍️"
        case .pet: return "🦊"
        case .bonus: return "🎁"
        case .boss: return "🧅"
        case .levels: return "⭐"
        case .exchange: return "🥙"
        case .achievements: return "🏆"
        case .stocks: return "📈"
        case .bank: return "🏦"
        case .lottery: return "🎟️"
        case .realEstate: return "🏘️"
        case .crypto: return "💹"
        case .heist: return "🦹"
        }
    }

    var color: Color {
        switch self {
        case .gambling: return .purple
        case .games: return .blue
        case .listening: return .pink
        case .shop: return .orange
        case .pet: return Color(red: 0.95, green: 0.5, blue: 0.15)
        case .bonus: return .green
        case .boss: return .red
        case .levels: return .yellow
        case .exchange: return .brown
        case .achievements: return .mint
        case .stocks: return .teal
        case .bank: return .indigo
        case .lottery: return .cyan
        case .realEstate: return Color(red: 0.6, green: 0.45, blue: 0.3)
        case .crypto: return Color(red: 0.95, green: 0.6, blue: 0.1)
        case .heist: return .gray
        }
    }
}

struct CoinTransaction: Codable, Identifiable {
    var id = UUID()
    var date: Date
    var amount: Int          // + income, − spending
    var category: CoinCategory
    var note: String
}

// MARK: - Shop catalogue

enum ShopCategory: String, CaseIterable, Identifiable {
    case pet = "Pet", outfits = "Outfits", skins = "Skins", themes = "Themes", boss = "Boss gear", boosts = "Boosts", secret = "Black market"
    var id: String { rawValue }
    var emoji: String {
        switch self {
        case .pet: return "🍗"
        case .outfits: return "🎩"
        case .skins: return "🎨"
        case .themes: return "🌈"
        case .boss: return "⚔️"
        case .boosts: return "🚀"
        case .secret: return "🕶️"
        }
    }
}

enum EquipSlot: String, Codable {
    case petHead, petFace, petRoom, snakeHead, snakeFood, flappy, clicker, weapon, armor, intro
}

struct ShopItem: Identifiable {
    enum Kind {
        case consumable          // stacks, used up
        case permanent           // bought once
        case equip(EquipSlot)    // bought once, can be worn / selected
    }
    let id: String
    let name: String
    let emoji: String
    /// The catalogue price before the v7.7 price rise.
    let basePrice: Int
    let category: ShopCategory
    let desc: String
    let kind: Kind
    var minLevel = 1
    var hex: String? = nil       // glass colour themes

    /// What it costs now (+15 %).
    var price: Int { Prices.up(basePrice) }

    init(id: String, name: String, emoji: String, price: Int, category: ShopCategory, desc: String, kind: Kind,
         minLevel: Int = 1, hex: String? = nil) {
        self.id = id; self.name = name; self.emoji = emoji; self.basePrice = price
        self.category = category; self.desc = desc; self.kind = kind; self.minLevel = minLevel; self.hex = hex
    }

    var isConsumable: Bool { if case .consumable = kind { return true }; return false }
    var slot: EquipSlot? { if case .equip(let s) = kind { return s }; return nil }
}

/// What eating something does to the fox.
struct FoodEffect {
    var hunger = 0.0, fun = 0.0, energy = 0.0, hygiene = 0.0, health = 0.0
}

enum Shop {
    static let items: [ShopItem] = {
        var list: [ShopItem] = []
        // Pet food & care
        let food: [(String, String, String, Int, String)] = [
            ("food.doner", "Döner", "🥙", 15, "Hunger +35, fun +5. His favourite."),
            ("food.apple", "Apple", "🍎", 6, "Hunger +12, health +5."),
            ("food.carrot", "Carrot", "🥕", 6, "Hunger +12, health +6."),
            ("food.grapes", "Grapes", "🍇", 9, "Hunger +15, fun +3."),
            ("food.pizza", "Pizza", "🍕", 22, "Hunger +40, fun +8, health −3."),
            ("food.burger", "Burger", "🍔", 25, "Hunger +45, fun +6, health −4."),
            ("food.chicken", "Chicken", "🍗", 30, "Hunger +50, energy +5."),
            ("food.sushi", "Sushi", "🍣", 45, "Hunger +40, health +10, fun +5."),
            ("food.cake", "Cake", "🍰", 35, "Fun +25, hunger +20, health −3."),
            ("food.choc", "Chocolate", "🍫", 12, "Fun +15, hunger +6."),
            ("food.icecream", "Ice cream", "🍦", 16, "Fun +20, hunger +8."),
            ("food.ayran", "Ayran", "🥛", 8, "Hunger +6, energy +8, health +3."),
            ("food.coffee", "Coffee", "☕", 20, "Energy +35, fun +2."),
            ("food.medicine", "Medicine", "💊", 60, "Health +50. Cures being sick."),
            ("food.vitamins", "Vitamins", "🧃", 25, "Health +15, energy +10.")
        ]
        for f in food {
            list.append(ShopItem(id: f.0, name: f.1, emoji: f.2, price: f.3, category: .pet, desc: f.4, kind: .consumable))
        }
        list.append(ShopItem(id: "toy.ball", name: "Tennis ball", emoji: "🎾", price: 120, category: .pet,
                             desc: "Petting your fox gives twice the fun.", kind: .permanent))
        list.append(ShopItem(id: "toy.bed", name: "Fluffy bed", emoji: "🛏️", price: 400, category: .pet,
                             desc: "Your fox recharges energy twice as fast while sleeping.", kind: .permanent, minLevel: 4))
        list.append(ShopItem(id: "toy.bath", name: "Bubble bath", emoji: "🫧", price: 250, category: .pet,
                             desc: "Washing cleans twice as fast.", kind: .permanent, minLevel: 3))

        // Rooms
        let rooms: [(String, String, String, Int, Int)] = [
            ("room.sunset", "Sunset room", "🌅", 300, 2), ("room.forest", "Forest room", "🌲", 450, 4),
            ("room.night", "Night sky room", "🌌", 700, 6), ("room.beach", "Beach room", "🏖️", 900, 8),
            ("room.imbiss", "Imbiss room", "🏪", 1500, 12), ("room.gold", "Golden palace", "🏰", 5000, 20)
        ]
        for r in rooms {
            list.append(ShopItem(id: r.0, name: r.1, emoji: r.2, price: r.3, category: .pet,
                                 desc: "New wallpaper for your fox's home.", kind: .equip(.petRoom), minLevel: r.4))
        }

        // Outfits
        let heads: [(String, String, String, Int, Int)] = [
            ("hat.bow", "Bow", "🎀", 100, 1), ("hat.cap", "Cap", "🧢", 150, 1), ("hat.top", "Top hat", "🎩", 300, 3),
            ("hat.grad", "Graduation cap", "🎓", 400, 5), ("hat.helmet", "Army helmet", "🪖", 350, 4),
            ("hat.headphones", "Headphones", "🎧", 500, 6), ("hat.flower", "Flower", "🌸", 120, 2),
            ("hat.party", "Party hat", "🥳", 250, 3), ("hat.crown", "Crown", "👑", 2500, 15),
            ("hat.halo", "Halo", "😇", 6000, 25)
        ]
        for h in heads {
            list.append(ShopItem(id: h.0, name: h.1, emoji: h.2, price: h.3, category: .outfits,
                                 desc: "Something for your fox's head.", kind: .equip(.petHead), minLevel: h.4))
        }
        let faces: [(String, String, String, Int, Int)] = [
            ("face.glasses", "Glasses", "👓", 120, 1), ("face.sun", "Sunglasses", "🕶️", 250, 2),
            ("face.goggles", "Goggles", "🥽", 200, 3), ("face.monocle", "Monocle", "🧐", 900, 10),
            ("face.mask", "Mask", "😷", 80, 1)
        ]
        for f in faces {
            list.append(ShopItem(id: f.0, name: f.1, emoji: f.2, price: f.3, category: .outfits,
                                 desc: "Something for your fox's face.", kind: .equip(.petFace), minLevel: f.4))
        }

        // Game skins
        let snakeHeads: [(String, String, String, Int, Int)] = [
            ("snake.head.wheel", "Manual wheelchair", "🧑‍🦽", 200, 2), ("snake.head.motor", "Motor wheelchair", "🧑‍🦼", 350, 3),
            ("snake.head.fox", "Fox", "🦊", 500, 5), ("snake.head.snake", "Actual snake", "🐍", 300, 2),
            ("snake.head.rocket", "Rocket", "🚀", 800, 8), ("snake.head.ufo", "UFO", "🛸", 1500, 12)
        ]
        for s in snakeHeads {
            list.append(ShopItem(id: s.0, name: s.1, emoji: s.2, price: s.3, category: .skins,
                                 desc: "Snake head.", kind: .equip(.snakeHead), minLevel: s.4))
        }
        let snakeFood: [(String, String, String, Int, Int)] = [
            ("snake.food.pizza", "Pizza", "🍕", 150, 1), ("snake.food.burrito", "Burrito", "🌯", 150, 1),
            ("snake.food.burger", "Burger", "🍔", 200, 2), ("snake.food.taco", "Taco", "🌮", 200, 2),
            ("snake.food.donut", "Donut", "🍩", 250, 3), ("snake.food.coin", "♿ coin", "🪙", 1000, 10)
        ]
        for s in snakeFood {
            list.append(ShopItem(id: s.0, name: s.1, emoji: s.2, price: s.3, category: .skins,
                                 desc: "What the snake eats.", kind: .equip(.snakeFood), minLevel: s.4))
        }
        let flappy: [(String, String, String, Int, Int)] = [
            ("flappy.fox", "Fox", "🦊", 400, 3), ("flappy.bird", "Bird", "🐦", 200, 1),
            ("flappy.heli", "Helicopter", "🚁", 600, 5), ("flappy.ufo", "UFO", "🛸", 1200, 10),
            ("flappy.dragon", "Dragon", "🐉", 3000, 18)
        ]
        for s in flappy {
            list.append(ShopItem(id: s.0, name: s.1, emoji: s.2, price: s.3, category: .skins,
                                 desc: "Who flies in Flappy.", kind: .equip(.flappy), minLevel: s.4))
        }
        // Themes: exclusive glass colours + intro styles
        let tints: [(String, String, String, Int, Int)] = [
            ("Gold rush", "D4AF37", "👑", 400, 2), ("Toxic", "39FF14", "☢️", 500, 3), ("Blood moon", "8A0303", "🩸", 500, 3),
            ("Galaxy", "4B0082", "🌌", 700, 5), ("Rose gold", "B76E79", "🌹", 600, 4), ("Sakura", "FFB7C5", "🌸", 600, 4),
            ("Deep ocean", "003B5C", "🌊", 800, 6), ("Neon pink", "FF10F0", "💖", 900, 7), ("Sunset", "FF5E3A", "🌅", 900, 7),
            ("Emerald", "046307", "💚", 1200, 9), ("Ice queen", "A5F2F3", "🧊", 1500, 11), ("Döner brown", "8B5A2B", "🥙", 2000, 14),
            ("Royal purple", "7851A9", "👑", 3500, 20), ("Pure light", "FFFDE7", "✨", 8000, 30)
        ]
        for t in tints {
            list.append(ShopItem(id: "tint.\(t.1)", name: t.0, emoji: t.2, price: t.3, category: .themes,
                                 desc: "Exclusive Liquid Glass colour. Shows up in Settings › Themes.",
                                 kind: .permanent, minLevel: t.4, hex: t.1))
        }
        let intros: [(String, String, String, Int, Int)] = [
            ("intro.rounded", "Rounded intro", "🔵", 300, 2), ("intro.mono", "Typewriter intro", "⌨️", 400, 3),
            ("intro.bold", "Bold intro", "🅱️", 400, 3), ("intro.gold", "Golden intro", "🏆", 1500, 10),
            ("intro.rainbow", "Rainbow intro", "🌈", 3000, 16)
        ]
        for i in intros {
            list.append(ShopItem(id: i.0, name: i.1, emoji: i.2, price: i.3, category: .themes,
                                 desc: "New look for the \"welcome back.\" intro.", kind: .equip(.intro), minLevel: i.4))
        }

        // Boss gear
        let weapons: [(String, String, String, Int, Int, String)] = [
            ("weapon.sauce", "Sauce cannon", "🧴", 800, 5, "Hits 60 % harder."),
            ("weapon.chili", "Chili spreader", "🌶️", 2000, 7, "Shoots three at once."),
            ("weapon.ayran", "Ayran laser", "🥛", 5000, 10, "Super fast, goes through everything."),
            ("weapon.knife", "Knife storm", "🔪", 12000, 15, "Five knives at once, hits hard.")
        ]
        for w in weapons {
            list.append(ShopItem(id: w.0, name: w.1, emoji: w.2, price: w.3, category: .boss,
                                 desc: w.5, kind: .equip(.weapon), minLevel: w.4))
        }
        let armor: [(String, String, String, Int, Int, String)] = [
            ("armor.shield", "Pita shield", "🛡️", 1000, 5, "+1 heart."),
            ("armor.helmet", "Onion-proof helmet", "⛑️", 2500, 8, "+2 hearts."),
            ("armor.vest", "Garlic-proof vest", "🦺", 6000, 12, "+3 hearts.")
        ]
        for a in armor {
            list.append(ShopItem(id: a.0, name: a.1, emoji: a.2, price: a.3, category: .boss,
                                 desc: a.5, kind: .equip(.armor), minLevel: a.4))
        }
        list.append(ShopItem(id: "boss.potion", name: "Health potion", emoji: "🧪", price: 150, category: .boss,
                             desc: "Heals 2 hearts during a boss fight.", kind: .consumable, minLevel: 5))
        list.append(ShopItem(id: "boss.bomb", name: "Garlic bomb", emoji: "💣", price: 300, category: .boss,
                             desc: "Clears every bullet and hits the boss hard.", kind: .consumable, minLevel: 5))
        list.append(ShopItem(id: "boss.slow", name: "Slow-mo", emoji: "⏱️", price: 250, category: .boss,
                             desc: "Everything slows down for 6 seconds.", kind: .consumable, minLevel: 5))

        // Boosts
        list.append(ShopItem(id: "boost.xp", name: "XP potion", emoji: "🧬", price: 500, category: .boosts,
                             desc: "Double XP for 30 minutes.", kind: .consumable, minLevel: 3))
        list.append(ShopItem(id: "boost.coins", name: "Coin magnet", emoji: "🧲", price: 600, category: .boosts,
                             desc: "Double coins from listening for 1 hour.", kind: .consumable, minLevel: 3))
        list.append(ShopItem(id: "boost.lucky", name: "Lucky clover", emoji: "🍀", price: 1500, category: .boosts,
                             desc: "Your next 10 gambling wins pay 10 % more.", kind: .consumable, minLevel: 6))
        return list
    }()

    static func item(_ id: String) -> ShopItem? { everything.first { $0.id == id } }

    static let foodEffects: [String: FoodEffect] = [
        "food.doner": .init(hunger: 35, fun: 5), "food.apple": .init(hunger: 12, health: 5),
        "food.carrot": .init(hunger: 12, health: 6), "food.grapes": .init(hunger: 15, fun: 3),
        "food.pizza": .init(hunger: 40, fun: 8, health: -3), "food.burger": .init(hunger: 45, fun: 6, health: -4),
        "food.chicken": .init(hunger: 50, energy: 5), "food.sushi": .init(hunger: 40, fun: 5, health: 10),
        "food.cake": .init(hunger: 20, fun: 25, health: -3), "food.choc": .init(hunger: 6, fun: 15),
        "food.icecream": .init(hunger: 8, fun: 20), "food.ayran": .init(hunger: 6, energy: 8, health: 3),
        "food.coffee": .init(fun: 2, energy: 35), "food.medicine": .init(health: 50),
        "food.vitamins": .init(energy: 10, health: 15),
        "food.golden": .init(hunger: 40, fun: 40, energy: 40, hygiene: 40, health: 40),
        "food.phoenix": .init(energy: 100, health: 100)
    ]
}

// MARK: - Achievements across the whole app

struct AppAchievement: Identifiable {
    let id: String
    let name: String
    let desc: String
    let emoji: String
    let reward: Int
    let check: @MainActor (Economy) -> Bool
}

enum AppAchievements {
    @MainActor static let all: [AppAchievement] = {
        var list: [AppAchievement] = []
        let levels: [(Int, String, String)] = [
            (2, "Baby steps", "👶"), (5, "Getting somewhere", "🚶"), (10, "Double digits", "🔟"),
            (15, "Regular", "🧍"), (20, "Veteran", "🎖️"), (25, "Quarter century", "🥈"),
            (30, "Tycoon", "💼"), (40, "Sensei", "🥋"), (50, "Döner god", "🔱"), (75, "Legend", "🐐"), (100, "Eternal habibi", "♾️")
        ]
        for (lv, name, e) in levels {
            list.append(.init(id: "lvl.\(lv)", name: name, desc: "Reach level \(lv).", emoji: e, reward: lv * 40,
                              check: { $0.level >= lv }))
        }
        let rich: [(Int, String, String)] = [(1_000, "Pocket money", "💵"), (10_000, "Saver", "🏦"),
                                             (100_000, "Rich", "💰"), (1_000_000, "Millionaire", "🤑")]
        for (n, name, e) in rich {
            list.append(.init(id: "rich.\(n)", name: name, desc: "Have \(n.formatted()) ♿ coins at once.", emoji: e,
                              reward: n / 20, check: { $0.balance >= n }))
        }
        let counters: [(String, Double, String, String, String, Int)] = [
            ("bets", 1, "First bet", "Place your first bet.", "🎲", 25),
            ("bets", 100, "Gambler", "Place 100 bets.", "🃏", 300),
            ("bets", 1000, "Addicted", "Place 1,000 bets. Maybe take a break.", "🎰", 1500),
            ("betWins", 50, "Lucky streak", "Win 50 bets.", "🍀", 400),
            ("bigWin", 1000, "Big win", "Win 1,000 coins in a single bet.", "💥", 500),
            ("bigWin", 10000, "Jackpot energy", "Win 10,000 coins in a single bet.", "🌟", 2000),
            ("bigLoss", 1000, "Ouch", "Lose 1,000 coins in a single bet.", "📉", 100),
            ("gamesPlayed", 50, "Player", "Play 50 rounds of anything.", "🕹️", 150),
            ("gamesPlayed", 500, "No life", "Play 500 rounds of anything.", "👾", 800),
            ("petFeeds", 10, "Fox feeder", "Feed your fox 10 times.", "🥙", 100),
            ("petFeeds", 100, "Personal chef", "Feed your fox 100 times.", "👨‍🍳", 600),
            ("petWashes", 20, "Squeaky clean", "Wash your fox 20 times.", "🧼", 200),
            ("petPets", 100, "Good boy", "Pet your fox 100 times.", "🫶", 250),
            ("bossKills", 1, "Onion slayer", "Beat the giant onion.", "🧅", 500),
            ("bossTier3", 1, "Zwiebel Supreme", "Beat the final boss.", "👑", 5000),
            ("bossNoHit", 1, "Untouchable", "Beat a boss without getting hit.", "🦸", 2500),
            ("diaryEntries", 1, "Dear diary", "Write your first diary entry.", "📔", 50),
            ("diaryEntries", 30, "Storyteller", "Write 30 diary entries.", "📚", 600),
            ("pinnedSongs", 10, "Soundtrack of my life", "Pin 10 songs in your diary.", "📌", 300),
            ("minutes", 600, "10 hours", "Listen to 10 hours of music.", "🎧", 300),
            ("minutes", 6000, "100 hours", "Listen to 100 hours of music.", "🎶", 2500),
            ("shopBuys", 10, "Customer", "Buy 10 things in the shop.", "🛒", 150),
            ("shopBuys", 100, "Shopaholic", "Buy 100 things in the shop.", "🛍️", 1000),
            ("dailyStreak", 7, "One week", "Claim the daily bonus 7 days in a row.", "📅", 500),
            ("dailyStreak", 30, "Loyal", "Claim the daily bonus 30 days in a row.", "💎", 3000),
            ("snakeCoins", 100, "Snake charmer", "Earn 100 coins in Snake.", "🐍", 200),
            ("flappyCoins", 100, "Frequent flyer", "Earn 100 coins in Flappy.", "✈️", 200),
            ("russianSurvived", 20, "Nine lives", "Survive Russian roulette 20 times.", "😮‍💨", 400),
            ("doubleStreak", 8, "Greedy", "Double 8 times in a row and cash out.", "🤑", 800),
            ("propertiesBought", 1, "Landlord", "Buy your first property.", "🏘️", 300),
            ("propertiesBought", 8, "Monopoly", "Own every kind of property.", "🎩", 25000),
            ("cryptoBest", 1000, "To the moon", "Make 1,000 coins on one crypto sale.", "🌕", 500),
            ("heists", 1, "Smooth criminal", "Pull off your first heist.", "🦹", 400),
            ("heists", 10, "Ocean's ten", "Pull off 10 heists.", "💼", 3000),
            ("duelsWon", 1, "Onion crusher", "Beat Zwiebel Zoran in a weekly duel.", "🥊", 800),
            ("keysFound", 5, "Treasure hunter", "Find the black market key 5 times.", "🗝️", 1000),
            ("towerTop", 1, "Top of the tower", "Reach the top of the onion tower.", "🗼", 500),
            ("royalFlush", 1, "Royal flush", "Hit a royal flush in video poker.", "👑", 3000),
            ("rushOrders", 100, "Döner chef", "Serve 100 orders in Döner rush.", "🧑‍🍳", 500),
            ("memoryPerfect", 1, "Photographic memory", "Clear cover memory in 8 moves.", "🧠", 800),
            ("safesCracked", 10, "Safecracker", "Crack 10 safes in the lock picker.", "🔐", 600),
            ("hoopStreak", 10, "On fire", "Score 10 baskets in a row.", "🏀", 600),
            ("dropLines", 100, "Line chef", "Clear 100 lines in Döner drop.", "🧱", 600),
            ("questsDone", 50, "Mission maniac", "Finish 50 missions or challenges.", "🎯", 2000)
        ]
        for c in counters {
            list.append(.init(id: "cnt.\(c.0).\(Int(c.1))", name: c.2, desc: c.3, emoji: c.4, reward: c.5,
                              check: { ($0.counters[c.0] ?? 0) >= c.1 }))
        }
        return list
    }()
}

// MARK: - Store

@MainActor
final class Economy: ObservableObject {
    static let shared = Economy()

    struct Saved: Codable {
        var balance = 500
        var history: [CoinTransaction] = []
        var xp = 0
        var items: [String: Int] = [:]
        var equipped: [String: String] = [:]
        var achievements: [String] = []
        var counters: [String: Double] = [:]
        var lastDaily: String?
        var dailyStreak = 0
        var lastWelfare: Date?
        var xpBoostUntil: Date?
        var coinBoostUntil: Date?
        var luckyWins = 0
        var bossBeaten = 0
        var listeningSeconds = 0.0
        var pendingFrenzy = false
    }

    @Published private(set) var s: Saved
    @Published var toast: String?
    @Published var levelUp: Int?

    private var saveTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?

    private static let url: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("economy.json")
    }()

    init() {
        if let data = try? Data(contentsOf: Self.url), let saved = try? JSONDecoder().decode(Saved.self, from: data) {
            s = saved
        } else {
            s = Saved()
            s.history = [CoinTransaction(date: Date(), amount: 500, category: .bonus, note: "Welcome gift")]
            s.items = ["food.doner": 3, "food.apple": 2]
        }
        refundRemovedItems()
        freshStartOnce()
    }

    /// One-time wipe of the wallet, history, level, items and achievements.
    private func freshStartOnce() {
        let key = "economy.freshStart.1"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        s = Saved()
        s.history = [CoinTransaction(date: Date(), amount: 500, category: .bonus, note: "Welcome gift")]
        s.items = ["food.doner": 3, "food.apple": 2]
        save()
    }

    /// Clicker skins and Frenzy cans were removed from the shop: give the coins back.
    private func refundRemovedItems() {
        let removed: [String: Int] = ["clicker.burrito": 300, "clicker.pizza": 300, "clicker.burger": 500,
                                      "clicker.fox": 800, "boost.frenzy": 400]
        var refund = 0
        for (id, price) in removed {
            if let n = s.items[id], n > 0 { refund += n * price }
            s.items[id] = nil
        }
        if s.equipped["clicker"] != nil { s.equipped["clicker"] = nil }
        if s.pendingFrenzy { refund += 400; s.pendingFrenzy = false }
        if refund > 0 {
            s.balance += refund
            s.history.insert(CoinTransaction(date: Date(), amount: refund, category: .shop, note: "Refund: removed clicker items"), at: 0)
            save()
        }
    }

    // MARK: Reading

    var balance: Int { s.balance }
    var history: [CoinTransaction] { s.history }
    var counters: [String: Double] { s.counters }
    var unlocked: Set<String> { Set(s.achievements) }

    static func xpNeeded(forLevel level: Int) -> Int { 100 + (level - 1) * 60 }
    /// Share of XP you actually get (v7.7: leveling is harder).
    static let xpRate = 0.6

    var level: Int {
        var lv = 1, rest = s.xp
        while rest >= Self.xpNeeded(forLevel: lv) { rest -= Self.xpNeeded(forLevel: lv); lv += 1 }
        return lv
    }

    /// XP inside the current level and how much the level needs.
    var levelProgress: (have: Int, need: Int) {
        var lv = 1, rest = s.xp
        while rest >= Self.xpNeeded(forLevel: lv) { rest -= Self.xpNeeded(forLevel: lv); lv += 1 }
        return (rest, Self.xpNeeded(forLevel: lv))
    }

    var totalXP: Int { s.xp }

    static let ranks: [(Int, String, String)] = [
        (1, "Imbiss trainee", "🧽"), (5, "Sauce apprentice", "🧴"), (10, "Döner cutter", "🔪"),
        (15, "Spit master", "🍖"), (20, "Imbiss owner", "🏪"), (25, "Kebab baron", "🎩"),
        (30, "Döner tycoon", "💼"), (40, "Sauce sensei", "🥋"), (50, "Döner god", "🔱"),
        (75, "♿ Legend", "🐐"), (100, "Eternal habibi", "♾️")
    ]

    var rank: (name: String, emoji: String) {
        let r = Self.ranks.last { level >= $0.0 } ?? Self.ranks[0]
        return (r.1, r.2)
    }

    var nextRank: (level: Int, name: String)? {
        Self.ranks.first { $0.0 > level }.map { ($0.0, $0.1) }
    }

    var xpBoosted: Bool { (s.xpBoostUntil ?? .distantPast) > Date() }
    var coinBoosted: Bool { (s.coinBoostUntil ?? .distantPast) > Date() }

    func quantity(_ id: String) -> Int { s.items[id] ?? 0 }
    func owns(_ id: String) -> Bool { quantity(id) > 0 }
    func equipped(_ slot: EquipSlot) -> String? { s.equipped[slot.rawValue] }
    func equippedItem(_ slot: EquipSlot) -> ShopItem? { equipped(slot).flatMap(Shop.item) }

    /// Emoji for a skin slot, or the default.
    func skin(_ slot: EquipSlot, default fallback: String) -> String {
        equippedItem(slot)?.emoji ?? fallback
    }

    var ownedTints: [ShopItem] { Shop.everything.filter { $0.hex != nil && owns($0.id) } }

    var canClaimDaily: Bool { s.lastDaily != StatsStore.dayKey(Date()) }

    var nextDailyAmount: Int {
        let yesterday = StatsStore.dayKey(Date().addingTimeInterval(-24 * 3600))
        let streak = s.lastDaily == yesterday ? s.dailyStreak + 1 : 1
        return min(300, 50 + (streak - 1) * 25)
    }

    var dailyStreak: Int { s.dailyStreak }

    var canClaimWelfare: Bool {
        balance < 25 && (s.lastWelfare ?? .distantPast).addingTimeInterval(6 * 3600) < Date()
    }

    var bossBeaten: Int { s.bossBeaten }
    var luckyWinsLeft: Int { s.luckyWins }

    // MARK: Money

    func earn(_ amount: Int, _ category: CoinCategory, _ note: String) {
        guard amount > 0 else { return }
        s.balance += amount
        record(amount, category, note)
        if category == .games {
            Quests.shared.skillCoins(amount)
            DuelStore.shared.earned(amount, note: note)
        }
        checkAchievements()
        save()
    }

    @discardableResult
    func spend(_ amount: Int, _ category: CoinCategory, _ note: String) -> Bool {
        guard amount > 0 else { return true }
        guard s.balance >= amount else {
            show("Not enough ♿ coins")
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            return false
        }
        s.balance -= amount
        record(-amount, category, note)
        save()
        return true
    }

    private func record(_ amount: Int, _ category: CoinCategory, _ note: String) {
        // listening income is kept as one line per day
        if category == .listening, let i = s.history.prefix(60).firstIndex(where: {
            $0.category == .listening && StatsStore.dayKey($0.date) == StatsStore.dayKey(Date())
        }) {
            s.history[i].amount += amount
            s.history[i].date = Date()
            let tx = s.history.remove(at: i)
            s.history.insert(tx, at: 0)
            return
        }
        s.history.insert(CoinTransaction(date: Date(), amount: amount, category: category, note: note), at: 0)
        if s.history.count > 1500 { s.history.removeLast(s.history.count - 1500) }
    }

    /// Takes the stake for a gambling round. False if you can't afford it.
    func bet(_ amount: Int, game: String) -> Bool {
        guard spend(amount, .gambling, "\(game) bet") else { return false }
        Quests.shared.betPlaced(amount, game: game)
        count("bets")
        count("gamesPlayed")
        addXP(2 + min(20, amount / 100), "Gambling")
        return true
    }

    /// Pays out a gambling win (total returned, including the stake).
    func payout(_ total: Int, bet: Int, game: String) {
        var total = total
        // house luck: every win pays 5 % more (refunds stay the same)
        if total > bet { total = Int((Double(total) * Luck.payBoost).rounded()) }
        if total > bet, s.luckyWins > 0 {
            total += Int(Double(total - bet) * 0.1)
            s.luckyWins -= 1
        }
        if total > 0 { earn(total, .gambling, total > bet ? "\(game) win" : "\(game) refund") }
        Quests.shared.paidOut(total, bet: bet)
        let profit = total - bet
        if profit > 0 {
            count("betWins")
            setMax("bigWin", Double(profit))
            addXP(5 + min(50, profit / 50), "Gambling")
        }
    }

    func lost(_ bet: Int) {
        setMax("bigLoss", Double(bet))
        let nets = UserDefaults.standard.integer(forKey: "safetyNet")
        if nets > 0, bet >= 2 {
            UserDefaults.standard.set(nets - 1, forKey: "safetyNet")
            earn(bet / 2, .gambling, "Safety net (half back)")
            show("🪂 Safety net: \(bet / 2) coins back")
        }
    }

    // MARK: XP

    func addXP(_ amount: Int, _ source: String) {
        guard amount > 0 else { return }
        let before = level
        // harder leveling (v7.7): 40 % less XP. Levels you already have stay. The leftover
        // fraction is carried over so small gains (1–2 XP) still add up.
        let raw = Double(amount * (xpBoosted ? 2 : 1)) * Self.xpRate + s.counters["xp.carry", default: 0]
        let gained = Int(raw)
        s.counters["xp.carry"] = raw - Double(gained)
        s.xp += gained
        s.counters["xp.\(source)", default: 0] += Double(amount)
        let after = level
        if after > before {
            var reward = 0
            for lv in (before + 1)...after { reward += lv * 50 }
            s.balance += reward
            record(reward, .levels, "Reached level \(after)")
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { levelUp = after }
        }
        checkAchievements()
        save()
    }

    /// One round of any game played.
    func played(_ game: String, won: Bool = false) {
        Quests.shared.round(game)
        count("gamesPlayed")
        addXP(won ? 15 : 5, "Games")
    }

    // MARK: Counters & achievements

    func count(_ key: String, by amount: Double = 1) {
        s.counters[key, default: 0] += amount
        Quests.shared.counter(key, amount)
        checkAchievements()
        save()
    }

    func setMax(_ key: String, _ value: Double) {
        if value > (s.counters[key] ?? 0) { s.counters[key] = value }
        checkAchievements()
        save()
    }

    func checkAchievements() {
        var have = Set(s.achievements)
        var reward = 0
        var newest: AppAchievement?
        for a in AppAchievements.all where !have.contains(a.id) && a.check(self) {
            have.insert(a.id)
            s.achievements.append(a.id)
            reward += a.reward
            newest = a
            s.history.insert(CoinTransaction(date: Date(), amount: a.reward, category: .achievements, note: a.name), at: 0)
        }
        if let newest {
            s.balance += reward
            show("\(newest.emoji) \(newest.name)  +\(reward) ♿")
        }
    }

    // MARK: Daily & welfare

    func claimDaily() {
        guard canClaimDaily else { return }
        let amount = nextDailyAmount
        let yesterday = StatsStore.dayKey(Date().addingTimeInterval(-24 * 3600))
        s.dailyStreak = s.lastDaily == yesterday ? s.dailyStreak + 1 : 1
        s.lastDaily = StatsStore.dayKey(Date())
        setMax("dailyStreak", Double(s.dailyStreak))
        earn(amount, .bonus, "Daily bonus (day \(s.dailyStreak))")
        addXP(20, "Daily")
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    func claimWelfare() {
        guard canClaimWelfare else { return }
        s.lastWelfare = Date()
        earn(150, .bonus, "Emergency döner fund")
    }

    // MARK: Listening (called by the player every few seconds)

    func listened(seconds: Double) {
        s.listeningSeconds += seconds
        guard s.listeningSeconds >= 60 else { return }
        let minutes = Int(s.listeningSeconds / 60)
        s.listeningSeconds -= Double(minutes) * 60
        let coins = minutes * (coinBoosted ? 2 : 1)
        s.balance += coins
        record(coins, .listening, "Listening to music")
        s.counters["minutes", default: 0] += Double(minutes)
        Quests.shared.listenedMinutes(minutes)
        addXP(minutes * 2, "Listening")
    }

    // MARK: Shop

    func buy(_ item: ShopItem) -> Bool {
        guard level >= item.minLevel else { show("Unlocks at level \(item.minLevel)"); return false }
        if !item.isConsumable, owns(item.id) { return false }
        guard spend(item.price, .shop, item.name) else { return false }
        s.items[item.id, default: 0] += 1
        count("shopBuys")
        addXP(max(2, item.price / 100), "Shop")
        if let slot = item.slot { s.equipped[slot.rawValue] = item.id }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        save()
        return true
    }

    func equip(_ item: ShopItem?, slot: EquipSlot) {
        if let item {
            guard owns(item.id) else { return }
            s.equipped[slot.rawValue] = item.id
        } else {
            s.equipped[slot.rawValue] = nil
        }
        save()
    }

    /// Free items (events, rewards).
    func grant(_ id: String, _ n: Int = 1) {
        s.items[id, default: 0] += n
        save()
    }

    func addLuckyWins(_ n: Int) {
        s.luckyWins += n
        save()
    }

    /// Uses up one consumable. False if you have none.
    func consume(_ id: String) -> Bool {
        guard quantity(id) > 0 else { return false }
        s.items[id, default: 0] -= 1
        save()
        return true
    }

    func useBoost(_ id: String) {
        guard consume(id) else { return }
        switch id {
        case "boost.xp": s.xpBoostUntil = max(s.xpBoostUntil ?? Date(), Date()).addingTimeInterval(30 * 60)
        case "boost.coins": s.coinBoostUntil = max(s.coinBoostUntil ?? Date(), Date()).addingTimeInterval(3600)
        case "boost.lucky": s.luckyWins += 10
        case "boost.golden": s.luckyWins += 25
        case "boost.megaxp": s.xpBoostUntil = max(s.xpBoostUntil ?? Date(), Date()).addingTimeInterval(3 * 3600)
        case "boost.safety":
            UserDefaults.standard.set(UserDefaults.standard.integer(forKey: "safetyNet") + 5, forKey: "safetyNet")
        default: break
        }
        show("Boost active!")
        save()
    }

    // MARK: Boss

    func bossWon(tier: Int, reward: Int, xp: Int) {
        let first = tier > s.bossBeaten
        if first { s.bossBeaten = tier }
        count("bossKills")
        if tier >= 3 { count("bossTier3") }
        earn(first ? reward : reward / 3, .boss, first ? "Beat boss tier \(tier)" : "Beat boss tier \(tier) again")
        addXP(first ? xp : xp / 3, "Boss")
    }

    // MARK: UI helpers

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
        CloudSync.shared.touch("economy")
        saveTask?.cancel()
        let snapshot = s
        let url = Self.url
        saveTask = Task.detached(priority: .utility) {
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled, let data = try? JSONEncoder().encode(snapshot) else { return }
            try? data.write(to: url, options: .atomic)
        }
    }

    // MARK: Stats for the wallet

    func income(since date: Date) -> Int {
        s.history.filter { $0.date >= date && $0.amount > 0 }.reduce(0) { $0 + $1.amount }
    }

    func spending(since date: Date) -> Int {
        -s.history.filter { $0.date >= date && $0.amount < 0 }.reduce(0) { $0 + $1.amount }
    }

    /// Last 7 days: (label, income, spending)
    var lastWeek: [(label: String, income: Int, spending: Int)] {
        let cal = Calendar.current
        let fmt = DateFormatter()
        fmt.dateFormat = "EEE"
        return (0..<7).reversed().map { back in
            let day = cal.startOfDay(for: Date().addingTimeInterval(Double(-back) * 86400))
            let next = day.addingTimeInterval(86400)
            let txs = s.history.filter { $0.date >= day && $0.date < next }
            let inc = txs.filter { $0.amount > 0 }.reduce(0) { $0 + $1.amount }
            let sp = -txs.filter { $0.amount < 0 }.reduce(0) { $0 + $1.amount }
            return (fmt.string(from: day), inc, sp)
        }
    }

    func totals(income: Bool) -> [(CoinCategory, Int)] {
        var sums: [CoinCategory: Int] = [:]
        for tx in s.history where (income ? tx.amount > 0 : tx.amount < 0) {
            sums[tx.category, default: 0] += abs(tx.amount)
        }
        return sums.sorted { $0.value > $1.value }.map { ($0.key, $0.value) }
    }

    var gamblingNet: Int {
        s.history.filter { $0.category == .gambling }.reduce(0) { $0 + $1.amount }
    }
}

// MARK: - Small shared views

/// The ♿ coin from the coin flip, small.
struct CoinIcon: View {
    var size: CGFloat = 18
    var body: some View { CoinFace(heads: true, size: size) }
}

/// The v7.7 price rise: everything you buy costs 15 % more.
enum Prices {
    static let factor = 1.15
    static func up(_ n: Int) -> Int { Int((Double(n) * factor).rounded()) }
}

/// House luck for every gambling game (v7.7): wins pay 5 % more (in `Economy.payout`) and
/// every win is about 10 % more likely. A chance p becomes min(p × 1.1, 1 − (1 − p) / 1.1):
/// 10 % more likely to win, or 10 % less likely to lose, whichever is smaller (so near-sure wins
/// don't become free money).
enum Luck {
    static let payBoost = 1.05
    static let winBoost = 1.10

    static func chance(_ p: Double) -> Double {
        guard p > 0 else { return 0 }
        guard p < 1 else { return 1 }
        return min(p * winBoost, 1 - (1 - p) / winBoost)
    }

    /// A win with the boosted chance.
    static func win(_ p: Double) -> Bool {
        Double.random(in: 0..<1, using: &secureRandom) < chance(p)
    }

    /// After a round came out as a loss: true when the round should be rolled once more.
    /// The re-roll wins with p again, so overall the win chance goes from p to chance(p).
    static func retry(_ p: Double) -> Bool {
        guard p > 0, p < 1 else { return false }
        let r = min(1, (chance(p) - p) / (p * (1 - p)))
        return Double.random(in: 0..<1, using: &secureRandom) < r
    }

    /// After a round came out as a loss: true when luck turns it into a win, so that overall
    /// the win chance goes from p to chance(p). Then pick a winning outcome instead.
    static func rescue(_ p: Double) -> Bool {
        guard p > 0, p < 1 else { return false }
        let q = (chance(p) - p) / (1 - p)
        return Double.random(in: 0..<1, using: &secureRandom) < q
    }
}

/// The ♿ coin as a picture, for places that only take text or images (Canvas, emoji strings).
/// Rule: the app never shows the 🪙 emoji; every coin is this asset.
@MainActor
enum CoinGlyph {
    private static var cache: [Int: UIImage] = [:]

    static func image(_ size: CGFloat) -> UIImage {
        let key = Int(size.rounded())
        if let hit = cache[key] { return hit }
        let renderer = ImageRenderer(content: CoinFace(heads: true, size: CGFloat(key)))
        renderer.scale = 3
        let img = renderer.uiImage ?? UIImage()
        cache[key] = img
        return img
    }

    /// Text where every 🪙 is swapped for the ♿ coin.
    static func text(_ string: String, size: CGFloat = 17) -> Text {
        let parts = string.components(separatedBy: "🪙")
        var result = Text(parts[0])
        for part in parts.dropFirst() {
            let coin = Text(Image(uiImage: image(size))).baselineOffset(-size * 0.15)
            result = Text("\(result)\(coin)\(part)")
        }
        return result
    }
}

struct CoinAmount: View {
    let amount: Int
    var size: CGFloat = 16
    var signed = false

    var body: some View {
        HStack(spacing: 5) {
            CoinIcon(size: size + 2)
            Text((signed && amount > 0 ? "+" : "") + amount.formatted())
                .font(.system(size: size, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
        }
    }
}

/// Balance + stake chips. Used by every gambling game.
struct BetBar: View {
    @Binding var bet: Int
    var disabled = false
    @ObservedObject private var eco = Economy.shared

    private let chips = [10, 50, 100, 500, 1000, 5000]

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                CoinAmount(amount: eco.balance)
                Spacer()
                Text("bet").font(.caption).foregroundStyle(.secondary)
                CoinAmount(amount: bet, size: 15)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(chips.filter { $0 <= max(10, eco.balance) }, id: \.self) { c in
                        chip("\(c >= 1000 ? "\(c / 1000)k" : "\(c)")", selected: bet == c) { bet = c }
                    }
                    chip("½", selected: false) { bet = max(10, bet / 2) }
                    chip("×2", selected: false) { bet = min(max(10, eco.balance), bet * 2) }
                    chip("All in", selected: bet == eco.balance && eco.balance > 0) { bet = max(10, eco.balance) }
                }
                .padding(.vertical, 2)
            }
        }
        .padding(12)
        .themedSurface(cornerRadius: 18)
        .disabled(disabled)
        .opacity(disabled ? 0.55 : 1)
        .onAppear { clamp() }
        .onChange(of: eco.balance) { _, _ in clamp() }
    }

    private func clamp() {
        if bet > eco.balance { bet = max(10, min(bet, eco.balance)) }
        if bet < 10 { bet = 10 }
    }

    private func chip(_ label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            Text(label)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(Color.white.opacity(selected ? 0.25 : 0.08), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.yellow.opacity(selected ? 0.8 : 0), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }
}

/// Top banner for economy messages and level ups, shown over the games screen.
struct EconomyOverlay: View {
    @ObservedObject private var eco = Economy.shared

    var body: some View {
        ZStack(alignment: .top) {
            if let toast = eco.toast {
                Text(toast)
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .themedSurface(cornerRadius: 20)
                    .padding(.top, 58)
                    .padding(.horizontal, 30)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
            if let lv = eco.levelUp {
                LevelUpCard(level: lv) { withAnimation(.easeInOut(duration: 0.3)) { eco.levelUp = nil } }
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                    .zIndex(2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private struct LevelUpCard: View {
    let level: Int
    let onClose: () -> Void
    @State private var glow = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea().onTapGesture(perform: onClose)
            VStack(spacing: 14) {
                Text("LEVEL UP")
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .tracking(4)
                    .foregroundStyle(.yellow)
                Text("\(level)")
                    .font(.system(size: 96, weight: .black, design: .rounded))
                    .shadow(color: .yellow.opacity(glow ? 0.9 : 0.3), radius: glow ? 30 : 10)
                let rank = Economy.ranks.last { level >= $0.0 }
                if let rank, rank.0 == level {
                    Text("New rank: \(rank.2) \(rank.1)").font(.headline)
                }
                HStack(spacing: 6) {
                    Text("+").font(.headline)
                    CoinAmount(amount: level * 50, size: 20)
                }
                let unlocks = Shop.items.filter { $0.minLevel == level }
                if !unlocks.isEmpty {
                    CoinGlyph.text("New in the shop: " + unlocks.prefix(6).map(\.emoji).joined(separator: " "))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Button("Nice", action: onClose)
                    .font(.headline)
                    .padding(.horizontal, 40)
                    .padding(.vertical, 12)
                    .background { LiquidGlassBackground(cornerRadius: 22, tint: .yellow, strong: true) }
                    .foregroundStyle(.black)
                    .buttonStyle(PlopButtonStyle())
            }
            .padding(30)
            .themedSurface(cornerRadius: 32)
            .padding(30)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { glow = true }
        }
    }
}

// MARK: - Skill game pay (v8.1)

/// How much skill games pay. Games that used to pay 100 per thing now pay `big`;
/// every other skill game pays `boost` times its old amount.
enum GamePay {
    nonisolated static let big = 25_000
    nonisolated static let boost = 70
}

// MARK: - Cloud sync (CloudSync.swift)

extension Economy {
    func syncData() -> Data? { try? JSONEncoder().encode(s) }

    /// Takes over the save from another device. Returns it re-encoded, or nil if it doesn't decode.
    func applySynced(_ data: Data) -> Data? {
        guard let new = try? JSONDecoder().decode(Saved.self, from: data) else { return nil }
        s = new
        save()
        return try? JSONEncoder().encode(new)
    }
}
