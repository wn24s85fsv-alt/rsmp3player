import SwiftUI

private struct ScreenHeader: View {
    let title: String
    let onBack: () -> Void
    @ObservedObject private var eco = Economy.shared
    var body: some View {
        HStack {
            BackArrow(action: onBack)
            Spacer()
            Text(title).font(.headline)
            Spacer()
            CoinAmount(amount: eco.balance).padding(.horizontal, 12).frame(height: 40).themedSurface(cornerRadius: 20)
        }
    }
}

// MARK: - Real estate

struct RealEstateView: View {
    let onBack: () -> Void
    @ObservedObject private var emp = EmpireStore.shared
    @ObservedObject private var eco = Economy.shared
    @State private var tick = Date()
    @State private var confirmSell: String?
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            ScrollView {
                VStack(spacing: 14) {
                    ScreenHeader(title: "🏘️ Real estate", onBack: onBack)
                    skyline
                    rentCard
                    ForEach(PropertyType.all.filter { emp.e.properties[$0.id] != nil }) { t in owned(t) }
                    if PropertyType.all.contains(where: { emp.e.properties[$0.id] == nil }) {
                        Text("For sale").font(.headline).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
                    }
                    ForEach(PropertyType.all.filter { emp.e.properties[$0.id] == nil }) { t in forSale(t) }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
        }
        .onReceive(timer) { tick = $0; emp.payHourlyRent() }
        .confirmationDialog("Sell this property?", isPresented: Binding(get: { confirmSell != nil }, set: { if !$0 { confirmSell = nil } }),
                            titleVisibility: .visible) {
            if let id = confirmSell {
                Button("Sell for \(Int(emp.sellValue(id)).formatted())", role: .destructive) { emp.sellProperty(id) }
            }
        }
    }

    private var skyline: some View {
        let owned = PropertyType.all.filter { emp.e.properties[$0.id] != nil }
        return ZStack(alignment: .bottom) {
            LinearGradient(colors: [Color(red: 0.25, green: 0.3, blue: 0.6), Color(red: 0.9, green: 0.55, blue: 0.4)],
                           startPoint: .top, endPoint: .bottom)
            Rectangle().fill(Color.black.opacity(0.35)).frame(height: 18)
            HStack(alignment: .bottom, spacing: 6) {
                if owned.isEmpty {
                    Text("your empire starts here").font(.system(size: 16, weight: .light, design: .serif)).italic()
                        .foregroundStyle(.white).padding(.bottom, 40)
                }
                ForEach(owned) { t in
                    let lv = emp.e.properties[t.id]?.level ?? 1
                    VStack(spacing: 0) {
                        Text(String(repeating: "⭐", count: lv)).font(.system(size: 7))
                        Text(t.emoji).font(.system(size: 30 + CGFloat(lv) * 4))
                    }
                }
            }
            .padding(.bottom, 10)
        }
        .frame(height: 140)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var rentCard: some View {
        VStack(spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Rent waiting").font(.caption).foregroundStyle(.secondary)
                    CoinAmount(amount: Int(emp.totalPendingRent), size: 24)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("per hour").font(.caption).foregroundStyle(.secondary)
                    Text(Int(emp.totalRentPerHour).formatted()).font(.headline)
                }
            }
            Button { emp.collectAll() } label: {
                Text("Collect rent").font(.headline).frame(maxWidth: .infinity).frame(height: 48)
                    .background { LiquidGlassBackground(cornerRadius: 16, tint: .green, strong: emp.totalPendingRent >= 1) }
            }
            .buttonStyle(PlopButtonStyle())
            .disabled(emp.totalPendingRent < 1)
            Text("Rent pays into your wallet every full hour. It piles up for at most 3 days.").font(.caption2).foregroundStyle(.secondary)
        }
        .padding(16)
        .themedSurface(cornerRadius: 22)
        .id(tick)
    }

    private func owned(_ t: PropertyType) -> some View {
        let p = emp.e.properties[t.id]!
        let factor = emp.marketFactor(t.id)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text(t.emoji).font(.system(size: 40))
                VStack(alignment: .leading, spacing: 2) {
                    Text(t.name).font(.headline)
                    Text(String(repeating: "⭐", count: p.level) + String(repeating: "☆", count: 5 - p.level)).font(.caption)
                    Text("\(Int(emp.rentPerHour(t.id)).formatted()) per hour · waiting \(Int(emp.pendingRent(t.id)).formatted())")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            HStack {
                Text("Worth \(Int(emp.sellValue(t.id)).formatted())").font(.caption.weight(.semibold))
                Text(String(format: "market %@%.0f%%", factor >= 1 ? "+" : "", (factor - 1) * 100))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(factor >= 1 ? Color.green : Color.red)
                Spacer()
            }
            HStack(spacing: 10) {
                if let cost = emp.upgradeCost(t.id) {
                    Button { emp.upgrade(t.id) } label: {
                        HStack(spacing: 4) { Text("Upgrade"); CoinAmount(amount: cost, size: 13) }
                            .font(.subheadline.weight(.bold)).frame(maxWidth: .infinity).frame(height: 42)
                            .background { LiquidGlassBackground(cornerRadius: 14, tint: .blue, strong: eco.balance >= cost) }
                    }
                    .buttonStyle(PlopButtonStyle())
                } else {
                    Text("Max level").font(.subheadline.weight(.bold)).frame(maxWidth: .infinity).frame(height: 42)
                        .themedSurface(cornerRadius: 14)
                }
                Button { confirmSell = t.id } label: {
                    Text("Sell").font(.subheadline.weight(.bold)).frame(width: 80, height: 42)
                        .background { LiquidGlassBackground(cornerRadius: 14, tint: .red, strong: false) }
                }
                .buttonStyle(PlopButtonStyle())
            }
        }
        .padding(16)
        .themedSurface(cornerRadius: 22)
    }

    private func forSale(_ t: PropertyType) -> some View {
        let locked = eco.level < t.minLevel
        return HStack(spacing: 12) {
            Text(t.emoji).font(.system(size: 34)).grayscale(locked ? 1 : 0).opacity(locked ? 0.4 : 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(t.name).font(.subheadline.weight(.semibold))
                Text(t.blurb).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                Text("\(Int(t.rent).formatted()) rent per hour").font(.caption2.weight(.semibold)).foregroundStyle(.green)
            }
            Spacer()
            Button { emp.buyProperty(t) } label: {
                Group {
                    if locked { Text("🔒 \(t.minLevel)") } else { CoinAmount(amount: t.price, size: 13) }
                }
                .font(.caption.weight(.bold))
                .padding(.horizontal, 10).frame(height: 36)
                .background { LiquidGlassBackground(cornerRadius: 12, tint: !locked && eco.balance >= t.price ? .green : nil, strong: true) }
            }
            .buttonStyle(PlopButtonStyle())
            .disabled(locked)
        }
        .padding(14)
        .themedSurface(cornerRadius: 18)
    }
}

