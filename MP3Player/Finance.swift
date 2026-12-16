import SwiftUI

// MARK: - Stocks (prices follow a fixed formula, so the future can be "forecast")

struct StockInfo: Identifiable {
    let symbol: String
    let name: String
    let emoji: String
    let base: Double
    let volatility: Double
    let dividend: Double      // per day, as a fraction of the holding's value
    let seed: UInt64
    var id: String { symbol }

    static let all: [StockInfo] = [
        StockInfo(symbol: "DÖNR", name: "Döner Corp", emoji: "🥙", base: 120, volatility: 0.8, dividend: 0.005, seed: 11),
        StockInfo(symbol: "AYRN", name: "Ayran Inc", emoji: "🥛", base: 45, volatility: 0.6, dividend: 0.01, seed: 23),
        StockInfo(symbol: "ZWBL", name: "Zwiebel Holdings", emoji: "🧅", base: 30, volatility: 1.6, dividend: 0, seed: 37),
        StockInfo(symbol: "KNBL", name: "Knoblauch AG", emoji: "🧄", base: 75, volatility: 1.2, dividend: 0, seed: 41),
        StockInfo(symbol: "WHLC", name: "Wheelchair Motors", emoji: "♿", base: 260, volatility: 1.0, dividend: 0.003, seed: 53),
        StockInfo(symbol: "SAUC", name: "Sauce Labs", emoji: "🧴", base: 15, volatility: 2.2, dividend: 0, seed: 67),
        StockInfo(symbol: "FOXX", name: "Fox Entertainment", emoji: "🦊", base: 90, volatility: 1.1, dividend: 0.002, seed: 79),
        StockInfo(symbol: "RSMP", name: "RSMP3 Records", emoji: "🎧", base: 500, volatility: 0.7, dividend: 0.004, seed: 97)
    ]

    static func find(_ symbol: String) -> StockInfo? { all.first { $0.symbol == symbol } }

    private static func noise(_ seed: UInt64, _ i: Int) -> Double {
        var z = seed &* 0x9E3779B97F4A7C15 &+ UInt64(bitPattern: Int64(i)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        z ^= z >> 31
        return Double(z % 2_000_001) / 1_000_000 - 1
    }

    private func smooth(_ t: Double, step: Double, salt: UInt64) -> Double {
        let k = floor(t / step)
        let f = t / step - k
        let a = Self.noise(seed ^ salt, Int(k)), b = Self.noise(seed ^ salt, Int(k) + 1)
        let s = f * f * (3 - 2 * f)
        return a + (b - a) * s
    }

    /// Price at any moment, past or future.
    func price(at date: Date) -> Double {
        let t = date.timeIntervalSince1970 / 60       // minutes
        let ph = Double(seed)
        var x = 0.0
        x += 0.16 * volatility * sin(2 * .pi * t / 360 + ph)          // 6 hour waves
        x += 0.09 * volatility * sin(2 * .pi * t / 95 + ph * 1.7)     // ~1.5 hours
        x += 0.04 * volatility * sin(2 * .pi * t / 21 + ph * 2.3)     // ~20 minutes
        x += 0.10 * volatility * smooth(t, step: 240, salt: 0xA5)       // slow drift
        x += 0.05 * volatility * smooth(t, step: 7, salt: 0x3C)         // jitter
        return max(0.5, base * exp(x))
    }

    func change(over minutes: Double, at date: Date = Date()) -> Double {
        let now = price(at: date), before = price(at: date.addingTimeInterval(-minutes * 60))
        return (now - before) / before
    }
}

// MARK: - Finance store (stocks, bank, lottery)

struct Holding: Codable { var shares: Int; var avgCost: Double }

struct TermDeposit: Codable, Identifiable {
    var id = UUID()
    var amount: Int
    var payout: Int
    var start: Date
    var end: Date
}

struct LottoTicket: Codable, Identifiable {
    var id = UUID()
    var numbers: [Int]
    var drawDay: String
    var checked = false
    var won = 0
}

struct FinanceState: Codable {
    var holdings: [String: Holding] = [:]
    var lastDividend = Date()
    var savings: Double = 0
    var lastAccrual = Date()
    var deposits: [TermDeposit] = []
    var loan: Double = 0
    var loanDue: Date?
    var creditScore = 650
    var tickets: [LottoTicket] = []
    var jackpot: Double = 25_000
    var lastJackpotTick = Date()
    var tradeVolume: Double = 0
}

@MainActor
final class FinanceStore: ObservableObject {
    static let shared = FinanceStore()
    @Published private(set) var f: FinanceState
    @Published var notice: String?

    static let fee = 0.01
    static let lottoPrice = 58   // 50 + 15 % (v7.7)
    static let lottoRange = 1...30
    static let lottoPick = 5
    static let maxSavings: Double = 250_000

    private static let url: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("finance.json")
    }()

    init() {
        if let data = try? Data(contentsOf: Self.url), let saved = try? JSONDecoder().decode(FinanceState.self, from: data) {
            f = saved
        } else {
            f = FinanceState()
        }
    }

    private var eco: Economy { Economy.shared }

