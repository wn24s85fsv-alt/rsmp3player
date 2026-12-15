import SwiftUI
import UIKit
import CoreMotion
import QuartzCore

// v7.6 skill games that pay coins: Onion invaders, Döner catch (100 per catch),
// Perfect pour, Döner 2048 and Döner jumper.

/// Round-over card for the v7.6 games.
private struct EndCard: View {
    let title: String
    let coins: Int
    var detail: String?
    var hint = "tap to play again"

    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(.system(size: 34, weight: .bold, design: .serif))
            if let detail { Text(detail).font(.headline) }
            CoinAmount(amount: coins, size: 20, signed: true)
            Text(hint).font(.system(size: 17, weight: .light, design: .serif)).italic()
        }
        .padding(24)
        .themedSurface(cornerRadius: 24)
        .transition(.scale.combined(with: .opacity))
    }
}

// MARK: - Onion invaders

@MainActor
final class InvadersModel: NSObject, ObservableObject {
    enum State { case ready, playing, over }
    struct Shot { var p: CGPoint }

    @Published var state: State = .ready
    @Published var onions: [CGPoint] = []          // centres
    @Published var shots: [Shot] = []
    @Published var tears: [Shot] = []
    @Published var playerX: CGFloat = 0
    @Published var lives = 3
    @Published var killed = 0
    @Published var wave = 1
    @Published var hitFlash = false

    var size: CGSize = .zero
    var targetX: CGFloat?
    let r: CGFloat = 16
    private var dir: CGFloat = 1
    private var fireTimer = 0.0
    private var tearTimer = 0.0
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0

    var playerY: CGFloat { size.height - 46 }
    var coins: Int { killed * 10 * GamePay.boost }

    func reset() {
        stop()
        lives = 3
        killed = 0
        wave = 1
        shots = []
        tears = []
        playerX = size.width / 2
        targetX = nil
        spawnWave()
        state = .ready
    }

    private func spawnWave() {
        dir = 1
        let cols = 6, rows = min(5, 2 + wave)
        let gap: CGFloat = min(52, (size.width - 40) / CGFloat(cols))
        let left = (size.width - gap * CGFloat(cols - 1)) / 2
        onions = (0..<(cols * rows)).map { i in
            CGPoint(x: left + CGFloat(i % cols) * gap, y: 70 + CGFloat(i / cols) * 44)
        }
    }