// MARK: - Crypto

struct CryptoView: View {
    let onBack: () -> Void
    @ObservedObject private var emp = EmpireStore.shared
    @ObservedObject private var eco = Economy.shared
    @State private var selected = "WHC"
    @State private var range = 60
    @State private var spend = 100
    private let timer = Timer.publish(every: 10, on: .main, in: .common).autoconnect()

    private var coin: CryptoInfo { CryptoInfo.find(selected) ?? CryptoInfo.all[0] }
    private var state: CryptoState? { emp.e.crypto[selected] }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            ScrollView {
                VStack(spacing: 14) {
                    ScreenHeader(title: "💹 Crypto", onBack: onBack)
                    picker
                    if let s = state { main(s) }
                    newsFeed
                    Text("Crypto has no forecast. Pumps, crashes, tweets, hacks, whales and rug pulls can happen any time, even while the app is closed. 2 % fee.")
                        .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
        }
        .onAppear { emp.update() }
        .onReceive(timer) { _ in emp.update() }
    }

    private var picker: some View {
        HStack(spacing: 8) {
            ForEach(CryptoInfo.all) { c in
                let s = emp.e.crypto[c.id]
                Button { withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { selected = c.id } } label: {
                    VStack(spacing: 2) {
                        Text(c.emoji).font(.system(size: 26))
                        Text(c.id).font(.caption.weight(.bold))
                        Text(s?.deadUntil != nil ? "RUGGED" : price(s?.price ?? 0)).font(.caption2.monospacedDigit())
                            .foregroundStyle(s?.deadUntil != nil ? Color.red : Color.secondary)
                    }
                    .frame(maxWidth: .infinity).frame(height: 78)
                    .themedSurface(cornerRadius: 16)
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.white.opacity(selected == c.id ? 0.85 : 0), lineWidth: 1.5)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func price(_ p: Double) -> String {
        p >= 100 ? String(format: "%.1f", p) : (p >= 1 ? String(format: "%.2f", p) : String(format: "%.4f", p))
    }

    @ViewBuilder
    private func main(_ s: CryptoState) -> some View {
        let hist = Array(s.history.suffix(range))
        let first = hist.first ?? s.price
        let change = first > 0 ? (s.price - first) / first : 0
        VStack(alignment: .leading, spacing: 10) {
            Text(coin.name).font(.subheadline).foregroundStyle(.secondary)
            if let dead = s.deadUntil {
                Text("🧶 RUG PULLED").font(.system(size: 30, weight: .black, design: .rounded)).foregroundStyle(.red)
                Text("Relaunching " + dead.formatted(.relative(presentation: .named))).font(.caption)
            } else {
                HStack(alignment: .firstTextBaseline) {
                    Text(price(s.price)).font(.system(size: 36, weight: .black, design: .rounded)).monospacedDigit()
                    Text(String(format: "%@%.1f%%", change >= 0 ? "+" : "", change * 100))
                        .font(.headline).foregroundStyle(change >= 0 ? Color.green : Color.red)
                }
            }
            Picker("", selection: $range) {
                Text("1H").tag(60)
                Text("6H").tag(360)
                Text("24H").tag(1440)
            }
            .pickerStyle(.segmented)
            Canvas { ctx, size in
                let pts = hist + [s.price]
                guard pts.count > 1, let lo = pts.min(), let hi = pts.max() else { return }
                let span = max(hi - lo, hi * 0.001)
                var path = Path()
                for (i, v) in pts.enumerated() {
                    let p = CGPoint(x: size.width * CGFloat(i) / CGFloat(pts.count - 1),
                                    y: size.height * (1 - CGFloat((v - lo) / span)))
                    if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
                }
                ctx.stroke(path, with: .color(change >= 0 ? .green : .red), lineWidth: 2)
                if s.holdings > 0, s.avgCost > 0 {
                    let unitCost = s.avgCost
                    if unitCost >= lo && unitCost <= hi {
                        let y = size.height * (1 - CGFloat((unitCost - lo) / span))
                        ctx.stroke(Path { p in p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: size.width, y: y)) },
                                   with: .color(.blue.opacity(0.7)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    }
                }
            }
            .frame(height: 170)
        }
        .padding(14)
        .themedSurface(cornerRadius: 22)

        VStack(alignment: .leading, spacing: 10) {
            let value = s.holdings * s.price
            let cost = s.holdings * s.avgCost
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("You hold").font(.caption).foregroundStyle(.secondary)
                    Text(String(format: "%.4f %@", s.holdings, coin.id)).font(.subheadline.weight(.semibold))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    CoinAmount(amount: Int(value), size: 16)
                    if s.holdings > 0 {
                        Text(String(format: "%@%.0f", value >= cost ? "+" : "", value - cost))
                            .font(.caption.weight(.bold)).foregroundStyle(value >= cost ? Color.green : Color.red)
                    }
                }
            }
            HStack(spacing: 6) {
                ForEach([100, 500, 1000, 5000], id: \.self) { n in
                    Button(n >= 1000 ? "\(n / 1000)k" : "\(n)") { spend = n }
                        .font(.caption.weight(.bold)).padding(.horizontal, 12).frame(height: 30)
                        .background(Color.white.opacity(spend == n ? 0.25 : 0.08), in: Capsule()).buttonStyle(.plain)
                }
                Button("all") { spend = max(1, eco.balance) }
                    .font(.caption.weight(.bold)).padding(.horizontal, 12).frame(height: 30)
                    .background(Color.white.opacity(0.08), in: Capsule()).buttonStyle(.plain)
                Spacer()
            }
            Button { emp.buyCrypto(coin, coins: min(spend, eco.balance)) } label: {
                HStack(spacing: 4) { Text("Buy for"); CoinAmount(amount: min(spend, eco.balance), size: 14) }
                    .font(.headline).frame(maxWidth: .infinity).frame(height: 48)
                    .background { LiquidGlassBackground(cornerRadius: 16, tint: .green, strong: true) }
            }
            .buttonStyle(PlopButtonStyle())
            .disabled(s.deadUntil != nil || eco.balance < 1)
            HStack(spacing: 8) {
                ForEach([0.25, 0.5, 1.0], id: \.self) { f in
                    Button { emp.sellCrypto(coin, fraction: f) } label: {
                        Text(f == 1 ? "Sell all" : "Sell \(Int(f * 100)) %")
                            .font(.subheadline.weight(.bold)).frame(maxWidth: .infinity).frame(height: 42)
                            .background { LiquidGlassBackground(cornerRadius: 14, tint: .red, strong: false) }
                    }
                    .buttonStyle(PlopButtonStyle())
                    .disabled(s.holdings <= 0 || s.deadUntil != nil)
                    .opacity(s.holdings <= 0 ? 0.4 : 1)
                }
            }
        }
        .padding(14)
        .themedSurface(cornerRadius: 22)
    }

    private var newsFeed: some View {
        let items = emp.e.news.filter { n in CryptoInfo.all.contains { n.text.contains($0.name) } }.prefix(10)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Crypto news").font(.headline)
            if items.isEmpty { Text("Quiet… for now.").font(.caption).foregroundStyle(.secondary) }
            ForEach(Array(items)) { n in
                HStack(alignment: .top, spacing: 8) {
                    Text(n.emoji)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(n.text).font(.caption)
                        Text(n.date.formatted(.relative(presentation: .named))).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .themedSurface(cornerRadius: 22)
    }
}

// MARK: - Rival

struct RivalView: View {
    let onBack: () -> Void
    @ObservedObject private var emp = EmpireStore.shared
    @State private var taunt = ""
    @State private var bob = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            ScrollView {
                VStack(spacing: 14) {
                    ScreenHeader(title: "😈 Rivals", onBack: onBack)
                    zoran
                    duel
                    race
                    board
                    town
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
        }
        .onAppear {
            emp.update()
            taunt = emp.zoranTaunt
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { bob = true }
        }
    }

    private var zoran: some View {
        VStack(spacing: 10) {
            Text(taunt)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.black)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            ZStack {
                Text("🧅").font(.system(size: 90))
                Text("😈").font(.system(size: 34)).offset(y: 8)
                Text("🕶️").font(.system(size: 30)).offset(y: -4)
            }
            .offset(y: bob ? -6 : 0)
            Text("Zwiebel Zoran").font(.title3.weight(.bold))
            HStack(spacing: 6) {
                Text("worth").font(.caption).foregroundStyle(.secondary)
                CoinAmount(amount: Int(emp.e.zoran), size: 16)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .themedSurface(cornerRadius: 24)
        .onTapGesture { taunt = emp.zoranTaunt }
    }

    private var duel: some View {
        let you = emp.duelYou, zor = emp.duelZoran
        let top = max(1, max(you, emp.e.duelTarget))
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("🥊 Weekly duel").font(.headline)
                Spacer()
                Text("won \(emp.e.duelsWon)×").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            Text("Earn more coins than Zoran this week. Winner gets \((3_000 + Economy.shared.level * 100).formatted()) coins on Monday.")
                .font(.caption).foregroundStyle(.secondary)
            bar("You", you, top, .green)
            bar("Zoran", zor, top, .red)
            Text(you > zor ? "You're ahead. Keep going." : "Zoran is ahead. Do something!")
                .font(.caption.weight(.semibold))
                .foregroundStyle(you > zor ? Color.green : Color.red)
        }
        .padding(16)
        .themedSurface(cornerRadius: 22)
    }

    private func bar(_ name: String, _ value: Int, _ top: Int, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(name).font(.subheadline)
                Spacer()
                Text(value.formatted()).font(.subheadline.weight(.bold)).monospacedDigit()
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.1))
                    Capsule().fill(color).frame(width: max(4, g.size.width * CGFloat(value) / CGFloat(top)))
                }
            }
            .frame(height: 10)
        }
    }

    private var race: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Net worth race (14 days)").font(.headline)
            Canvas { ctx, size in
                let a = emp.e.youHistory.map(Double.init), b = emp.e.zoranHistory.map(Double.init)
                let all = a + b
                guard all.count > 1, let hi = all.max(), let lo = all.min() else { return }
                let span = max(1, hi - lo)
                func line(_ v: [Double], _ c: Color) {
                    guard v.count > 1 else { return }
                    var p = Path()
                    for (i, x) in v.enumerated() {
                        let pt = CGPoint(x: size.width * CGFloat(i) / CGFloat(v.count - 1), y: size.height * (1 - CGFloat((x - lo) / span)))
                        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                    }
                    ctx.stroke(p, with: .color(c), lineWidth: 2.5)
                }
                line(b, .red)
                line(a, .green)
            }
            .frame(height: 120)
            HStack(spacing: 14) {
                HStack(spacing: 4) { Circle().fill(Color.green).frame(width: 8); Text("you").font(.caption2) }
                HStack(spacing: 4) { Circle().fill(Color.red).frame(width: 8); Text("Zoran").font(.caption2) }
                Spacer()
                Text("updates once a day").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .themedSurface(cornerRadius: 22)
    }

    private var board: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("🏆 Leaderboard").font(.headline)
            ForEach(Array(emp.leaderboard.enumerated()), id: \.offset) { i, row in
                HStack(spacing: 12) {
                    Text(i == 0 ? "🥇" : (i == 1 ? "🥈" : (i == 2 ? "🥉" : "\(i + 1).")))
                        .font(.system(size: 18, weight: .bold, design: .rounded)).frame(width: 34)
                    Text(row.emoji).font(.system(size: 22))
                    Text(row.name).font(.subheadline.weight(row.you ? .heavy : .regular))
                    Spacer()
                    Text(row.worth.formatted()).font(.subheadline.weight(.semibold)).monospacedDigit()
                }
                .padding(.vertical, 4)
                .padding(.horizontal, 8)
                .background(row.you ? Color.yellow.opacity(0.15) : Color.clear, in: RoundedRectangle(cornerRadius: 10))
            }
            Text("Net worth = coins + stocks + savings + property + crypto − loans").font(.caption2).foregroundStyle(.secondary)
        }
        .padding(16)
        .themedSurface(cornerRadius: 22)
    }

    private var town: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("📰 Town news").font(.headline)
            if emp.e.news.isEmpty { Text("Nothing happened yet.").font(.caption).foregroundStyle(.secondary) }
            ForEach(emp.e.news.prefix(15)) { n in
                HStack(alignment: .top, spacing: 8) {
                    Text(n.emoji)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(n.text).font(.caption)
                        Text(n.date.formatted(.relative(presentation: .named))).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .themedSurface(cornerRadius: 22)
    }
}

