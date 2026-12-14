import SwiftUI
import UIKit

// v7.6 casino games: Döner derby (race), Pachinko, Craps, Street crossing,
// Giant slots and Multi slots. All use bet() → payout() / lost().

// MARK: - Shared slot maths (same odds as the classic Slots)

enum SlotMath {
    /// Three reel symbols. The ♿♿♿ jackpot comes up 1 in 220 spins.
    /// With house luck: the jackpot is 1 in 200, and a losing spin is sometimes spun again.
    static func spin() -> (reels: [String], jackpot: Bool) {
        if Luck.win(1.0 / 220) {
            return ([jackpotSymbol, jackpotSymbol, jackpotSymbol], true)
        }
        var out = plain()
        if SlotsGame.payout(out) == 0, Luck.retry(0.4) { out = plain() }
        return (out, false)
    }

    private static func plain() -> [String] {
        var out: [String]
        repeat {
            out = (0..<3).map { _ in slotReel.randomElement(using: &secureRandom)! }
        } while out.allSatisfy { $0 == jackpotSymbol }
        return out
    }

    static let gold = LinearGradient(colors: [Color(red: 1, green: 0.85, blue: 0.4), Color(red: 0.7, green: 0.48, blue: 0.1)],
                                     startPoint: .top, endPoint: .bottom)
}

/// Blinking bulbs in a row.
private struct Bulbs: View {
    let count: Int
    var size: CGFloat = 8
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.35)) { tl in
            let tick = Int(tl.date.timeIntervalSinceReferenceDate / 0.35)
            HStack(spacing: size * 1.2) {
                ForEach(0..<count, id: \.self) { i in
                    let on = (i + tick) % 2 == 0
                    Circle().fill(on ? Color.yellow : Color(red: 0.5, green: 0.35, blue: 0.1))
                        .frame(width: size, height: size)
                        .shadow(color: on ? .yellow : .clear, radius: 4)
                }
            }
        }
    }
}

// MARK: - Döner derby

struct DonerDerbyGame: View {
    let onBack: () -> Void

    private static let names = ["Sauce Bolt", "Onion Express", "Spicy Lightning", "Garlic Gallop", "Ayran Dream", "Zoran's Pick"]
    private static let colors: [Color] = [.red, .orange, .yellow, .green, .cyan, .purple]
    private static let baseChances = [0.30, 0.22, 0.17, 0.13, 0.10, 0.08]

    @State private var chances = DonerDerbyGame.baseChances
    @State private var pick = 0
    @State private var bet = 50
    @State private var racing = false
    @State private var finished = false
    @State private var start = Date()
    @State private var times: [Double] = Array(repeating: 6, count: 6)
    @State private var wobble: [(Double, Double, Double)] = Array(repeating: (0, 0, 0), count: 6)
    @State private var winner: Int?
    @State private var won: Bool?
    @State private var lastWin = 0

    private func multiplier(_ i: Int) -> Double { (0.95 / chances[i] * 10).rounded(.down) / 10 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 12) {
                HStack { BackArrow(action: onBack); Spacer() }
                Text("döner derby").font(.system(size: 30, weight: .light, design: .serif)).italic()

                track

                Group {
                    if let won {
                        RoundResult(won: won, amount: lastWin,
                                    text: won ? "you won!!!" : "\(Self.names[winner ?? 0]) won.")
                    } else {
                        Text(racing ? "and they're off…" : "pick a runner")
                            .font(.system(size: 18, weight: .light, design: .serif)).italic()
                    }
                }
                .frame(height: 50)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(0..<6, id: \.self) { i in
                        Button {
                            hapticTap()
                            pick = i
                        } label: {
                            HStack(spacing: 6) {
                                Circle().fill(Self.colors[i]).frame(width: 10, height: 10)
                                Text(Self.names[i]).font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                                Spacer(minLength: 2)
                                Text(String(format: "%.1f×", multiplier(i))).font(.system(size: 13, weight: .heavy, design: .rounded).monospacedDigit())
                            }
                            .padding(.horizontal, 10)
                            .frame(height: 38)
                            .background(Color.white.opacity(pick == i ? 0.25 : 0.07), in: RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .disabled(racing)

                BetBar(bet: $bet, disabled: racing)
                GameButton(title: "Start race", icon: "flag.checkered") { race() }
                    .disabled(racing)
                    .opacity(racing ? 0.5 : 1)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .onAppear { newOdds() }
    }

    private var track: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !racing)) { tl in
            let elapsed = racing ? tl.date.timeIntervalSince(start) : (finished ? 100 : 0)
            VStack(spacing: 4) {
                ForEach(0..<6, id: \.self) { i in
                    GeometryReader { geo in
                        let p = position(i, elapsed)
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(i % 2 == 0 ? 0.07 : 0.04))
                            // finish line
                            Rectangle()
                                .fill(Color.white.opacity(0.6))
                                .frame(width: 3)
                                .offset(x: geo.size.width - 36)
                            HStack(spacing: 2) {
                                Text("\(i + 1)")
                                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                                    .frame(width: 16, height: 16)
                                    .background(Self.colors[i], in: Circle())
                                    .foregroundStyle(.black)
                                Text("🥙").font(.system(size: 24))
                                    .rotationEffect(.degrees(racing ? sin(elapsed * 18 + Double(i)) * 8 : 0))
                            }
                            .offset(x: p * (geo.size.width - 48))
                            if finished, winner == i {
                                Text("🏆").font(.system(size: 18)).frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 4)
                            }
                        }
                    }
                    .frame(height: 34)
                }
            }
            .padding(8)
            .themedSurface(cornerRadius: 20)
        }
    }

    /// 0 = start, 1 = finish line.
    private func position(_ i: Int, _ e: Double) -> Double {
        let base = min(1, e / times[i])
        let w = wobble[i]
        let jiggle = w.0 * sin(e * w.1 + w.2) * base * (1 - base) * 4
        return max(0, min(1, base + jiggle))
    }

    private func newOdds() {
        chances = Self.baseChances.shuffled(using: &secureRandom)
    }

    private func race() {
        guard !racing, Economy.shared.bet(bet, game: "Döner derby") else { return }
        let stake = bet
        let chosen = pick
        let payoutMultiplier = multiplier(chosen)

        // decide the winner by the odds, then script the race around it
        let odds = chances
        let race: () -> Int = {
            var roll = Double.random(in: 0..<1, using: &secureRandom)
            for i in 0..<6 {
                roll -= odds[i]
                if roll < 0 { return i }
            }
            return 5
        }
        var win = race()
        if win != chosen, Luck.retry(odds[chosen]) { win = race() }   // house luck
        var t = (0..<6).map { _ in Double.random(in: 5.25...6.6) }
        t[win] = 5.0
        times = t
        wobble = (0..<6).map { _ in (Double.random(in: 0.04...0.09), Double.random(in: 1.5...3.5), Double.random(in: 0...6)) }
        winner = win
        won = nil
        finished = false
        start = Date()
        racing = true
        hapticTap(.medium)

        Task {
            await delay(5.05)
            hapticNote(win == chosen ? .success : .error)
            await delay((t.max() ?? 6) - 5.0)
            racing = false
            finished = true
            if win == chosen {
                let total = Int(Double(stake) * payoutMultiplier)
                Economy.shared.payout(total, bet: stake, game: "Döner derby")
                lastWin = total
            } else {
                Economy.shared.lost(stake)
            }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { won = win == chosen }
            await delay(1.2)
            if !racing { newOdds() }
        }
    }
}

