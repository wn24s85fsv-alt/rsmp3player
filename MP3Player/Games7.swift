import SwiftUI
import UIKit

// v7.3 gambling games: Hi-Lo, onion tower, limbo, dice, plinko, video poker,
// shell game, hot potato, multiplier wheel and coin pusher.

// MARK: - Shared bits

@MainActor
func hapticTap(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
    UIImpactFeedbackGenerator(style: style).impactOccurred()
}

@MainActor
func hapticNote(_ type: UINotificationFeedbackGenerator.FeedbackType) {
    UINotificationFeedbackGenerator().notificationOccurred(type)
}

/// Small option button ("easy", "2×" …), like the ones in Mines and Crash.
struct OptionPill: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button {
            hapticTap()
            action()
        } label: {
            Text(title)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .padding(.horizontal, 11)
                .frame(height: 30)
                .background(Color.white.opacity(selected ? 0.25 : 0.08), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// "you won!!!" / "you lost." with the coins won.
struct RoundResult: View {
    let won: Bool
    var amount = 0
    var text: String?

    var body: some View {
        VStack(spacing: 4) {
            Text(text ?? (won ? "you won!!!" : "you lost."))
                .font(.system(size: 24, weight: .bold, design: .serif))
                .foregroundStyle(won ? Color.green : Color.red)
            if won && amount > 0 { CoinAmount(amount: amount, size: 16, signed: true) }
        }
        .transition(.scale.combined(with: .opacity))
    }
}

private func randomCard() -> PlayingCard {
    PlayingCard(rank: Int.random(in: 1...13, using: &secureRandom),
                suit: PlayingCard.Suit.allCases.randomElement(using: &secureRandom) ?? .spades)
}

// MARK: - Hi-Lo

struct HiLoGame: View {
    let onBack: () -> Void
    @State private var bet = 50
    @State private var stake = 0
    @State private var card = randomCard()
    @State private var trail: [PlayingCard] = []
    @State private var multiplier = 1.0
    @State private var streak = 0
    @State private var playing = false
    @State private var outcome: Bool?
    @State private var lastWin = 0

    /// Chance that the next card is higher-or-same / lower-or-same (Ace is low).
    private func chance(higher: Bool) -> Double {
        higher ? Double(14 - card.rank) / 13 : Double(card.rank) / 13
    }

    private func step(higher: Bool) -> Double { 0.97 / chance(higher: higher) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 14) {
                HStack { BackArrow(action: onBack); Spacer() }
                VStack(spacing: 2) {
                    Text(playing ? String(format: "×%.2f", multiplier) : "hi-lo")
                        .font(.system(size: 34, weight: .black, design: .rounded))
                        .contentTransition(.numericText())
                    Text(playing ? "streak \(streak)" : "higher or lower? Ace is low")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(height: 60)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: -20) {
                        ForEach(trail.prefix(8)) { c in
                            CardFace(card: c).scaleEffect(0.5).frame(width: 40, height: 56)
                                .transition(.move(edge: .trailing).combined(with: .opacity))
                        }
                    }
                    .padding(.horizontal, 10)
                }
                .frame(height: 60)

                CardFace(card: card)
                    .scaleEffect(1.7)
                    .frame(width: 124, height: 178)
                    .id(card.id)
                    .transition(.asymmetric(insertion: .move(edge: .top).combined(with: .opacity),
                                            removal: .opacity))

                Group {
                    if let outcome {
                        RoundResult(won: outcome, amount: lastWin)
                    } else {
                        Color.clear
                    }
                }
                .frame(height: 56)

                Spacer(minLength: 0)

                if playing {
                    HStack(spacing: 10) {
                        guessButton(higher: true)
                        guessButton(higher: false)
                    }
                    HStack(spacing: 10) {
                        GameButton(title: "Skip", icon: "forward.fill") { skip() }
                        GameButton(title: "Cash out \(Int(Double(stake) * multiplier).formatted())", icon: "banknote") { cashOut() }
                            .disabled(streak == 0)
                            .opacity(streak == 0 ? 0.5 : 1)
                    }
                } else {
                    BetBar(bet: $bet)
                    GameButton(title: "Start", icon: "play.fill") { start() }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
    }

    private func guessButton(higher: Bool) -> some View {
        let m = step(higher: higher)
        return Button { guess(higher: higher) } label: {
            VStack(spacing: 2) {
                Label(higher ? "Higher" : "Lower", systemImage: higher ? "arrow.up" : "arrow.down")
                    .font(.body.weight(.semibold))
                Text(String(format: "×%.2f · %d%%", m, Int((chance(higher: higher) * 100).rounded())))
                    .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 60)
            .themedSurface(cornerRadius: 16)
        }
        .buttonStyle(PlopButtonStyle())
        .disabled(m < 1)
        .opacity(m < 1 ? 0.4 : 1)
    }

    private func start() {
        guard Economy.shared.bet(bet, game: "Hi-Lo") else { return }
        stake = bet
        withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
            multiplier = 1
            streak = 0
            trail = []
            outcome = nil
            card = randomCard()
            playing = true
        }
    }

    private func skip() {
        hapticTap()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
            trail.insert(card, at: 0)
            card = randomCard()
        }
    }

    private func guess(higher: Bool) {
        guard playing else { return }
        let m = step(higher: higher)
        let old = card.rank
        var next = randomCard()
        let wins: (PlayingCard) -> Bool = { higher ? $0.rank >= old : $0.rank <= old }
        if !wins(next), Luck.retry(chance(higher: higher)) { next = randomCard() }   // house luck
        let ok = wins(next)
        withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
            trail.insert(card, at: 0)
            card = next
        }
        if ok {
            hapticTap(.medium)
            withAnimation { multiplier *= m; streak += 1 }
        } else {
            hapticNote(.error)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
                playing = false
                outcome = false
            }
            Economy.shared.lost(stake)
        }
    }

    private func cashOut() {
        guard playing, streak > 0 else { return }
        let total = Int(Double(stake) * multiplier)
        Economy.shared.payout(total, bet: stake, game: "Hi-Lo")
        hapticNote(.success)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
            lastWin = total
            outcome = true
            playing = false
        }
    }
}

// MARK: - Onion tower

struct OnionTowerGame: View {
    let onBack: () -> Void

    enum Mode: Int, CaseIterable {
        case easy, medium, hard
        var tiles: Int { [4, 3, 2][rawValue] }
        var name: String { ["easy", "medium", "hard"][rawValue] }
    }