    func touch(_ x: CGFloat) {
        targetX = x
        if state == .ready {
            state = .playing
            last = 0
            let l = CADisplayLink(target: self, selector: #selector(step(_:)))
            l.add(to: .main, forMode: .common)
            link = l
        }
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func step(_ link: CADisplayLink) {
        if last == 0 { last = link.timestamp; return }
        let dt = min(link.timestamp - last, 1.0 / 30)
        last = link.timestamp
        guard state == .playing else { return }
        let fdt = CGFloat(dt)

        if let tx = targetX { playerX += (tx - playerX) * min(1, fdt * 12) }
        playerX = max(20, min(size.width - 20, playerX))

        // auto fire
        fireTimer += dt
        if fireTimer > 0.32 {
            fireTimer = 0
            shots.append(Shot(p: CGPoint(x: playerX, y: playerY - 24)))
        }
        for i in shots.indices { shots[i].p.y -= 620 * fdt }
        shots.removeAll { $0.p.y < -10 }

        // onions march
        let speed = (36 + CGFloat(wave) * 10) * (1 + CGFloat(30 - min(30, onions.count)) / 12)
        var drop = false
        for i in onions.indices { onions[i].x += dir * speed * fdt }
        if onions.contains(where: { $0.x > size.width - r - 4 }) && dir > 0 { dir = -1; drop = true }
        if onions.contains(where: { $0.x < r + 4 }) && dir < 0 { dir = 1; drop = true }
        if drop { for i in onions.indices { onions[i].y += 18 } }

        // onion tears
        tearTimer += dt
        if tearTimer > max(0.45, 1.3 - Double(wave) * 0.12), let shooter = onions.randomElement() {
            tearTimer = 0
            tears.append(Shot(p: CGPoint(x: shooter.x, y: shooter.y + r)))
        }
        for i in tears.indices { tears[i].p.y += (220 + CGFloat(wave) * 20) * fdt }
        tears.removeAll { $0.p.y > size.height + 10 }

        // hits on onions
        var hitShots = Set<Int>()
        var hitOnions = Set<Int>()
        for (si, s) in shots.enumerated() {
            if let oi = onions.indices.first(where: { !hitOnions.contains($0) && hypot(onions[$0].x - s.p.x, onions[$0].y - s.p.y) < r + 5 }) {
                hitShots.insert(si)
                hitOnions.insert(oi)
            }
        }
        if !hitOnions.isEmpty {
            onions = onions.enumerated().filter { !hitOnions.contains($0.offset) }.map(\.element)
            shots = shots.enumerated().filter { !hitShots.contains($0.offset) }.map(\.element)
            killed += hitOnions.count
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }

        // tears hitting the bottle
        if let ti = tears.firstIndex(where: { abs($0.p.x - playerX) < 20 && abs($0.p.y - playerY) < 22 }) {
            tears.remove(at: ti)
            lives -= 1
            hitFlash.toggle()
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            if lives <= 0 { end(); return }
        }

        if onions.contains(where: { $0.y > playerY - 30 }) { end(); return }
        if onions.isEmpty {
            wave += 1
            shots = []
            tears = []
            spawnWave()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    private func end() {
        state = .over
        stop()
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}

struct OnionInvadersGame: View {
    let onBack: () -> Void
    @StateObject private var model = InvadersModel()
    @AppStorage("invaders.best") private var best = 0

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            GeometryReader { geo in
                Canvas { ctx, _ in
                    let onion = ctx.resolve(Text("🧅").font(.system(size: 30)))
                    for o in model.onions { ctx.draw(onion, at: o) }
                    for s in model.shots {
                        ctx.fill(Path(roundedRect: CGRect(x: s.p.x - 3, y: s.p.y - 9, width: 6, height: 18), cornerRadius: 3),
                                 with: .color(Color(red: 1, green: 0.97, blue: 0.85)))
                    }
                    let tear = ctx.resolve(Text("💧").font(.system(size: 16)))
                    for t in model.tears { ctx.draw(tear, at: t.p) }
                    ctx.draw(Text("🧴").font(.system(size: 40)), at: CGPoint(x: model.playerX, y: model.playerY))
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            if model.state != .over { model.touch(v.location.x) }
                        }
                        .onEnded { _ in
                            if model.state == .over { model.reset() }
                        }
                )
                .onAppear {
                    model.size = geo.size
                    model.reset()
                }
            }
            .ignoresSafeArea(edges: .bottom)

            VStack(spacing: 6) {
                HStack(spacing: 14) {
                    Text(String(repeating: "❤️", count: max(0, model.lives)))
                    Text("wave \(model.wave)")
                    Text("🧅 \(model.killed)")
                }
                .font(.system(size: 18, weight: .heavy, design: .rounded).monospacedDigit())
                .padding(.top, 60)
                if model.state == .ready {
                    Text("drag to move the sauce. it fires by itself.\ndodge the onion tears.")
                        .font(.system(size: 17, weight: .light, design: .serif)).italic()
                        .multilineTextAlignment(.center)
                        .padding(.top, 200)
                }
                if model.state == .over {
                    EndCard(title: "invaded.", coins: model.coins, detail: "\(model.killed) onions · best \(best)")
                        .padding(.top, 140)
                }
            }
            .frame(maxWidth: .infinity)
            .allowsHitTesting(false)
            .animation(.spring(response: 0.4, dampingFraction: 0.6), value: model.state)

            BackArrow { model.stop(); onBack() }
                .padding(.leading, 16)
                .padding(.top, 8)
        }
        .onDisappear { model.stop() }
        .onChange(of: model.state) { _, state in
            guard state == .over else { return }
            if model.coins > 0 { Economy.shared.earn(model.coins, .games, "Onion invaders (\(model.killed) onions)") }
            Economy.shared.played("Onion invaders", won: model.wave >= 3)
            best = max(best, model.killed)
        }
    }
}

// MARK: - Döner catch

@MainActor
final class CatchModel: NSObject, ObservableObject {
    enum State { case ready, playing, over }
    struct Item: Identifiable {
        let id = UUID()
        var p: CGPoint
        let emoji: String
        let bad: Bool
        let speed: CGFloat
    }

    static let good = ["🥩", "🥬", "🍅", "🧀", "🌶️", "🥒"]

    @Published var state: State = .ready
    @Published var items: [Item] = []
    @Published var pitaX: CGFloat = 0
    @Published var caught = 0
    @Published var lives = 3
    @Published var pops: [(id: UUID, p: CGPoint, text: String)] = []

    var size: CGSize = .zero
    var targetX: CGFloat?
    private var spawn = 0.0
    private var clock = 0.0
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0

    var pitaY: CGFloat { size.height - 60 }
    /// 100 coins for every ingredient caught (a comeback game).
    var coins: Int { caught * GamePay.big }

    func reset() {
        stop()
        items = []
        caught = 0
        lives = 3
        clock = 0
        pitaX = size.width / 2
        targetX = nil
        state = .ready
    }

    func touch(_ x: CGFloat) {
        targetX = x
        if state == .ready {
            state = .playing
            last = 0
            let l = CADisplayLink(target: self, selector: #selector(step(_:)))
            l.add(to: .main, forMode: .common)
            link = l
        }
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func step(_ link: CADisplayLink) {
        if last == 0 { last = link.timestamp; return }
        let dt = min(link.timestamp - last, 1.0 / 30)
        last = link.timestamp
        guard state == .playing else { return }
        clock += dt
        let fdt = CGFloat(dt)

        if let tx = targetX { pitaX += (tx - pitaX) * min(1, fdt * 16) }
        pitaX = max(36, min(size.width - 36, pitaX))

        spawn += dt
        let every = max(0.32, 0.9 - clock * 0.008)
        if spawn > every {
            spawn = 0
            let bad = Double.random(in: 0..<1) < min(0.42, 0.22 + clock * 0.002)
            let base = 170 + CGFloat(min(clock, 120)) * 2.6
            items.append(Item(p: CGPoint(x: CGFloat.random(in: 26...(max(27, size.width - 26))), y: -20),
                              emoji: bad ? "🧅" : Self.good.randomElement()!,
                              bad: bad,
                              speed: base * CGFloat.random(in: 0.85...1.25)))
        }

        var keep: [Item] = []
        for var it in items {
            it.p.y += it.speed * fdt
            if abs(it.p.y - pitaY) < 20 && abs(it.p.x - pitaX) < 42 {
                if it.bad {
                    lives -= 1
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                    pop(it.p, "💔")
                    if lives <= 0 {
                        items = []
                        state = .over
                        stop()
                        return
                    }
                } else {
                    caught += 1
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    pop(it.p, "+100")
                }
                continue
            }
            if it.p.y < size.height + 30 { keep.append(it) }
        }
        items = keep
    }

    private func pop(_ p: CGPoint, _ text: String) {
        let id = UUID()
        pops.append((id, p, text))
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 600_000_000)
            pops.removeAll { $0.id == id }
        }
    }
}

struct DonerCatchGame: View {
    let onBack: () -> Void
    @StateObject private var model = CatchModel()
    @AppStorage("catch.best") private var best = 0

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            GeometryReader { geo in
                ZStack {
                    Canvas { ctx, _ in
                        for it in model.items {
                            ctx.draw(Text(it.emoji).font(.system(size: 34)), at: it.p)
                        }
                        ctx.draw(Text("🫓").font(.system(size: 64)), at: CGPoint(x: model.pitaX, y: model.pitaY))
                    }
                    ForEach(model.pops, id: \.id) { p in
                        Text(p.text)
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                            .foregroundStyle(p.text == "💔" ? Color.red : Color.yellow)
                            .position(x: p.p.x, y: p.p.y - 30)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { v in if model.state != .over { model.touch(v.location.x) } }
                        .onEnded { _ in if model.state == .over { model.reset() } }
                )
                .onAppear {
                    model.size = geo.size
                    model.reset()
                }
            }
            .ignoresSafeArea(edges: .bottom)

            VStack(spacing: 6) {
                HStack(spacing: 16) {
                    Text(String(repeating: "❤️", count: max(0, model.lives)))
                    HStack(spacing: 4) {
                        CoinIcon(size: 20)
                        Text(model.coins.formatted())
                    }
                }
                .font(.system(size: 20, weight: .heavy, design: .rounded).monospacedDigit())
                .padding(.top, 60)
                if model.state == .ready {
                    Text("drag the pita to catch the ingredients.\n100 coins each. onions cost a heart.")
                        .font(.system(size: 17, weight: .light, design: .serif)).italic()
                        .multilineTextAlignment(.center)
                        .padding(.top, 200)
                }
                if model.state == .over {
                    EndCard(title: "too many onions.", coins: model.coins, detail: "\(model.caught) caught · best \(best)")
                        .padding(.top, 140)
                }
            }
            .frame(maxWidth: .infinity)
            .allowsHitTesting(false)
            .animation(.spring(response: 0.4, dampingFraction: 0.6), value: model.state)

            BackArrow { model.stop(); onBack() }
                .padding(.leading, 16)
                .padding(.top, 8)
        }
        .onDisappear { model.stop() }
        .onChange(of: model.state) { _, state in
            guard state == .over else { return }
            if model.coins > 0 { Economy.shared.earn(model.coins, .games, "Döner catch (\(model.caught) caught)") }
            Economy.shared.played("Döner catch", won: model.caught >= 30)
            best = max(best, model.caught)
        }
    }
}

// MARK: - Perfect pour

struct PerfectPourGame: View {
    let onBack: () -> Void