// MARK: - Pachinko

struct PachinkoGame: View {
    let onBack: () -> Void

    private struct Ball: Identifiable {
        let id: Int
        var x: CGFloat
        var y: CGFloat
    }

    private enum Pocket { case out, half, one, two, tulip }

    // lattice: x = 0.05 + j * 0.05 (j 0…18), rows of pegs every 0.062
    private static let rows = 12
    private static let top: CGFloat = 0.1
    private static let rowH: CGFloat = 0.062
    private static let tulipRow = 6

    @State private var bet = 20
    @State private var balls: [Ball] = []
    @State private var nextID = 0
    @State private var digits = [7, 7, 7]
    @State private var reelBusy = false
    @State private var tulipOpen = false
    @State private var log: [String] = []
    @State private var session = 0

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 10) {
                HStack {
                    BackArrow(action: onBack)
                    Spacer()
                    if session != 0 {
                        Text("session").font(.caption).foregroundStyle(.secondary)
                        CoinAmount(amount: session, size: 15, signed: true)
                    }
                }

                // the digital screen
                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { i in
                        Text("\(digits[i])")
                            .font(.system(size: 34, weight: .black, design: .rounded).monospacedDigit())
                            .foregroundStyle(digits.allSatisfy { $0 == digits[0] } && !reelBusy ? Color.yellow : Color.white)
                            .frame(width: 46, height: 52)
                            .background(Color.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 8))
                    }
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color(red: 0.25, green: 0.05, blue: 0.35)))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(SlotMath.gold, lineWidth: 3))

                board

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(log.prefix(14).enumerated()), id: \.offset) { _, s in
                            Text(s).font(.system(size: 12, weight: .bold, design: .rounded))
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background((s == "0×" ? Color.red : Color.green).opacity(0.3), in: Capsule())
                        }
                    }
                }
                .frame(height: 24)

                Text("pockets 0.5× · 1.5× · 2.5× · the tulip spins the screen: 3 of a kind = 25×, else 2×")
                    .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
                BetBar(bet: $bet)
                GameButton(title: "Launch ball", icon: "circle.circle") { launch() }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
    }

    private var board: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                Canvas { ctx, size in
                    // pegs
                    for r in 0..<Self.rows {
                        let y = (Self.top + CGFloat(r) * Self.rowH + Self.rowH / 2) * size.height
                        let offset: CGFloat = r % 2 == 0 ? 0.1 : 0.05
                        var x = offset
                        while x < 0.96 {
                            if !(r >= Self.tulipRow - 1 && r <= Self.tulipRow && abs(x - 0.5) < 0.04) {
                                let p = CGPoint(x: x * size.width, y: y)
                                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 2.5, y: p.y - 2.5, width: 5, height: 5)),
                                         with: .color(Color(white: 0.85)))
                            }
                            x += 0.1
                        }
                    }
                    // pockets
                    let labels = ["out", "0.5×", "1.5×", "2.5×", "2.5×", "1.5×", "0.5×", "out"]
                    let pw = size.width * 0.9 / 8
                    let py = (Self.top + CGFloat(Self.rows) * Self.rowH + 0.02) * size.height
                    for (i, label) in labels.enumerated() {
                        let r = CGRect(x: size.width * 0.05 + CGFloat(i) * pw + 1, y: py, width: pw - 2, height: size.height - py - 4)
                        let color: Color = label == "out" ? .red : (label == "2.5×" ? .yellow : .green)
                        ctx.fill(Path(roundedRect: r, cornerRadius: 5), with: .color(color.opacity(0.25)))
                        ctx.draw(Text(label).font(.system(size: 10, weight: .heavy, design: .rounded)),
                                 at: CGPoint(x: r.midX, y: r.midY))
                    }
                }
                // tulip
                Text(tulipOpen ? "🌷" : "🌱")
                    .font(.system(size: 26))
                    .scaleEffect(tulipOpen ? 1.3 : 1)
                    .position(x: w * 0.5, y: (Self.top + CGFloat(Self.tulipRow) * Self.rowH + Self.rowH * 0.7) * h)
                ForEach(balls) { b in
                    Circle()
                        .fill(RadialGradient(colors: [.white, Color(white: 0.55)], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 7))
                        .frame(width: 11, height: 11)
                        .position(x: b.x * w, y: b.y * h)
                }
            }
        }
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(LinearGradient(colors: [Color(red: 0.15, green: 0.2, blue: 0.35), Color(red: 0.05, green: 0.08, blue: 0.15)],
                                     startPoint: .top, endPoint: .bottom))
        )
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Color(white: 0.7), lineWidth: 2))
    }

    private func launch() {
        guard balls.count < 6, Economy.shared.bet(bet, game: "Pachinko") else { return }
        let stake = bet
        hapticTap(.rigid)

        // outcome first: out 42 %, ½× 25 %, 1.5× 20 %, 2.5× 7 %, tulip 6 %  (about 95 % back)
        let draw: () -> Pocket = {
            let u = Double.random(in: 0..<1, using: &secureRandom)
            return u < 0.42 ? .out : u < 0.67 ? .half : u < 0.87 ? .one : u < 0.94 ? .two : .tulip
        }
        var pocket = draw()
        // house luck: a losing ball (out or ½×) is sometimes launched again
        if pocket == .out || pocket == .half, Luck.retry(0.33) { pocket = draw() }

        let steps: Int
        let target: Int
        switch pocket {
        case .tulip:
            steps = Self.tulipRow
            target = 9
        default:
            steps = Self.rows
            let options: [Int]
            switch pocket {
            case .out: options = [0, 7]
            case .half: options = [1, 6]
            case .one: options = [2, 5]
            default: options = [3, 4]
            }
            let p = options.randomElement(using: &secureRandom)!
            // lattice columns inside pocket p
            let lo = 0.05 + CGFloat(p) * 0.1125, hi = lo + 0.1125
            let cols = (0...18).filter { j in
                let x = 0.05 + CGFloat(j) * 0.05
                return x > lo + 0.005 && x < hi - 0.005
            }
            target = cols.randomElement(using: &secureRandom) ?? 9
        }
        let path = Self.walk(to: target, steps: steps)
        let id = nextID
        nextID += 1
        balls.append(Ball(id: id, x: 0.05 + CGFloat(path[0]) * 0.05, y: 0.02))

        Task {
            for (r, j) in path.enumerated() {
                let y = Self.top + CGFloat(r) * Self.rowH + Self.rowH * 0.55
                withAnimation(.easeIn(duration: r == 0 ? 0.25 : 0.12)) {
                    if let i = balls.firstIndex(where: { $0.id == id }) {
                        balls[i].x = 0.05 + CGFloat(j) * 0.05
                        balls[i].y = y
                    }
                }
                if r > 0 && r % 3 == 0 { hapticTap(.soft) }
                await delay(r == 0 ? 0.25 : 0.12)
            }
            var total = 0
            switch pocket {
            case .tulip:
                withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { tulipOpen = true }
                balls.removeAll { $0.id == id }
                hapticNote(.warning)
                while reelBusy { await delay(0.1) }
                reelBusy = true
                let jackpot = Luck.win(1.0 / 6)   // house luck
                let n = Int.random(in: 1...7, using: &secureRandom)
                var final = [n, n, n]
                if !jackpot {
                    repeat { final = (0..<3).map { _ in Int.random(in: 1...7, using: &secureRandom) } } while Set(final).count == 1
                }
                for k in 0..<3 {
                    for _ in 0..<(8 + k * 5) {
                        digits[k] = Int.random(in: 1...7)
                        await delay(0.05)
                    }
                    digits[k] = final[k]
                    hapticTap(.light)
                }
                reelBusy = false
                withAnimation(.easeOut(duration: 0.4)) { tulipOpen = false }
                total = stake * (jackpot ? 25 : 2)
                if jackpot { hapticNote(.success) }
                log.insert(jackpot ? "🌷 25×" : "🌷 2×", at: 0)
            default:
                let y = Self.top + CGFloat(Self.rows) * Self.rowH + 0.06
                withAnimation(.easeIn(duration: 0.15)) {
                    if let i = balls.firstIndex(where: { $0.id == id }) { balls[i].y = y }
                }
                await delay(0.3)
                balls.removeAll { $0.id == id }
                switch pocket {
                case .half: total = stake / 2
                case .one: total = stake * 3 / 2
                case .two: total = stake * 5 / 2
                default: total = 0
                }
                log.insert(pocket == .out ? "0×" : pocket == .half ? "0.5×" : pocket == .one ? "1.5×" : "2.5×", at: 0)
            }
            if total > 0 {
                Economy.shared.payout(total, bet: stake, game: "Pachinko")
            } else {
                Economy.shared.lost(stake)
            }
            session += total - stake
        }
    }

    /// Random walk on the lattice that ends at `target` after `steps` rows.
    private static func walk(to target: Int, steps: Int) -> [Int] {
        for _ in 0..<200 {
            let starts = (2...16).filter { s in abs(target - s) <= steps && (target - s - steps) % 2 == 0 }
            guard let s = starts.randomElement() else { break }
            let ups = (steps + (target - s)) / 2
            var moves = Array(repeating: 1, count: ups) + Array(repeating: -1, count: steps - ups)
            moves.shuffle()
            var path = [s]
            var ok = true
            for m in moves {
                let n = path.last! + m
                if n < 0 || n > 18 { ok = false; break }
                path.append(n)
            }
            if ok { return path }
        }
        return Array(repeating: target, count: steps + 1)
    }
}

