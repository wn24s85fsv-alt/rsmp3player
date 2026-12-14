import SwiftUI
import UIKit

// MARK: - Russian roulette

/// Simple drawn revolver, pointing right.
struct Revolver: View {
    let width: CGFloat

    var body: some View {
        let w = width, h = width * 0.62
        let metal = LinearGradient(colors: [Color(white: 0.62), Color(white: 0.32), Color(white: 0.18)],
                                   startPoint: .top, endPoint: .bottom)
        let dark = LinearGradient(colors: [Color(white: 0.4), Color(white: 0.14)], startPoint: .top, endPoint: .bottom)
        let wood = LinearGradient(colors: [Color(red: 0.55, green: 0.3, blue: 0.13), Color(red: 0.3, green: 0.14, blue: 0.05)],
                                  startPoint: .leading, endPoint: .trailing)
        ZStack {
            // grip
            RoundedRectangle(cornerRadius: h * 0.08, style: .continuous)
                .fill(wood)
                .frame(width: w * 0.17, height: h * 0.5)
                .rotationEffect(.degrees(22))
                .position(x: w * 0.17, y: h * 0.62)
            // trigger guard + trigger
            Circle().trim(from: 0, to: 0.5)
                .stroke(Color(white: 0.3), lineWidth: h * 0.035)
                .frame(width: h * 0.26, height: h * 0.26)
                .position(x: w * 0.35, y: h * 0.42)
            Capsule().fill(Color(white: 0.25))
                .frame(width: h * 0.04, height: h * 0.13)
                .rotationEffect(.degrees(15))
                .position(x: w * 0.35, y: h * 0.47)
            // frame
            RoundedRectangle(cornerRadius: h * 0.05, style: .continuous)
                .fill(metal)
                .frame(width: w * 0.34, height: h * 0.27)
                .position(x: w * 0.31, y: h * 0.3)
            // hammer
            RoundedRectangle(cornerRadius: h * 0.02)
                .fill(dark)
                .frame(width: w * 0.06, height: h * 0.12)
                .rotationEffect(.degrees(-30))
                .position(x: w * 0.13, y: h * 0.16)
            // barrel + under-lug + front sight
            RoundedRectangle(cornerRadius: h * 0.03, style: .continuous)
                .fill(metal)
                .frame(width: w * 0.56, height: h * 0.13)
                .position(x: w * 0.7, y: h * 0.21)
            RoundedRectangle(cornerRadius: h * 0.03, style: .continuous)
                .fill(dark)
                .frame(width: w * 0.42, height: h * 0.08)
                .position(x: w * 0.63, y: h * 0.31)
            RoundedRectangle(cornerRadius: 1)
                .fill(Color(white: 0.3))
                .frame(width: w * 0.03, height: h * 0.06)
                .position(x: w * 0.96, y: h * 0.13)
            // cylinder
            RoundedRectangle(cornerRadius: h * 0.06, style: .continuous)
                .fill(dark)
                .frame(width: w * 0.2, height: h * 0.25)
                .overlay {
                    HStack(spacing: w * 0.025) {
                        ForEach(0..<3, id: \.self) { _ in
                            Capsule().fill(Color.black.opacity(0.45)).frame(width: w * 0.018, height: h * 0.17)
                        }
                    }
                }
                .position(x: w * 0.36, y: h * 0.28)
        }
        .frame(width: w, height: h)
    }
}

struct RussianRouletteGame: View {
    let onBack: () -> Void
    @State private var kick: CGFloat = 0
    @State private var skull = false
    @State private var gunOpacity: Double = 1
    @State private var clickText = false
    @State private var busy = false
    @State private var bet = 50

    private let gunWidth: CGFloat = 280

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()

