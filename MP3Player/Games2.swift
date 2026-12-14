import SwiftUI
import UIKit

// MARK: - Magic 8-ball

struct EightBallGame: View {
    let onBack: () -> Void

    static let answers = [
        // the 20 classic answers
        "It is certain.", "It is decidedly so.", "Without a doubt.", "Yes, definitely.",
        "You may rely on it.", "As I see it, yes.", "Most likely.", "Outlook good.",
        "Yes.", "Signs point to yes.",
        "Reply hazy, try again.", "Ask again later.", "Better not tell you now.",
        "Cannot predict now.", "Concentrate and ask again.",
        "Don't count on it.", "My reply is no.", "My sources say no.",
        "Outlook not so good.", "Very doubtful.",
        // extras
        "du h*rensohn", "k*hba", "habibi"
    ]

    @State private var answer: String?
    @State private var showAnswer = false
    @State private var shaking = false
    @State private var wobble: Double = 0

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()

            VStack(spacing: 34) {
                Spacer()
                Text(answer ?? "shake your iPhone")
                    .font(answer == nil ? .system(size: 18, weight: .light, design: .serif).italic()
                                        : .system(size: 30, weight: .semibold, design: .serif))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(answer == nil ? .secondary : .primary)
                    .opacity(answer == nil || showAnswer ? 1 : 0)
                    .frame(height: 90)
                    .padding(.horizontal, 30)

                ball
                    .rotationEffect(.degrees(wobble))
                    .offset(x: wobble * 1.5)
                Spacer()
                Spacer()
            }
            .frame(maxWidth: .infinity)

            BackArrow(action: onBack)
                .padding(.leading, 16)
                .padding(.top, 8)
        }
        .onShake(perform: ask)
    }

    private var ball: some View {
        let size: CGFloat = 270
        return ZStack {
            Circle().fill(Color.white.opacity(0.02))
                .frame(width: size, height: size)
                .themedSurface(cornerRadius: size / 2)
            Circle()
                .fill(RadialGradient(colors: [.white.opacity(0.55), .clear],
                                     center: UnitPoint(x: 0.3, y: 0.22), startRadius: 0, endRadius: size * 0.45))
            Circle().strokeBorder(Color.white.opacity(0.3), lineWidth: 1)

            // Window
            ZStack {
                Circle().fill(Color(red: 0.02, green: 0.04, blue: 0.16))
                Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 3)
                if showAnswer {
                    Triangle()
                        .fill(LinearGradient(colors: [Color(red: 0.15, green: 0.35, blue: 0.95),
                                                      Color(red: 0.05, green: 0.15, blue: 0.6)],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(width: 72, height: 62)
                        .shadow(color: Color.blue.opacity(0.6), radius: 10)
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                } else if !shaking {
                    Circle().fill(Color.white).frame(width: 62, height: 62)
                        .overlay(Text("8").font(.system(size: 40, weight: .heavy, design: .rounded)).foregroundStyle(.black))
                        .transition(.opacity)
                }
            }
            .frame(width: 120, height: 120)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.35), radius: 25, y: 15)
    }

    private func ask() {
        Economy.shared.addXP(1, "Games")
        guard !shaking else { return }
        shaking = true
        withAnimation(.easeOut(duration: 0.2)) { showAnswer = false }
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()

        Task {
            for step in 0..<6 {
                withAnimation(.easeInOut(duration: 0.09)) { wobble = step % 2 == 0 ? 10 : -10 }
                await delay(0.09)
            }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.5)) { wobble = 0 }
            await delay(0.7)
            var next = Self.answers.randomElement(using: &secureRandom)!
            while next == answer { next = Self.answers.randomElement(using: &secureRandom)! }
            answer = next
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            withAnimation(.easeInOut(duration: 0.9)) { showAnswer = true }
            shaking = false
        }
    }
}

struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

// MARK: - Roulette (European, single zero)