    @State private var level: Double = 0          // 0 … 1.15 (over 1 = spilled)
    @State private var target: Double = 0.6
    @State private var flow: Double = 0.35         // cup fill per second
    @State private var pouring = false
    @State private var done = false
    @State private var round = 1
    @State private var total = 0
    @State private var last: (text: String, coins: Int)?
    @State private var pourTask: Task<Void, Never>?
    @AppStorage("pour.perfects") private var perfects = 0

    private let rounds = 5

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 14) {
                HStack {
                    BackArrow { pourTask?.cancel(); onBack() }
                    Spacer()
                    Text("pour \(min(round, rounds)) / \(rounds)").font(.system(size: 16, weight: .heavy, design: .rounded))
                    CoinAmount(amount: total, size: 15)
                }
                Text("perfect pour").font(.system(size: 30, weight: .light, design: .serif)).italic()
                Text("hold to pour the ayran. let go right at the line.")
                    .font(.caption).foregroundStyle(.secondary)

                Spacer(minLength: 0)
                cup
                    .frame(width: 170, height: 260)

                Group {
                    if let last {
                        VStack(spacing: 4) {
                            Text(last.text).font(.system(size: 24, weight: .bold, design: .serif))
                                .foregroundStyle(last.coins > 0 ? Color.green : Color.red)
                            if last.coins > 0 { CoinAmount(amount: last.coins, size: 16, signed: true) }
                        }
                        .transition(.scale.combined(with: .opacity))
                    } else {
                        Color.clear
                    }
                }
                .frame(height: 60)
                Spacer(minLength: 0)

                if round > rounds {
                    VStack(spacing: 8) {
                        Text("all poured.").font(.system(size: 26, weight: .light, design: .serif)).italic()
                        Text("perfect pours ever: \(perfects)").font(.caption).foregroundStyle(.secondary)
                        GameButton(title: "Again", icon: "arrow.clockwise") { restart() }
                    }
                } else if done {
                    GameButton(title: "Next cup", icon: "arrow.right") { nextCup() }
                } else {
                    Text(pouring ? "pouring…" : "hold")
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .frame(height: 90)
                        .themedSurface(cornerRadius: 22)
                        .scaleEffect(pouring ? 0.95 : 1)
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { _ in if !pouring { startPour() } }
                                .onEnded { _ in stopPour() }
                        )
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .onAppear { nextCupSetup() }
        .onDisappear { pourTask?.cancel() }
    }