            VStack {
                Spacer()
                ZStack {
                    Text("click.")
                        .font(.system(size: 22, weight: .light, design: .serif)).italic()
                        .foregroundStyle(.secondary)
                        .opacity(clickText ? 1 : 0)
                        .offset(y: -gunWidth * 0.45)

                    Text("🔫")
                        .font(.system(size: gunWidth * 0.62))
                        .scaleEffect(x: -1, y: 1)          // point right
                        .frame(width: gunWidth, height: gunWidth * 0.62)
                        .contentShape(Rectangle())
                        .rotationEffect(.degrees(-12 * kick), anchor: .bottomLeading)
                        .offset(x: -36 * kick)
                        .opacity(gunOpacity)
                        .onTapGesture(perform: pull)

                    Text("💀")
                        .font(.system(size: 70))
                        .scaleEffect(skull ? 1 : 0.2)
                        .opacity(skull ? 1 : 0)
                        .offset(x: gunWidth * 0.66, y: -gunWidth * 0.62 * 0.22)
                }
                .frame(width: gunWidth, height: gunWidth * 0.62)
                .offset(x: -30)
                Spacer()
                VStack(spacing: 8) {
                    BetBar(bet: $bet, disabled: busy)
                    Text("1 in 6 · survive and win ×1.18 · tap the gun")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .frame(maxWidth: .infinity)

            BackArrow(action: onBack)
                .padding(.leading, 16)
                .padding(.top, 8)
        }
    }

    private func pull() {
        guard !busy else { return }
        guard Economy.shared.bet(bet, game: "Russian roulette") else { return }
        let stake = bet
        busy = true
        let dead = Int.random(in: 0..<6, using: &secureRandom) == 0
        if dead {
            Economy.shared.lost(stake)
        } else {
            Economy.shared.payout(stake * 118 / 100, bet: stake, game: "Russian roulette")
            Economy.shared.count("russianSurvived")
        }

        // recoil
        UIImpactFeedbackGenerator(style: dead ? .heavy : .rigid).impactOccurred()
        withAnimation(.spring(response: 0.1, dampingFraction: 0.5)) { kick = 1 }

        Task {
            await delay(0.12)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) { kick = 0 }

            if dead {
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                withAnimation(.spring(response: 0.35, dampingFraction: 0.5)) { skull = true }
                await delay(1.2)
                withAnimation(.easeInOut(duration: 1.0)) { gunOpacity = 0; skull = false }
                await delay(1.4)
                withAnimation(.easeInOut(duration: 0.8)) { gunOpacity = 1 }
                await delay(0.8)
            } else {
                withAnimation(.easeOut(duration: 0.15)) { clickText = true }
                await delay(0.5)
                withAnimation(.easeIn(duration: 0.4)) { clickText = false }
            }
            busy = false
        }
    }
}

// MARK: - Slots

let slotSymbols = ["🍒", "🍋", "🍊", "🍇", "🍉", "🔔", "⭐", "💎"]
let jackpotSymbol = "♿"
let slotReel = slotSymbols + [jackpotSymbol]

/// One slot reel (shared by Slots, Giant slots and Multi slots).
struct Reel: View {
    let symbol: String
    let spinning: Bool
    let cell: CGFloat