// MARK: - Craps

private struct PipDie: View {
    let value: Int
    var size: CGFloat = 70

    private static let spots: [[(CGFloat, CGFloat)]] = [
        [],
        [(0.5, 0.5)],
        [(0.27, 0.27), (0.73, 0.73)],
        [(0.27, 0.27), (0.5, 0.5), (0.73, 0.73)],
        [(0.27, 0.27), (0.73, 0.27), (0.27, 0.73), (0.73, 0.73)],
        [(0.27, 0.27), (0.73, 0.27), (0.5, 0.5), (0.27, 0.73), (0.73, 0.73)],
        [(0.27, 0.25), (0.73, 0.25), (0.27, 0.5), (0.73, 0.5), (0.27, 0.75), (0.73, 0.75)]
    ]

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.2, style: .continuous)
                .fill(LinearGradient(colors: [.white, Color(white: 0.85)], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.4), radius: 4, y: 3)
            ForEach(Array(Self.spots[max(0, min(6, value))].enumerated()), id: \.offset) { _, s in
                Circle().fill(value == 1 ? Color.red : Color.black)
                    .frame(width: size * 0.17, height: size * 0.17)
                    .position(x: s.0 * size, y: s.1 * size)
            }
        }
        .frame(width: size, height: size)
    }
}