    private let floors = 8
    @State private var bet = 50
    @State private var stake = 0
    @State private var mode: Mode = .medium
    @State private var onions: [Int] = []
    @State private var picks: [Int] = []
    @State private var playing = false
    @State private var boom: Int?
    @State private var cashed: Int?

    private func multiplier(_ climbed: Int) -> Double {
        guard climbed > 0 else { return 1 }
        let t = Double(mode.tiles)
        return pow(t / (t - 1), Double(climbed)) * 0.97
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 12) {
                HStack { BackArrow(action: onBack); Spacer() }
                VStack(spacing: 2) {
                    Text(playing ? String(format: "×%.2f", multiplier(picks.count)) : "onion tower")
                        .font(.system(size: 32, weight: .black, design: .rounded))
                        .contentTransition(.numericText())
                    if let cashed {
                        CoinAmount(amount: cashed, size: 16, signed: true)
                    } else if boom != nil {
                        Text("onion. 🧅💥").font(.system(size: 18, weight: .bold, design: .serif)).foregroundStyle(.red)
                    } else {
                        Text("climb to the top, one onion per floor").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(height: 56)

                VStack(spacing: 6) {
                    ForEach((0..<floors).reversed(), id: \.self) { f in floorRow(f) }
                }

                Spacer(minLength: 0)

                if playing {
                    GameButton(title: "Cash out \(Int(Double(stake) * multiplier(picks.count)).formatted())", icon: "banknote") { cashOut() }
                        .disabled(picks.isEmpty)
                        .opacity(picks.isEmpty ? 0.5 : 1)
                } else {
                    HStack(spacing: 6) {
                        ForEach(Mode.allCases, id: \.self) { m in
                            OptionPill(title: m.name, selected: mode == m) { mode = m }
                        }
                        Spacer()
                    }
                    BetBar(bet: $bet)
                    GameButton(title: "Climb", icon: "arrow.up.to.line") { start() }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
    }

    private func floorRow(_ f: Int) -> some View {
        let isCurrent = playing && f == picks.count
        let over = !playing && !onions.isEmpty
        return HStack(spacing: 6) {
            ForEach(0..<mode.tiles, id: \.self) { i in
                let picked = f < picks.count && picks[f] == i
                let isOnion = onions.count > f && onions[f] == i
                let show = picked || (over && f < onions.count) || (boom == f && isOnion)
                Button { pick(floor: f, tile: i) } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(show ? (isOnion ? Color.red.opacity(boom == f ? 0.6 : 0.22) : Color.green.opacity(picked ? 0.4 : 0.12))
                                       : Color.white.opacity(isCurrent ? 0.2 : 0.07))
                        if show {
                            Text(isOnion ? "🧅" : "🥙").font(.system(size: 20))
                                .opacity(picked || boom == f ? 1 : 0.5)
                        }
                    }
                    .frame(height: 38)
                }
                .buttonStyle(PlopButtonStyle())
                .disabled(!isCurrent)
            }
            Text(String(format: "×%.2f", multiplier(f + 1)))
                .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(f < picks.count ? Color.green : Color.secondary)
                .frame(width: 58, alignment: .trailing)
        }
    }

    private func start() {
        guard Economy.shared.bet(bet, game: "Onion tower") else { return }
        stake = bet
        withAnimation(.easeInOut(duration: 0.25)) {
            onions = (0..<floors).map { _ in Int.random(in: 0..<mode.tiles, using: &secureRandom) }
            picks = []
            boom = nil
            cashed = nil
            playing = true
        }
    }

    private func pick(floor f: Int, tile i: Int) {
        guard playing, f == picks.count, f < onions.count else { return }
        // house luck: sometimes the onion was under another tile after all
        if onions[f] == i, mode.tiles > 1, Luck.rescue(Double(mode.tiles - 1) / Double(mode.tiles)) {
            onions[f] = (i + Int.random(in: 1..<mode.tiles, using: &secureRandom)) % mode.tiles
        }
        if onions[f] == i {
            hapticNote(.error)
            hapticTap(.heavy)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
                boom = f
                playing = false
            }
            Economy.shared.lost(stake)
        } else {
            hapticTap()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { picks.append(i) }
            if picks.count == floors {
                Economy.shared.count("towerTop")
                cashOut()
            }
        }
    }

    private func cashOut() {
        guard playing, !picks.isEmpty else { return }
        let total = Int(Double(stake) * multiplier(picks.count))
        Economy.shared.payout(total, bet: stake, game: "Onion tower")
        hapticNote(.success)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
            cashed = total
            playing = false
        }
    }
}

// MARK: - Limbo

struct LimboGame: View {
    let onBack: () -> Void
    @State private var bet = 50
    @State private var target = 2.0
    @State private var shown = 1.0
    @State private var rolling = false
    @State private var won: Bool?
    @State private var lastWin = 0
    @State private var history: [Double] = []

    private let targets: [Double] = [1.5, 2, 3, 5, 10, 25, 100]

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 14) {
                HStack { BackArrow(action: onBack); Spacer() }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(history.prefix(12).enumerated()), id: \.offset) { _, h in
                            Text(String(format: "%.2f×", h))
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background((h >= 2 ? Color.green : Color.red).opacity(0.3), in: Capsule())
                        }
                    }
                }
                .frame(height: 26)

                Spacer(minLength: 0)
                VStack(spacing: 8) {
                    Text(String(format: "%.2f×", shown))
                        .font(.system(size: 72, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(won == nil ? Color.primary : (won == true ? Color.green : Color.red))
                        .minimumScaleFactor(0.4)
                        .lineLimit(1)
                    Text("target \(String(format: "%g", target))×")
                        .font(.system(size: 18, weight: .light, design: .serif)).italic()
                        .foregroundStyle(.secondary)
                    Group {
                        if let won { RoundResult(won: won, amount: lastWin) } else { Color.clear }
                    }
                    .frame(height: 56)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .themedSurface(cornerRadius: 24)
                Spacer(minLength: 0)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("target").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Text(String(format: "win chance %.1f %%", 97 / target)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(targets, id: \.self) { t in
                                OptionPill(title: String(format: "%g×", t), selected: target == t) { target = t }
                            }
                        }
                    }
                }
                .disabled(rolling)
                BetBar(bet: $bet, disabled: rolling)
                GameButton(title: "Roll", icon: "dice") { roll() }
                    .disabled(rolling)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
    }

    private func roll() {
        guard !rolling, Economy.shared.bet(bet, game: "Limbo") else { return }
        let stake = bet
        let goal = target
        let u = Double.random(in: 0..<1, using: &secureRandom)
        // house luck: every target is 10 % more likely
        let result = min(1_000_000, max(1, (0.97 * Luck.winBoost / (1 - u) * 100).rounded(.down) / 100))
        rolling = true
        won = nil
        hapticTap(.medium)
        Task {
            let frames = 24
            for i in 1...frames {
                let p = Double(i) / Double(frames)
                let eased = 1 - pow(1 - p, 3)
                shown = 1 + (result - 1) * eased
                await delay(0.03)
            }
            shown = result
            let win = result >= goal
            if win {
                let total = Int(Double(stake) * goal)
                Economy.shared.payout(total, bet: stake, game: "Limbo")
                lastWin = total
                hapticNote(.success)
            } else {
                Economy.shared.lost(stake)
                hapticNote(.error)
            }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { won = win }
            history.insert(result, at: 0)
            rolling = false
        }
    }
}