// MARK: - Trophy room

struct TrophyRoomView: View {
    let onBack: () -> Void
    @ObservedObject private var eco = Economy.shared
    @ObservedObject private var emp = EmpireStore.shared
    @State private var tilt: CGSize = .zero
    @State private var detail: Trophy?
    @State private var shine = false

    struct Trophy: Identifiable {
        let id: String
        let emoji: String
        let title: String
        let value: String
        let unlocked: Bool
    }

    private var trophies: [Trophy] {
        let c = eco.counters
        let d = UserDefaults.standard
        func n(_ key: String) -> Int { Int(c[key] ?? 0) }
        return [
            Trophy(id: "b1", emoji: "🧅", title: "Giant Onion", value: "defeated", unlocked: eco.bossBeaten >= 1),
            Trophy(id: "b2", emoji: "🧄", title: "Garlic King", value: "defeated", unlocked: eco.bossBeaten >= 2),
            Trophy(id: "b3", emoji: "👑", title: "Zwiebel Supreme", value: "defeated", unlocked: eco.bossBeaten >= 3),
            Trophy(id: "win", emoji: "💰", title: "Biggest win", value: n("bigWin").formatted() + " coins", unlocked: n("bigWin") > 0),
            Trophy(id: "trade", emoji: "📈", title: "Best stock trade", value: "+" + n("bestTrade").formatted(), unlocked: n("bestTrade") > 0),
            Trophy(id: "crypto", emoji: "🌕", title: "Best crypto sale", value: "+" + n("cryptoBest").formatted(), unlocked: n("cryptoBest") > 0),
            Trophy(id: "heist", emoji: "🦹", title: "Biggest heist", value: n("biggestHeist").formatted() + " coins", unlocked: n("biggestHeist") > 0),
            Trophy(id: "lotto", emoji: "🎟️", title: "Best lotto win", value: n("lottoBest").formatted(), unlocked: n("lottoBest") > 0),
            Trophy(id: "snake", emoji: "🐍", title: "Snake record", value: "\(d.integer(forKey: "snake.best"))", unlocked: d.integer(forKey: "snake.best") > 0),
            Trophy(id: "flappy", emoji: "🪽", title: "Flappy record", value: "\(d.integer(forKey: "flappy.best"))", unlocked: d.integer(forKey: "flappy.best") > 0),
            Trophy(id: "stack", emoji: "🥙", title: "Döner stack record", value: "\(d.integer(forKey: "stack.best"))", unlocked: d.integer(forKey: "stack.best") > 0),
            Trophy(id: "double", emoji: "✖️", title: "Double streak", value: "\(d.integer(forKey: "double.best"))", unlocked: d.integer(forKey: "double.best") > 0),
            Trophy(id: "pet", emoji: "🦊", title: PetStore.shared.stage.name, value: "level \(PetStore.shared.level)", unlocked: true),
            Trophy(id: "estate", emoji: "🏘️", title: "Properties", value: "\(emp.e.properties.count) owned", unlocked: !emp.e.properties.isEmpty),
            Trophy(id: "duel", emoji: "🥊", title: "Duels vs Zoran", value: "\(emp.e.duelsWon) won", unlocked: emp.e.duelsWon > 0),
            Trophy(id: "keys", emoji: "🗝️", title: "Keys found", value: "\(n("keysFound"))", unlocked: n("keysFound") > 0),
            Trophy(id: "level", emoji: eco.rank.emoji, title: eco.rank.name, value: "level \(eco.level)", unlocked: true),
            Trophy(id: "ach", emoji: "🏅", title: "Achievements", value: "\(eco.unlocked.count)/\(AppAchievements.all.count)", unlocked: !eco.unlocked.isEmpty)
        ]
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(red: 0.22, green: 0.12, blue: 0.06), Color(red: 0.08, green: 0.04, blue: 0.02)],
                           startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            RadialGradient(colors: [Color.yellow.opacity(0.18), .clear], center: .top, startRadius: 10, endRadius: 500)
                .ignoresSafeArea().allowsHitTesting(false)
            ScrollView {
                VStack(spacing: 18) {
                    ScreenHeader(title: "🏆 Trophy room", onBack: onBack)
                    Text("\(trophies.filter(\.unlocked).count) of \(trophies.count) on display")
                        .font(.caption).foregroundStyle(.secondary)
                    let rows = stride(from: 0, to: trophies.count, by: 3).map { Array(trophies[$0..<min($0 + 3, trophies.count)]) }
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in shelf(row) }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 40)
                .rotation3DEffect(.degrees(Double(tilt.width) / 18), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
                .rotation3DEffect(.degrees(Double(-tilt.height) / 30), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
            }
            .simultaneousGesture(
                DragGesture()
                    .onChanged { g in tilt = CGSize(width: g.translation.width, height: 0) }
                    .onEnded { _ in withAnimation(.spring(response: 0.6, dampingFraction: 0.5)) { tilt = .zero } }
            )

            if let t = detail {
                Color.black.opacity(0.6).ignoresSafeArea().onTapGesture { withAnimation { detail = nil } }
                VStack(spacing: 10) {
                    Text(t.unlocked ? t.emoji : "❓").font(.system(size: 90))
                        .shadow(color: .yellow.opacity(0.7), radius: 24)
                    Text(t.title).font(.title2.weight(.bold))
                    Text(t.unlocked ? t.value : "Not earned yet").font(.headline).foregroundStyle(.secondary)
                }
                .padding(30)
                .themedSurface(cornerRadius: 28)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.scale.combined(with: .opacity))
                .onTapGesture { withAnimation { detail = nil } }
            }
        }
        .onAppear { withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) { shine = true } }
    }

    private func shelf(_ row: [Trophy]) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(row) { t in
                    Button { withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { detail = t } } label: {
                        VStack(spacing: 4) {
                            Text(t.emoji)
                                .font(.system(size: 44))
                                .brightness(t.unlocked ? 0 : -1)
                                .opacity(t.unlocked ? 1 : 0.35)
                                .shadow(color: .yellow.opacity(t.unlocked ? (shine ? 0.6 : 0.2) : 0), radius: 12)
                            RoundedRectangle(cornerRadius: 3)
                                .fill(LinearGradient(colors: [Color(red: 0.9, green: 0.75, blue: 0.4), Color(red: 0.55, green: 0.4, blue: 0.15)],
                                                     startPoint: .top, endPoint: .bottom))
                                .frame(width: 60, height: 14)
                                .overlay(Text(t.title).font(.system(size: 6, weight: .bold)).foregroundStyle(.black).lineLimit(1).padding(.horizontal, 2))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PlopButtonStyle())
                }
            }
            .padding(.horizontal, 8)
            // the wooden plank
            RoundedRectangle(cornerRadius: 4)
                .fill(LinearGradient(colors: [Color(red: 0.55, green: 0.33, blue: 0.16), Color(red: 0.32, green: 0.18, blue: 0.08)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(height: 16)
                .shadow(color: .black.opacity(0.6), radius: 8, y: 8)
        }
    }
}