struct CrapsGame: View {
    let onBack: () -> Void

    private enum BetKind: String, CaseIterable { case pass = "Pass line", dontPass = "Don't pass", field = "Field" }

    @State private var kind = BetKind.pass
    @State private var bet = 50
    @State private var dice = [3, 4]
    @State private var spin = [0.0, 0.0]
    @State private var rolling = false
    @State private var point: Int?
    @State private var stake = 0
    @State private var message = "pass line wins on 7 or 11"
    @State private var won: Bool?
    @State private var lastWin = 0

    private var inRound: Bool { point != nil }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 14) {
                HStack { BackArrow(action: onBack); Spacer() }
                Text("craps").font(.system(size: 30, weight: .light, design: .serif)).italic()

                VStack(spacing: 16) {
                    HStack(spacing: 6) {
                        ForEach([4, 5, 6, 8, 9, 10], id: \.self) { n in
                            Text("\(n)")
                                .font(.system(size: 16, weight: .heavy, design: .rounded))
                                .frame(maxWidth: .infinity).frame(height: 34)
                                .background(point == n ? Color.yellow.opacity(0.85) : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                                .foregroundStyle(point == n ? Color.black : Color.primary)
                        }
                    }
                    HStack(spacing: 22) {
                        PipDie(value: dice[0]).rotationEffect(.degrees(spin[0]))
                        PipDie(value: dice[1]).rotationEffect(.degrees(spin[1]))
                    }
                    .frame(height: 110)
                    Text(point.map { "point is \($0) · hit it again before a 7" } ?? message)
                        .font(.system(size: 16, weight: .light, design: .serif)).italic()
                        .multilineTextAlignment(.center)
                    Group {
                        if let won { RoundResult(won: won, amount: lastWin, text: won ? nil : (lastWin == -1 ? "push." : nil)) } else { Color.clear }
                    }
                    .frame(height: 50)
                }
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 24).fill(Color(red: 0.05, green: 0.35, blue: 0.18).opacity(0.85)))
                .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Color(red: 0.55, green: 0.35, blue: 0.15), lineWidth: 5))

                HStack(spacing: 6) {
                    ForEach(BetKind.allCases, id: \.self) { k in
                        OptionPill(title: k.rawValue, selected: kind == k) { kind = k; message = help(k) }
                    }
                }
                .disabled(inRound || rolling)
                Text(help(kind)).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)

                Spacer(minLength: 0)
                BetBar(bet: $bet, disabled: inRound || rolling)
                GameButton(title: inRound ? "Roll again" : "Roll", icon: "dice") { roll() }
                    .disabled(rolling)
                    .opacity(rolling ? 0.5 : 1)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
    }

    private func help(_ k: BetKind) -> String {
        switch k {
        case .pass: return "wins on 7 or 11, loses on 2, 3, 12. other numbers set a point: roll it again before a 7. pays 2×"
        case .dontPass: return "the opposite: wins on 2 or 3, 12 is a push. after a point, a 7 wins. pays 2×"
        case .field: return "one roll: wins on 2, 3, 4, 9, 10, 11, 12. pays 2×, and 3× on 2 or 12"
        }
    }

    private func roll() {
        guard !rolling else { return }
        if !inRound {
            guard Economy.shared.bet(bet, game: "Craps") else { return }
            stake = bet
            won = nil
        }
        rolling = true
        hapticTap(.medium)
        var a = Int.random(in: 1...6, using: &secureRandom), b = Int.random(in: 1...6, using: &secureRandom)
        // house luck: a roll that would lose you the bet is sometimes rolled again
        if losing(a + b), Luck.retry(0.47) {
            a = Int.random(in: 1...6, using: &secureRandom); b = Int.random(in: 1...6, using: &secureRandom)
        }
        Task {
            for i in 0..<10 {
                dice = [Int.random(in: 1...6), Int.random(in: 1...6)]
                withAnimation(.linear(duration: 0.06)) { spin = [Double(i) * 37, Double(i) * -41] }
                await delay(0.06)
            }
            dice = [a, b]
            withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { spin = [0, 0] }
            hapticTap(.rigid)
            resolve(a + b)
            rolling = false
        }
    }

    /// True when this sum ends the round as a loss.
    private func losing(_ sum: Int) -> Bool {
        switch kind {
        case .field: return [5, 6, 7, 8].contains(sum)
        case .pass: return point.map { sum == 7 && $0 != 7 } ?? [2, 3, 12].contains(sum)
        case .dontPass: return point.map { sum == $0 } ?? [7, 11].contains(sum)
        }
    }

    private func resolve(_ sum: Int) {
        switch kind {
        case .field:
            if [2, 12].contains(sum) { finish(win: true, total: stake * 3) }
            else if [3, 4, 9, 10, 11].contains(sum) { finish(win: true, total: stake * 2) }
            else { finish(win: false, total: 0) }
        case .pass:
            if let p = point {
                if sum == p { finish(win: true, total: stake * 2) } else if sum == 7 { finish(win: false, total: 0) }
            } else if [7, 11].contains(sum) { finish(win: true, total: stake * 2) }
            else if [2, 3, 12].contains(sum) { finish(win: false, total: 0) }
            else { withAnimation { point = sum } }
        case .dontPass:
            if let p = point {
                if sum == 7 { finish(win: true, total: stake * 2) } else if sum == p { finish(win: false, total: 0) }
            } else if [2, 3].contains(sum) { finish(win: true, total: stake * 2) }
            else if sum == 12 { push() }
            else if [7, 11].contains(sum) { finish(win: false, total: 0) }
            else { withAnimation { point = sum } }
        }
    }

    private func finish(win: Bool, total: Int) {
        if win {
            Economy.shared.payout(total, bet: stake, game: "Craps")
            lastWin = total
            hapticNote(.success)
        } else {
            Economy.shared.lost(stake)
            lastWin = 0
            hapticNote(.error)
        }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
            point = nil
            won = win
        }
    }

    private func push() {
        Economy.shared.payout(stake, bet: stake, game: "Craps")
        lastWin = -1
        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
            point = nil
            won = false
        }
    }
}