// MARK: - Dice over / under

struct DiceGame: View {
    let onBack: () -> Void
    @State private var bet = 50
    @State private var target = 50.0
    @State private var over = true
    @State private var roll: Double?
    @State private var shown = 50.0
    @State private var rolling = false
    @State private var won: Bool?
    @State private var lastWin = 0

    private var chance: Double { over ? (100 - target) / 100 : target / 100 }
    private var payoutMultiplier: Double { 0.97 / chance }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 14) {
                HStack { BackArrow(action: onBack); Spacer() }
                Spacer(minLength: 0)
                VStack(spacing: 6) {
                    Text(roll == nil && !rolling ? "🎲" : String(format: "%.2f", shown))
                        .font(.system(size: 72, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(won == nil ? Color.primary : (won == true ? Color.green : Color.red))
                    Text("roll \(over ? "over" : "under") \(Int(target))")
                        .font(.system(size: 18, weight: .light, design: .serif)).italic()
                        .foregroundStyle(.secondary)
                    Group {
                        if let won { RoundResult(won: won, amount: lastWin) } else { Color.clear }
                    }
                    .frame(height: 56)
                }

                bar.frame(height: 34)

                Spacer(minLength: 0)

                VStack(spacing: 10) {
                    HStack(spacing: 6) {
                        OptionPill(title: "over", selected: over) { over = true }
                        OptionPill(title: "under", selected: !over) { over = false }
                        Spacer()
                        Text(String(format: "×%.2f · %.0f %% chance", payoutMultiplier, chance * 100))
                            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    Slider(value: $target, in: 5...95, step: 1)
                }
                .padding(12)
                .themedSurface(cornerRadius: 18)
                .disabled(rolling)

                BetBar(bet: $bet, disabled: rolling)
                GameButton(title: "Roll", icon: "dice.fill") { play() }
                    .disabled(rolling)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
    }

    private var bar: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let cut = w * CGFloat(target / 100)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.red.opacity(0.45))
                Rectangle().fill(Color.green.opacity(0.55))
                    .frame(width: over ? w - cut : cut)
                    .offset(x: over ? cut : 0)
                    .clipShape(Capsule())
                if let roll {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 26, height: 26)
                        .shadow(radius: 4)
                        .offset(x: w * CGFloat((rolling ? shown : roll) / 100) - 13)
                }
            }
            .frame(height: 16)
            .frame(maxHeight: .infinity)
        }
    }

    private func play() {
        guard !rolling, Economy.shared.bet(bet, game: "Dice") else { return }
        let stake = bet
        let goal = target
        let isOver = over
        let mult = payoutMultiplier
        var result = Double(Int.random(in: 0...9999, using: &secureRandom)) / 100
        // house luck
        let pWin = isOver ? (100 - goal) / 100 : goal / 100
        if !(isOver ? result > goal : result < goal), Luck.retry(pWin) {
            result = Double(Int.random(in: 0...9999, using: &secureRandom)) / 100
        }
        rolling = true
        won = nil
        roll = 50
        Task {
            for _ in 0..<14 {
                shown = Double(Int.random(in: 0...9999, using: &secureRandom)) / 100
                hapticTap(.soft)
                await delay(0.05)
            }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                shown = result
                roll = result
            }
            let win = isOver ? result > goal : result < goal
            if win {
                let total = Int(Double(stake) * mult)
                Economy.shared.payout(total, bet: stake, game: "Dice")
                lastWin = total
                hapticNote(.success)
            } else {
                Economy.shared.lost(stake)
                hapticNote(.error)
            }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { won = win }
            rolling = false
        }
    }
}

// MARK: - Plinko

struct PlinkoGame: View {
    let onBack: () -> Void

    enum Risk: Int, CaseIterable {
        case low, medium, high
        var name: String { ["low", "medium", "high"][rawValue] }
        var table: [Double] {
            switch self {
            case .low: return [8.9, 3, 1.4, 1.1, 1, 0.5, 1, 1.1, 1.4, 3, 8.9]
            case .medium: return [22, 5, 2, 1.4, 0.6, 0.4, 0.6, 1.4, 2, 5, 22]
            case .high: return [76, 10, 3, 0.9, 0.3, 0.2, 0.3, 0.9, 3, 10, 76]
            }
        }
    }

    private struct Ball: Identifiable {
        let id = UUID()
        let path: [Bool]
        let start: Date
    }