// MARK: - Heist

struct HeistView: View {
    let onBack: () -> Void
    @ObservedObject private var emp = EmpireStore.shared
    @ObservedObject private var eco = Economy.shared

    enum Phase: Equatable { case plan, code, lasers, loot, escaped, busted }

    @State private var phase = Phase.plan
    @State private var target = HeistTarget.all[0]
    @State private var hacker = false
    @State private var driver = false
    @State private var muscle = false
    // code
    @State private var sequence: [Int] = []
    @State private var input: [Int] = []
    @State private var showing: Int?
    @State private var showingDone = false
    // lasers
    @State private var round = 0
    @State private var zone: ClosedRange<Double> = 0.4...0.6
    @State private var roundStart = Date()
    // loot
    @State private var bags: [Bag] = []
    @State private var loot = 0
    @State private var lootEnds = Date()
    @State private var siren = false

    struct Bag: Identifiable { let id = UUID(); let x: CGFloat; let y: CGFloat; let value: Int }

    private func crewCost(_ base: Int) -> Int { Prices.up(base * (target.id == "bank" ? 1 : (target.id == "villa" ? 3 : 10))) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(red: 0.05, green: 0.06, blue: 0.12), .black], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            if phase == .busted {
                Color.red.opacity(siren ? 0.35 : 0.05).ignoresSafeArea()
                    .animation(.easeInOut(duration: 0.35).repeatForever(autoreverses: true), value: siren)
            }
            VStack(spacing: 14) {
                HStack {
                    BackArrow(action: onBack).disabled(phase != .plan && phase != .escaped && phase != .busted)
                    Spacer()
                    Text("🦹 Heist").font(.headline)
                    Spacer()
                    CoinAmount(amount: eco.balance).padding(.horizontal, 12).frame(height: 40).themedSurface(cornerRadius: 20)
                }
                switch phase {
                case .plan: plan
                case .code: code
                case .lasers: lasers
                case .loot: lootRoom
                case .escaped: result(true)
                case .busted: result(false)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
    }

    // MARK: Plan

    private var plan: some View {
        ScrollView {
            VStack(spacing: 14) {
                Text("Pick a target, hire a crew, don't get caught.").font(.subheadline).foregroundStyle(.secondary)
                ForEach(HeistTarget.all) { t in
                    let locked = eco.level < t.minLevel
                    let cooling = emp.heistReady(t)
                    Button { if !locked && cooling == nil { target = t } } label: {
                        HStack(spacing: 12) {
                            Text(t.emoji).font(.system(size: 36))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t.name).font(.headline)
                                Text("\(t.codeLength)-step code · \(t.lasers) lasers · bags worth \(t.loot.lowerBound)–\(t.loot.upperBound)")
                                    .font(.caption2).foregroundStyle(.secondary)
                                if locked { Text("🔒 level \(t.minLevel)").font(.caption.weight(.bold)) }
                                else if let c = cooling { Text("laying low until " + c.formatted(date: .omitted, time: .shortened)).font(.caption).foregroundStyle(.orange) }
                                else { Text("fine if caught: \(t.fine.formatted())").font(.caption2).foregroundStyle(.red) }
                            }
                            Spacer()
                        }
                        .padding(14)
                        .themedSurface(cornerRadius: 18)
                        .overlay {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(Color.white.opacity(target.id == t.id ? 0.85 : 0), lineWidth: 2)
                        }
                        .opacity(locked || cooling != nil ? 0.5 : 1)
                    }
                    .buttonStyle(.plain)
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Crew").font(.headline)
                    crewToggle("🧑‍💻 Hacker", "code is 2 steps shorter", cost: crewCost(150), on: $hacker)
                    crewToggle("🚗 Driver", "4 more seconds to grab loot", cost: crewCost(120), on: $driver)
                    crewToggle("💪 Muscle", "bigger safe zone at the lasers", cost: crewCost(130), on: $muscle)
                }
                .padding(14)
                .themedSurface(cornerRadius: 18)
                let ready = eco.level >= target.minLevel && emp.heistReady(target) == nil
                Button(action: start) {
                    Text("Start the heist").font(.headline).frame(maxWidth: .infinity).frame(height: 54)
                        .background { LiquidGlassBackground(cornerRadius: 18, tint: .purple, strong: ready) }
                }
                .buttonStyle(PlopButtonStyle())
                .disabled(!ready)
                .opacity(ready ? 1 : 0.5)
            }
            .padding(.bottom, 30)
        }
    }

    private func crewToggle(_ title: String, _ desc: String, cost: Int, on: Binding<Bool>) -> some View {
        Toggle(isOn: on) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) { Text(title).font(.subheadline.weight(.semibold)); CoinAmount(amount: cost, size: 12) }
                Text(desc).font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private func start() {
        let cost = (hacker ? crewCost(150) : 0) + (driver ? crewCost(120) : 0) + (muscle ? crewCost(130) : 0)
        if cost > 0 { guard eco.spend(cost, .heist, "Hired a crew") else { return } }
        let length = max(3, target.codeLength - (hacker ? 2 : 0))
        sequence = (0..<length).map { _ in Int.random(in: 0..<4, using: &secureRandom) }
        input = []
        showingDone = false
        withAnimation { phase = .code }
        Task { await playSequence() }
    }

    // MARK: Code

    private let pads: [Color] = [.red, .blue, .green, .yellow]

    private var code: some View {
        VStack(spacing: 20) {
            Text("1 · Crack the vault code").font(.title3.weight(.bold))
            Text(showingDone ? "Repeat the code (\(input.count)/\(sequence.count))" : "Watch closely…")
                .font(.subheadline).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                ForEach(0..<4, id: \.self) { i in
                    Button { press(i) } label: {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(pads[i].opacity(showing == i ? 1 : 0.35))
                            .frame(height: 130)
                            .shadow(color: pads[i].opacity(showing == i ? 0.9 : 0), radius: 20)
                    }
                    .buttonStyle(PlopButtonStyle())
                    .disabled(!showingDone)
                }
            }
            Spacer()
        }
    }

    private func playSequence() async {
        try? await Task.sleep(nanoseconds: 700_000_000)
        for s in sequence {
            withAnimation(.easeOut(duration: 0.15)) { showing = s }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            try? await Task.sleep(nanoseconds: 450_000_000)
            withAnimation(.easeOut(duration: 0.15)) { showing = nil }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        showingDone = true
    }

    private func press(_ i: Int) {
        guard showingDone, phase == .code else { return }
        withAnimation(.easeOut(duration: 0.1)) { showing = i }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { withAnimation { showing = nil } }
        input.append(i)
        if sequence[input.count - 1] != i {
            bust()
            return
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if input.count == sequence.count {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            round = 0
            newLaserRound()
            withAnimation { phase = .lasers }
        }
    }

    // MARK: Lasers

    private func newLaserRound() {
        let width = (muscle ? 0.26 : 0.17) - Double(round) * 0.015
        let start = Double.random(in: 0.05...(0.95 - width))
        zone = start...(start + width)
        roundStart = Date()
    }

    private func markerPosition(_ now: Date) -> Double {
        let speed = 0.7 + Double(round) * 0.25
        let d = now.timeIntervalSince(roundStart) * speed
        let c = d.truncatingRemainder(dividingBy: 2)
        return c < 1 ? c : 2 - c
    }

    private var lasers: some View {
        VStack(spacing: 22) {
            Text("2 · Get past the lasers").font(.title3.weight(.bold))
            Text("Tap when the marker is in the green gap (\(round + 1)/\(target.lasers))").font(.subheadline).foregroundStyle(.secondary)
            TimelineView(.animation) { tl in
                GeometryReader { g in
                    let x = markerPosition(tl.date)
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 10).fill(Color.red.opacity(0.6))
                        RoundedRectangle(cornerRadius: 6).fill(Color.green)
                            .frame(width: g.size.width * CGFloat(zone.upperBound - zone.lowerBound))
                            .offset(x: g.size.width * CGFloat(zone.lowerBound))
                        Rectangle().fill(Color.white).frame(width: 5, height: g.size.height + 16)
                            .offset(x: g.size.width * CGFloat(x) - 2.5)
                            .shadow(color: .white, radius: 6)
                    }
                }
                .frame(height: 50)
            }
            HStack(spacing: 6) {
                ForEach(0..<target.lasers, id: \.self) { i in
                    Text(i < round ? "✅" : "🔴").font(.system(size: 22))
                }
            }
            Spacer()
            Button(action: laserTap) {
                Text("NOW").font(.system(size: 28, weight: .black, design: .rounded))
                    .frame(maxWidth: .infinity).frame(height: 90)
                    .background { LiquidGlassBackground(cornerRadius: 26, tint: .green, strong: true) }
            }
            .buttonStyle(PlopButtonStyle())
        }
    }

    private func laserTap() {
        let x = markerPosition(Date())
        guard zone.contains(x) else { bust(); return }
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
        round += 1
        if round >= target.lasers {
            startLoot()
        } else {
            newLaserRound()
        }
    }

    // MARK: Loot

    private func startLoot() {
        loot = 0
        bags = (0..<6).map { _ in makeBag() }
        lootEnds = Date().addingTimeInterval(driver ? 10 : 6)
        withAnimation { phase = .loot }
        Task {
            while Date() < lootEnds {
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
            guard phase == .loot else { return }
            emp.heistFinished(target, success: true, loot: loot)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation { phase = .escaped }
        }
    }

    private func makeBag() -> Bag {
        Bag(x: CGFloat.random(in: 0.1...0.9), y: CGFloat.random(in: 0.1...0.9), value: Int.random(in: target.loot))
    }

    private var lootRoom: some View {
        VStack(spacing: 12) {
            Text("3 · Grab the loot!").font(.title3.weight(.bold))
            TimelineView(.periodic(from: .now, by: 0.1)) { tl in
                let left = max(0, lootEnds.timeIntervalSince(tl.date))
                HStack {
                    Text(String(format: "⏱️ %.1f s", left)).font(.headline.monospacedDigit())
                    Spacer()
                    CoinAmount(amount: loot, size: 18)
                }
            }
            GeometryReader { g in
                ZStack {
                    RoundedRectangle(cornerRadius: 24).fill(Color.white.opacity(0.05))
                    Text("🚨").font(.system(size: 30)).opacity(0.5).position(x: 24, y: 24)
                    ForEach(bags) { b in
                        Button {
                            loot += b.value
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) {
                                bags.removeAll { $0.id == b.id }
                                bags.append(makeBag())
                            }
                        } label: {
                            Text("💰").font(.system(size: 46))
                        }
                        .buttonStyle(PlopButtonStyle())
                        .position(x: b.x * g.size.width, y: b.y * g.size.height)
                        .transition(.scale.combined(with: .opacity))
                    }
                }
            }
        }
    }

    // MARK: Results

    private func bust() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        emp.heistFinished(target, success: false, loot: 0)
        withAnimation { phase = .busted }
        siren = true
    }

    private func result(_ success: Bool) -> some View {
        VStack(spacing: 16) {
            Spacer()
            Text(success ? "🚗💨" : "🚓🚨").font(.system(size: 80))
            Text(success ? "you got away!!!" : "busted.")
                .font(.system(size: 40, weight: .black, design: .serif))
                .foregroundStyle(success ? Color.green : Color.red)
            if success {
                CoinAmount(amount: loot, size: 26, signed: true)
            } else {
                Text("You paid a fine of \(min(target.fine, eco.balance + target.fine).formatted()). Lay low for a while.")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            GameButton(title: "Back to planning", icon: "map") {
                siren = false
                withAnimation { phase = .plan }
            }
            .frame(width: 260)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Random event card

struct EventOverlay: View {
    @ObservedObject private var emp = EmpireStore.shared

    var body: some View {
        if let ev = emp.event {
            ZStack {
                Color.black.opacity(0.55).ignoresSafeArea()
                VStack(spacing: 14) {
                    Text("RANDOM EVENT").font(.system(size: 12, weight: .heavy, design: .rounded)).tracking(4).foregroundStyle(.yellow)
                    Text(ev.emoji).font(.system(size: 70))
                    Text(ev.title).font(.title2.weight(.bold))
                    Text(ev.text).font(.subheadline).multilineTextAlignment(.center).foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        ForEach(Array(ev.choices.enumerated()), id: \.offset) { i, choice in
                            Button { emp.resolve(i) } label: {
                                Text(choice).font(.headline).frame(maxWidth: .infinity).frame(height: 48)
                                    .background { LiquidGlassBackground(cornerRadius: 16, tint: i == 0 ? .yellow : nil, strong: i == 0) }
                            }
                            .buttonStyle(PlopButtonStyle())
                        }
                    }
                }
                .padding(26)
                .themedSurface(cornerRadius: 30)
                .padding(26)
            }
            .transition(.scale(scale: 0.8).combined(with: .opacity))
            .zIndex(10)
        }
    }
}