    private var cup: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack(alignment: .bottom) {
                // liquid
                Rectangle()
                    .fill(LinearGradient(colors: [Color(white: 0.98), Color(white: 0.88)], startPoint: .top, endPoint: .bottom))
                    .frame(height: h * min(1, level))
                // target line
                Rectangle().fill(Color.red).frame(height: 3)
                    .offset(y: -h * target)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                Text("◀").font(.system(size: 14)).foregroundStyle(.red)
                    .offset(x: w / 2 + 12, y: -h * target + 9)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                if level > 1 {
                    Text("💦").font(.system(size: 34)).offset(y: -h - 10)
                }
            }
            .frame(width: w, height: h)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.white.opacity(0.7), lineWidth: 3))
            .overlay(alignment: .top) {
                if pouring {
                    Rectangle().fill(Color(white: 0.95)).frame(width: 10, height: h * (1 - min(1, level)) + 30)
                        .offset(y: -30)
                }
            }
        }
    }

    private func nextCupSetup() {
        level = 0
        target = Double.random(in: 0.35...0.88)
        flow = Double.random(in: 0.22...0.5) * (1 + Double(round - 1) * 0.08)
        last = nil
        done = false
    }

    private func startPour() {
        guard !done, round <= rounds else { return }
        pouring = true
        hapticTap(.soft)
        pourTask = Task {
            var t = 0.0
            while !Task.isCancelled && pouring {
                await delay(1.0 / 60)
                t += 1.0 / 60
                // a little faster as the cup fills
                level += flow / 60 * (1 + t * 0.15)
                if level >= 1.15 { stopPour(); break }
            }
        }
    }

    private func stopPour() {
        guard pouring else { return }
        pouring = false
        pourTask?.cancel()
        Task {
            // the stream that's still in the air lands
            for _ in 0..<6 {
                level += flow / 60 * 0.6
                await delay(1.0 / 60)
            }
            score()
        }
    }

    private func score() {
        let miss = abs(level - target)
        var text = ""
        var coins = 0
        if level > 1 { text = "spilled. 💦" }
        else if miss < 0.01 { text = "PERFECT!!!"; coins = 150 * GamePay.boost }
        else if miss < 0.03 { text = "so close!"; coins = 60 * GamePay.boost }
        else if miss < 0.06 { text = "not bad."; coins = 25 * GamePay.boost }
        else if miss < 0.1 { text = "meh."; coins = 5 * GamePay.boost }
        else { text = level < target ? "too little." : "too much." }
        if miss < 0.01 && level <= 1 { perfects += 1 }
        hapticNote(coins >= 60 * GamePay.boost ? .success : (coins > 0 ? .warning : .error))
        if coins > 0 { Economy.shared.earn(coins, .games, "Perfect pour (\(text))") }
        total += coins
        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) {
            last = (text, coins)
            done = true
        }
    }

    private func nextCup() {
        round += 1
        if round > rounds {
            Economy.shared.played("Perfect pour", won: total >= 200)
            return
        }
        nextCupSetup()
    }

    private func restart() {
        round = 1
        total = 0
        nextCupSetup()
    }
}