    private let rows = 10
    private let dropTime = 2.2
    @State private var bet = 10
    @State private var risk: Risk = .medium
    @State private var balls: [Ball] = []
    @State private var hits: [Double] = []
    @State private var flash: Int?

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 12) {
                HStack { BackArrow(action: onBack); Spacer() }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(hits.prefix(12).enumerated()), id: \.offset) { _, h in
                            Text(String(format: "%g×", h))
                                .font(.system(size: 12, weight: .bold, design: .rounded))
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background((h >= 1 ? Color.green : Color.red).opacity(0.3), in: Capsule())
                        }
                    }
                }
                .frame(height: 26)

                board
                    .frame(maxWidth: .infinity)
                    .frame(height: 380)
                    .themedSurface(cornerRadius: 24)

                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    Text("risk").font(.caption).foregroundStyle(.secondary)
                    ForEach(Risk.allCases, id: \.self) { r in
                        OptionPill(title: r.name, selected: risk == r) { risk = r }
                    }
                    Spacer()
                }
                BetBar(bet: $bet)
                GameButton(title: "Drop", icon: "arrow.down.circle.fill") { drop() }
                    .disabled(balls.count >= 10)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
    }

    private var board: some View {
        TimelineView(.animation(paused: balls.isEmpty)) { timeline in
            Canvas { ctx, size in
                let table = risk.table
                let spacing = (size.width - 20) / CGFloat(rows + 1)
                let top: CGFloat = 26
                let rowH = (size.height - top - 54) / CGFloat(rows)
                let cx = size.width / 2
                // pegs
                for r in 0..<rows {
                    for i in 0...r {
                        let x = cx + (CGFloat(i) - CGFloat(r) / 2) * spacing
                        let y = top + CGFloat(r) * rowH
                        ctx.fill(Path(ellipseIn: CGRect(x: x - 3, y: y - 3, width: 6, height: 6)), with: .color(.white.opacity(0.75)))
                    }
                }
                // slots
                let slotY = top + CGFloat(rows) * rowH + 8
                for k in 0...rows {
                    let x = cx + (CGFloat(k) - CGFloat(rows) / 2) * spacing
                    let m = table[k]
                    let heat = min(1, log10(max(m, 0.1) * 10) / 3)
                    let rect = CGRect(x: x - spacing / 2 + 1.5, y: slotY + (flash == k ? 4 : 0), width: spacing - 3, height: 30)
                    ctx.fill(Path(roundedRect: rect, cornerRadius: 6),
                             with: .color(Color(hue: 0.33 - 0.33 * heat, saturation: 0.8, brightness: 0.85).opacity(flash == k ? 1 : 0.75)))
                    ctx.draw(Text(String(format: "%g", m)).font(.system(size: spacing > 30 ? 10 : 8, weight: .heavy, design: .rounded)).foregroundColor(.black),
                             at: CGPoint(x: rect.midX, y: rect.midY))
                }
                // balls
                let now = timeline.date
                for ball in balls {
                    let p = min(Double(rows), now.timeIntervalSince(ball.start) / dropTime * Double(rows))
                    let s = min(rows, Int(p))
                    let f = CGFloat(p - Double(s))
                    func offset(_ stage: Int) -> CGFloat {
                        let rights = ball.path.prefix(stage).filter { $0 }.count
                        return (CGFloat(rights) - CGFloat(stage) / 2) * spacing
                    }
                    let x0 = offset(s)
                    let x1 = offset(min(rows, s + 1))
                    let x = cx + x0 + (x1 - x0) * f
                    let y = top + (CGFloat(s) + f) * rowH - 10 - sin(f * .pi) * rowH * 0.45
                    ctx.fill(Path(ellipseIn: CGRect(x: x - 7, y: y - 7, width: 14, height: 14)),
                             with: .color(Color(red: 1, green: 0.82, blue: 0.3)))
                }
            }
        }
    }

    private func drop() {
        guard balls.count < 10, Economy.shared.bet(bet, game: "Plinko") else { return }
        hapticTap()
        let table = risk.table
        let n = rows
        let roll = { (0..<n).map { _ in Bool.random(using: &secureRandom) } }
        var path = roll()
        // house luck: a ball heading for a losing slot sometimes gets dropped again
        if table[path.filter { $0 }.count] <= 1 {
            var pWin = 0.0, c = 1.0
            for k in 0...n {
                if table[k] > 1 { pWin += c / pow(2, Double(n)) }
                c = c * Double(n - k) / Double(k + 1)
            }
            if Luck.retry(pWin) { path = roll() }
        }
        let ball = Ball(path: path, start: Date())
        let stake = bet
        balls.append(ball)
        Task {
            await delay(dropTime)
            let k = ball.path.filter { $0 }.count
            let m = table[k]
            let total = Int((Double(stake) * m).rounded())
            Economy.shared.payout(total, bet: stake, game: "Plinko")
            hapticTap(m >= 2 ? .heavy : .light)
            if m >= 10 { hapticNote(.success) }
            balls.removeAll { $0.id == ball.id }
            hits.insert(m, at: 0)
            withAnimation(.spring(response: 0.2, dampingFraction: 0.5)) { flash = k }
            await delay(0.25)
            withAnimation { if flash == k { flash = nil } }
        }
    }
}

// MARK: - Video poker (Jacks or better)

enum PokerHand: Int, CaseIterable {
    case jacks, twoPair, trips, straight, flush, fullHouse, quads, straightFlush, royal

    var name: String {
        ["Jacks or better", "Two pair", "Three of a kind", "Straight", "Flush", "Full house",
         "Four of a kind", "Straight flush", "Royal flush"][rawValue]
    }
    var pays: Int { [1, 2, 3, 4, 6, 9, 25, 50, 250][rawValue] }

    static func evaluate(_ cards: [PlayingCard]) -> PokerHand? {
        guard cards.count == 5 else { return nil }
        let ranks = cards.map(\.rank).sorted()
        var counts: [Int: Int] = [:]
        for r in ranks { counts[r, default: 0] += 1 }
        let groups = counts.values.sorted(by: >)
        let flush = Set(cards.map(\.suit)).count == 1
        let broadway = ranks == [1, 10, 11, 12, 13]
        let straight = Set(ranks).count == 5 && (ranks[4] - ranks[0] == 4 || broadway)
        if straight && flush { return broadway ? .royal : .straightFlush }
        if groups[0] == 4 { return .quads }
        if groups == [3, 2] { return .fullHouse }
        if flush { return .flush }
        if straight { return .straight }
        if groups[0] == 3 { return .trips }
        if groups == [2, 2, 1] { return .twoPair }
        if groups[0] == 2, let pair = counts.first(where: { $0.value == 2 })?.key, pair == 1 || pair >= 11 { return .jacks }
        return nil
    }
}

struct VideoPokerGame: View {
    let onBack: () -> Void
    enum Phase { case idle, holding, done }

