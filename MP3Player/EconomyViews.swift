import SwiftUI

// MARK: - Wallet

struct WalletView: View {
    let onBack: () -> Void
    @ObservedObject private var eco = Economy.shared
    @State private var filter = 0          // 0 all, 1 income, 2 spending
    @State private var breakdownIncome = true
    @State private var shown = 60

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HStack {
                        BackArrow(action: onBack)
                        Spacer()
                        Text("Wallet").font(.headline)
                        Spacer()
                        Color.clear.frame(width: 44, height: 44)
                    }
                    balanceCard
                    bonusCard
                    weekTiles
                    weekChart
                    breakdown
                    transactions
                    SecretKey(spot: .wallet)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
        }
    }

    private var balanceCard: some View {
        VStack(spacing: 10) {
            CoinIcon(size: 64)
            Text(eco.balance.formatted())
                .font(.system(size: 46, weight: .black, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
            Text("♿ coins").font(.subheadline).foregroundStyle(.secondary)
            let fin = FinanceStore.shared
            let worth = eco.balance + Int(fin.portfolioValue) + Int(fin.f.savings)
                + fin.f.deposits.reduce(0) { $0 + $1.amount } - Int(fin.f.loan.rounded(.up))
            if worth != eco.balance {
                Text("net worth \(worth.formatted()) (stocks, savings, deposits, loans)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                if eco.xpBoosted { badge("🧬 2× XP") }
                if eco.coinBoosted { badge("🧲 2× listening coins") }
                if eco.luckyWinsLeft > 0 { badge("🍀 \(eco.luckyWinsLeft) lucky wins") }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .themedSurface(cornerRadius: 28)
    }

    private func badge(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.1), in: Capsule())
    }

    private var bonusCard: some View {
        VStack(spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Daily bonus").font(.headline)
                    Text(eco.canClaimDaily ? "Streak: \(eco.dailyStreak) days. Come back every day for more."
                                           : "Claimed. Come back tomorrow (streak \(eco.dailyStreak)).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button { eco.claimDaily() } label: {
                    HStack(spacing: 5) {
                        Text(eco.canClaimDaily ? "Claim" : "Done")
                        if eco.canClaimDaily { CoinAmount(amount: eco.nextDailyAmount, size: 14) }
                    }
                    .font(.subheadline.weight(.bold))
                    .padding(.horizontal, 14)
                    .frame(height: 40)
                    .background { LiquidGlassBackground(cornerRadius: 20, tint: eco.canClaimDaily ? .green : nil, strong: eco.canClaimDaily) }
                }
                .buttonStyle(PlopButtonStyle())
                .disabled(!eco.canClaimDaily)
            }
            if eco.canClaimWelfare {
                Divider().opacity(0.3)
                HStack {
                    Text("Broke? The emergency döner fund can help.").font(.caption)
                    Spacer()
                    Button("Get 150") { eco.claimWelfare() }
                        .font(.subheadline.weight(.bold))
                }
            }
        }
        .padding(16)
        .themedSurface(cornerRadius: 22)
    }

    private var weekTiles: some View {
        let weekAgo = Date().addingTimeInterval(-7 * 86400)
        let inc = eco.income(since: weekAgo), sp = eco.spending(since: weekAgo)
        return HStack(spacing: 10) {
            tile("Income", inc, .green)
            tile("Spending", sp, .red)
            tile("Net", inc - sp, inc - sp >= 0 ? .green : .red)
        }
    }

    private func tile(_ title: String, _ value: Int, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text((title == "Net" && value > 0 ? "+" : "") + value.formatted())
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text("7 days").font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .themedSurface(cornerRadius: 16)
    }

    private var weekChart: some View {
        let days = eco.lastWeek
        let top = max(1, days.map { max($0.income, $0.spending) }.max() ?? 1)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Last 7 days").font(.headline)
                Spacer()
                legend("income", .green)
                legend("spending", .red)
            }
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                    VStack(spacing: 4) {
                        HStack(alignment: .bottom, spacing: 2) {
                            bar(day.income, top, .green)
                            bar(day.spending, top, .red)
                        }
                        .frame(height: 120, alignment: .bottom)
                        Text(day.label).font(.caption2).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(16)
        .themedSurface(cornerRadius: 22)
    }

    private func legend(_ text: String, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func bar(_ value: Int, _ top: Int, _ color: Color) -> some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(color.opacity(0.85))
            .frame(width: 9, height: max(2, CGFloat(value) / CGFloat(top) * 120))
    }

    private var breakdown: some View {
        let rows = eco.totals(income: breakdownIncome)
        let top = max(1, rows.first?.1 ?? 1)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Where it \(breakdownIncome ? "comes from" : "goes")").font(.headline)
                Spacer()
                Picker("", selection: $breakdownIncome) {
                    Text("Income").tag(true)
                    Text("Spending").tag(false)
                }
                .pickerStyle(.segmented)
                .frame(width: 170)
            }
            if rows.isEmpty {
                Text("Nothing yet.").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                let cat = row.0, amount = row.1
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("\(cat.emoji) \(cat.label)").font(.subheadline)
                        Spacer()
                        Text(amount.formatted()).font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                    GeometryReader { g in
                        Capsule().fill(cat.color.opacity(0.85))
                            .frame(width: max(4, g.size.width * CGFloat(amount) / CGFloat(top)))
                    }
                    .frame(height: 6)
                }
            }
            let net = eco.gamblingNet
            Divider().opacity(0.3)
            HStack {
                Text("🎰 Casino all time").font(.subheadline)
                Spacer()
                Text((net > 0 ? "+" : "") + net.formatted())
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(net >= 0 ? Color.green : Color.red)
            }
        }
        .padding(16)
        .themedSurface(cornerRadius: 22)
    }

    private var transactions: some View {
        let all = eco.history.filter { filter == 0 || (filter == 1 ? $0.amount > 0 : $0.amount < 0) }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Transactions").font(.headline)
                Spacer()
                Picker("", selection: $filter) {
                    Text("All").tag(0)
                    Text("In").tag(1)
                    Text("Out").tag(2)
                }
                .pickerStyle(.segmented)
                .frame(width: 160)
            }
            ForEach(all.prefix(shown)) { tx in
                HStack(spacing: 12) {
                    Text(tx.category.emoji)
                        .font(.system(size: 20))
                        .frame(width: 38, height: 38)
                        .background(tx.category.color.opacity(0.2), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tx.note).font(.subheadline.weight(.medium)).lineLimit(1)
                        Text(tx.date.formatted(.relative(presentation: .named)))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text((tx.amount > 0 ? "+" : "") + tx.amount.formatted())
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(tx.amount > 0 ? Color.green : Color.red)
                        .monospacedDigit()
                }
            }
            if all.count > shown {
                Button("Show more") { shown += 100 }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(16)
        .themedSurface(cornerRadius: 22)
    }
}