    /// Settles everything that happened since last time (interest, dividends, draws, due dates).
    func update(now: Date = Date()) {
        var messages: [String] = []

        // savings interest: 1 % a day, continuously
        let days = now.timeIntervalSince(f.lastAccrual) / 86400
        if days > 0 {
            if f.savings > 0 { f.savings *= pow(1.01, days) }
            if f.loan > 0 { f.loan *= pow(1.03, days) }
            f.lastAccrual = now
        }

        // dividends, paid once at least an hour has passed
        let dHours = now.timeIntervalSince(f.lastDividend) / 3600
        if dHours >= 1 {
            var total = 0.0
            for (sym, h) in f.holdings {
                guard let s = StockInfo.find(sym), s.dividend > 0 else { continue }
                total += Double(h.shares) * s.price(at: now) * s.dividend * min(dHours, 24 * 7) / 24
            }
            f.lastDividend = now
            if total >= 1 {
                eco.earn(Int(total), .stocks, "Dividends")
                messages.append("💸 Dividends: +\(Int(total))")
            }
        }

        // matured deposits
        let matured = f.deposits.filter { $0.end <= now }
        for d in matured {
            eco.earn(d.payout, .bank, "Fixed deposit matured")
            messages.append("🏦 Deposit matured: +\(d.payout)")
        }
        f.deposits.removeAll { $0.end <= now }

        // overdue loan: the bank takes what it can
        if f.loan > 0.5, let due = f.loanDue, due < now {
            let owed = Int(f.loan.rounded(.up))
            let take = min(eco.balance, owed)
            if take > 0, eco.spend(take, .bank, "Loan collected (overdue)") {
                f.loan -= Double(take)
            }
            f.creditScore = max(300, f.creditScore - 80)
            f.loanDue = now.addingTimeInterval(86400)
            messages.append("⚠️ Your loan was overdue. The bank collected \(take).")
            if f.loan < 0.5 { f.loan = 0; f.loanDue = nil }
        }

        // lotto: other players keep buying tickets
        let jHours = now.timeIntervalSince(f.lastJackpotTick) / 3600
        if jHours > 0 {
            f.jackpot += 320 * jHours
            f.lastJackpotTick = now
        }
        // lotto results
        for i in f.tickets.indices where !f.tickets[i].checked {
            let day = f.tickets[i].drawDay
            guard let drawn = Self.drawnNumbers(day: day, now: now) else { continue }
            let hits = Set(f.tickets[i].numbers).intersection(drawn).count
            var prize: Int
            switch hits {
            case 5: prize = Int(f.jackpot); f.jackpot = 25_000
            case 4: prize = 10_000
            case 3: prize = 500
            case 2: prize = 100
            default: prize = 0
            }
            prize = Int((Double(prize) * Luck.payBoost).rounded())   // house luck: wins pay 5 % more
            f.tickets[i].checked = true
            f.tickets[i].won = prize
            if prize > 0 {
                eco.setMax("lottoBest", Double(prize))
                eco.earn(prize, .lottery, hits == 5 ? "LOTTO JACKPOT!!!" : "Lotto: \(hits) numbers right")
                messages.append(hits == 5 ? "🎉 JACKPOT! +\(prize)" : "🎟️ Lotto: \(hits) right, +\(prize)")
            }
        }
        // keep a week of tickets
        let weekAgo = StatsStore.dayKey(now.addingTimeInterval(-7 * 86400))
        f.tickets.removeAll { $0.checked && $0.drawDay < weekAgo }

        if !messages.isEmpty { notice = messages.joined(separator: "\n") }
        save()
    }

    // MARK: Stocks

    func shares(_ symbol: String) -> Int { f.holdings[symbol]?.shares ?? 0 }

    var portfolioValue: Double {
        f.holdings.reduce(0) { sum, kv in
            sum + Double(kv.value.shares) * (StockInfo.find(kv.key)?.price(at: Date()) ?? 0)
        }
    }

    var portfolioCost: Double { f.holdings.values.reduce(0) { $0 + Double($1.shares) * $1.avgCost } }

    func buyCost(_ s: StockInfo, shares n: Int) -> Int {
        let raw = s.price(at: Date()) * Double(n)
        return Int((raw * (1 + Self.fee)).rounded(.up))
    }

    func sellValue(_ s: StockInfo, shares n: Int) -> Int {
        let raw = s.price(at: Date()) * Double(n)
        return Int((raw * (1 - Self.fee)).rounded(.down))
    }

    func buy(_ s: StockInfo, shares n: Int) {
        guard n > 0 else { return }
        let cost = buyCost(s, shares: n)
        guard eco.spend(cost, .stocks, "Bought \(n) \(s.symbol)") else { return }
        var h = f.holdings[s.symbol] ?? Holding(shares: 0, avgCost: 0)
        h.avgCost = (h.avgCost * Double(h.shares) + Double(cost)) / Double(h.shares + n)
        h.shares += n
        f.holdings[s.symbol] = h
        f.tradeVolume += Double(cost)
        eco.addXP(2 + min(30, cost / 500), "Stocks")
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        save()
    }

    func sell(_ s: StockInfo, shares n: Int) {
        guard var h = f.holdings[s.symbol], n > 0, h.shares >= n else { return }
        let value = sellValue(s, shares: n)
        let profit = Double(value) - h.avgCost * Double(n)
        h.shares -= n
        f.holdings[s.symbol] = h.shares > 0 ? h : nil
        eco.earn(value, .stocks, "Sold \(n) \(s.symbol)")
        f.tradeVolume += Double(value)
        if profit > 0 {
            eco.setMax("bestTrade", profit)
            eco.addXP(3 + min(50, Int(profit) / 200), "Stocks")
        }
        UINotificationFeedbackGenerator().notificationOccurred(profit >= 0 ? .success : .warning)
        save()
    }

    // MARK: Bank

    var maxLoan: Int {
        let factor = Double(f.creditScore - 300) / 550     // 0…1
        return Int(Double(eco.level * 600) * (0.4 + factor))
    }

