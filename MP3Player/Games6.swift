import SwiftUI

// MARK: - Mines

struct MinesGame: View {
    let onBack: () -> Void
    @State private var bet = 50
    @State private var mineCount = 3
    @State private var mines: Set<Int> = []
    @State private var revealed: Set<Int> = []
    @State private var playing = false
    @State private var boom: Int?
    @State private var cashed: Int?
    @State private var stake = 0

    private let size = 25

    /// Total payout multiplier after `picks` safe tiles (3 % house edge).
    private func multiplier(picks: Int) -> Double {
        var m = 1.0
        for i in 0..<picks { m *= Double(size - i) / Double(size - mineCount - i) }
        return m * 0.97
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 14) {
                HStack { BackArrow(action: onBack); Spacer() }
                VStack(spacing: 2) {
                    Text(playing ? String(format: "×%.2f", multiplier(picks: revealed.count)) : "mines")
                        .font(.system(size: 34, weight: .black, design: .rounded))
                        .contentTransition(.numericText())
                    if playing {
                        Text(String(format: "next tile: ×%.2f", multiplier(picks: revealed.count + 1)))
                            .font(.caption).foregroundStyle(.secondary)
                    } else if let cashed {
                        CoinAmount(amount: cashed, size: 18, signed: true)
                    } else if boom != nil {
                        Text("boom. 💥").font(.system(size: 20, weight: .bold, design: .serif)).foregroundStyle(.red)
                    } else {
                        Text("find the döner, avoid the bombs").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(height: 64)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                    ForEach(0..<size, id: \.self) { i in tile(i) }
                }
                .padding(.horizontal, 4)

                Spacer(minLength: 0)

                if playing {
                    GameButton(title: "Cash out \(Int(Double(stake) * multiplier(picks: revealed.count)).formatted())",
                               icon: "banknote") { cashOut() }
                        .disabled(revealed.isEmpty)
                        .opacity(revealed.isEmpty ? 0.5 : 1)
                } else {
                    HStack(spacing: 6) {
                        Text("bombs").font(.caption).foregroundStyle(.secondary)
                        ForEach([1, 3, 5, 10, 24], id: \.self) { n in
                            Button("\(n)") { mineCount = n }
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .padding(.horizontal, 12).frame(height: 32)
                                .background(Color.white.opacity(mineCount == n ? 0.25 : 0.08), in: Capsule())
                                .buttonStyle(.plain)
                        }
                        Spacer()
                    }
                    BetBar(bet: $bet)
                    GameButton(title: "Start", icon: "play.fill") { start() }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
    }

    private func tile(_ i: Int) -> some View {
        let open = revealed.contains(i) || (!playing && (boom != nil || cashed != nil) && !mines.isEmpty)
        let isMine = mines.contains(i)
        return Button { pick(i) } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(open ? (isMine ? Color.red.opacity(i == boom ? 0.7 : 0.25) : Color.green.opacity(revealed.contains(i) ? 0.35 : 0.12))
                               : Color.white.opacity(0.09))
                if open {
                    Text(isMine ? "💣" : "🥙")
                        .font(.system(size: 30))
                        .opacity(revealed.contains(i) || i == boom ? 1 : 0.45)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .aspectRatio(1, contentMode: .fit)
        }
        .buttonStyle(PlopButtonStyle())
        .disabled(!playing || revealed.contains(i))
    }

    private func start() {
        guard Economy.shared.bet(bet, game: "Mines") else { return }
        stake = bet
        var all = Array(0..<size)
        all.shuffle(using: &secureRandom)
        withAnimation(.easeInOut(duration: 0.25)) {
            mines = Set(all.prefix(mineCount))
            revealed = []
            boom = nil
            cashed = nil
            playing = true
        }
    }

    private func pick(_ i: Int) {
        guard playing else { return }
        // house luck: sometimes the mine you hit quietly moves to another hidden tile
        if mines.contains(i) {
            let hidden = (0..<size).filter { $0 != i && !revealed.contains($0) && !mines.contains($0) }
            let pSafe = Double(size - mineCount - revealed.count) / Double(size - revealed.count)
            if let spot = hidden.randomElement(using: &secureRandom), Luck.rescue(pSafe) {
                mines.remove(i)
                mines.insert(spot)
            }
        }
        if mines.contains(i) {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
                boom = i
                playing = false
            }
            Economy.shared.lost(stake)
        } else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            _ = withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { revealed.insert(i) }
            if revealed.count == size - mineCount { cashOut() }
        }
    }