    var body: some View {
        ZStack {
            if spinning {
                TimelineView(.animation) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate * 16
                    let index = Int(t)
                    let frac = t - floor(t)
                    VStack(spacing: 0) {
                        ForEach(0..<3, id: \.self) { row in
                            let i = ((index - row) % slotReel.count + slotReel.count) % slotReel.count
                            Text(slotReel[i]).font(.system(size: cell * 0.6)).frame(height: cell)
                        }
                    }
                    .offset(y: frac * cell)
                    .blur(radius: 3.5)
                }
            } else {
                Text(symbol)
                    .font(.system(size: cell * 0.6))
                    .transition(.offset(y: -cell * 0.3).combined(with: .opacity))
            }
        }
        .frame(width: cell * 0.9, height: cell)
        .background(LinearGradient(colors: [Color(white: 0.82), .white, Color(white: 0.82)],
                                   startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct SlotMachine: View {
    let reels: [String]
    let spinning: [Bool]
    let leverPulled: Bool

    static let width: CGFloat = 270
    static let height: CGFloat = 360

    var body: some View {
        let w = Self.width, h = Self.height
        let gold = LinearGradient(colors: [Color(red: 1, green: 0.85, blue: 0.4), Color(red: 0.7, green: 0.48, blue: 0.1)],
                                  startPoint: .top, endPoint: .bottom)
        ZStack {
            // lever
            ZStack(alignment: .bottom) {
                Capsule().fill(LinearGradient(colors: [Color(white: 0.85), Color(white: 0.45)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 9, height: 110)
                Circle().fill(RadialGradient(colors: [Color(red: 1, green: 0.4, blue: 0.4), Color(red: 0.6, green: 0, blue: 0)],
                                             center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 20))
                    .frame(width: 32, height: 32)
                    .offset(y: -110)
            }
            .frame(height: 110)
            .rotation3DEffect(.degrees(leverPulled ? 165 : 0), axis: (x: 1, y: 0, z: 0), anchor: .bottom, perspective: 0.3)
            .position(x: w * 0.5 + w * 0.43 + 14, y: h * 0.48 - 55)

            // body
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.85, green: 0.12, blue: 0.15), Color(red: 0.45, green: 0.03, blue: 0.06)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(gold, lineWidth: 6))
                .frame(width: w * 0.86, height: h * 0.8)
                .position(x: w * 0.5, y: h * 0.58)

            // marquee
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.2, green: 0.05, blue: 0.3), Color(red: 0.08, green: 0.02, blue: 0.12)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(gold, lineWidth: 4))
                .overlay {
                    Text("SLOTS")
                        .font(.system(size: 30, weight: .black, design: .serif))
                        .tracking(5)
                        .foregroundStyle(gold)
                        .shadow(color: .orange.opacity(0.8), radius: 6)
                }
                .overlay(alignment: .top) {
                    HStack(spacing: 14) {
                        ForEach(0..<9, id: \.self) { _ in Circle().fill(Color.yellow).frame(width: 6, height: 6).shadow(color: .yellow, radius: 3) }
                    }
                    .padding(.top, 7)
                }
                .frame(width: w * 0.74, height: h * 0.2)
                .position(x: w * 0.5, y: h * 0.12)

            // reel window
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { i in
                    Reel(symbol: reels[i], spinning: spinning[i], cell: 72)
                }
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.75)))
            .overlay(Rectangle().fill(Color.red.opacity(0.55)).frame(height: 2))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(gold, lineWidth: 3))
            .position(x: w * 0.5, y: h * 0.48)

            // tray
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.15), Color(white: 0.35)], startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(gold, lineWidth: 2))
                .frame(width: w * 0.55, height: h * 0.1)
                .position(x: w * 0.5, y: h * 0.84)
        }
        .frame(width: w, height: h)
    }
}

struct SlotsGame: View {
    let onBack: () -> Void

    private struct Piece: Identifiable {
        let id: Int
        let col: Int, row: Int
        let vx: CGFloat, vy: CGFloat, spin: Double
    }
    private struct Flame: Identifiable {
        let id: Int
        let x: CGFloat, y: CGFloat, size: CGFloat, delay: Double
    }

    @State private var reels = ["🍒", "🔔", "💎"]
    @State private var spinning = [false, false, false]
    @State private var leverPulled = false
    @State private var busy = false
    @State private var exploded = false
    @State private var boom: CGFloat = 0
    @State private var debrisOpacity: Double = 1
    @State private var machineOpacity: Double = 1
    @State private var flash: Double = 0
    @State private var shake: CGFloat = 0
    @State private var pieces: [Piece] = []
    @State private var flames: [Flame] = []
    @State private var flamesOn = false
    @State private var flicker = false
    @State private var bet = 20
    @State private var lastWin: Int?

    private let cols = 4, rows = 5

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()