// MARK: - Döner 2048

struct Doner2048Game: View {
    let onBack: () -> Void

    private struct Tile: Identifiable, Equatable {
        let id: Int
        var value: Int
        var row: Int
        var col: Int
    }

    private static let ladder: [Int: String] = [
        2: "🥬", 4: "🍅", 8: "🥒", 16: "🌶️", 32: "🧀", 64: "🥩",
        128: "🍖", 256: "🫓", 512: "🌯", 1024: "🥙", 2048: "👑", 4096: "♿"
    ]

    @State private var tiles: [Tile] = []
    @State private var nextID = 0
    @State private var score = 0
    @State private var over = false
    @State private var paid = false
    @AppStorage("2048.best") private var best = 0

    private var coins: Int { score / 10 * GamePay.boost }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 14) {
                HStack {
                    BackArrow { finish(); onBack() }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("\(score)").font(.system(size: 22, weight: .black, design: .rounded).monospacedDigit())
                        Text("best \(best)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text("döner 2048").font(.system(size: 30, weight: .light, design: .serif)).italic()
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach([2, 4, 8, 16, 32, 64, 128, 256, 512, 1024, 2048, 4096], id: \.self) { v in
                            Text(Self.ladder[v] ?? "").font(.system(size: 18))
                            if v != 4096 { Image(systemName: "chevron.right").font(.system(size: 8)).foregroundStyle(.secondary) }
                        }
                    }
                }

                GeometryReader { geo in
                    let side = min(geo.size.width, geo.size.height)
                    let gap: CGFloat = 8
                    let cell = (side - gap * 5) / 4
                    ZStack(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.08))
                        ForEach(0..<16, id: \.self) { i in
                            RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06))
                                .frame(width: cell, height: cell)
                                .offset(x: gap + CGFloat(i % 4) * (cell + gap), y: gap + CGFloat(i / 4) * (cell + gap))
                        }
                        ForEach(tiles) { t in
                            tileView(t, cell: cell)
                                .offset(x: gap + CGFloat(t.col) * (cell + gap), y: gap + CGFloat(t.row) * (cell + gap))
                                .transition(.scale)
                        }
                    }
                    .frame(width: side, height: side)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 18).onEnded { v in
                            let dx = v.translation.width, dy = v.translation.height
                            if abs(dx) > abs(dy) { move(dx > 0 ? (0, 1) : (0, -1)) } else { move(dy > 0 ? (1, 0) : (-1, 0)) }
                        }
                    )
                }
                .aspectRatio(1, contentMode: .fit)

                if over {
                    VStack(spacing: 6) {
                        Text("no moves left.").font(.system(size: 26, weight: .light, design: .serif)).italic()
                        CoinAmount(amount: coins, size: 18, signed: true)
                        GameButton(title: "New game", icon: "arrow.clockwise") { newGame() }
                    }
                    .transition(.scale.combined(with: .opacity))
                } else {
                    Text("swipe to slide. same ingredients merge. 1 coin per 10 points, paid when you finish.")
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    GameButton(title: "Finish & cash in", icon: "banknote") { finish(); newGame() }
                        .disabled(score == 0)
                        .opacity(score == 0 ? 0.5 : 1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .onAppear { if tiles.isEmpty { newGame() } }
        .onDisappear { finish() }
        .animation(.spring(response: 0.35, dampingFraction: 0.7), value: over)
    }

    private func tileView(_ t: Tile, cell: CGFloat) -> some View {
        let tier = Int(log2(Double(t.value)))
        return VStack(spacing: 0) {
            Text(Self.ladder[t.value] ?? "♿").font(.system(size: cell * 0.46))
            Text("\(t.value)").font(.system(size: cell * 0.16, weight: .heavy, design: .rounded))
                .foregroundStyle(.white.opacity(0.85))
        }
        .frame(width: cell, height: cell)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(hue: 0.08 + Double(tier) * 0.07, saturation: 0.6, brightness: 0.55).opacity(0.85))
        )
    }

    private func newGame() {
        tiles = []
        score = 0
        over = false
        paid = false
        addTile()
        addTile()
    }

    private func addTile() {
        let taken = Set(tiles.map { $0.row * 4 + $0.col })
        guard let spot = (0..<16).filter({ !taken.contains($0) }).randomElement() else { return }
        tiles.append(Tile(id: nextID, value: Double.random(in: 0..<1) < 0.9 ? 2 : 4, row: spot / 4, col: spot % 4))
        nextID += 1
    }

    /// dir = (dRow, dCol) the tiles slide toward.
    private func move(_ dir: (Int, Int)) {
        guard !over else { return }
        var grid = [[Tile?]](repeating: [Tile?](repeating: nil, count: 4), count: 4)
        for t in tiles { grid[t.row][t.col] = t }
        var newTiles: [Tile] = []
        var moved = false
        var gained = 0

        for line in 0..<4 {
            // cells of this line, ordered from the edge we slide toward
            var cells: [(Int, Int)] = (0..<4).map { i in
                dir.0 != 0 ? (i, line) : (line, i)
            }
            if dir.0 > 0 || dir.1 > 0 { cells.reverse() }
            let lineTiles = cells.compactMap { grid[$0.0][$0.1] }
            var placed: [Tile] = []
            var mergedLast = false
            for t in lineTiles {
                if let lastT = placed.last, lastT.value == t.value, !mergedLast {
                    placed[placed.count - 1].value *= 2
                    gained += lastT.value * 2
                    mergedLast = true
                    moved = true
                } else {
                    placed.append(t)
                    mergedLast = false
                }
            }
            for (i, tile) in placed.enumerated() {
                var t = tile
                let target = cells[i]
                if t.row != target.0 || t.col != target.1 { moved = true }
                t.row = target.0
                t.col = target.1
                newTiles.append(t)
            }
        }
        guard moved else { return }
        withAnimation(.spring(response: 0.22, dampingFraction: 0.85)) {
            tiles = newTiles
            score += gained
        }
        hapticTap(gained >= 128 ? .medium : .light)
        Task {
            await delay(0.12)
            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { addTile() }
            if !canMove() {
                over = true
                finish()
                hapticNote(.error)
            }
        }
    }

    private func canMove() -> Bool {
        if tiles.count < 16 { return true }
        var grid = [[Int]](repeating: [Int](repeating: 0, count: 4), count: 4)
        for t in tiles { grid[t.row][t.col] = t.value }
        for r in 0..<4 {
            for c in 0..<4 {
                if c < 3 && grid[r][c] == grid[r][c + 1] { return true }
                if r < 3 && grid[r][c] == grid[r + 1][c] { return true }
            }
        }
        return false
    }

    /// Pays the coins for this game once.
    private func finish() {
        guard !paid, score > 0 else { return }
        paid = true
        if coins > 0 { Economy.shared.earn(coins, .games, "Döner 2048 (\(score) points)") }
        Economy.shared.played("Döner 2048", won: (tiles.map(\.value).max() ?? 0) >= 1024)
        best = max(best, score)
    }
}