// MARK: - Street crossing

struct StreetCrossingGame: View {
    let onBack: () -> Void

    private enum Phase { case idle, walking, hit, cashed }
    private static let lanes = 20
    private static let levels: [(String, Double)] = [("easy", 0.04), ("medium", 0.10), ("hard", 0.18), ("insane", 0.30)]

    @State private var level = 1
    @State private var bet = 50
    @State private var stake = 0
    @State private var phase = Phase.idle
    @State private var at = 0                 // lanes crossed
    @State private var moving = false
    @State private var crashLane: Int?
    @State private var crashY: CGFloat = -120
    @State private var lastWin = 0

    private var risk: Double { Self.levels[level].1 }

    private func multiplier(_ k: Int) -> Double {
        ((0.97 / pow(1 - risk, Double(k))) * 100).rounded(.down) / 100
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 12) {
                HStack { BackArrow(action: onBack); Spacer() }
                Text("street crossing").font(.system(size: 30, weight: .light, design: .serif)).italic()

                road

                Group {
                    switch phase {
                    case .hit: RoundResult(won: false, text: "run over. 🚑")
                    case .cashed: RoundResult(won: true, amount: lastWin)
                    case .walking: Text(String(format: "%.2f× right now", at == 0 ? 1 : multiplier(at)))
                            .font(.system(size: 20, weight: .heavy, design: .rounded).monospacedDigit())
                    case .idle: Text("cross lane by lane. every lane raises the multiplier.")
                            .font(.system(size: 16, weight: .light, design: .serif)).italic()
                    }
                }
                .frame(height: 50)

                HStack(spacing: 6) {
                    ForEach(0..<Self.levels.count, id: \.self) { i in
                        OptionPill(title: Self.levels[i].0, selected: level == i) { level = i }
                    }
                }
                .disabled(phase == .walking)

                Spacer(minLength: 0)
                BetBar(bet: $bet, disabled: phase == .walking)
                if phase == .walking {
                    HStack(spacing: 10) {
                        GameButton(title: "Go", icon: "figure.roll") { step() }
                            .disabled(moving)
                        GameButton(title: at > 0 ? String(format: "Cash out %.2f×", multiplier(at)) : "Cash out", icon: "banknote") { cashOut() }
                            .disabled(moving || at == 0)
                            .opacity(at == 0 ? 0.5 : 1)
                    }
                } else {
                    GameButton(title: "Start", icon: "play.fill") { begin() }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
    }

    private var road: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    sidewalk(start: true).id(0)
                    ForEach(1...Self.lanes, id: \.self) { k in lane(k).id(k) }
                    sidewalk(start: false).id(Self.lanes + 1)
                }
            }
            .frame(height: 300)
            .background(Color(white: 0.16))
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .onChange(of: at) { _, k in
                withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo(k, anchor: .center) }
            }
            .onChange(of: phase) { _, p in
                if p == .idle || p == .walking && at == 0 { proxy.scrollTo(0, anchor: .leading) }
            }
        }
    }

    private func sidewalk(start: Bool) -> some View {
        ZStack {
            Color(white: 0.45)
            VStack(spacing: 18) {
                ForEach(0..<8, id: \.self) { _ in Rectangle().fill(Color(white: 0.38)).frame(height: 2) }
            }
            if start && at == 0 { player }
            if !start { Text("🥙").font(.system(size: 34)) }
            if !start && at == Self.lanes { player.offset(y: 44) }
        }
        .frame(width: 80)
    }

    private func lane(_ k: Int) -> some View {
        let crossed = k <= at
        return ZStack {
            Color(white: 0.2)
            // dashed divider on the right
            VStack(spacing: 10) {
                ForEach(0..<12, id: \.self) { _ in Rectangle().fill(Color.white.opacity(0.5)).frame(width: 3, height: 14) }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)

            // traffic in lanes ahead
            if !crossed && phase != .hit || (phase == .hit && k != crashLane && k > at) {
                TimelineView(.animation) { tl in
                    let t = tl.date.timeIntervalSinceReferenceDate
                    let speed = 260 + Double(k % 4) * 60
                    let y = (t * speed + Double(k) * 137).truncatingRemainder(dividingBy: 520) - 110
                    Text(k % 3 == 0 ? "🚕" : (k % 3 == 1 ? "🚗" : "🚙"))
                        .font(.system(size: 34))
                        .rotationEffect(.degrees(-90))
                        .offset(y: CGFloat(y) - 150)
                }
                .allowsHitTesting(false)
            }
            if crossed { Text("🚧").font(.system(size: 26)).offset(y: -112) }

            // multiplier manhole
            Text(String(format: "%.2f×", multiplier(k)))
                .font(.system(size: 13, weight: .heavy, design: .rounded).monospacedDigit())
                .frame(width: 64, height: 64)
                .background(Circle().fill(crossed ? Color.green.opacity(0.45) : Color(white: 0.32)))
                .overlay(Circle().strokeBorder(Color(white: 0.5), lineWidth: 2))
                .offset(y: 70)

            if k == at && at > 0 && at < Self.lanes || (phase == .hit && k == crashLane) { player }
            if phase == .hit && k == crashLane {
                Text("🚚").font(.system(size: 46)).rotationEffect(.degrees(-90)).offset(y: crashY)
            }
        }
        .frame(width: 92)
        .clipped()
    }

    private var player: some View {
        Text(phase == .hit ? "💥" : "♿").font(.system(size: 40))
    }

    private func begin() {
        guard Economy.shared.bet(bet, game: "Street crossing") else { return }
        stake = bet
        at = 0
        crashLane = nil
        lastWin = 0
        phase = .walking
        hapticTap(.medium)
    }

    private func step() {
        guard phase == .walking, !moving, at < Self.lanes else { return }
        moving = true
        let next = at + 1
        let hit = !Luck.win(1 - risk)   // house luck
        Task {
            if hit {
                crashLane = next
                crashY = -200
                withAnimation(.easeInOut(duration: 0.18)) { at = next }
                await delay(0.15)
                withAnimation(.easeIn(duration: 0.22)) { crashY = 0 }
                await delay(0.22)
                hapticNote(.error)
                hapticTap(.heavy)
                phase = .hit
                Economy.shared.lost(stake)
            } else {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { at = next }
                hapticTap(.light)
                await delay(0.25)
                if next == Self.lanes { cashOut() }
            }
            moving = false
        }
    }

    private func cashOut() {
        guard phase == .walking, at > 0 else { return }
        let total = Int(Double(stake) * multiplier(at))
        Economy.shared.payout(total, bet: stake, game: "Street crossing")
        lastWin = total
        hapticNote(.success)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { phase = .cashed }
    }
}