// MARK: - Shop

struct ShopView: View {
    let onBack: () -> Void
    var start: ShopCategory = .pet
    @ObservedObject private var eco = Economy.shared
    @State private var category: ShopCategory = .pet

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 12) {
                HStack {
                    BackArrow(action: onBack)
                    Spacer()
                    Text("Shop").font(.headline)
                    Spacer()
                    CoinAmount(amount: eco.balance)
                        .padding(.horizontal, 12)
                        .frame(height: 40)
                        .themedSurface(cornerRadius: 20)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(ShopCategory.allCases.filter { $0 != .secret }) { c in
                            Button {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { category = c }
                            } label: {
                                Text("\(c.emoji) \(c.rawValue)")
                                    .font(.subheadline.weight(category == c ? .bold : .regular))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .themedSurface(cornerRadius: 16)
                                    .overlay {
                                        if category == c {
                                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                .stroke(Color.primary.opacity(0.8), lineWidth: 1.5)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(Shop.items.filter { $0.category == category }) { item in
                            ShopCard(item: item)
                        }
                    }
                    Text("🗝️ Rumour has it a key is hidden today \(SecretSpot.today().hint). It moves every day.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 10)
                    SecretKey(spot: .shop)
                        .padding(.bottom, 40)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        .onAppear { category = start }
    }
}

struct ShopCard: View {
    let item: ShopItem
    @ObservedObject private var eco = Economy.shared

    private var locked: Bool { eco.level < item.minLevel }
    private var owned: Bool { eco.owns(item.id) }
    private var isEquipped: Bool { item.slot.map { eco.equipped($0) == item.id } ?? false }

    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .topTrailing) {
                Text(item.emoji)
                    .font(.system(size: 46))
                    .frame(maxWidth: .infinity)
                    .frame(height: 70)
                    .background {
                        if let hex = item.hex, let c = Color(hex: hex) {
                            Circle().fill(c).frame(width: 64, height: 64).blur(radius: 6).opacity(0.8)
                        }
                    }
                    .grayscale(locked ? 1 : 0)
                    .opacity(locked ? 0.4 : 1)
                if item.isConsumable && eco.quantity(item.id) > 0 {
                    Text("×\(eco.quantity(item.id))")
                        .font(.caption.weight(.heavy))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.green.opacity(0.85), in: Capsule())
                }
            }
            Text(item.name).font(.subheadline.weight(.semibold)).lineLimit(1)
            Text(item.desc)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .frame(height: 40, alignment: .top)
            action
        }
        .padding(12)
        .themedSurface(cornerRadius: 20)
    }

    @ViewBuilder
    private var action: some View {
        if locked {
            label(AnyView(Text("🔒 Level \(item.minLevel)")), tint: nil)
        } else if item.isConsumable {
            HStack(spacing: 6) {
                Button { _ = eco.buy(item) } label: {
                    label(AnyView(CoinAmount(amount: item.price, size: 14)), tint: eco.balance >= item.price ? .green : nil)
                }
                .buttonStyle(PlopButtonStyle())
                if item.category == .boosts && eco.quantity(item.id) > 0 {
                    Button { eco.useBoost(item.id) } label: {
                        label(AnyView(Text("Use")), tint: .blue)
                    }
                    .buttonStyle(PlopButtonStyle())
                }
            }
        } else if !owned {
            Button { _ = eco.buy(item) } label: {
                label(AnyView(CoinAmount(amount: item.price, size: 14)), tint: eco.balance >= item.price ? .green : nil)
            }
            .buttonStyle(PlopButtonStyle())
        } else if let slot = item.slot {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                eco.equip(isEquipped ? nil : item, slot: slot)
            } label: {
                label(AnyView(Text(isEquipped ? "✓ Equipped" : "Equip")), tint: isEquipped ? .blue : nil)
            }
            .buttonStyle(PlopButtonStyle())
        } else {
            label(AnyView(Text("✓ Owned")), tint: nil)
        }
    }

    private func label(_ content: AnyView, tint: Color?) -> some View {
        content
            .font(.caption.weight(.bold))
            .frame(maxWidth: .infinity)
            .frame(height: 34)
            .background { LiquidGlassBackground(cornerRadius: 12, tint: tint, strong: tint != nil) }
    }
}