enum Roulette {
    /// Pocket order around a European wheel, clockwise from 0.
    static let order = [0, 32, 15, 19, 4, 21, 2, 25, 17, 34, 6, 27, 13, 36, 11, 30, 8, 23, 10,
                        5, 24, 16, 33, 1, 20, 14, 31, 9, 22, 18, 29, 7, 28, 12, 35, 3, 26]
    static let reds: Set<Int> = [1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36]

    static func color(_ n: Int) -> Color {
        if n == 0 { return Color(red: 0.05, green: 0.5, blue: 0.2) }
        return reds.contains(n) ? Color(red: 0.78, green: 0.08, blue: 0.1) : Color(red: 0.08, green: 0.08, blue: 0.08)
    }

    enum Bet: String, CaseIterable, Identifiable {
        case red = "Red", black = "Black", even = "Even", odd = "Odd", low = "1–18", high = "19–36", zero = "0"
        var id: String { rawValue }

        func wins(_ n: Int) -> Bool {
            switch self {
            case .red: return reds.contains(n)
            case .black: return n != 0 && !reds.contains(n)
            case .even: return n != 0 && n % 2 == 0
            case .odd: return n % 2 == 1
            case .low: return (1...18).contains(n)
            case .high: return (19...36).contains(n)
            case .zero: return n == 0
            }
        }

        var tint: Color? {
            switch self {
            case .red: return Roulette.color(1)
            case .black: return Roulette.color(2)
            case .zero: return Roulette.color(0)
            default: return nil
            }
        }
    }
}

struct RouletteWheel: View {
    let size: CGFloat

    var body: some View {
        let showLabels = size > 120
        let fontSize = size * 0.035
        return Canvas { ctx, canvasSize in
            RouletteWheel.draw(in: &ctx, size: canvasSize, labels: showLabels, fontSize: fontSize)
        }
        .frame(width: size, height: size)
    }

    private static let gold = Color(red: 0.95, green: 0.8, blue: 0.4)

    private static func circle(_ c: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2))
    }

    private static func point(_ c: CGPoint, _ radius: CGFloat, _ angle: CGFloat) -> CGPoint {
        CGPoint(x: c.x + CGFloat(cos(Double(angle))) * radius, y: c.y + CGFloat(sin(Double(angle))) * radius)
    }

    static func draw(in ctx: inout GraphicsContext, size: CGSize, labels: Bool, fontSize: CGFloat) {
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        let r: CGFloat = min(size.width, size.height) / 2
        let seg: CGFloat = 2 * .pi / 37

        // Wooden rim
        let rimTop = CGPoint(x: c.x, y: c.y - r)
        let rimBottom = CGPoint(x: c.x, y: c.y + r)
        let rimGradient = Gradient(colors: [Color(red: 0.5, green: 0.28, blue: 0.12), Color(red: 0.25, green: 0.12, blue: 0.04)])
        ctx.fill(circle(c, r), with: .linearGradient(rimGradient, startPoint: rimTop, endPoint: rimBottom))

        // Ball track
        ctx.fill(circle(c, r * 0.9), with: .color(Color(red: 0.16, green: 0.1, blue: 0.06)))

        // Pockets
        let outer: CGFloat = r * 0.8
        let inner: CGFloat = r * 0.52
        let separator = Color(red: 0.85, green: 0.7, blue: 0.35).opacity(0.8)
        for (k, n) in Roulette.order.enumerated() {
            let mid: CGFloat = -.pi / 2 + CGFloat(k) * seg
            let a0: CGFloat = mid - seg / 2
            let a1: CGFloat = mid + seg / 2
            var wedge = Path()
            wedge.addArc(center: c, radius: outer, startAngle: .radians(Double(a0)), endAngle: .radians(Double(a1)), clockwise: false)
            wedge.addArc(center: c, radius: inner, startAngle: .radians(Double(a1)), endAngle: .radians(Double(a0)), clockwise: true)
            wedge.closeSubpath()
            ctx.fill(wedge, with: .color(Roulette.color(n)))
            ctx.stroke(wedge, with: .color(separator), lineWidth: 0.8)

            if labels {
                var label = ctx
                let spot = point(c, r * 0.72, mid)
                label.translateBy(x: spot.x, y: spot.y)
                label.rotate(by: .radians(Double(mid) + .pi / 2))
                let text = Text("\(n)").font(.system(size: fontSize, weight: .bold)).foregroundColor(.white)
                label.draw(text, at: .zero)
            }
        }

        // Hub
        let hub: CGFloat = inner * 0.98
        let hubGradient = Gradient(colors: [Color(red: 0.55, green: 0.32, blue: 0.15), Color(red: 0.28, green: 0.14, blue: 0.05)])
        ctx.fill(circle(c, hub), with: .radialGradient(hubGradient, center: c, startRadius: 0, endRadius: hub))

        // Turret with four spokes
        let spokeWidth: CGFloat = max(1.5, r * 0.024)
        let knobRadius: CGFloat = r * 0.024
        for k in 0..<4 {
            let a: CGFloat = CGFloat(k) * .pi / 2
            let end = point(c, hub * 0.75, a)
            var spoke = Path()
            spoke.move(to: c)
            spoke.addLine(to: end)
            ctx.stroke(spoke, with: .color(gold), style: StrokeStyle(lineWidth: spokeWidth, lineCap: .round))
            ctx.fill(circle(end, knobRadius), with: .color(gold))
        }
        ctx.fill(circle(c, hub * 0.16), with: .color(Color(red: 0.98, green: 0.86, blue: 0.5)))
    }
}