            ZStack {
                if !exploded {
                    SlotMachine(reels: reels, spinning: spinning, leverPulled: leverPulled)
                        .opacity(machineOpacity)
                        .onTapGesture(perform: pull)
                } else {
                    debris
                }
            }
            .offset(x: shake)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Color.white.opacity(flash).ignoresSafeArea().allowsHitTesting(false)

            VStack(spacing: 8) {
                if let lastWin {
                    Group {
                        if lastWin > 0 {
                            CoinAmount(amount: lastWin, size: 22, signed: true)
                        } else {
                            Text("no luck.").font(.system(size: 20, weight: .light, design: .serif)).italic()
                        }
                    }
                    .transition(.scale.combined(with: .opacity))
                }
                Spacer()
                BetBar(bet: $bet, disabled: busy)
                Text("pair ×1.2 · 🍒🍋🍊🍇🍉 ×10 · 🔔 ×15 · ⭐ ×25 · 💎 ×50 · ♿♿♿ ×100")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 16)
            .padding(.top, 70)
            .padding(.bottom, 20)
            .opacity(exploded ? 0 : 1)

            BackArrow(action: onBack)
                .padding(.leading, 16)
                .padding(.top, 8)
        }
    }

    private var debris: some View {
        let w = SlotMachine.width, h = SlotMachine.height
        let pw = w / CGFloat(cols), ph = h / CGFloat(rows)
        let wreck = SlotMachine(reels: [jackpotSymbol, jackpotSymbol, jackpotSymbol],
                                spinning: [false, false, false], leverPulled: true)
        return ZStack {
            ForEach(pieces) { p in
                wreck
                    .offset(x: -CGFloat(p.col) * pw, y: -CGFloat(p.row) * ph)
                    .frame(width: pw, height: ph, alignment: .topLeading)
                    .clipped()
                    .rotationEffect(.degrees(p.spin * Double(boom)))
                    .position(x: (CGFloat(p.col) + 0.5) * pw, y: (CGFloat(p.row) + 0.5) * ph)
                    .offset(x: p.vx * boom, y: p.vy * boom + 520 * boom * boom)
            }
            ForEach(flames) { f in
                Text("🔥")
                    .font(.system(size: f.size))
                    .scaleEffect(flamesOn ? (flicker ? 1.12 : 0.92) : 0.1)
                    .rotationEffect(.degrees(flicker ? 6 : -6))
                    .opacity(flamesOn ? 1 : 0)
                    .position(x: f.x, y: f.y)
                    .animation(.spring(response: 0.4, dampingFraction: 0.45).delay(f.delay), value: flamesOn)
                    .animation(.easeInOut(duration: 0.25).repeatForever(autoreverses: true), value: flicker)
            }
        }
        .frame(width: w, height: h)
        .opacity(debrisOpacity)
    }

    private func pull() {
        guard !busy else { return }
        guard Economy.shared.bet(bet, game: "Slots") else { return }
        let stake = bet
        busy = true
        withAnimation(.easeOut(duration: 0.2)) { lastWin = nil }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()

        // Decide the outcome up front
        let jackpot = Double.random(in: 0..<1, using: &secureRandom) < 1.0 / 220
        var outcome: [String]
        if jackpot {
            outcome = [jackpotSymbol, jackpotSymbol, jackpotSymbol]
        } else {
            repeat {
                outcome = (0..<3).map { _ in slotReel.randomElement(using: &secureRandom)! }
            } while outcome.allSatisfy { $0 == jackpotSymbol }
        }

        Task {
            withAnimation(.easeIn(duration: 0.35)) { leverPulled = true }
            await delay(0.3)
            withAnimation(.easeOut(duration: 0.15)) { spinning = [true, true, true] }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.6).delay(0.15)) { leverPulled = false }

            for i in 0..<3 {
                await delay(i == 0 ? 1.1 : 0.5)
                reels[i] = outcome[i]
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) { spinning[i] = false }
            }

            let multiplier = SlotsGame.payout(outcome)
            let total = Int((Double(stake) * multiplier).rounded(.down))
            if total > 0 {
                Economy.shared.payout(total, bet: stake, game: jackpot ? "Slots JACKPOT" : "Slots")
            } else {
                Economy.shared.lost(stake)
            }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { lastWin = total - stake > 0 ? total : 0 }
            if jackpot {
                await delay(0.6)
                await explode()
            }
            busy = false
        }
    }

    /// Return as a multiple of the bet (0 = lost).
    static func payout(_ reels: [String]) -> Double {
        if reels.allSatisfy({ $0 == reels[0] }) {
            switch reels[0] {
            case jackpotSymbol: return 100
            case "💎": return 50
            case "⭐": return 25
            case "🔔": return 15
            default: return 10
            }
        }
        if Set(reels).count == 2 { return 1.2 }
        return 0
    }

    private func explode() async {
        let w = SlotMachine.width, h = SlotMachine.height
        pieces = (0..<(cols * rows)).map { i in
            let col = i % cols, row = i / cols
            let dx = CGFloat(col) - CGFloat(cols - 1) / 2
            let dy = CGFloat(row) - CGFloat(rows - 1) / 2
            return Piece(id: i, col: col, row: row,
                         vx: dx * CGFloat.random(in: 90...180) + CGFloat.random(in: -40...40),
                         vy: dy * CGFloat.random(in: 60...140) - CGFloat.random(in: 120...260),
                         spin: Double.random(in: -260...260))
        }
        flames = (0..<7).map { i in
            Flame(id: i, x: CGFloat.random(in: w * 0.1...w * 0.9), y: CGFloat.random(in: h * 0.45...h * 0.95),
                  size: CGFloat.random(in: 44...86), delay: Double(i) * 0.08)
        }
        boom = 0
        debrisOpacity = 1
        flamesOn = false
        exploded = true

        UINotificationFeedbackGenerator().notificationOccurred(.success)
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        withAnimation(.easeOut(duration: 0.08)) { flash = 0.9 }
        withAnimation(.easeOut(duration: 1.1)) { boom = 1 }
        for i in 0..<8 {
            withAnimation(.linear(duration: 0.04)) { shake = i % 2 == 0 ? 12 : -12 }
            await delay(0.04)
        }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.4)) { shake = 0 }
        withAnimation(.easeOut(duration: 0.6)) { flash = 0 }
        flamesOn = true
        flicker = true

        await delay(5.0)
        withAnimation(.easeInOut(duration: 1.0)) { debrisOpacity = 0 }
        await delay(1.0)
        exploded = false
        flamesOn = false
        flicker = false
        reels = ["🍒", "🔔", "💎"]
        machineOpacity = 0
        withAnimation(.easeInOut(duration: 1.0)) { machineOpacity = 1 }
        await delay(1.0)
    }
}