    @State private var bet = 50
    @State private var stake = 0
    @State private var deck: [PlayingCard] = []
    @State private var hand: [PlayingCard] = []
    @State private var held: Set<Int> = []
    @State private var phase: Phase = .idle
    @State private var hint: PokerHand?
    @State private var lastWin = 0

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 14) {
                HStack { BackArrow(action: onBack); Spacer() }
                payTable
                Spacer(minLength: 0)

                VStack(spacing: 6) {
                    Text(hint?.name ?? (phase == .done ? "nothing." : " "))
                        .font(.system(size: 22, weight: .bold, design: .serif))
                        .foregroundStyle(phase == .done ? (hint == nil ? Color.red : Color.green) : Color.primary)
                    if phase == .done, lastWin > 0 { CoinAmount(amount: lastWin, size: 16, signed: true) }
                    if phase == .holding { Text("tap cards to hold them").font(.caption).foregroundStyle(.secondary) }
                }
                .frame(height: 56)

                HStack(spacing: 5) {
                    if hand.isEmpty {
                        ForEach(0..<5, id: \.self) { _ in
                            CardBack().scaleEffect(0.86).frame(width: 62, height: 90)
                        }
                    } else {
                        ForEach(Array(hand.enumerated()), id: \.element.id) { i, card in
                            CardFace(card: card)
                                .scaleEffect(0.86)
                                .frame(width: 62, height: 90)
                                .overlay(alignment: .bottom) {
                                    if held.contains(i) {
                                        Text("HELD")
                                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                                            .padding(.horizontal, 6).padding(.vertical, 2)
                                            .background(Color.yellow, in: Capsule())
                                            .foregroundStyle(.black)
                                            .offset(y: 12)
                                    }
                                }
                                .offset(y: held.contains(i) ? -10 : 0)
                                .onTapGesture { toggle(i) }
                                .transition(.asymmetric(insertion: .move(edge: .top).combined(with: .opacity), removal: .opacity))
                        }
                    }
                }
                .frame(height: 120)

                Spacer(minLength: 0)

                if phase == .holding {
                    GameButton(title: "Draw", icon: "rectangle.stack.badge.plus") { drawCards() }
                } else {
                    BetBar(bet: $bet)
                    GameButton(title: "Deal", icon: "suit.club.fill") { deal() }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
    }

    private var payTable: some View {
        VStack(spacing: 3) {
            ForEach(PokerHand.allCases.reversed(), id: \.self) { h in
                HStack {
                    Text(h.name)
                    Spacer()
                    Text("×\(h.pays)").monospacedDigit()
                }
                .font(.system(size: 12, weight: hint == h ? .heavy : .regular, design: .rounded))
                .foregroundStyle(hint == h ? Color.yellow : Color.secondary)
            }
        }
        .padding(12)
        .themedSurface(cornerRadius: 16)
    }

    private func toggle(_ i: Int) {
        guard phase == .holding else { return }
        hapticTap()
        withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) {
            if held.contains(i) { held.remove(i) } else { held.insert(i) }
        }
    }

    private func deal() {
        guard Economy.shared.bet(bet, game: "Video poker") else { return }
        stake = bet
        deck = PlayingCard.freshDeck()
        held = []
        lastWin = 0
        let cards = Array(deck.suffix(5))
        deck.removeLast(5)
        withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
            hand = cards
            hint = PokerHand.evaluate(cards)
            phase = .holding
        }
        hapticTap()
    }

    private func drawCards() {
        guard phase == .holding else { return }
        var next = hand
        for i in 0..<5 where !held.contains(i) && !deck.isEmpty {
            next[i] = deck.removeLast()
        }
        let result = PokerHand.evaluate(next)
        withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
            hand = next
            hint = result
            held = []
            phase = .done
        }
        if let result {
            let total = stake * result.pays
            Economy.shared.payout(total, bet: stake, game: "Video poker")
            lastWin = total
            if result == .royal { Economy.shared.count("royalFlush") }
            hapticNote(.success)
        } else {
            Economy.shared.lost(stake)
            hapticNote(.error)
        }
    }
}

// MARK: - Shell game

struct CupShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        p.move(to: CGPoint(x: rect.minX + w * 0.2, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - w * 0.2, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - w * 0.04, y: rect.minY + h * 0.88))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + h * 0.88))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + h * 0.88))
        p.addLine(to: CGPoint(x: rect.minX + w * 0.04, y: rect.minY + h * 0.88))
        p.closeSubpath()
        return p
    }
}

struct ShellGame: View {
    let onBack: () -> Void
    enum Phase { case idle, showing, shuffling, choosing, done }

    @State private var bet = 50
    @State private var stake = 0
    @State private var slot = [0, 1, 2]
    @State private var doner = 1
    @State private var lifted: Set<Int> = []
    @State private var phase: Phase = .idle
    @State private var won: Bool?
    @State private var lastWin = 0

    private var swapTime: Double { stake >= 1000 ? 0.17 : (stake >= 100 ? 0.24 : 0.32) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 14) {
                HStack { BackArrow(action: onBack); Spacer() }
                VStack(spacing: 2) {
                    Text("shell game").font(.system(size: 32, weight: .black, design: .rounded))
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)

                GeometryReader { geo in
                    let gap = min(120, geo.size.width / 3)
                    ZStack {
                        ForEach(0..<3, id: \.self) { cup in
                            ZStack {
                                if cup == doner {
                                    Text("🥙").font(.system(size: 44)).offset(y: 34)
                                        .opacity(lifted.contains(cup) ? 1 : 0)
                                }
                                CupShape()
                                    .fill(LinearGradient(colors: [Color(red: 0.85, green: 0.2, blue: 0.2), Color(red: 0.5, green: 0.06, blue: 0.08)],
                                                         startPoint: .top, endPoint: .bottom))
                                    .overlay(CupShape().stroke(Color.white.opacity(0.25), lineWidth: 1.5))
                                    .frame(width: 84, height: 100)
                                    .shadow(color: .black.opacity(0.4), radius: 6, y: 4)
                                    .offset(y: lifted.contains(cup) ? -80 : 0)
                            }
                            .offset(x: (CGFloat(slot[cup]) - 1) * gap)
                            .onTapGesture { choose(cup) }
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
                .frame(height: 220)

                Group {
                    if let won { RoundResult(won: won, amount: lastWin) } else { Color.clear }
                }
                .frame(height: 56)

                Spacer(minLength: 0)
                BetBar(bet: $bet, disabled: phase != .idle && phase != .done)
                GameButton(title: "Play", icon: "play.fill") { play() }
                    .disabled(phase != .idle && phase != .done)
                    .opacity(phase != .idle && phase != .done ? 0.5 : 1)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
    }

    private var subtitle: String {
        switch phase {
        case .idle, .done: return "follow the döner · wins pay ×2.9"
        case .showing: return "watch closely…"
        case .shuffling: return "shuffling…"
        case .choosing: return "where is it?"
        }
    }

    private func play() {
        guard phase == .idle || phase == .done, Economy.shared.bet(bet, game: "Shell game") else { return }
        stake = bet
        won = nil
        doner = Int.random(in: 0..<3, using: &secureRandom)
        phase = .showing
        Task {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { lifted = [doner] }
            await delay(1.0)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { lifted = [] }
            await delay(0.5)
            phase = .shuffling
            let d = swapTime
            for _ in 0..<10 {
                let a = Int.random(in: 0..<3, using: &secureRandom)
                var b = Int.random(in: 0..<3, using: &secureRandom)
                if b == a { b = (a + 1) % 3 }
                withAnimation(.easeInOut(duration: d)) { slot.swapAt(a, b) }
                hapticTap(.soft)
                await delay(d + 0.04)
            }
            phase = .choosing
        }
    }

    private func choose(_ cup: Int) {
        guard phase == .choosing else { return }
        // house luck: sometimes the döner was under your cup after all (the cups are closed)
        if cup != doner, Luck.rescue(1.0 / 3) { doner = cup }
        let win = cup == doner
        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
            lifted = [cup]
        }
        Task {
            await delay(0.5)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { lifted = [0, 1, 2] }
        }
        if win {
            let total = stake * 29 / 10
            Economy.shared.payout(total, bet: stake, game: "Shell game")
            lastWin = total
            hapticNote(.success)
        } else {
            Economy.shared.lost(stake)
            hapticNote(.error)
        }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
            won = win
            phase = .done
        }
    }
}

// MARK: - Hot potato

struct HotPotatoGame: View {
    let onBack: () -> Void
    @State private var bet = 50
    @State private var stake = 0
    @State private var running = false
    @State private var started = Date()
    @State private var boomAt = 1.0
    @State private var current = 1.0
    @State private var exploded = false
    @State private var thrownAt: Double?
    @State private var zoranAt = 2.0
    @State private var zoranThrew = false
    @State private var bonus = 0
    @State private var lastWin = 0
    @State private var loop: Task<Void, Never>?