    func deposit(_ amount: Int) {
        let room = Int(Self.maxSavings - f.savings)
        let n = min(amount, room)
        guard n > 0, eco.spend(n, .bank, "Moved to savings") else { return }
        f.savings += Double(n)
        save()
    }

    func withdraw(_ amount: Int) {
        let n = min(amount, Int(f.savings))
        guard n > 0 else { return }
        f.savings -= Double(n)
        eco.earn(n, .bank, "Taken from savings")
        save()
    }

    static let terms: [(days: Int, rate: Double, label: String)] = [(1, 0.025, "1 day"), (3, 0.08, "3 days"), (7, 0.22, "7 days")]

    func openDeposit(_ amount: Int, days: Int, rate: Double) {
        guard amount >= 100, eco.spend(amount, .bank, "Fixed deposit (\(days) d)") else { return }
        f.deposits.append(TermDeposit(amount: amount, payout: Int(Double(amount) * (1 + rate)),
                                      start: Date(), end: Date().addingTimeInterval(Double(days) * 86400)))
        eco.addXP(5, "Bank")
        save()
    }

    func borrow(_ amount: Int) {
        let room = maxLoan - Int(f.loan.rounded(.up))
        let n = min(amount, room)
        guard n > 0 else { return }
        f.loan += Double(n)
        if f.loanDue == nil { f.loanDue = Date().addingTimeInterval(7 * 86400) }
        eco.earn(n, .bank, "Loan")
        save()
    }

    func repay(_ amount: Int) {
        let owed = Int(f.loan.rounded(.up))
        let n = min(amount, owed)
        guard n > 0, eco.spend(n, .bank, "Loan repayment") else { return }
        f.loan -= Double(n)
        if f.loan < 0.5 {
            f.loan = 0
            if let due = f.loanDue, due > Date() { f.creditScore = min(850, f.creditScore + 30) }
            f.loanDue = nil
            eco.addXP(10, "Bank")
        }
        save()
    }

    // MARK: Lotto (daily draw at 20:00)

    static func drawDate(for day: String) -> Date? {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd HH:mm"
        return fmt.date(from: day + " 20:00")
    }

    /// The draw a ticket bought now goes into.
    static func nextDrawDay(now: Date = Date()) -> String {
        let today = StatsStore.dayKey(now)
        if let d = drawDate(for: today), now < d { return today }
        return StatsStore.dayKey(now.addingTimeInterval(86400))
    }

    static func drawnNumbers(day: String, now: Date = Date()) -> Set<Int>? {
        guard let d = drawDate(for: day), now >= d else { return nil }
        var rng = SeededRandom(seed: "lotto-" + day)
        var pool = Array(lottoRange)
        pool.shuffle(using: &rng)
        return Set(pool.prefix(lottoPick))
    }

    func buyTicket(_ numbers: [Int]) {
        guard numbers.count == Self.lottoPick else { return }
        let day = Self.nextDrawDay()
        guard f.tickets.filter({ $0.drawDay == day }).count < 20 else { eco.show("Max 20 tickets per draw"); return }
        guard eco.spend(Self.lottoPrice, .lottery, "Lotto ticket") else { return }
        f.tickets.append(LottoTicket(numbers: numbers.sorted(), drawDay: day))
        f.jackpot += Double(Self.lottoPrice) * 0.4
        eco.addXP(2, "Lottery")
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        save()
    }

    func freeTicket(_ numbers: [Int]) {
        f.tickets.append(LottoTicket(numbers: numbers.sorted(), drawDay: Self.nextDrawDay()))
        save()
    }

    func save() {
        CloudSync.shared.touch("finance")
        if let data = try? JSONEncoder().encode(f) { try? data.write(to: Self.url, options: .atomic) }
    }
}

// MARK: - Stock market UI