// MARK: - Giant slots

struct GiantSlotsGame: View {
    let onBack: () -> Void

    @State private var reels = ["🍒", "♿", "💎"]
    @State private var spinning = [false, false, false]
    @State private var busy = false
    @State private var bet = 50
    @State private var lastWin: Int?
    @State private var lever: CGFloat = 0
    @State private var celebrate = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 10) {
                HStack { BackArrow(action: onBack); Spacer() }

                GeometryReader { geo in
                    machine(size: geo.size)
                }

                Group {
                    if let lastWin {
                        if lastWin > 0 { CoinAmount(amount: lastWin, size: 26, signed: true) }
                        else { Text("no luck.").font(.system(size: 22, weight: .light, design: .serif)).italic() }
                    } else {
                        Text("pull the lever or tap spin").font(.system(size: 18, weight: .light, design: .serif)).italic()
                    }
                }
                .frame(height: 36)
                .transition(.scale.combined(with: .opacity))

                BetBar(bet: $bet, disabled: busy)
                GameButton(title: "Spin", icon: "arrow.triangle.2.circlepath") { spin() }
                    .disabled(busy)
                    .opacity(busy ? 0.5 : 1)
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 16)

            if celebrate {
                CoinShower().allowsHitTesting(false).transition(.opacity)
            }
        }
    }

    private func machine(size: CGSize) -> some View {
        let leverW: CGFloat = 34
        let w = size.width - leverW - 6
        let h = size.height
        let cell = min((w - 60) / 3 / 0.9, h * 0.5)
        return HStack(alignment: .center, spacing: 6) {
            VStack(spacing: 12) {
                // marquee
                VStack(spacing: 6) {
                    Bulbs(count: 11, size: 7)
                    Text("MEGA ♿ SLOTS")
                        .font(.system(size: min(34, w * 0.1), weight: .black, design: .serif))
                        .tracking(3)
                        .foregroundStyle(SlotMath.gold)
                        .shadow(color: .orange.opacity(0.8), radius: 8)
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                }
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 18).fill(Color(red: 0.18, green: 0.03, blue: 0.28)))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(SlotMath.gold, lineWidth: 4))

                // reels
                HStack(spacing: 8) {
                    ForEach(0..<3, id: \.self) { i in
                        Reel(symbol: reels[i], spinning: spinning[i], cell: cell)
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color.black.opacity(0.8)))
                .overlay(Rectangle().fill(Color.red.opacity(0.6)).frame(height: 3))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(SlotMath.gold, lineWidth: 4))

                Text("pair ×1.2 · fruit ×10 · 🔔 ×15 · ⭐ ×25 · 💎 ×50 · ♿♿♿ ×100")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
                Bulbs(count: 11, size: 7)
            }
            .padding(14)
            .frame(width: w, height: h)
            .background(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(LinearGradient(colors: [Color(red: 0.85, green: 0.12, blue: 0.15), Color(red: 0.4, green: 0.02, blue: 0.05)],
                                         startPoint: .top, endPoint: .bottom))
            )
            .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(SlotMath.gold, lineWidth: 7))

            // lever: drag the knob down
            ZStack(alignment: .top) {
                Capsule().fill(LinearGradient(colors: [Color(white: 0.85), Color(white: 0.45)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 10, height: h * 0.5)
                    .offset(y: 20)
                Circle()
                    .fill(RadialGradient(colors: [Color(red: 1, green: 0.4, blue: 0.4), Color(red: 0.6, green: 0, blue: 0)],
                                         center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 22))
                    .frame(width: 34, height: 34)
                    .offset(y: lever)
                    .gesture(
                        DragGesture()
                            .onChanged { v in if !busy { lever = max(0, min(h * 0.45, v.translation.height)) } }
                            .onEnded { _ in
                                let pulled = lever > h * 0.25
                                withAnimation(.spring(response: 0.4, dampingFraction: 0.5)) { lever = 0 }
                                if pulled { spin() }
                            }
                    )
            }
            .frame(width: leverW, height: h * 0.6)
        }
    }

    private func spin() {
        guard !busy, Economy.shared.bet(bet, game: "Giant slots") else { return }
        let stake = bet
        busy = true
        withAnimation(.easeOut(duration: 0.2)) { lastWin = nil }
        hapticTap(.heavy)
        let result = SlotMath.spin()
        Task {
            withAnimation(.easeOut(duration: 0.15)) { spinning = [true, true, true] }
            for i in 0..<3 {
                await delay(i == 0 ? 1.2 : (i == 2 && result.reels[0] == result.reels[1] ? 1.3 : 0.6))
                reels[i] = result.reels[i]
                hapticTap(.rigid)
                withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { spinning[i] = false }
            }
            let total = Int((Double(stake) * SlotsGame.payout(result.reels)).rounded(.down))
            if total > 0 {
                Economy.shared.payout(total, bet: stake, game: result.jackpot ? "Giant slots JACKPOT" : "Giant slots")
            } else {
                Economy.shared.lost(stake)
            }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { lastWin = total > stake ? total : 0 }
            if total >= stake * 10 {
                hapticNote(.success)
                withAnimation { celebrate = true }
                await delay(2.5)
                withAnimation { celebrate = false }
            }
            busy = false
        }
    }
}