// MARK: - Profile: level, XP and achievements

struct ProfileView: View {
    let onBack: () -> Void
    @ObservedObject private var eco = Economy.shared
    @State private var glow = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HStack {
                        BackArrow(action: onBack)
                        Spacer()
                        Text("Profile").font(.headline)
                        Spacer()
                        Color.clear.frame(width: 44, height: 44)
                    }
                    levelCard
                    sources
                    road
                    achievements
                    SecretKey(spot: .profile)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { glow = true }
        }
    }

    private var levelCard: some View {
        let p = eco.levelProgress
        let fraction = CGFloat(p.have) / CGFloat(max(1, p.need))
        return VStack(spacing: 12) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.1), lineWidth: 12)
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(AngularGradient(colors: [.yellow, .orange, .pink, .yellow], center: .center),
                            style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: .yellow.opacity(glow ? 0.6 : 0.2), radius: glow ? 14 : 6)
                VStack(spacing: 0) {
                    Text(eco.rank.emoji).font(.system(size: 34))
                    Text("\(eco.level)")
                        .font(.system(size: 54, weight: .black, design: .rounded))
                        .contentTransition(.numericText())
                    Text("level").font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(width: 190, height: 190)
            Text(eco.rank.name).font(.title3.weight(.bold))
            Text("\(p.have.formatted()) / \(p.need.formatted()) XP to level \(eco.level + 1)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let next = eco.nextRank {
                Text("Next rank at level \(next.level): \(next.name)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 18) {
                VStack { Text(eco.totalXP.formatted()).font(.headline); Text("total XP").font(.caption2).foregroundStyle(.secondary) }
                VStack { Text("\(eco.unlocked.count)/\(AppAchievements.all.count)").font(.headline); Text("achievements").font(.caption2).foregroundStyle(.secondary) }
                VStack { CoinAmount(amount: eco.balance, size: 15); Text("coins").font(.caption2).foregroundStyle(.secondary) }
            }
            if eco.xpBoosted {
                Text("🧬 Double XP active").font(.caption.weight(.semibold)).foregroundStyle(.green)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 22)
        .themedSurface(cornerRadius: 28)
    }

    private var sources: some View {
        let keys: [(String, String, String)] = [
            ("Listening", "🎧", "1 coin + 2 XP per minute of music"),
            ("Games", "🎮", "every round, more when you win"),
            ("Gambling", "🎰", "every bet, more for big wins"),
            ("Pet", "🦊", "feeding, washing, petting, sleeping"),
            ("Boss", "🧅", "beating the onion"),
            ("Diary", "📔", "writing entries"),
            ("Daily", "📅", "daily bonus & fortune cookie"),
            ("Shop", "🛍️", "buying things")
        ]
        let total = max(1.0, keys.map { eco.counters["xp.\($0.0)"] ?? 0 }.reduce(0, +))
        return VStack(alignment: .leading, spacing: 10) {
            Text("Where your XP comes from").font(.headline)
            ForEach(Array(keys.enumerated()), id: \.offset) { _, row in
                let key = row.0, emoji = row.1, hint = row.2
                let v = eco.counters["xp.\(key)"] ?? 0
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text("\(emoji) \(key)").font(.subheadline)
                        Text(hint).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        Spacer()
                        Text(Int(v).formatted()).font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                    GeometryReader { g in
                        Capsule().fill(Color.yellow.opacity(0.8)).frame(width: max(3, g.size.width * CGFloat(v / total)))
                    }
                    .frame(height: 5)
                }
            }
        }
        .padding(16)
        .themedSurface(cornerRadius: 22)
    }

    private var road: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Coming up").font(.headline)
            ForEach((eco.level + 1)...(eco.level + 8), id: \.self) { lv in
                let unlocks = Shop.items.filter { $0.minLevel == lv }
                let ach = AppAchievements.all.first { $0.id == "lvl.\(lv)" }
                let rank = Economy.ranks.first { $0.0 == lv }
                HStack(spacing: 12) {
                    Text("\(lv)")
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                        .frame(width: 40, height: 40)
                        .background(Color.white.opacity(0.08), in: Circle())
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            CoinAmount(amount: lv * 50, size: 13, signed: true)
                            if let rank { Text("· rank \(rank.2) \(rank.1)").font(.caption.weight(.semibold)) }
                            if let ach { Text("· \(ach.emoji) \(ach.name)").font(.caption) }
                        }
                        if !unlocks.isEmpty {
                            Text("unlocks " + unlocks.map(\.emoji).joined(separator: " "))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                }
            }
        }
        .padding(16)
        .themedSurface(cornerRadius: 22)
    }

    private var achievements: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Achievements").font(.headline)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 10)], spacing: 10) {
                ForEach(AppAchievements.all) { a in
                    let done = eco.unlocked.contains(a.id)
                    VStack(spacing: 4) {
                        Text(done ? a.emoji : "🔒").font(.system(size: 30))
                        Text(a.name).font(.caption.weight(.semibold)).lineLimit(1)
                        Text(a.desc).font(.system(size: 10)).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center).lineLimit(2)
                        CoinAmount(amount: a.reward, size: 11, signed: true).opacity(done ? 0.5 : 1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(10)
                    .themedSurface(cornerRadius: 16)
                    .opacity(done ? 1 : 0.55)
                }
            }
        }
        .padding(16)
        .themedSurface(cornerRadius: 22)
    }
}