struct StocksView: View {
    let onBack: () -> Void
    @ObservedObject private var fin = FinanceStore.shared
    @ObservedObject private var eco = Economy.shared
    @State private var selected: StockInfo?
    private let ticker = Timer.publish(every: 2, on: .main, in: .common).autoconnect()
    @State private var now = Date()

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            if let s = selected {
                StockDetail(stock: s, now: now) { withAnimation(.easeInOut(duration: 0.25)) { selected = nil } }
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                list.transition(.opacity)
            }
        }
        .onReceive(ticker) { _ in now = Date() }
        .onAppear { fin.update() }
    }

    private var list: some View {
        ScrollView {
            VStack(spacing: 12) {
                HStack {
                    BackArrow(action: onBack)
                    Spacer()
                    Text("Stocks").font(.headline)
                    Spacer()
                    CoinAmount(amount: eco.balance).padding(.horizontal, 12).frame(height: 40).themedSurface(cornerRadius: 20)
                }
                portfolio
                ForEach(StockInfo.all) { s in
                    Button { withAnimation(.easeInOut(duration: 0.25)) { selected = s } } label: { row(s) }
                        .buttonStyle(PlopButtonStyle())
                }
                Text("Prices move every second. Trades cost a 1 % fee. Some stocks pay daily dividends.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 4)
                SecretKey(spot: .stocks)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
    }

    private var portfolio: some View {
        let value = fin.portfolioValue, cost = fin.portfolioCost
        let pl = value - cost
        return VStack(alignment: .leading, spacing: 6) {
            Text("Your portfolio").font(.caption).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline) {
                CoinAmount(amount: Int(value), size: 26)
                Spacer()
                if cost > 0 {
                    Text(String(format: "%@%.0f (%.1f%%)", pl >= 0 ? "+" : "", pl, pl / cost * 100))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(pl >= 0 ? Color.green : Color.red)
                }
            }
            if fin.f.holdings.isEmpty {
                Text("You don't own any shares yet. Tap a stock to buy.").font(.caption).foregroundStyle(.secondary)
            } else {
                Text(fin.f.holdings.map { "\(StockInfo.find($0.key)?.emoji ?? "") \($0.value.shares)" }.sorted().joined(separator: "   "))
                    .font(.caption)
            }
        }
        .padding(16)
        .themedSurface(cornerRadius: 22)
    }

    private func row(_ s: StockInfo) -> some View {
        let price = s.price(at: now)
        let ch = s.change(over: 60, at: now)
        return HStack(spacing: 12) {
            Text(s.emoji).font(.system(size: 28)).frame(width: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(s.symbol).font(.headline)
                Text(s.name).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Sparkline(stock: s, now: now).frame(width: 70, height: 30)
            VStack(alignment: .trailing, spacing: 2) {
                Text(String(format: "%.2f", price)).font(.system(size: 16, weight: .bold, design: .rounded)).monospacedDigit()
                Text(String(format: "%@%.2f%%", ch >= 0 ? "+" : "", ch * 100))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(ch >= 0 ? Color.green : Color.red)
            }
            .frame(width: 80, alignment: .trailing)
        }
        .padding(12)
        .themedSurface(cornerRadius: 18)
    }
}

private struct Sparkline: View {
    let stock: StockInfo
    let now: Date

    var body: some View {
        Canvas { ctx, size in
            let pts = (0...30).map { i in stock.price(at: now.addingTimeInterval(Double(i - 30) * 120)) }
            guard let lo = pts.min(), let hi = pts.max(), hi > lo else { return }
            var path = Path()
            for (i, v) in pts.enumerated() {
                let p = CGPoint(x: size.width * CGFloat(i) / 30, y: size.height * (1 - CGFloat((v - lo) / (hi - lo))))
                if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
            ctx.stroke(path, with: .color(pts.last! >= pts.first! ? .green : .red), lineWidth: 1.6)
        }
    }
}

private struct StockDetail: View {
    let stock: StockInfo
    let now: Date
    let onBack: () -> Void
    @ObservedObject private var fin = FinanceStore.shared
    @ObservedObject private var eco = Economy.shared
    @State private var range = 60.0          // minutes of history
    @State private var amount = 1

    private let forecast = 30.0               // minutes ahead

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack {
                    BackArrow(action: onBack)
                    Spacer()
                    Text("\(stock.emoji) \(stock.symbol)").font(.headline)
                    Spacer()
                    CoinAmount(amount: eco.balance).padding(.horizontal, 12).frame(height: 40).themedSurface(cornerRadius: 20)
                }
                header
                chart
                forecastBox
                trade
                position
                SecretKey(spot: .stockDetail)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
    }

    private var header: some View {
        let price = stock.price(at: now)
        let ch = stock.change(over: range, at: now)
        return VStack(alignment: .leading, spacing: 4) {
            Text(stock.name).font(.subheadline).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline) {
                Text(String(format: "%.2f", price))
                    .font(.system(size: 40, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(String(format: "%@%.2f%%", ch >= 0 ? "+" : "", ch * 100))
                    .font(.headline)
                    .foregroundStyle(ch >= 0 ? Color.green : Color.red)
                Spacer()
            }
            if stock.dividend > 0 {
                Text(String(format: "Pays %.1f %% dividend per day", stock.dividend * 100))
                    .font(.caption).foregroundStyle(.green)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var chart: some View {
        VStack(spacing: 10) {
            Picker("", selection: $range) {
                Text("1H").tag(60.0)
                Text("6H").tag(360.0)
                Text("24H").tag(1440.0)
            }
            .pickerStyle(.segmented)

            Canvas { ctx, size in
                let start = now.addingTimeInterval(-range * 60)
                let end = now.addingTimeInterval(forecast * 60)
                let total = end.timeIntervalSince(start)
                let samples = 160
                let pts: [(Date, Double)] = (0...samples).map { i in
                    let d = start.addingTimeInterval(total * Double(i) / Double(samples))
                    return (d, stock.price(at: d))
                }
                let avg = fin.f.holdings[stock.symbol]?.avgCost
                var lo = pts.map(\.1).min() ?? 0, hi = pts.map(\.1).max() ?? 1
                if let avg { lo = min(lo, avg); hi = max(hi, avg) }
                let pad = (hi - lo) * 0.08 + 0.01
                lo -= pad; hi += pad
                func point(_ d: Date, _ v: Double) -> CGPoint {
                    CGPoint(x: size.width * CGFloat(d.timeIntervalSince(start) / total),
                            y: size.height * (1 - CGFloat((v - lo) / (hi - lo))))
                }
                // forecast area
                let nowX = point(now, 0).x
                ctx.fill(Path(CGRect(x: nowX, y: 0, width: size.width - nowX, height: size.height)),
                         with: .color(.white.opacity(0.05)))
                var past = Path(), future = Path()
                var startedFuture = false
                for (i, (d, v)) in pts.enumerated() {
                    let p = point(d, v)
                    if d <= now {
                        if i == 0 { past.move(to: p) } else { past.addLine(to: p) }
                    } else {
                        if !startedFuture { future.move(to: point(now, stock.price(at: now))); startedFuture = true }
                        future.addLine(to: p)
                    }
                }
                let up = stock.price(at: now) >= pts.first!.1
                ctx.stroke(past, with: .color(up ? .green : .red), lineWidth: 2.2)
                ctx.stroke(future, with: .color(.yellow.opacity(0.9)), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                if let avg {
                    var line = Path()
                    line.move(to: CGPoint(x: 0, y: point(now, avg).y))
                    line.addLine(to: CGPoint(x: size.width, y: point(now, avg).y))
                    ctx.stroke(line, with: .color(.blue.opacity(0.7)), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
                let c = point(now, stock.price(at: now))
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - 4, y: c.y - 4, width: 8, height: 8)), with: .color(.white))
            }
            .frame(height: 200)
            HStack(spacing: 14) {
                legend("past", up: true)
                HStack(spacing: 4) { Rectangle().fill(Color.yellow).frame(width: 14, height: 2); Text("forecast (30 min)").font(.caption2) }
                if fin.f.holdings[stock.symbol] != nil {
                    HStack(spacing: 4) { Rectangle().fill(Color.blue).frame(width: 14, height: 2); Text("your buy price").font(.caption2) }
                }
                Spacer()
            }
            .foregroundStyle(.secondary)
        }
        .padding(14)
        .themedSurface(cornerRadius: 22)
    }

    private func legend(_ text: String, up: Bool) -> some View {
        HStack(spacing: 4) { Rectangle().fill(Color.green).frame(width: 14, height: 2); Text(text).font(.caption2) }
    }

    private var forecastBox: some View {
        let points = stride(from: 1.0, through: forecast, by: 1.0).map { m in (m, stock.price(at: now.addingTimeInterval(m * 60))) }
        let high = points.max { $0.1 < $1.1 }!, low = points.min { $0.1 < $1.1 }!
        let price = stock.price(at: now)
        return VStack(alignment: .leading, spacing: 8) {
            Text("🔮 Forecast").font(.headline)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Highest in \(Int(high.0)) min").font(.caption).foregroundStyle(.secondary)
                    Text(String(format: "%.2f  (%@%.1f%%)", high.1, high.1 >= price ? "+" : "", (high.1 - price) / price * 100))
                        .font(.subheadline.weight(.bold)).foregroundStyle(.green)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Lowest in \(Int(low.0)) min").font(.caption).foregroundStyle(.secondary)
                    Text(String(format: "%.2f  (%@%.1f%%)", low.1, low.1 >= price ? "+" : "", (low.1 - price) / price * 100))
                        .font(.subheadline.weight(.bold)).foregroundStyle(.red)
                }
            }
            Text(low.0 < high.0 && low.1 < price ? "Tip: buy around the low, sell around the high." :
                    (high.1 > price * 1.01 ? "Tip: looks like it's going up." : "Tip: might be a good time to sell."))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .themedSurface(cornerRadius: 22)
    }

    private var trade: some View {
        let owned = fin.shares(stock.symbol)
        let price = stock.price(at: now)
        let maxBuy = max(0, Int(Double(eco.balance) / (price * (1 + FinanceStore.fee))))
        return VStack(spacing: 10) {
            HStack {
                Text("Shares").font(.subheadline)
                Spacer()
                Stepper("\(amount)", value: $amount, in: 1...max(1, max(maxBuy, owned)))
                    .fixedSize()
            }
            HStack(spacing: 6) {
                ForEach([1, 10, 100], id: \.self) { n in
                    Button("\(n)") { amount = n }
                        .font(.caption.weight(.bold)).padding(.horizontal, 12).frame(height: 30)
                        .background(Color.white.opacity(0.08), in: Capsule()).buttonStyle(.plain)
                }
                Button("max buy") { amount = max(1, maxBuy) }
                    .font(.caption.weight(.bold)).padding(.horizontal, 12).frame(height: 30)
                    .background(Color.white.opacity(0.08), in: Capsule()).buttonStyle(.plain)
                if owned > 0 {
                    Button("all mine") { amount = owned }
                        .font(.caption.weight(.bold)).padding(.horizontal, 12).frame(height: 30)
                        .background(Color.white.opacity(0.08), in: Capsule()).buttonStyle(.plain)
                }
                Spacer()
            }
            HStack(spacing: 10) {
                Button { fin.buy(stock, shares: amount) } label: {
                    VStack(spacing: 1) {
                        Text("Buy").font(.headline)
                        Text("\(fin.buyCost(stock, shares: amount).formatted())").font(.caption2)
                    }
                    .frame(maxWidth: .infinity).frame(height: 52)
                    .background { LiquidGlassBackground(cornerRadius: 16, tint: .green, strong: true) }
                }
                .buttonStyle(PlopButtonStyle())
                .disabled(fin.buyCost(stock, shares: amount) > eco.balance)
                Button { fin.sell(stock, shares: amount) } label: {
                    VStack(spacing: 1) {
                        Text("Sell").font(.headline)
                        Text("\(fin.sellValue(stock, shares: amount).formatted())").font(.caption2)
                    }
                    .frame(maxWidth: .infinity).frame(height: 52)
                    .background { LiquidGlassBackground(cornerRadius: 16, tint: .red, strong: true) }
                }
                .buttonStyle(PlopButtonStyle())
                .disabled(owned < amount)
                .opacity(owned < amount ? 0.4 : 1)
            }
        }
        .padding(14)
        .themedSurface(cornerRadius: 22)
    }

    @ViewBuilder
    private var position: some View {
        if let h = fin.f.holdings[stock.symbol] {
            let value = Double(h.shares) * stock.price(at: now)
            let pl = value - h.avgCost * Double(h.shares)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("You own \(h.shares) shares").font(.subheadline.weight(.semibold))
                    Text(String(format: "bought at %.2f on average", h.avgCost)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    CoinAmount(amount: Int(value), size: 15)
                    Text(String(format: "%@%.0f", pl >= 0 ? "+" : "", pl))
                        .font(.caption.weight(.bold)).foregroundStyle(pl >= 0 ? Color.green : Color.red)
                }
            }
            .padding(14)
            .themedSurface(cornerRadius: 18)
        }
    }
}

// MARK: - Bank UI

struct BankView: View {
    let onBack: () -> Void
    @ObservedObject private var fin = FinanceStore.shared
    @ObservedObject private var eco = Economy.shared
    @State private var amount = 100
    @State private var tick = Date()
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HStack {
                        BackArrow(action: onBack)
                        Spacer()
                        Text("🏦 Döner Bank").font(.headline)
                        Spacer()
                        CoinAmount(amount: eco.balance).padding(.horizontal, 12).frame(height: 40).themedSurface(cornerRadius: 20)
                    }
                    amountPicker
                    savings
                    deposits
                    loan
                    SecretKey(spot: .bank)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
        }
        .onAppear { fin.update() }
        .onReceive(timer) { tick = $0 }
    }

    private var amountPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Amount").font(.caption).foregroundStyle(.secondary)
            HStack {
                CoinAmount(amount: amount, size: 24)
                Spacer()
                Stepper("", value: $amount, in: 10...1_000_000, step: 50).labelsHidden()
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach([100, 500, 1000, 5000, 10000, 50000], id: \.self) { n in
                        Button(n >= 1000 ? "\(n / 1000)k" : "\(n)") { amount = n }
                            .font(.caption.weight(.bold)).padding(.horizontal, 12).frame(height: 30)
                            .background(Color.white.opacity(amount == n ? 0.25 : 0.08), in: Capsule()).buttonStyle(.plain)
                    }
                    Button("all") { amount = max(10, eco.balance) }
                        .font(.caption.weight(.bold)).padding(.horizontal, 12).frame(height: 30)
                        .background(Color.white.opacity(0.08), in: Capsule()).buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .themedSurface(cornerRadius: 20)
    }

    private var savings: some View {
        let live = fin.f.savings * pow(1.01, tick.timeIntervalSince(fin.f.lastAccrual) / 86400)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("💰 Savings").font(.headline)
                Spacer()
                Text("1 % per day").font(.caption.weight(.semibold)).foregroundStyle(.green)
            }
            Text(String(format: "%.2f", live))
                .font(.system(size: 30, weight: .black, design: .rounded))
                .monospacedDigit()
            Text("Grows every second. Max \(Int(FinanceStore.maxSavings).formatted()).").font(.caption2).foregroundStyle(.secondary)
            HStack(spacing: 10) {
                bankButton("Deposit", tint: .green) { fin.update(); fin.deposit(amount) }
                bankButton("Withdraw", tint: .orange) { fin.update(); fin.withdraw(amount) }
            }
        }
        .padding(16)
        .themedSurface(cornerRadius: 22)
    }

    private var deposits: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("🔒 Fixed deposits").font(.headline)
            Text("Lock coins away for a while and get more back. You can't take them out early.")
                .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 8) {
                ForEach(Array(FinanceStore.terms.enumerated()), id: \.offset) { _, t in
                    Button { fin.openDeposit(amount, days: t.days, rate: t.rate) } label: {
                        VStack(spacing: 2) {
                            Text(t.label).font(.subheadline.weight(.bold))
                            Text("+\(Int(t.rate * 100)) %").font(.caption).foregroundStyle(.green)
                        }
                        .frame(maxWidth: .infinity).frame(height: 56)
                        .themedSurface(cornerRadius: 16)
                    }
                    .buttonStyle(PlopButtonStyle())
                }
            }
            ForEach(fin.f.deposits) { d in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(d.amount.formatted()) → \(d.payout.formatted())").font(.subheadline.weight(.semibold))
                        Text("ready " + d.end.formatted(.relative(presentation: .named))).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    ProgressView(value: min(1, max(0, tick.timeIntervalSince(d.start) / d.end.timeIntervalSince(d.start))))
                        .frame(width: 90)
                }
                .padding(10)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(16)
        .themedSurface(cornerRadius: 22)
    }

    private var loan: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("💳 Loan").font(.headline)
                Spacer()
                Text("credit score \(fin.f.creditScore)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(fin.f.creditScore >= 700 ? Color.green : (fin.f.creditScore >= 550 ? Color.yellow : Color.red))
            }
            Text("3 % interest per day. Pay it back within 7 days, or the bank takes it from your wallet and your credit score drops.")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("You owe").font(.caption).foregroundStyle(.secondary)
                    Text(String(format: "%.0f", fin.f.loan)).font(.title3.weight(.bold)).foregroundStyle(fin.f.loan > 0 ? Color.red : Color.primary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("You can borrow up to").font(.caption).foregroundStyle(.secondary)
                    Text(max(0, fin.maxLoan - Int(fin.f.loan.rounded(.up))).formatted()).font(.title3.weight(.bold))
                }
            }
            if let due = fin.f.loanDue {
                Text("Due " + due.formatted(.relative(presentation: .named)))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(due < Date().addingTimeInterval(86400) ? Color.red : Color.secondary)
            }
            HStack(spacing: 10) {
                bankButton("Borrow", tint: .purple) { fin.update(); fin.borrow(amount) }
                bankButton("Pay back", tint: .blue) { fin.update(); fin.repay(amount) }
            }
        }
        .padding(16)
        .themedSurface(cornerRadius: 22)
    }

    private func bankButton(_ title: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            Text(title).font(.headline)
                .frame(maxWidth: .infinity).frame(height: 48)
                .background { LiquidGlassBackground(cornerRadius: 16, tint: tint, strong: true) }
        }
        .buttonStyle(PlopButtonStyle())
    }
}

