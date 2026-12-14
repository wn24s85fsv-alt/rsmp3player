import SwiftUI

extension Notification.Name {
    static let openSecretShop = Notification.Name("openSecretShop")
}

// MARK: - Items only sold in the black market

extension Shop {
    static let secretItems: [ShopItem] = [
        ShopItem(id: "food.golden", name: "Golden döner", emoji: "🥙✨", price: 400, category: .secret,
                 desc: "Every need +40. Your fox will never forget this.", kind: .consumable),
        ShopItem(id: "food.phoenix", name: "Phoenix feather", emoji: "🪶", price: 1500, category: .secret,
                 desc: "Health and energy to 100. Cures anything.", kind: .consumable),
        ShopItem(id: "hat.diamond", name: "Diamond", emoji: "💎", price: 8000, category: .secret,
                 desc: "A diamond for your fox's head.", kind: .equip(.petHead)),
        ShopItem(id: "hat.rainbow", name: "Rainbow", emoji: "🌈", price: 5000, category: .secret,
                 desc: "Your fox, but fabulous.", kind: .equip(.petHead)),
        ShopItem(id: "hat.fire", name: "Hellfire", emoji: "🔥", price: 6000, category: .secret,
                 desc: "Hot head. Literally.", kind: .equip(.petHead)),
        ShopItem(id: "face.robot", name: "Robot face", emoji: "🤖", price: 4000, category: .secret,
                 desc: "Beep boop habibi.", kind: .equip(.petFace)),
        ShopItem(id: "face.clown", name: "Clown nose", emoji: "🤡", price: 1500, category: .secret,
                 desc: "For when your fox gambles too much.", kind: .equip(.petFace)),
        ShopItem(id: "room.void", name: "The Void", emoji: "🕳️", price: 7000, category: .secret,
                 desc: "A room with nothing in it. Except your fox.", kind: .equip(.petRoom)),
        ShopItem(id: "room.matrix", name: "The Matrix", emoji: "🟩", price: 6000, category: .secret,
                 desc: "Green code everywhere.", kind: .equip(.petRoom)),
        ShopItem(id: "snake.head.unicorn", name: "Unicorn snake", emoji: "🦄", price: 3000, category: .secret,
                 desc: "Snake head.", kind: .equip(.snakeHead)),
        ShopItem(id: "snake.food.gem", name: "Gems", emoji: "💎", price: 2500, category: .secret,
                 desc: "What the snake eats. Expensive taste.", kind: .equip(.snakeFood)),
        ShopItem(id: "flappy.unicorn", name: "Flying unicorn", emoji: "🦄", price: 4000, category: .secret,
                 desc: "Who flies in Flappy.", kind: .equip(.flappy)),
        ShopItem(id: "flappy.angel", name: "Angel", emoji: "👼", price: 3500, category: .secret,
                 desc: "Who flies in Flappy.", kind: .equip(.flappy)),
        ShopItem(id: "weapon.thunder", name: "Thunder blade", emoji: "⚡", price: 20000, category: .secret,
                 desc: "Seven bolts at once. The onion is scared.", kind: .equip(.weapon)),
        ShopItem(id: "armor.angel", name: "Angel wings", emoji: "🪽", price: 15000, category: .secret,
                 desc: "+4 hearts in boss fights.", kind: .equip(.armor)),
        ShopItem(id: "boost.megaxp", name: "Mega XP potion", emoji: "⚗️", price: 2500, category: .secret,
                 desc: "Double XP for 3 hours.", kind: .consumable),
        ShopItem(id: "boost.golden", name: "Golden clover", emoji: "🌟", price: 4000, category: .secret,
                 desc: "Your next 25 gambling wins pay 10 % more.", kind: .consumable),
        ShopItem(id: "boost.safety", name: "Safety net", emoji: "🪂", price: 1800, category: .secret,
                 desc: "Your next 5 lost bets give you half back.", kind: .consumable),
        ShopItem(id: "tint.0D0D0D", name: "Black market", emoji: "🖤", price: 3000, category: .secret,
                 desc: "Exclusive Liquid Glass colour.", kind: .permanent, hex: "0D0D0D"),
        ShopItem(id: "tint.7DF9FF", name: "Hologram", emoji: "🫧", price: 5000, category: .secret,
                 desc: "Exclusive Liquid Glass colour.", kind: .permanent, hex: "7DF9FF")
    ]