/// Falling ♿ coins for big wins.
private struct CoinShower: View {
    @State private var start = Date()
    private let drops: [(x: CGFloat, delay: Double, speed: Double, size: CGFloat)] = (0..<40).map { _ in
        (CGFloat.random(in: 0...1), Double.random(in: 0...1.2), Double.random(in: 380...700), CGFloat.random(in: 18...34))
    }

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation) { tl in
                let t = tl.date.timeIntervalSince(start)
                ZStack {
                    ForEach(0..<drops.count, id: \.self) { i in
                        let d = drops[i]
                        let y = CGFloat(max(0, t - d.delay) * d.speed) - 40
                        CoinIcon(size: d.size)
                            .rotationEffect(.degrees(t * 200 + Double(i) * 20))
                            .position(x: d.x * geo.size.width, y: y)
                    }
                }
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Multi slots

struct MultiSlotsGame: View {
    let onBack: () -> Void

    @State private var count = 3
    @State private var bet = 20
    @State private var reels: [[String]] = Array(repeating: ["🍒", "🔔", "💎"], count: 5)
    @State private var spinning: [[Bool]] = Array(repeating: [false, false, false], count: 5)
    @State private var wins: [Int?] = Array(repeating: nil, count: 5)
    @State private var busy = false
    @State private var total: Int?
    @State private var flash = 0.0

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            Color.yellow.opacity(flash).ignoresSafeArea().allowsHitTesting(false)
            VStack(spacing: 10) {
                HStack {
                    BackArrow(action: onBack)
                    Spacer()
                    Text("multi slots").font(.system(size: 22, weight: .light, design: .serif)).italic()
                }

                GeometryReader { geo in
                    let rowH = (geo.size.height - CGFloat(count - 1) * 8) / CGFloat(count)
                    let cell = min(rowH - 18, (geo.size.width - 120) / 3 / 0.9)
                    VStack(spacing: 8) {
                        ForEach(0..<count, id: \.self) { m in
                            HStack(spacing: 10) {
                                HStack(spacing: 5) {
                                    ForEach(0..<3, id: \.self) { i in
                                        Reel(symbol: reels[m][i], spinning: spinning[m][i], cell: cell)
                                    }
                                }
                                .padding(6)
                                .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.8)))
                                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(SlotMath.gold, lineWidth: 3))

                                Group {
                                    if let w = wins[m] {
                                        if w > 0 { CoinAmount(amount: w, size: 14, signed: true) }
                                        else { Text("–").font(.headline).foregroundStyle(.secondary) }
                                    } else {
                                        Text("#\(m + 1)").font(.system(size: 14, weight: .heavy, design: .rounded)).foregroundStyle(.secondary)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .padding(8)
                            .frame(height: rowH)
                            .background(
                                RoundedRectangle(cornerRadius: 18)
                                    .fill(LinearGradient(colors: [Color(red: 0.8, green: 0.1, blue: 0.15), Color(red: 0.4, green: 0.02, blue: 0.06)],
                                                         startPoint: .top, endPoint: .bottom))
                            )
                            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(SlotMath.gold, lineWidth: 3))
                        }
                    }
                }

                Group {
                    if let total {
                        if total > 0 { CoinAmount(amount: total, size: 24, signed: true) }
                        else { Text("no luck.").font(.system(size: 20, weight: .light, design: .serif)).italic() }
                    } else {
                        Text("\(count) machines · \((bet * count).formatted()) per spin")
                            .font(.system(size: 16, weight: .light, design: .serif)).italic()
                    }
                }
                .frame(height: 34)

                HStack(spacing: 6) {
                    Text("machines").font(.caption).foregroundStyle(.secondary)
                    ForEach([3, 4, 5], id: \.self) { n in
                        OptionPill(title: "\(n)", selected: count == n) { count = n }
                    }
                    Spacer()
                }
                .disabled(busy)
                BetBar(bet: $bet, disabled: busy)
                GameButton(title: "Spin all", icon: "arrow.triangle.2.circlepath") { spin() }
                    .disabled(busy)
                    .opacity(busy ? 0.5 : 1)
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
    }

    private func spin() {
        let n = count
        let stake = bet * n
        guard !busy, Economy.shared.bet(stake, game: "Multi slots") else { return }
        busy = true
        total = nil
        wins = Array(repeating: nil, count: 5)
        hapticTap(.heavy)
        let results = (0..<n).map { _ in SlotMath.spin() }
        Task {
            for m in 0..<n { spinning[m] = [true, true, true] }
            await delay(0.9)
            var sum = 0
            for m in 0..<n {
                for i in 0..<3 {
                    await delay(0.22)
                    reels[m][i] = results[m].reels[i]
                    hapticTap(.light)
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) { spinning[m][i] = false }
                }
                let w = Int((Double(bet) * SlotsGame.payout(results[m].reels)).rounded(.down))
                sum += w
                withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { wins[m] = w }
                if w > bet { hapticNote(.success) }
            }
            if sum > 0 {
                Economy.shared.payout(sum, bet: stake, game: results.contains { $0.jackpot } ? "Multi slots JACKPOT" : "Multi slots")
            } else {
                Economy.shared.lost(stake)
            }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { total = sum > stake ? sum : 0 }
            if sum >= stake * 3 {
                for _ in 0..<3 {
                    withAnimation(.easeOut(duration: 0.12)) { flash = 0.35 }
                    await delay(0.12)
                    withAnimation(.easeIn(duration: 0.12)) { flash = 0 }
                    await delay(0.12)
                }
            }
            busy = false
        }
    }
}