// MARK: - Lottery & scratch cards UI

struct LotteryView: View {
    let onBack: () -> Void
    @ObservedObject private var fin = FinanceStore.shared
    @ObservedObject private var eco = Economy.shared
    @State private var picked: Set<Int> = []
    @State private var tick = Date()
    @State private var scratching = false
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            if scratching {
                ScratchCardView { withAnimation(.easeInOut(duration: 0.3)) { scratching = false } }
                    .transition(.opacity)
            } else {
                ScrollView {
                    VStack(spacing: 14) {
                        HStack {
                            BackArrow(action: onBack)
                            Spacer()
                            Text("🎟️ Lotto").font(.headline)
                            Spacer()
                            CoinAmount(amount: eco.balance).padding(.horizontal, 12).frame(height: 40).themedSurface(cornerRadius: 20)
                        }
                        jackpotCard
                        picker
                        scratchCard
                        myTickets
                        SecretKey(spot: .lottery)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 40)
                }
                .transition(.opacity)
            }
        }
        .onAppear { fin.update() }
        .onReceive(timer) { now in
            tick = now
            if Int(now.timeIntervalSince1970) % 15 == 0 { fin.update() }
        }
    }

    private var jackpotCard: some View {
        let day = FinanceStore.nextDrawDay(now: tick)
        let draw = FinanceStore.drawDate(for: day) ?? tick
        let left = max(0, Int(draw.timeIntervalSince(tick)))
        return VStack(spacing: 6) {
            Text("JACKPOT").font(.system(size: 13, weight: .heavy, design: .rounded)).tracking(4).foregroundStyle(.yellow)
            CoinAmount(amount: Int(fin.f.jackpot), size: 34)
            Text(String(format: "next draw in %02d:%02d:%02d · every day at 20:00", left / 3600, (left % 3600) / 60, left % 60))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            Text("5 right: jackpot · 4: 10,000 · 3: 500 · 2: 100").font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .themedSurface(cornerRadius: 24)
    }

    private var picker: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Pick \(FinanceStore.lottoPick) numbers").font(.headline)
                Spacer()
                Button("Quick pick") {
                    var pool = Array(FinanceStore.lottoRange)
                    pool.shuffle(using: &secureRandom)
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { picked = Set(pool.prefix(FinanceStore.lottoPick)) }
                }
                .font(.subheadline.weight(.semibold))
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                ForEach(Array(FinanceStore.lottoRange), id: \.self) { n in
                    let on = picked.contains(n)
                    Button {
                        if on { picked.remove(n) } else if picked.count < FinanceStore.lottoPick { picked.insert(n) }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    } label: {
                        Text("\(n)")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .frame(maxWidth: .infinity).frame(height: 40)
                            .background(on ? Color.yellow : Color.white.opacity(0.08), in: Circle())
                            .foregroundStyle(on ? Color.black : Color.primary)
                    }
                    .buttonStyle(.plain)
                }
            }
            Button {
                fin.buyTicket(Array(picked))
                withAnimation { picked = [] }
            } label: {
                HStack(spacing: 6) {
                    Text("Buy ticket")
                    CoinAmount(amount: FinanceStore.lottoPrice, size: 14)
                }
                .font(.headline)
                .frame(maxWidth: .infinity).frame(height: 50)
                .background { LiquidGlassBackground(cornerRadius: 18, tint: .yellow, strong: picked.count == FinanceStore.lottoPick) }
            }
            .buttonStyle(PlopButtonStyle())
            .disabled(picked.count != FinanceStore.lottoPick)
            .opacity(picked.count == FinanceStore.lottoPick ? 1 : 0.5)
        }
        .padding(14)
        .themedSurface(cornerRadius: 22)
    }

    private var scratchCard: some View {
        Button { withAnimation(.easeInOut(duration: 0.3)) { scratching = true } } label: {
            HStack(spacing: 14) {
                CoinIcon(size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Scratch cards").font(.headline)
                    Text("Instant win up to 1,000 · \(ScratchCardView.price) coins each").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
            }
            .padding(16)
            .themedSurface(cornerRadius: 20)
        }
        .buttonStyle(PlopButtonStyle())
    }

    private var myTickets: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("My tickets").font(.headline)
            if fin.f.tickets.isEmpty {
                Text("No tickets yet.").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(fin.f.tickets.reversed()) { t in
                let drawn = FinanceStore.drawnNumbers(day: t.drawDay, now: tick)
                HStack(spacing: 6) {
                    ForEach(t.numbers, id: \.self) { n in
                        let hit = drawn?.contains(n) == true
                        Text("\(n)")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .frame(width: 30, height: 30)
                            .background(hit ? Color.green : Color.white.opacity(0.1), in: Circle())
                    }
                    Spacer()
                    if drawn == nil {
                        Text(t.drawDay == StatsStore.dayKey(tick) ? "today 20:00" : "tomorrow").font(.caption2).foregroundStyle(.secondary)
                    } else if t.won > 0 {
                        CoinAmount(amount: t.won, size: 13, signed: true)
                    } else {
                        Text("no luck").font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            if let last = fin.f.tickets.last(where: { FinanceStore.drawnNumbers(day: $0.drawDay, now: tick) != nil }),
               let drawn = FinanceStore.drawnNumbers(day: last.drawDay, now: tick) {
                Text("Last draw: " + drawn.sorted().map(String.init).joined(separator: " · "))
                    .font(.caption.weight(.semibold))
                    .padding(.top, 4)
            }
        }
        .padding(14)
        .themedSurface(cornerRadius: 22)
    }
}

struct ScratchCardView: View {
    let onBack: () -> Void
    static let price = 29   // 25 + 15 % (v7.7)
    private static let prizes: [(String, Int, Double)] = [("💎", 1000, 0.003), ("♿", 250, 0.012), ("🦊", 100, 0.03),
                                                          ("🥙", 50, 0.08), ("🍀", 25, 0.12)]
    private static let symbols = ["💎", "♿", "🦊", "🥙", "🍀", "🧅"]

    @State private var cells: [String] = []
    @State private var revealed: Set<Int> = []
    @State private var prize = 0
    @State private var paid = false
    @ObservedObject private var eco = Economy.shared

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                BackArrow(action: onBack)
                Spacer()
                CoinAmount(amount: eco.balance).padding(.horizontal, 12).frame(height: 40).themedSurface(cornerRadius: 20)
            }
            Text("Scratch card").font(.system(size: 28, weight: .light, design: .serif)).italic()
            Text("3 of the same wins · 💎 1000 · ♿ 250 · 🦊 100 · 🥙 50 · 🍀 25").font(.caption).foregroundStyle(.secondary)
            if cells.isEmpty {
                Spacer()
                Button(action: buy) {
                    HStack(spacing: 6) { Text("Buy a card"); CoinAmount(amount: Self.price, size: 15) }
                        .font(.headline).padding(.horizontal, 28).frame(height: 54)
                        .background { LiquidGlassBackground(cornerRadius: 27, tint: .yellow, strong: true) }
                }
                .buttonStyle(PlopButtonStyle())
                Spacer()
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(96), spacing: 10), count: 3), spacing: 10) {
                    ForEach(0..<9, id: \.self) { i in
                        ZStack {
                            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.1))
                            Text(cells[i]).font(.system(size: 46))
                            if !revealed.contains(i) {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(LinearGradient(colors: [Color(white: 0.85), Color(white: 0.55), Color(white: 0.8)],
                                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                                    .overlay(Text("?").font(.title.weight(.black)).foregroundStyle(.white.opacity(0.6)))
                                    .transition(.opacity.combined(with: .scale(scale: 1.2)))
                            }
                        }
                        .frame(width: 96, height: 96)
                        .onTapGesture { scratch(i) }
                    }
                }
                if revealed.count == 9 {
                    VStack(spacing: 10) {
                        if prize > 0 {
                            Text("you won!!!").font(.system(size: 30, weight: .bold, design: .serif)).foregroundStyle(.green)
                            CoinAmount(amount: prize, size: 22, signed: true)
                        } else {
                            Text("no luck.").font(.system(size: 26, weight: .light, design: .serif)).italic()
                        }
                        GameButton(title: "Another one", icon: "arrow.clockwise") { buy() }
                            .frame(width: 220)
                    }
                    .transition(.scale.combined(with: .opacity))
                } else {
                    Button("Reveal all") { withAnimation(.easeOut(duration: 0.4)) { revealed = Set(0..<9) }; finish() }
                        .font(.subheadline.weight(.semibold))
                }
                Spacer()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 20)
    }

    private func buy() {
        guard Economy.shared.bet(Self.price, game: "Scratch card") else { return }
        // house luck: every prize is 10 % more likely
        var roll = Double.random(in: 0..<1, using: &secureRandom) / Luck.winBoost
        var win: (String, Int)?
        for p in Self.prizes {
            if roll < p.2 { win = (p.0, p.1); break }
            roll -= p.2
        }
        var grid: [String] = []
        if let win { grid = Array(repeating: win.0, count: 3) }
        // fill without making any other triple
        while grid.count < 9 {
            let s = Self.symbols.randomElement(using: &secureRandom)!
            if s == win?.0 { continue }
            if grid.filter({ $0 == s }).count >= 2 { continue }
            grid.append(s)
        }
        withAnimation(.easeInOut(duration: 0.3)) {
            cells = grid.shuffled(using: &secureRandom)
            revealed = []
            prize = win?.1 ?? 0
            paid = false
        }
    }

    private func scratch(_ i: Int) {
        guard !revealed.contains(i) else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        _ = withAnimation(.easeOut(duration: 0.35)) { revealed.insert(i) }
        if revealed.count == 9 { finish() }
    }

    private func finish() {
        guard !paid else { return }
        paid = true
        if prize > 0 {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            Economy.shared.payout(prize, bet: Self.price, game: "Scratch card")
        } else {
            Economy.shared.lost(Self.price)
        }
    }
}

// MARK: - Cloud sync (CloudSync.swift)

extension FinanceStore {
    func syncData() -> Data? { try? JSONEncoder().encode(f) }

    /// Takes over the save from another device. Returns it re-encoded, or nil if it doesn't decode.
    func applySynced(_ data: Data) -> Data? {
        guard let new = try? JSONDecoder().decode(FinanceState.self, from: data) else { return nil }
        f = new
        save()
        return try? JSONEncoder().encode(new)
    }
}