    private let growth = 0.2

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 14) {
                HStack { BackArrow { loop?.cancel(); finishIfHolding(); onBack() }; Spacer() }
                VStack(spacing: 2) {
                    Text("hot potato").font(.system(size: 32, weight: .black, design: .rounded))
                    Text("throw the burning onion before it blows. outlast Zoran for +10 %")
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }

                Spacer(minLength: 0)
                TimelineView(.animation(paused: !running)) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    let shake = running ? CGFloat(min(14, (current - 1) * 4)) : 0
                    ZStack {
                        if exploded && thrownAt == nil {
                            Text("💥").font(.system(size: 150))
                        } else {
                            Text("🧅").font(.system(size: 140))
                            Text("🔥").font(.system(size: 60)).offset(y: -90)
                                .scaleEffect(running ? 1 + CGFloat(sin(t * 18)) * 0.08 : 1)
                        }
                    }
                    .offset(x: CGFloat(sin(t * 47)) * shake, y: CGFloat(cos(t * 39)) * shake * 0.5)
                }
                .frame(height: 220)

                Text(String(format: "%.2f×", current))
                    .font(.system(size: 54, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(exploded && thrownAt == nil ? Color.red : (thrownAt != nil ? Color.green : Color.primary))

                HStack(spacing: 8) {
                    Text("😈 Zoran:")
                    Text(zoranText).foregroundStyle(.secondary)
                }
                .font(.subheadline.weight(.semibold))

                Group {
                    if thrownAt != nil {
                        RoundResult(won: true, amount: lastWin,
                                    text: bonus > 0 ? "outlasted Zoran!!" : "you threw it!")
                    } else if exploded {
                        RoundResult(won: false, text: "it blew up.")
                    } else {
                        Color.clear
                    }
                }
                .frame(height: 56)

                Spacer(minLength: 0)
                if running && thrownAt == nil {
                    GameButton(title: "Throw! \(Int(Double(stake) * current).formatted())", icon: "hand.raised.fill") { throwIt() }
                } else {
                    BetBar(bet: $bet)
                    GameButton(title: "Light the fuse 🔥", icon: "flame.fill") { light() }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .onDisappear { loop?.cancel(); finishIfHolding() }
    }

    private var zoranText: String {
        if !running && thrownAt == nil && !exploded { return "waiting" }
        if zoranThrew { return String(format: "threw at %.2f×", zoranAt) }
        if exploded && zoranAt >= boomAt { return "exploded too 💥" }
        return "still holding…"
    }

    private func light() {
        guard Economy.shared.bet(bet, game: "Hot potato") else { return }
        stake = bet
        let u = Double.random(in: 0..<1, using: &secureRandom)
        boomAt = max(1, (0.96 * Luck.winBoost / (1 - u) * 100).rounded(.down) / 100)   // + house luck
        zoranAt = Double.random(in: 1.2...4, using: &secureRandom)
        zoranThrew = false
        current = 1
        exploded = false
        thrownAt = nil
        bonus = 0
        started = Date()
        running = true
        hapticTap(.medium)
        loop?.cancel()
        loop = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 33_000_000)
                let m = exp(growth * Date().timeIntervalSince(started))
                if m >= boomAt {
                    current = boomAt
                    explode()
                    break
                }
                current = (m * 100).rounded(.down) / 100
                if !zoranThrew, current >= zoranAt {
                    zoranThrew = true
                    hapticTap(.rigid)
                }
            }
        }
    }

    private func throwIt() {
        guard running, thrownAt == nil else { return }
        loop?.cancel()
        let m = current
        var total = Int(Double(stake) * m)
        if zoranThrew {
            bonus = max(0, (total - stake) / 10)
            total += bonus
        }
        Economy.shared.payout(total, bet: stake, game: "Hot potato")
        hapticNote(.success)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
            lastWin = total
            thrownAt = m
            running = false
        }
    }

    private func explode() {
        hapticNote(.error)
        hapticTap(.heavy)
        Economy.shared.lost(stake)
        withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) {
            exploded = true
            running = false
        }
    }

    /// Leaving mid-round counts as throwing at the current value.
    private func finishIfHolding() {
        if running && thrownAt == nil && !exploded { throwIt() }
    }
}

// MARK: - Multiplier wheel

enum MultiplierWheelData {
    /// -1 is the ⭐ bonus segment.
    static let values: [Double] = [0, 1.5, 0, 0.4, 0, 2, 0, 1.5, 0, 0.4, 0, 3,
                                   0, 1.5, 0, 0.4, 0, -1, 0, 1.5, 0, 0.4, 0, 0]