    static var everything: [ShopItem] { items + secretItems }

    /// Six items from the black market, different every day.
    @MainActor static func todaysSecretStock() -> [ShopItem] {
        let day = StatsStore.dayKey(Date())
        var rng = SeededRandom(seed: "blackmarket-" + day)
        return Array(secretItems.shuffled(using: &rng).prefix(6))
    }
}

// MARK: - The hidden key

enum SecretSpot: String, CaseIterable {
    case hub, wallet, shop, profile, pet, boss, diary, stocks, stockDetail, bank, lottery

    @MainActor static func today(_ date: Date = Date()) -> SecretSpot {
        var rng = SeededRandom(seed: "key-" + StatsStore.dayKey(date))
        return allCases[Int.random(in: 0..<allCases.count, using: &rng)]
    }

    var hint: String {
        switch self {
        case .hub: return "where all the games live"
        case .wallet: return "where your money sleeps"
        case .shop: return "where you spend it"
        case .profile: return "where you see how far you've come"
        case .pet: return "with someone furry"
        case .boss: return "near the onion"
        case .diary: return "between your thoughts"
        case .stocks: return "where numbers go up and down"
        case .stockDetail: return "inside one of the stocks"
        case .bank: return "where money makes money"
        case .lottery: return "where dreams cost 50 coins"
        }
    }
}

/// A tiny, faint 🗝️ that only shows up in today's spot.
struct SecretKey: View {
    let spot: SecretSpot
    @State private var wiggle = false

    var body: some View {
        if SecretSpot.today() == spot {
            Button {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                Economy.shared.count("keysFound")
                NotificationCenter.default.post(name: .openSecretShop, object: nil)
            } label: {
                Text("🗝️")
                    .font(.system(size: 15))
                    .opacity(0.22)
                    .rotationEffect(.degrees(wiggle ? 8 : -8))
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: spot.rawValue.count % 2 == 0 ? .trailing : .leading)
            .onAppear {
                withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) { wiggle = true }
            }
        }
    }
}

// MARK: - Black market

struct SecretShopView: View {
    let onBack: () -> Void
    @ObservedObject private var eco = Economy.shared
    @State private var tick = Date()
    @State private var line = SecretShopView.lines.randomElement()!
    @State private var glow = false
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    static let lines = [
        "psst… you didn't see me.", "cash only, habibi.", "the onion doesn't know I'm here.",
        "everything fell off a döner truck.", "new stuff every night at midnight.", "you found me. respect."
    ]

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(red: 0.05, green: 0.0, blue: 0.1), Color.black], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            RadialGradient(colors: [Color.purple.opacity(glow ? 0.35 : 0.15), .clear], center: .top, startRadius: 10, endRadius: 420)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            ScrollView {
                VStack(spacing: 14) {
                    HStack {
                        BackArrow(action: onBack)
                        Spacer()
                        CoinAmount(amount: eco.balance).padding(.horizontal, 12).frame(height: 40).themedSurface(cornerRadius: 20)
                    }
                    VStack(spacing: 6) {
                        Text("🕶️🦊").font(.system(size: 64))
                        Text("BLACK MARKET")
                            .font(.system(size: 28, weight: .black, design: .monospaced))
                            .tracking(3)
                            .foregroundStyle(LinearGradient(colors: [.purple, .pink], startPoint: .leading, endPoint: .trailing))
                        Text("\"\(line)\"").font(.system(size: 15, design: .serif)).italic().foregroundStyle(.secondary)
                        Text("restocks in \(timeToMidnight())").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 10)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(Shop.todaysSecretStock()) { item in
                            ShopCard(item: item)
                        }
                    }
                    Text("The key will be somewhere else tomorrow. Tomorrow's hint: \(SecretSpot.today(Date().addingTimeInterval(86400)).hint).")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 8)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
        }
        .onReceive(timer) { tick = $0 }
        .onAppear {
            withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) { glow = true }
        }
    }

    private func timeToMidnight() -> String {
        let midnight = Calendar.current.startOfDay(for: tick).addingTimeInterval(86400)
        let s = max(0, Int(midnight.timeIntervalSince(tick)))
        return String(format: "%02d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }
}