// MARK: - Döner jumper

@MainActor
final class JumperModel: NSObject, ObservableObject {
    enum State { case ready, playing, over }
    enum Kind { case normal, moving, breakable, spring }
    struct Platform: Identifiable {
        let id = UUID()
        var x: CGFloat
        var y: CGFloat          // world y (up is negative)
        let kind: Kind
        var broken = false
        var vx: CGFloat = 0
        var coin = false
    }

    @Published var state: State = .ready
    @Published var platforms: [Platform] = []
    @Published var p = CGPoint.zero        // world position
    @Published var camera: CGFloat = 0     // world y at the top of the screen
    @Published var height = 0
    @Published var coinsGot = 0

    var size: CGSize = .zero
    var manual: CGFloat?                   // -1 … 1 from touches
    private var v = CGVector.zero
    private var topY: CGFloat = 0          // highest platform made
    private let motion = CMMotionManager()
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0

    let platW: CGFloat = 68
    var coins: Int { (height / 10 + coinsGot * 20) * GamePay.boost }
    var motionAvailable: Bool { motion.isDeviceMotionAvailable }

    func reset() {
        stop()
        platforms = []
        let floorY = size.height - 40
        platforms.append(Platform(x: size.width / 2, y: floorY, kind: .normal))
        topY = floorY
        while topY > -size.height { addPlatform() }
        p = CGPoint(x: size.width / 2, y: floorY - 30)
        v = CGVector(dx: 0, dy: -820)
        camera = 0
        height = 0
        coinsGot = 0
        state = .ready
    }