    static func color(_ v: Double) -> Color {
        switch v {
        case ..<0: return Color(red: 1, green: 0.78, blue: 0.2)
        case 0: return Color(white: 0.2)
        case ..<1: return Color(red: 0.2, green: 0.45, blue: 0.85)
        case ..<2: return Color(red: 0.2, green: 0.65, blue: 0.35)
        case ..<3: return Color(red: 0.55, green: 0.3, blue: 0.85)
        default: return Color(red: 0.95, green: 0.5, blue: 0.15)
        }
    }

    static func label(_ v: Double) -> String { v < 0 ? "⭐" : String(format: "%g×", v) }
}

struct MultiplierWheel: View {
    let size: CGFloat
    var labels = true

    var body: some View {
        Canvas { ctx, s in
            let values = MultiplierWheelData.values
            let c = CGPoint(x: s.width / 2, y: s.height / 2)
            let r = min(s.width, s.height) / 2
            let seg = 360 / Double(values.count)
            for (i, v) in values.enumerated() {
                let a0 = (-90 + Double(i) * seg) * .pi / 180
                let a1 = (-90 + Double(i + 1) * seg) * .pi / 180
                var wedge = Path()
                wedge.move(to: c)
                wedge.addArc(center: c, radius: r, startAngle: .radians(a0), endAngle: .radians(a1), clockwise: false)
                wedge.closeSubpath()
                ctx.fill(wedge, with: .color(MultiplierWheelData.color(v)))
                ctx.stroke(wedge, with: .color(.black.opacity(0.35)), lineWidth: 1)
                if labels {
                    let mid = (a0 + a1) / 2
                    var l = ctx
                    l.translateBy(x: c.x + CGFloat(cos(mid)) * r * 0.74, y: c.y + CGFloat(sin(mid)) * r * 0.74)
                    l.rotate(by: .radians(mid + .pi / 2))
                    l.draw(Text(MultiplierWheelData.label(v)).font(.system(size: r * 0.085, weight: .heavy, design: .rounded)).foregroundColor(.white),
                           at: .zero)
                }
            }
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r * 0.16, y: c.y - r * 0.16, width: r * 0.32, height: r * 0.32)),
                     with: .color(Color(white: 0.12)))
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r + 1, y: c.y - r + 1, width: r * 2 - 2, height: r * 2 - 2)),
                       with: .color(Color(red: 1, green: 0.85, blue: 0.45)), lineWidth: max(2, r * 0.03))
        }
        .frame(width: size, height: size)
    }
}