private struct RouletteBall: View, Animatable {
    var angle: Double        // degrees, 0 = top
    var radius: CGFloat
    var animatableData: AnimatablePair<Double, CGFloat> {
        get { AnimatablePair(angle, radius) }
        set { angle = newValue.first; radius = newValue.second }
    }

    var body: some View {
        let a = angle * .pi / 180
        Circle()
            .fill(RadialGradient(colors: [.white, Color(white: 0.75)], center: UnitPoint(x: 0.35, y: 0.3),
                                 startRadius: 0, endRadius: 8))
            .frame(width: 13, height: 13)
            .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
            .offset(x: sin(a) * radius, y: -cos(a) * radius)
    }
}

struct RouletteGame: View {
    let onBack: () -> Void

    private let wheelSize: CGFloat = 300
    @State private var bet: Roulette.Bet?
    @State private var wheelAngle: Double = 0
    @State private var ballAngle: Double = 0
    @State private var ballRadius: CGFloat = 300 / 2 * 0.86
    @State private var spinning = false
    @State private var result: Int?
    @State private var won: Bool?
    @State private var history: [Int] = []
    @State private var stake = 50
    @State private var lastWin = 0

    private var trackRadius: CGFloat { wheelSize / 2 * 0.86 }
    private var pocketRadius: CGFloat { wheelSize / 2 * 0.6 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()

            VStack(spacing: 16) {
                // Result
                VStack(spacing: 6) {
                    if let result, let won {
                        HStack(spacing: 10) {
                            Text("\(result)")
                                .font(.system(size: 22, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .frame(width: 46, height: 46)
                                .background(Roulette.color(result), in: Circle())
                            VStack(alignment: .leading, spacing: 0) {
                                Text(won ? "you won!!!" : "you lost.")
                                    .font(.system(size: 30, weight: .bold, design: .serif))
                                    .foregroundStyle(won ? Color.green : Color.red)
                                if won { CoinAmount(amount: lastWin, size: 14, signed: true) }
                            }
                        }
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                    } else {
                        Text(bet == nil ? "pick a bet" : "tap the wheel or spin")
                            .font(.system(size: 18, weight: .light, design: .serif)).italic()
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(height: 56)
                .padding(.top, 50)

                // Wheel + ball
                ZStack {
                    RouletteWheel(size: wheelSize)
                        .rotationEffect(.degrees(wheelAngle))
                        .shadow(color: .black.opacity(0.5), radius: 20, y: 10)
                    RouletteBall(angle: ballAngle, radius: ballRadius)
                    // pointer
                    Triangle()
                        .fill(Color.white)
                        .frame(width: 14, height: 10)
                        .rotationEffect(.degrees(180))
                        .offset(y: -wheelSize / 2 - 6)
                }
                .frame(width: wheelSize, height: wheelSize)
                .onTapGesture(perform: spin)

                // History
                HStack(spacing: 6) {
                    ForEach(Array(history.prefix(10).enumerated()), id: \.offset) { _, n in
                        Text("\(n)")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                            .background(Roulette.color(n), in: Circle())
                    }
                }
                .frame(height: 28)

                Spacer(minLength: 0)

                BetBar(bet: $stake, disabled: spinning)
                    .padding(.horizontal, 16)
                Text("colours, even/odd and halves pay ×2 · zero pays ×36")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                // Bets
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                    ForEach(Roulette.Bet.allCases) { option in
                        Button {
                            guard !spinning else { return }
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { bet = option }
                        } label: {
                            Text(option.rawValue)
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .background {
                                    if let tint = option.tint {
                                        RoundedRectangle(cornerRadius: 14, style: .continuous).fill(tint)
                                    }
                                }
                                .themedSurface(cornerRadius: 14)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(Color.white.opacity(bet == option ? 0.95 : 0), lineWidth: 2)
                                }
                                .scaleEffect(bet == option ? 1.05 : 1)
                        }
                        .buttonStyle(PlopButtonStyle())
                    }

                    Button(action: spin) {
                        Text("Spin")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .themedSurface(cornerRadius: 14)
                            .opacity(bet == nil || spinning ? 0.4 : 1)
                    }
                    .buttonStyle(PlopButtonStyle())
                    .disabled(bet == nil || spinning)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 20)
            }
            .frame(maxWidth: .infinity)

            BackArrow(action: onBack)
                .padding(.leading, 16)
                .padding(.top, 8)
        }
    }

    private func spin() {
        guard let bet, !spinning else { return }
        guard Economy.shared.bet(stake, game: "Roulette") else { return }
        let placed = stake
        spinning = true
        withAnimation(.easeOut(duration: 0.2)) { result = nil; won = nil }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()

        var number = Roulette.order.randomElement(using: &secureRandom)!
        // house luck
        if !bet.wins(number), Luck.retry(bet == .zero ? 1.0 / 37 : 18.0 / 37) {
            number = Roulette.order.randomElement(using: &secureRandom)!
        }
        let index = Double(Roulette.order.firstIndex(of: number)!)
        let seg = 360.0 / 37

        // Wheel: several turns clockwise, ending with the winning pocket at the top
        func norm(_ x: Double) -> Double { let m = x.truncatingRemainder(dividingBy: 360); return m < 0 ? m + 360 : m }
        var delta = norm(-index * seg) - norm(wheelAngle)
        if delta < 0 { delta += 360 }
        let wheelTarget = wheelAngle + 4 * 360 + delta

        // Ball: the other way round, ending at the top
        let ballTarget = ballAngle - norm(ballAngle) - 7 * 360

        withAnimation(.easeOut(duration: 0.3)) { ballRadius = trackRadius }
        withAnimation(.timingCurve(0.12, 0.6, 0.25, 1, duration: 5.2)) { wheelAngle = wheelTarget }
        withAnimation(.timingCurve(0.1, 0.55, 0.3, 1, duration: 4.6)) { ballAngle = ballTarget }

        Task {
            await delay(3.3)
            // the ball drops off the track into the pockets
            withAnimation(.spring(response: 0.9, dampingFraction: 0.45)) { ballRadius = pocketRadius }
            await delay(2.0)
            let didWin = bet.wins(number)
            UINotificationFeedbackGenerator().notificationOccurred(didWin ? .success : .error)
            if didWin {
                let total = placed * (bet == .zero ? 36 : 2)
                lastWin = total - placed
                Economy.shared.payout(total, bet: placed, game: "Roulette")
            } else {
                Economy.shared.lost(placed)
            }
            withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) {
                result = number
                won = didWin
                history.insert(number, at: 0)
            }
            spinning = false
        }
    }
}