    private func cashOut() {
        guard playing, !revealed.isEmpty else { return }
        let total = Int(Double(stake) * multiplier(picks: revealed.count))
        Economy.shared.payout(total, bet: stake, game: "Mines")
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
            cashed = total
            playing = false
        }
    }
}

// MARK: - Crash

struct CrashGame: View {
    let onBack: () -> Void
    @State private var bet = 50
    @State private var autoCash: Double = 0          // 0 = off
    @State private var running = false
    @State private var started = Date()
    @State private var crashAt = 1.0
    @State private var current = 1.0
    @State private var crashed = false
    @State private var cashedAt: Double?
    @State private var stake = 0
    @State private var history: [Double] = []
    @State private var loop: Task<Void, Never>?

    private let growth = 0.11

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 12) {
                HStack { BackArrow { loop?.cancel(); onBack() }; Spacer() }
                // history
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

                graph
                    .frame(height: 300)
                    .themedSurface(cornerRadius: 24)

                Spacer(minLength: 0)

                if running && cashedAt == nil {
                    GameButton(title: "Cash out \(Int(Double(stake) * current).formatted())", icon: "banknote") { cashOut() }
                } else if !running {
                    HStack(spacing: 6) {
                        Text("auto").font(.caption).foregroundStyle(.secondary)
                        ForEach([0.0, 1.5, 2, 3, 5, 10], id: \.self) { a in
                            Button(a == 0 ? "off" : String(format: "%g×", a)) { autoCash = a }
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .padding(.horizontal, 10).frame(height: 30)
                                .background(Color.white.opacity(autoCash == a ? 0.25 : 0.08), in: Capsule())
                                .buttonStyle(.plain)
                        }
                        Spacer()
                    }
                    BetBar(bet: $bet)
                    GameButton(title: "Launch 🚀", icon: "flame.fill") { launch() }
                } else {
                    Text("cashed out, watching the rest…").font(.caption).foregroundStyle(.secondary).frame(height: 52)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .onDisappear { loop?.cancel() }
    }

    private var graph: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: !running)) { _ in
            Canvas { ctx, size in
                let t = running ? Date().timeIntervalSince(started) : log(max(1, current)) / growth
                let maxT = max(6, t * 1.15)
                let maxM = max(2, exp(growth * maxT))
                func pt(_ tt: Double) -> CGPoint {
                    let m = exp(growth * tt)
                    return CGPoint(x: 20 + (size.width - 40) * CGFloat(tt / maxT),
                                   y: size.height - 30 - (size.height - 60) * CGFloat((m - 1) / (maxM - 1)))
                }
                // grid
                for k in stride(from: 1.0, through: maxM, by: maxM > 10 ? 5 : 1) {
                    let y = size.height - 30 - (size.height - 60) * CGFloat((k - 1) / (maxM - 1))
                    ctx.stroke(Path { p in p.move(to: CGPoint(x: 20, y: y)); p.addLine(to: CGPoint(x: size.width - 20, y: y)) },
                               with: .color(.white.opacity(0.06)), lineWidth: 1)
                }
                var path = Path()
                path.move(to: pt(0))
                let steps = 80
                for i in 1...steps { path.addLine(to: pt(t * Double(i) / Double(steps))) }
                ctx.stroke(path, with: .color(crashed ? .red : (cashedAt != nil ? .green : .yellow)), lineWidth: 3)
                let tip = pt(t)
                ctx.draw(ctx.resolve(Text(crashed ? "💥" : "🚀").font(.system(size: 30))), at: tip)
                if let c = cashedAt {
                    let tc = log(c) / growth
                    ctx.draw(ctx.resolve(Text("💰").font(.system(size: 20))), at: pt(tc))
                }
            }
            .overlay {
                VStack(spacing: 2) {
                    Text(String(format: "%.2f×", current))
                        .font(.system(size: 46, weight: .black, design: .rounded))
                        .foregroundStyle(crashed ? Color.red : (cashedAt != nil ? Color.green : Color.primary))
                        .monospacedDigit()
                    if crashed { Text("crashed.").font(.system(size: 20, weight: .bold, design: .serif)).foregroundStyle(.red) }
                    if let c = cashedAt {
                        CoinAmount(amount: Int(Double(stake) * c), size: 16, signed: true)
                    }
                }
                .allowsHitTesting(false)
            }
        }
    }

    private func launch() {
        guard Economy.shared.bet(bet, game: "Crash") else { return }
        stake = bet
        let u = Double.random(in: 0..<1, using: &secureRandom)
        // house luck: the rocket flies 10 % further (every cash-out target 10 % more likely)
        crashAt = max(1.0, (0.97 * Luck.winBoost / (1 - u) * 100).rounded(.down) / 100)
        current = 1
        crashed = false
        cashedAt = nil
        started = Date()
        running = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        loop?.cancel()
        loop = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 33_000_000)
                let m = exp(growth * Date().timeIntervalSince(started))
                if m >= crashAt {
                    current = crashAt
                    crash()
                    break
                }
                current = (m * 100).rounded(.down) / 100
                if autoCash > 1, cashedAt == nil, current >= autoCash { cashOut(at: autoCash) }
            }
        }
    }

    private func cashOut(at value: Double? = nil) {
        guard running, cashedAt == nil else { return }
        let m = value ?? current
        cashedAt = m
        Economy.shared.payout(Int(Double(stake) * m), bet: stake, game: "Crash")
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func crash() {
        crashed = true
        running = false
        if cashedAt == nil {
            Economy.shared.lost(stake)
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        history.insert(crashAt, at: 0)
    }
}

// MARK: - Döner stack

struct DonerStackGame: View {
    let onBack: () -> Void

    private struct Layer: Identifiable {
        let id = UUID()
        var x: CGFloat        // left edge
        var width: CGFloat
        var kind: Int
    }

    private static let kinds: [(Color, String)] = [
        (Color(red: 0.55, green: 0.32, blue: 0.15), "meat"), (Color(red: 0.35, green: 0.75, blue: 0.3), "salad"),
        (Color(red: 0.9, green: 0.25, blue: 0.2), "tomato"), (Color(red: 0.75, green: 0.5, blue: 0.85), "onion"),
        (Color(red: 0.97, green: 0.95, blue: 0.9), "sauce"), (Color(red: 0.6, green: 0.2, blue: 0.5), "cabbage")
    ]
    private let layerHeight: CGFloat = 26

    @State private var layers: [Layer] = []
    @State private var spawn = Date()
    @State private var over = false
    @State private var started = false
    @State private var combo = 0
    @State private var falling: Layer?
    @State private var failAt = Date()
    @State private var perfectFlash = false
    @State private var boardWidth: CGFloat = 300
    @AppStorage("stack.best") private var best = 0

    private var score: Int { max(0, layers.count - 1) }
    private var speed: CGFloat { 150 + CGFloat(score) * 9 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            GeometryReader { geo in
                TimelineView(.animation(paused: !started || (over && falling == nil))) { timeline in
                    Canvas { ctx, size in
                        draw(&ctx, size, now: timeline.date)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { tap() }
                .onAppear {
                    boardWidth = geo.size.width
                    reset()
                }
            }
            .ignoresSafeArea(edges: .bottom)

            VStack(spacing: 6) {
                Text("\(score)")
                    .font(.system(size: 60, weight: .black, design: .rounded))
                    .contentTransition(.numericText())
                Text("best \(best) · 100 coins per layer").font(.caption).foregroundStyle(.secondary)
                if perfectFlash {
                    Text(combo > 1 ? "PERFECT ×\(combo)" : "PERFECT")
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                        .foregroundStyle(.yellow)
                        .transition(.scale.combined(with: .opacity))
                }
                if !started {
                    Text("tap to drop the döner").font(.system(size: 20, weight: .light, design: .serif)).italic().padding(.top, 20)
                }
                if over {
                    VStack(spacing: 10) {
                        Text("it fell.").font(.system(size: 36, weight: .bold, design: .serif))
                        if score > 0 { CoinAmount(amount: score * GamePay.big, size: 20, signed: true) }
                        GameButton(title: "Again", icon: "arrow.clockwise") { reset() }
                            .frame(width: 200)
                    }
                    .padding(24)
                    .themedSurface(cornerRadius: 24)
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 60)
            .animation(.spring(response: 0.4, dampingFraction: 0.6), value: over)

            BackArrow(action: onBack)
                .padding(.leading, 16)
                .padding(.top, 8)
        }
    }

    private func movingX(_ now: Date, width: CGFloat) -> CGFloat {
        let range = boardWidth - width
        guard range > 0 else { return 0 }
        let d = CGFloat(now.timeIntervalSince(spawn)) * speed
        let cycle = d.truncatingRemainder(dividingBy: range * 2)
        return cycle < range ? cycle : range * 2 - cycle
    }

    private func draw(_ ctx: inout GraphicsContext, _ size: CGSize, now: Date) {
        let base = size.height - 90
        // camera follows the stack
        let lift = max(0, CGFloat(layers.count) * layerHeight - size.height * 0.45)
        func rect(_ index: Int, x: CGFloat, width: CGFloat) -> CGRect {
            CGRect(x: x, y: base - CGFloat(index + 1) * layerHeight + lift, width: width, height: layerHeight - 2)
        }
        // plate
        ctx.fill(Path(roundedRect: CGRect(x: 20, y: base + lift, width: size.width - 40, height: 14), cornerRadius: 7),
                 with: .color(.white.opacity(0.8)))
        for (i, l) in layers.enumerated() {
            paint(&ctx, rect(i, x: l.x, width: l.width), kind: l.kind, pita: i == 0)
        }
        if started, !over, let top = layers.last {
            let w = top.width
            let x = movingX(now, width: w)
            paint(&ctx, rect(layers.count, x: x, width: w), kind: layers.count % Self.kinds.count, pita: false)
        }
        if let f = falling {
            let t = CGFloat(now.timeIntervalSince(failAt))
            var r = rect(layers.count, x: f.x, width: f.width)
            r.origin.y += 900 * t * t
            paint(&ctx, r, kind: f.kind, pita: false)
        }
    }

    private func paint(_ ctx: inout GraphicsContext, _ r: CGRect, kind: Int, pita: Bool) {
        let color = pita ? Color(red: 0.93, green: 0.78, blue: 0.5) : Self.kinds[kind].0
        ctx.fill(Path(roundedRect: r, cornerRadius: 8), with: .color(color))
        ctx.fill(Path(roundedRect: CGRect(x: r.minX + 4, y: r.minY + 3, width: max(0, r.width - 8), height: 5), cornerRadius: 2.5),
                 with: .color(.white.opacity(0.25)))
    }

    private func reset() {
        let w = boardWidth * 0.6
        withAnimation(.easeInOut(duration: 0.25)) {
            layers = [Layer(x: (boardWidth - w) / 2, width: w, kind: 0)]
            over = false
            started = false
            combo = 0
            falling = nil
        }
    }

    private func tap() {
        guard !over else { return }
        if !started {
            started = true
            spawn = Date()
            return
        }
        guard let top = layers.last else { return }
        var x = movingX(Date(), width: top.width)
        var width = top.width
        let kind = layers.count % Self.kinds.count
        let offset = x - top.x
        if abs(offset) < 5 {
            // perfect: snap and keep the width
            x = top.x
            combo += 1
            if combo >= 3 { width = min(boardWidth * 0.6, width + 6) ; x = max(0, top.x - 3) }
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            withAnimation(.spring(response: 0.25, dampingFraction: 0.5)) { perfectFlash = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { withAnimation { perfectFlash = false } }
        } else {
            combo = 0
            let left = max(x, top.x)
            let right = min(x + width, top.x + top.width)
            width = right - left
            if width <= 0 {
                fail(Layer(x: x, width: top.width, kind: kind))
                return
            }
            x = left
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
            layers.append(Layer(x: x, width: width, kind: kind))
        }
        spawn = Date()
    }

    private func fail(_ piece: Layer) {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        falling = piece
        failAt = Date()
        over = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { falling = nil }
        if score > best { best = score }
        if score > 0 {
            Economy.shared.earn(score * GamePay.big, .games, "Döner stack (\(score) layers)")
        }
        Economy.shared.played("Döner stack", won: score >= 20)
    }
}