struct MultiplierWheelGame: View {
    let onBack: () -> Void
    @State private var bet = 50
    @State private var angle = 0.0
    @State private var spinning = false
    @State private var landed: Double?
    @State private var bonusText: String?
    @State private var lastWin = 0
    @State private var won: Bool?

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 14) {
                HStack { BackArrow(action: onBack); Spacer() }
                VStack(spacing: 2) {
                    Text("wheel").font(.system(size: 32, weight: .black, design: .rounded))
                    Text("⭐ = bonus spin up to 50×").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                ZStack(alignment: .top) {
                    MultiplierWheel(size: 300)
                        .rotationEffect(.degrees(angle))
                    Image(systemName: "arrowtriangle.down.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(.white)
                        .shadow(radius: 4)
                        .offset(y: -14)
                }
                .frame(height: 310)

                VStack(spacing: 4) {
                    if let bonusText {
                        Text(bonusText).font(.system(size: 26, weight: .heavy, design: .rounded)).foregroundStyle(.yellow)
                    }
                    if let won { RoundResult(won: won, amount: lastWin, text: won ? nil : (landed == 0 ? "0×. you lost." : "you lost some.")) }
                }
                .frame(height: 80)

                Spacer(minLength: 0)
                BetBar(bet: $bet, disabled: spinning)
                GameButton(title: "Spin", icon: "arrow.clockwise") { spin() }
                    .disabled(spinning)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
    }

    private func spin() {
        guard !spinning, Economy.shared.bet(bet, game: "Wheel") else { return }
        let stake = bet
        let values = MultiplierWheelData.values
        let seg = 360 / Double(values.count)
        var i = Int.random(in: 0..<values.count, using: &secureRandom)
        // house luck (negative values are the ⭐ bonus, always a win)
        let isWin: (Double) -> Bool = { $0 < 0 || $0 > 1 }
        if !isWin(values[i]) {
            let pWin = Double(values.filter(isWin).count) / Double(values.count)
            if Luck.retry(pWin) { i = Int.random(in: 0..<values.count, using: &secureRandom) }
        }
        let jitter = Double.random(in: -seg * 0.35...seg * 0.35, using: &secureRandom)
        var desired = (360 - (Double(i) + 0.5) * seg + jitter).truncatingRemainder(dividingBy: 360)
        if desired < 0 { desired += 360 }
        var currentMod = angle.truncatingRemainder(dividingBy: 360)
        if currentMod < 0 { currentMod += 360 }
        var delta = desired - currentMod
        if delta < 0 { delta += 360 }
        spinning = true
        won = nil
        landed = nil
        bonusText = nil
        hapticTap(.medium)
        withAnimation(.timingCurve(0.15, 0.7, 0.2, 1, duration: 3.6)) { angle += 360 * 5 + delta }
        Task {
            await delay(3.7)
            var m = values[i]
            landed = m
            if m < 0 {
                hapticNote(.warning)
                let options: [(Double, Int)] = [(5, 70), (20, 25), (50, 5)]
                let roll = Int.random(in: 0..<100, using: &secureRandom)
                var acc = 0
                m = 5
                for (value, weight) in options {
                    acc += weight
                    if roll < acc { m = value; break }
                }
                for k in 0..<14 {
                    bonusText = "⭐ " + String(format: "%g×", options[k % 3].0)
                    hapticTap(.soft)
                    await delay(0.08 + Double(k) * 0.01)
                }
                bonusText = "⭐ BONUS " + String(format: "%g×", m)
            }
            let total = Int(Double(stake) * m)
            if total > 0 {
                Economy.shared.payout(total, bet: stake, game: "Wheel")
                lastWin = total
            } else {
                Economy.shared.lost(stake)
            }
            hapticNote(total > stake ? .success : .error)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { won = total > stake }
            spinning = false
        }
    }
}

// MARK: - Coin pusher

struct PusherCoin: Codable, Identifiable, Equatable {
    var id = UUID()
    var x: Double       // 0 left … 1 right
    var y: Double       // 0 back … 1 front edge
    var prize = false
}

struct CoinPusherGame: View {
    let onBack: () -> Void
    @State private var coins: [PusherCoin] = []
    @State private var busy = false
    @State private var popup: String?
    @State private var session = 0
    @AppStorage("pusher.pile") private var pileRaw = ""
    @ObservedObject private var eco = Economy.shared

    private let cost = 10
    private let prizePay = 60

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 14) {
                HStack { BackArrow(action: onBack); Spacer() }
                VStack(spacing: 2) {
                    Text("coin pusher").font(.system(size: 32, weight: .black, design: .rounded))
                    Text("tap the machine to drop a coin (\(cost) each) · 🎁 = \(prizePay)")
                        .font(.caption).foregroundStyle(.secondary)
                }

                GeometryReader { geo in
                    let w = geo.size.width
                    let h = geo.size.height
                    ZStack(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(LinearGradient(colors: [Color(white: 0.16), Color(white: 0.08)], startPoint: .top, endPoint: .bottom))
                        // side gutters
                        Rectangle().fill(Color.black.opacity(0.45)).frame(width: w * 0.08)
                        Rectangle().fill(Color.black.opacity(0.45)).frame(width: w * 0.08).offset(x: w * 0.92)
                        // pusher
                        TimelineView(.animation) { tl in
                            let t = tl.date.timeIntervalSinceReferenceDate
                            RoundedRectangle(cornerRadius: 6)
                                .fill(Color(white: 0.55))
                                .frame(width: w * 0.84, height: 26 + 14 * CGFloat(sin(t * 2.2)))
                                .offset(x: w * 0.08)
                        }
                        ForEach(coins) { c in
                            coinView(c)
                                .position(x: w * c.x, y: 30 + (h - 50) * c.y)
                                .opacity(c.y > 1.05 ? 0 : 1)
                        }
                        // front edge
                        Rectangle().fill(Color.yellow.opacity(0.5)).frame(height: 3).offset(y: h - 18)
                        if let popup {
                            Text(popup)
                                .font(.system(size: 26, weight: .heavy, design: .rounded))
                                .foregroundStyle(.yellow)
                                .shadow(radius: 4)
                                .frame(width: w)
                                .offset(y: h - 80)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .contentShape(Rectangle())
                    .gesture(SpatialTapGesture().onEnded { v in drop(at: Double(v.location.x / max(1, w))) })
                }
                .frame(height: 420)

                Spacer(minLength: 0)
                HStack {
                    CoinAmount(amount: eco.balance)
                    Spacer()
                    Text("this visit").font(.caption).foregroundStyle(.secondary)
                    CoinAmount(amount: session, size: 15, signed: true)
                }
                .padding(12)
                .themedSurface(cornerRadius: 18)
                GameButton(title: "Drop a coin", icon: "arrow.down.circle.fill") {
                    drop(at: Double.random(in: 0.2...0.8, using: &secureRandom))
                }
                .disabled(busy)
                .opacity(busy ? 0.6 : 1)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .onAppear(perform: load)
    }

    private func coinView(_ c: PusherCoin) -> some View {
        Group {
            if c.prize {
                Text("🎁").font(.system(size: 26))
            } else {
                Circle()
                    .fill(RadialGradient(colors: [Color(red: 1, green: 0.9, blue: 0.5), Color(red: 0.8, green: 0.58, blue: 0.15)],
                                         center: UnitPoint(x: 0.35, y: 0.3), startRadius: 1, endRadius: 18))
                    .overlay(Circle().strokeBorder(Color(red: 0.55, green: 0.36, blue: 0.08), lineWidth: 2))
                    .overlay(Text("♿").font(.system(size: 11)).grayscale(1).opacity(0.6))
                    .frame(width: 28, height: 28)
            }
        }
    }

    private func load() {
        if let data = pileRaw.data(using: .utf8), let saved = try? JSONDecoder().decode([PusherCoin].self, from: data), !saved.isEmpty {
            coins = saved
        } else {
            coins = (0..<26).map { _ in
                PusherCoin(x: Double.random(in: 0.14...0.86, using: &secureRandom),
                           y: Double.random(in: 0.25...0.95, using: &secureRandom))
            }
            save()
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(coins) { pileRaw = String(decoding: data, as: UTF8.self) }
    }

    private func drop(at x: Double) {
        guard !busy, Economy.shared.bet(cost, game: "Coin pusher") else { return }
        busy = true
        hapticTap()
        let prize = Luck.win(1.0 / 40)   // house luck
        let coin = PusherCoin(x: min(0.86, max(0.14, x + Double.random(in: -0.03...0.03, using: &secureRandom))), y: 0.02, prize: prize)
        withAnimation(.easeOut(duration: 0.3)) { coins.append(coin) }
        Task {
            await delay(0.4)
            // the pusher shoves everything forward a bit
            let shove = Double.random(in: 0.025...0.07, using: &secureRandom) * (coins.count > 34 ? 1.4 : 1)
            withAnimation(.easeInOut(duration: 0.5)) {
                for i in coins.indices {
                    coins[i].y += shove * Double.random(in: 0.7...1.3, using: &secureRandom)
                    coins[i].x = min(0.97, max(0.03, coins[i].x + Double.random(in: -0.015...0.015, using: &secureRandom)))
                }
            }
            hapticTap(.soft)
            await delay(0.55)
            let falling = coins.filter { $0.y > 1 }
            var value = 0
            var gutter = 0
            for c in falling {
                // some slide off the sides into the gutter
                if c.x < 0.1 || c.x > 0.9 || !Luck.win(0.8) {   // house luck: fewer lost to the gutter
                    gutter += 1
                } else {
                    value += c.prize ? prizePay : cost
                }
            }
            let ids = Set(falling.map(\.id))
            withAnimation(.easeIn(duration: 0.35)) {
                for i in coins.indices where ids.contains(coins[i].id) { coins[i].y += 0.2 }
            }
            await delay(0.35)
            coins.removeAll { ids.contains($0.id) }
            save()
            session -= cost
            if value > 0 {
                Economy.shared.payout(value, bet: cost, game: "Coin pusher")
                session += value
                hapticNote(.success)
                withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { popup = "+\(value)" }
            } else if gutter > 0 {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { popup = "gutter. 😭" }
            }
            busy = false
            await delay(0.9)
            withAnimation { popup = nil }
        }
    }
}