    func begin() {
        guard state == .ready else { return }
        state = .playing
        if motion.isDeviceMotionAvailable {
            motion.deviceMotionUpdateInterval = 1.0 / 60
            motion.startDeviceMotionUpdates()
        }
        last = 0
        let l = CADisplayLink(target: self, selector: #selector(step(_:)))
        l.add(to: .main, forMode: .common)
        link = l
    }

    func stop() {
        link?.invalidate()
        link = nil
        motion.stopDeviceMotionUpdates()
    }

    private func addPlatform() {
        let climbed = max(0, -topY) / 1000
        let gap = CGFloat.random(in: 55...(min(150, 85 + climbed * 6)))
        topY -= gap
        let roll = Double.random(in: 0..<1)
        let kind: Kind = roll < 0.1 ? .spring : roll < min(0.35, 0.1 + Double(climbed) * 0.02) ? .moving : .normal
        var plat = Platform(x: CGFloat.random(in: platW / 2...(max(platW / 2 + 1, size.width - platW / 2))), y: topY, kind: kind)
        if kind == .moving { plat.vx = CGFloat.random(in: 60...120) * (Bool.random() ? 1 : -1) }
        plat.coin = kind == .normal && Double.random(in: 0..<1) < 0.12
        platforms.append(plat)
        // extra breakable decoy now and then (never needed to climb)
        if Double.random(in: 0..<1) < 0.3 {
            platforms.append(Platform(x: CGFloat.random(in: platW / 2...(max(platW / 2 + 1, size.width - platW / 2))),
                                      y: topY + gap / 2, kind: .breakable))
        }
    }

    @objc private func step(_ link: CADisplayLink) {
        if last == 0 { last = link.timestamp; return }
        let dt = CGFloat(min(link.timestamp - last, 1.0 / 30))
        last = link.timestamp
        guard state == .playing else { return }

        var steer: CGFloat = 0
        if let m = manual { steer = m } else if let g = motion.deviceMotion?.gravity { steer = CGFloat(g.x) * 2.2 }
        v.dx = max(-420, min(420, steer * 420))
        v.dy += 1500 * dt
        let oldBottom = p.y + 18
        p.x += v.dx * dt
        p.y += v.dy * dt
        if p.x < -20 { p.x = size.width + 20 } else if p.x > size.width + 20 { p.x = -20 }

        // moving platforms
        for i in platforms.indices where platforms[i].kind == .moving {
            platforms[i].x += platforms[i].vx * dt
            if platforms[i].x < platW / 2 || platforms[i].x > size.width - platW / 2 { platforms[i].vx *= -1 }
        }

        // landing (only while falling)
        if v.dy > 0 {
            let bottom = p.y + 18
            for i in platforms.indices where !platforms[i].broken {
                let pl = platforms[i]
                if oldBottom <= pl.y && bottom >= pl.y && abs(p.x - pl.x) < platW / 2 + 10 {
                    if pl.kind == .breakable {
                        platforms[i].broken = true
                        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                        continue
                    }
                    p.y = pl.y - 18
                    v.dy = pl.kind == .spring ? -1380 : -820
                    UIImpactFeedbackGenerator(style: pl.kind == .spring ? .heavy : .light).impactOccurred()
                    break
                }
            }
        }

        // coins
        for i in platforms.indices where platforms[i].coin {
            if hypot(platforms[i].x - p.x, platforms[i].y - 30 - p.y) < 28 {
                platforms[i].coin = false
                coinsGot += 1
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        }

        // camera follows upward only
        let wantTop = p.y - size.height * 0.42
        if wantTop < camera { camera = wantTop }
        height = max(height, Int(max(0, -camera) / 10))

        while topY > camera - 200 { addPlatform() }
        platforms.removeAll { $0.y > camera + size.height + 60 }

        if p.y > camera + size.height + 40 {
            state = .over
            stop()
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }
}

struct DonerJumperGame: View {
    let onBack: () -> Void
    @StateObject private var model = JumperModel()
    @AppStorage("jumper.best") private var best = 0

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            GeometryReader { geo in
                Canvas { ctx, size in
                    let cam = model.camera
                    let coin = ctx.resolveSymbol(id: "coin")
                    for pl in model.platforms {
                        let y = pl.y - cam
                        guard y > -30 && y < size.height + 30 else { continue }
                        let r = CGRect(x: pl.x - model.platW / 2, y: y, width: model.platW, height: 13)
                        switch pl.kind {
                        case .normal:
                            ctx.fill(Path(roundedRect: r, cornerRadius: 6), with: .color(Color(red: 0.36, green: 0.78, blue: 0.32)))
                        case .moving:
                            ctx.fill(Path(roundedRect: r, cornerRadius: 6), with: .color(Color(red: 0.3, green: 0.6, blue: 0.95)))
                        case .spring:
                            ctx.fill(Path(roundedRect: r, cornerRadius: 6), with: .color(Color(red: 0.36, green: 0.78, blue: 0.32)))
                            var coil = Path()
                            coil.move(to: CGPoint(x: pl.x - 8, y: y))
                            for k in 0..<4 {
                                coil.addLine(to: CGPoint(x: pl.x + (k % 2 == 0 ? 8 : -8), y: y - 4 - CGFloat(k) * 4))
                            }
                            ctx.stroke(coil, with: .color(.yellow), lineWidth: 3)
                        case .breakable:
                            if !pl.broken {
                                ctx.fill(Path(roundedRect: r, cornerRadius: 6), with: .color(Color(red: 0.55, green: 0.36, blue: 0.2)))
                                var crack = Path()
                                crack.move(to: CGPoint(x: pl.x - 6, y: y))
                                crack.addLine(to: CGPoint(x: pl.x + 2, y: y + 6))
                                crack.addLine(to: CGPoint(x: pl.x - 3, y: y + 13))
                                ctx.stroke(crack, with: .color(.black.opacity(0.6)), lineWidth: 2)
                            } else {
                                ctx.fill(Path(roundedRect: r.offsetBy(dx: -10, dy: 20).insetBy(dx: 18, dy: 0), cornerRadius: 5),
                                         with: .color(Color(red: 0.55, green: 0.36, blue: 0.2).opacity(0.5)))
                            }
                        }
                        if pl.coin, let coin {
                            ctx.draw(coin, at: CGPoint(x: pl.x, y: y - 30))
                        }
                    }
                    ctx.draw(Text("🥙").font(.system(size: 40)), at: CGPoint(x: model.p.x, y: model.p.y - cam))
                } symbols: {
                    CoinIcon(size: 26).tag("coin")
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            if model.state == .ready { model.begin() }
                            if model.state == .playing, !model.motionAvailable {
                                model.manual = v.location.x < geo.size.width / 2 ? -1 : 1
                            }
                        }
                        .onEnded { _ in
                            model.manual = nil
                            if model.state == .over { model.reset() }
                        }
                )
                .onAppear {
                    model.size = geo.size
                    model.reset()
                }
            }
            .ignoresSafeArea(edges: .bottom)

            VStack(spacing: 6) {
                HStack(spacing: 16) {
                    Text("\(model.height) m")
                    HStack(spacing: 4) { CoinIcon(size: 20); Text("\(model.coinsGot)") }
                }
                .font(.system(size: 20, weight: .heavy, design: .rounded).monospacedDigit())
                .padding(.top, 60)
                if model.state == .ready {
                    Text("tilt the phone to steer the döner.\nsprings launch you, brown tiles break.\ntap to start")
                        .font(.system(size: 17, weight: .light, design: .serif)).italic()
                        .multilineTextAlignment(.center)
                        .padding(.top, 160)
                }
                if model.state == .over {
                    EndCard(title: "fell.", coins: model.coins, detail: "\(model.height) m · best \(best) m")
                        .padding(.top, 140)
                }
            }
            .frame(maxWidth: .infinity)
            .allowsHitTesting(false)
            .animation(.spring(response: 0.4, dampingFraction: 0.6), value: model.state)

            BackArrow { model.stop(); onBack() }
                .padding(.leading, 16)
                .padding(.top, 8)
        }
        .onDisappear { model.stop() }
        .onChange(of: model.state) { _, state in
            guard state == .over else { return }
            if model.coins > 0 { Economy.shared.earn(model.coins, .games, "Döner jumper (\(model.height) m)") }
            Economy.shared.played("Döner jumper", won: model.height >= 500)
            best = max(best, model.height)
        }
    }
}