// MARK: - Magic mirror

struct MagicMirrorGame: View {
    let onBack: () -> Void

    static let messages = [
        "you are.", "you aren't.", "don't say that.", "embrace it.", "you're so beautiful.",
        "forget it.", "leave it.", "you're strong.", "hayat bayat.", "hayaler Paris, hayat Somali."
    ]

    @State private var message: String?
    @State private var showMessage = false
    @State private var smoke: Double = 0
    @State private var busy = false

    private let mirrorShape = UnevenRoundedRectangle(topLeadingRadius: 120, bottomLeadingRadius: 26,
                                                     bottomTrailingRadius: 26, topTrailingRadius: 120,
                                                     style: .continuous)

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()

            VStack {
                Spacer()
                mirror
                    .onTapGesture(perform: ask)
                Spacer()
            }
            .frame(maxWidth: .infinity)

            BackArrow(action: onBack)
                .padding(.leading, 16)
                .padding(.top, 8)
        }
    }

    private var mirror: some View {
        let gold = LinearGradient(colors: [Color(red: 1, green: 0.88, blue: 0.5), Color(red: 0.62, green: 0.42, blue: 0.1),
                                           Color(red: 0.95, green: 0.78, blue: 0.35)],
                                  startPoint: .topLeading, endPoint: .bottomTrailing)
        return ZStack {
            // Glass
            mirrorShape
                .fill(LinearGradient(colors: [Color(red: 0.16, green: 0.2, blue: 0.27), Color(red: 0.05, green: 0.06, blue: 0.1)],
                                     startPoint: .top, endPoint: .bottom))
            mirrorShape
                .fill(LinearGradient(stops: [.init(color: .clear, location: 0.25),
                                             .init(color: .white.opacity(0.12), location: 0.32),
                                             .init(color: .clear, location: 0.4),
                                             .init(color: .white.opacity(0.07), location: 0.46),
                                             .init(color: .clear, location: 0.52)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))

            // Smoke
            SmokeView()
                .opacity(smoke)
                .clipShape(mirrorShape)

            if let message {
                Text(message)
                    .font(.system(size: 26, weight: .light, design: .serif))
                    .italic()
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)
                    .shadow(color: .white.opacity(0.7), radius: 10)
                    .padding(.horizontal, 24)
                    .opacity(showMessage ? 1 : 0)
                    .blur(radius: showMessage ? 0 : 6)
            }

            // Frame
            mirrorShape.strokeBorder(gold, lineWidth: 16)
            mirrorShape.inset(by: 12).strokeBorder(Color(red: 0.45, green: 0.3, blue: 0.08).opacity(0.8), lineWidth: 1.5)
        }
        .frame(width: 240, height: 420)
        .shadow(color: .black.opacity(0.5), radius: 25, y: 15)
    }

    private func ask() {
        Economy.shared.addXP(1, "Games")
        guard !busy else { return }
        busy = true
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        withAnimation(.easeOut(duration: 0.4)) { showMessage = false }

        Task {
            withAnimation(.easeIn(duration: 0.8)) { smoke = 1 }
            await delay(2.4)
            var next = Self.messages.randomElement(using: &secureRandom)!
            while next == message { next = Self.messages.randomElement(using: &secureRandom)! }
            message = next
            withAnimation(.easeOut(duration: 1.2)) { smoke = 0 }
            await delay(0.6)
            withAnimation(.easeInOut(duration: 1.2)) { showMessage = true }
            await delay(1.0)
            busy = false
        }
    }
}

/// Thick white smoke swirling across the whole mirror.
private struct SmokeView: View {
    private struct Puff {
        let x, y, size, rx, ry, speed, phase: Double
    }
    // Puffs spread over a grid covering the mirror, each swirling around its spot
    @State private var puffs: [Puff] = {
        var result: [Puff] = []
        for row in 0..<6 {
            for col in 0..<3 {
                result.append(Puff(x: (Double(col) - 1) * 85 + Double.random(in: -20...20),
                                   y: (Double(row) - 2.5) * 78 + Double.random(in: -20...20),
                                   size: Double.random(in: 150...230),
                                   rx: Double.random(in: 25...60), ry: Double.random(in: 25...70),
                                   speed: Double.random(in: 1.4...2.8) * (Bool.random() ? 1 : -1),
                                   phase: Double.random(in: 0...6.28)))
            }
        }
        return result
    }()

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                // base fog so no part of the glass stays clear
                Rectangle().fill(Color.white.opacity(0.3))
                ForEach(0..<puffs.count, id: \.self) { i in
                    let p = puffs[i]
                    Circle()
                        .fill(Color.white.opacity(0.4))
                        .frame(width: p.size, height: p.size)
                        .offset(x: p.x + cos(t * p.speed + p.phase) * p.rx,
                                y: p.y + sin(t * p.speed * 0.8 + p.phase) * p.ry)
                }
            }
            .blur(radius: 22)
        }
    }
}
