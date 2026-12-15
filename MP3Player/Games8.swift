import SwiftUI
import UIKit
import CoreMotion
import QuartzCore

// v7.3 skill games: Döner rush, meat slicer, endless roller, cover memory, lock picker, basketball.
// They all pay coins with earn(…, .games, …) when a round ends.

// MARK: - Döner rush

struct DonerRushGame: View {
    let onBack: () -> Void

    private struct Ingredient: Hashable {
        let emoji: String
        let name: String
    }

    private static let pita = Ingredient(emoji: "🫓", name: "pita")
    private static let pantry: [Ingredient] = [
        .init(emoji: "🥩", name: "meat"), .init(emoji: "🥗", name: "salad"), .init(emoji: "🍅", name: "tomato"),
        .init(emoji: "🧅", name: "onion"), .init(emoji: "🧀", name: "feta"), .init(emoji: "🌶️", name: "chili"),
        .init(emoji: "🥛", name: "sauce")
    ]
    private static let faces = ["🧑", "👩", "👴", "👵", "🧔", "👮", "👷", "🧕", "👨‍🎤", "🧑‍🚀"]
    private let roundLength = 60.0

    @State private var running = false
    @State private var over = false
    @State private var endAt = Date()
    @State private var order: [Ingredient] = []
    @State private var built = 0
    @State private var customer = "🧑"
    @State private var isZoran = false
    @State private var orderStart = Date()
    @State private var earned = 0
    @State private var served = 0
    @State private var wrong = false
    @State private var popup: String?
    @State private var timer: Task<Void, Never>?
    @AppStorage("rush.best") private var best = 0

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 14) {
                HStack {
                    BackArrow { endRound(); onBack() }
                    Spacer()
                    if running {
                        TimelineView(.periodic(from: .now, by: 0.2)) { tl in
                            let left = max(0, endAt.timeIntervalSince(tl.date))
                            Text("⏱ \(Int(left.rounded(.up)))")
                                .font(.system(size: 18, weight: .heavy, design: .rounded).monospacedDigit())
                                .foregroundStyle(left < 10 ? Color.red : Color.primary)
                        }
                    }
                    CoinAmount(amount: earned, size: 16)
                        .padding(.horizontal, 12)
                        .frame(height: 40)
                        .themedSurface(cornerRadius: 20)
                }

                if running {
                    VStack(spacing: 12) {
                        HStack(spacing: 12) {
                            Text(customer).font(.system(size: 54))
                            VStack(alignment: .leading, spacing: 6) {
                                Text(isZoran ? "Zoran (pays double, rudely)" : "order #\(served + 1)")
                                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                HStack(spacing: 4) {
                                    ForEach(Array(order.enumerated()), id: \.offset) { i, ing in
                                        Text(ing.emoji)
                                            .font(.system(size: 28))
                                            .opacity(i < built ? 0.25 : 1)
                                            .overlay {
                                                if i == built {
                                                    RoundedRectangle(cornerRadius: 6).strokeBorder(Color.yellow, lineWidth: 2).padding(-3)
                                                }
                                            }
                                    }
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(14)
                        .themedSurface(cornerRadius: 22)
                        .offset(x: wrong ? -10 : 0)

                        // the döner being built
                        HStack(spacing: -6) {
                            ForEach(Array(order.prefix(built).enumerated()), id: \.offset) { _, ing in
                                Text(ing.emoji).font(.system(size: 34))
                                    .transition(.scale.combined(with: .opacity))
                            }
                        }
                        .frame(height: 50)
                        .overlay(alignment: .trailing) {
                            if let popup {
                                Text(popup).font(.system(size: 22, weight: .heavy, design: .rounded)).foregroundStyle(.yellow)
                                    .transition(.move(edge: .bottom).combined(with: .opacity))
                            }
                        }
                    }
                } else {
                    Spacer(minLength: 0)
                    VStack(spacing: 10) {
                        Text("🧑‍🍳").font(.system(size: 80))
                        Text(over ? "shift over." : "döner rush")
                            .font(.system(size: 34, weight: .bold, design: .serif))
                        if over {
                            Text("\(served) orders served").font(.headline)
                            CoinAmount(amount: earned, size: 20, signed: true)
                        } else {
                            Text("build each order in the right order.\n60 seconds. fast orders get tips.")
                                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        }
                        Text("best \(best) orders").font(.caption).foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 0)

                if running {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                        ForEach([Self.pita] + Self.pantry, id: \.self) { ing in
                            Button { tap(ing) } label: {
                                VStack(spacing: 2) {
                                    Text(ing.emoji).font(.system(size: 34))
                                    Text(ing.name).font(.system(size: 11, weight: .semibold, design: .rounded))
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 76)
                                .themedSurface(cornerRadius: 18)
                            }
                            .buttonStyle(PlopButtonStyle())
                        }
                    }
                } else {
                    GameButton(title: over ? "Another shift" : "Start shift", icon: "play.fill") { start() }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .onDisappear { endRound() }
    }

    private func start() {
        earned = 0
        served = 0
        over = false
        endAt = Date().addingTimeInterval(roundLength)
        newOrder()
        withAnimation(.easeInOut(duration: 0.25)) { running = true }
        timer?.cancel()
        timer = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 100_000_000)
                if Date() >= endAt { endRound(); break }
            }
        }
    }

    private func newOrder() {
        let extra = min(Self.pantry.count, 2 + served / 3)
        var pantry = Self.pantry
        pantry.shuffle(using: &secureRandom)
        order = [Self.pita] + pantry.prefix(extra)
        isZoran = Int.random(in: 0..<8, using: &secureRandom) == 0
        customer = isZoran ? "😈" : (Self.faces.randomElement(using: &secureRandom) ?? "🧑")
        built = 0
        orderStart = Date()
    }

    private func tap(_ ing: Ingredient) {
        guard running, built < order.count else { return }
        if order[built] == ing {
            hapticTap()
            withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) { built += 1 }
            if built == order.count { serve() }
        } else {
            // wrong ingredient: the döner falls apart, start this order again
            hapticNote(.error)
            withAnimation(.spring(response: 0.15, dampingFraction: 0.2)) { wrong = true; built = 0 }
            Task {
                await delay(0.2)
                withAnimation(.spring(response: 0.2, dampingFraction: 0.5)) { wrong = false }
            }
        }
    }

    private func serve() {
        let seconds = Date().timeIntervalSince(orderStart)
        let tip = seconds < 1.1 * Double(order.count) ? 5 : 0
        let total = (3 + order.count * 2 + tip) * (isZoran ? 2 : 1) * GamePay.boost
        earned += total
        served += 1
        Economy.shared.count("rushOrders")
        hapticNote(.success)
        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { popup = tip > 0 ? "+\(total) tip!" : "+\(total)" }
        Task {
            await delay(0.7)
            withAnimation { popup = nil }
        }
        newOrder()
    }

    private func endRound() {
        guard running else { return }
        timer?.cancel()
        withAnimation(.easeInOut(duration: 0.25)) {
            running = false
            over = true
        }
        if earned > 0 { Economy.shared.earn(earned, .games, "Döner rush (\(served) orders)") }
        Economy.shared.played("Döner rush", won: served >= 10)
        if served > best { best = served }
    }
}

// MARK: - Meat slicer

struct MeatSlicerGame: View {
    let onBack: () -> Void
    private let total = 10

    @State private var running = false
    @State private var phaseStart = Date()
    @State private var pausedUntil = Date.distantPast
    @State private var slices: [Double] = []
    @State private var earned = 0
    @State private var last: String?
    @AppStorage("slicer.best") private var best = 0

    private var speed: Double { 2.2 + 0.35 * Double(slices.count) }

    private func position(at date: Date) -> Double {
        sin(date.timeIntervalSince(phaseStart) * speed - .pi / 2)
    }

    private static func coins(for d: Double) -> Int {
        (d < 0.06 ? 12 : max(1, Int(((1 - d) * 9).rounded()))) * GamePay.boost
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 14) {
                HStack {
                    BackArrow { finish(); onBack() }
                    Spacer()
                    CoinAmount(amount: earned, size: 16)
                        .padding(.horizontal, 12)
                        .frame(height: 40)
                        .themedSurface(cornerRadius: 20)
                }
                VStack(spacing: 2) {
                    Text("meat slicer").font(.system(size: 32, weight: .black, design: .rounded))
                    Text("slice \(min(slices.count + 1, total)) of \(total) · stop the knife in the middle")
                        .font(.caption).foregroundStyle(.secondary)
                }

                TimelineView(.animation(paused: !running)) { tl in
                    Canvas { ctx, size in
                        // spit on the left, plate on the right
                        DonerSpit.draw(in: &ctx, rect: CGRect(x: 20, y: 10, width: 110, height: size.height - 20), plateAtBottom: false)
                        let plate = CGRect(x: size.width - 150, y: size.height - 22, width: 130, height: 12)
                        ctx.fill(Path(roundedRect: plate, cornerRadius: 6), with: .color(.white.opacity(0.85)))
                        var y = plate.minY
                        for d in slices {
                            let h = 2 + CGFloat(d) * 14
                            y -= h + 1
                            let r = CGRect(x: plate.minX + 8, y: y, width: plate.width - 16, height: h)
                            ctx.fill(Path(roundedRect: r, cornerRadius: h / 2),
                                     with: .color(Color(red: 0.62 + 0.15 * d, green: 0.36, blue: 0.14)))
                        }
                        let knifeY = size.height * 0.45
                        let showKnife = running && tl.date >= pausedUntil
                        ctx.draw(Text("🔪").font(.system(size: 44)), at: CGPoint(x: 150, y: showKnife ? knifeY : knifeY + 30))
                    }
                }
                .frame(height: 260)
                .themedSurface(cornerRadius: 24)

                gauge.frame(height: 40)

                Group {
                    if let last {
                        Text(last).font(.system(size: 22, weight: .bold, design: .serif)).italic()
                    } else {
                        Color.clear
                    }
                }
                .frame(height: 34)

                Spacer(minLength: 0)
                if running {
                    GameButton(title: "Slice!", icon: "scissors") { slice() }
                } else {
                    VStack(spacing: 8) {
                        if !slices.isEmpty {
                            Text("done.").font(.system(size: 28, weight: .bold, design: .serif))
                        }
                        Text("best \(best) coins").font(.caption).foregroundStyle(.secondary)
                        GameButton(title: slices.isEmpty ? "Start slicing" : "Again", icon: "play.fill") { start() }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
            .contentShape(Rectangle())
        }
        .onDisappear { finish() }
    }

    private var gauge: some View {
        TimelineView(.animation(paused: !running)) { tl in
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.red.opacity(0.4))
                    Capsule().fill(Color.yellow.opacity(0.55)).frame(width: w * 0.3).offset(x: w * 0.35)
                    Capsule().fill(Color.green).frame(width: w * 0.06).offset(x: w * 0.47)
                    if running && tl.date >= pausedUntil {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.white)
                            .frame(width: 5, height: 40)
                            .shadow(radius: 3)
                            .offset(x: w * CGFloat((position(at: tl.date) + 1) / 2) - 2.5)
                    }
                }
                .frame(height: 18)
                .frame(maxHeight: .infinity)
            }
        }
    }

    private func start() {
        slices = []
        earned = 0
        last = nil
        phaseStart = Date()
        pausedUntil = .distantPast
        withAnimation { running = true }
    }

    private func slice() {
        guard running, Date() >= pausedUntil else { return }
        let d = abs(position(at: Date()))
        let c = Self.coins(for: d)
        hapticTap(d < 0.06 ? .heavy : .medium)
        if d < 0.06 { hapticNote(.success) }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
            slices.append(d)
            earned += c
            last = d < 0.06 ? "paper thin!!! +\(c)" : String(format: "%.1f mm · +%d", 1 + d * 9, c)
        }
        pausedUntil = Date().addingTimeInterval(0.45)
        phaseStart = pausedUntil
        if slices.count >= total { finish() }
    }

    private func finish() {
        guard running else { return }
        withAnimation { running = false }
        if earned > 0 { Economy.shared.earn(earned, .games, "Meat slicer (\(slices.count) slices)") }
        Economy.shared.played("Meat slicer", won: earned >= 80 * GamePay.boost)
        if earned > best { best = earned }
    }
}

// MARK: - Endless roller

@MainActor
final class RollerModel: NSObject, ObservableObject {
    enum Kind { case onion, coin, doner }
    enum State { case ready, playing, over }

    struct Thing: Identifiable {
        let id = UUID()
        let lane: Int
        var y: CGFloat
        let kind: Kind
        var taken = false
    }

    @Published var state: State = .ready
    @Published var things: [Thing] = []
    @Published var lane = 1
    @Published var playerX: CGFloat = 0
    @Published var distance: CGFloat = 0
    @Published var collected = 0

    var size: CGSize = .zero
    private var speed: CGFloat = 260
    private var nextSpawn: CGFloat = 200
    private var link: CADisplayLink?
    private var lastTime: CFTimeInterval = 0

    var playerY: CGFloat { size.height * 0.8 }
    func laneX(_ l: Int) -> CGFloat { size.width * CGFloat(l * 2 + 1) / 6 }

    /// 25,000 per coin picked up (a döner counts as 5 coins), plus a little for distance.
    var coinsEarned: Int { collected * GamePay.big + Int(distance / 300) * GamePay.boost }

    func reset() {
        things = []
        lane = 1
        playerX = laneX(1)
        distance = 0
        collected = 0
        speed = 260
        nextSpawn = 200
        state = .ready
    }

    func move(_ d: Int) {
        if state == .ready { begin() }
        guard state == .playing else { return }
        let n = max(0, min(2, lane + d))
        if n != lane {
            lane = n
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    private func begin() {
        state = .playing
        link?.invalidate()
        lastTime = 0
        let l = CADisplayLink(target: self, selector: #selector(step(_:)))
        l.add(to: .main, forMode: .common)
        link = l
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func step(_ link: CADisplayLink) {
        if lastTime == 0 { lastTime = link.timestamp; return }
        let dt = CGFloat(min(link.timestamp - lastTime, 1.0 / 30))
        lastTime = link.timestamp
        guard state == .playing else { return }

        speed = min(720, speed + 9 * dt)
        let dy = speed * dt
        distance += dy
        things.removeAll { $0.taken || $0.y > size.height + 60 }
        for i in things.indices { things[i].y += dy }
        playerX += (laneX(lane) - playerX) * min(1, dt * 14)

        if distance >= nextSpawn {
            spawnRow()
            nextSpawn = distance + CGFloat.random(in: 150...230)
        }

        for i in things.indices where !things[i].taken && things[i].lane == lane && abs(things[i].y - playerY) < 34 {
            switch things[i].kind {
            case .onion:
                gameOver()
                return
            case .coin:
                collected += 1
                things[i].taken = true
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            case .doner:
                collected += 5
                things[i].taken = true
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        }
    }

    private func spawnRow() {
        var lanes = [0, 1, 2]
        lanes.shuffle()
        let blocked = Int.random(in: 1...2)
        for l in lanes.prefix(blocked) { things.append(Thing(lane: l, y: -40, kind: .onion)) }
        for l in lanes.dropFirst(blocked) {
            let r = Int.random(in: 0..<100)
            if r < 5 {
                things.append(Thing(lane: l, y: -40, kind: .doner))
            } else if r < 65 {
                things.append(Thing(lane: l, y: -40, kind: .coin))
            }
        }
    }

    private func gameOver() {
        state = .over
        stop()
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
    }
}

struct EndlessRollerGame: View {
    let onBack: () -> Void
    @StateObject private var model = RollerModel()
    @AppStorage("roller.best") private var best = 0

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            GeometryReader { geo in
                Canvas { ctx, size in
                    let coin = ctx.resolveSymbol(id: "coin")
                    // road
                    ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(white: 0.12).opacity(0.85)))
                    let dash: CGFloat = 40
                    let shift = model.distance.truncatingRemainder(dividingBy: dash * 2)
                    for line in 1...2 {
                        let x = size.width * CGFloat(line) / 3
                        var y = -dash * 2 + shift
                        while y < size.height {
                            ctx.fill(Path(CGRect(x: x - 2, y: y, width: 4, height: dash)), with: .color(.white.opacity(0.35)))
                            y += dash * 2
                        }
                    }
                    for t in model.things where !t.taken {
                        let at = CGPoint(x: model.laneX(t.lane), y: t.y)
                        switch t.kind {
                        case .onion: ctx.draw(Text("🧅").font(.system(size: 40)), at: at)
                        case .coin: if let coin { ctx.draw(coin, at: at) }
                        case .doner: ctx.draw(Text("🥙").font(.system(size: 40)), at: at)
                        }
                    }
                    var p = ctx
                    p.translateBy(x: model.playerX, y: model.playerY)
                    p.rotate(by: .degrees(Double(model.playerX - model.laneX(model.lane)) * -0.25))
                    p.draw(Text("♿").font(.system(size: 48)), at: .zero)
                } symbols: {
                    CoinIcon(size: 32).tag("coin")
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0).onEnded { v in
                        if model.state == .over { model.reset(); return }
                        if abs(v.translation.width) > 20 {
                            model.move(v.translation.width > 0 ? 1 : -1)
                        } else {
                            model.move(v.location.x > geo.size.width / 2 ? 1 : -1)
                        }
                    }
                )
                .onAppear {
                    model.size = geo.size
                    model.reset()
                }
            }
            .ignoresSafeArea(edges: .bottom)

            VStack(spacing: 8) {
                HStack(spacing: 14) {
                    HStack(spacing: 5) {
                        CoinIcon(size: 24)
                        Text("\(model.collected)")
                    }
                    Text("\(Int(model.distance / 10)) m")
                }
                .font(.system(size: 22, weight: .heavy, design: .rounded).monospacedDigit())
                .padding(.top, 64)
                if model.state == .ready {
                    Text("swipe or tap left / right to dodge the onions")
                        .font(.system(size: 18, weight: .light, design: .serif)).italic()
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 30)
                }
                if model.state == .over {
                    VStack(spacing: 6) {
                        Text("onioned.").font(.system(size: 38, weight: .bold, design: .serif))
                        CoinAmount(amount: model.coinsEarned, size: 20, signed: true)
                        Text("best \(best) m").font(.headline).foregroundStyle(.secondary)
                        Text("tap to roll again").font(.system(size: 17, weight: .light, design: .serif)).italic()
                    }
                    .padding(24)
                    .themedSurface(cornerRadius: 24)
                    .transition(.scale.combined(with: .opacity))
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
            let coins = model.coinsEarned
            if coins > 0 { Economy.shared.earn(coins, .games, "Endless roller (\(Int(model.distance / 10)) m)") }
            Economy.shared.played("Endless roller", won: model.distance >= 10_000)
            best = max(best, Int(model.distance / 10))
        }
    }
}

// MARK: - Cover memory

struct CoverMemoryGame: View {
    let onBack: () -> Void
    @EnvironmentObject private var player: Player

    private struct Card: Identifiable {
        let id = UUID()
        let pair: Int
        let image: UIImage?
        let emoji: String
    }

    @State private var cards: [Card] = []
    @State private var faceUp: Set<UUID> = []
    @State private var matched: Set<UUID> = []
    @State private var first: UUID?
    @State private var moves = 0
    @State private var busy = false
    @State private var done = false
    @State private var reward = 0
    @AppStorage("memory.best") private var best = 0

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 14) {
                HStack { BackArrow(action: onBack); Spacer() }
                VStack(spacing: 2) {
                    Text("cover memory").font(.system(size: 32, weight: .black, design: .rounded))
                    Text("moves \(moves)\(best > 0 ? " · best \(best)" : "") · fewer moves, more coins")
                        .font(.caption).foregroundStyle(.secondary)
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                    ForEach(cards) { card in cardView(card) }
                }
                .frame(maxWidth: 460)

                Group {
                    if done {
                        VStack(spacing: 4) {
                            Text(moves <= 8 ? "perfect!!!" : "cleared!").font(.system(size: 26, weight: .bold, design: .serif)).foregroundStyle(.green)
                            CoinAmount(amount: reward, size: 16, signed: true)
                        }
                        .transition(.scale.combined(with: .opacity))
                    } else {
                        Color.clear
                    }
                }
                .frame(height: 60)

                Spacer(minLength: 0)
                GameButton(title: done ? "Again" : "New game", icon: "arrow.clockwise") { newGame() }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .onAppear { if cards.isEmpty { newGame() } }
    }

    private func cardView(_ card: Card) -> some View {
        let up = faceUp.contains(card.id) || matched.contains(card.id)
        return ZStack {
            if up {
                Color.clear
                    .overlay {
                        if let img = card.image {
                            Image(uiImage: img).resizable().scaledToFill()
                        } else {
                            Text(card.emoji).font(.system(size: 34))
                        }
                    }
                    .background(Color.white.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .opacity(matched.contains(card.id) ? 0.55 : 1)
            } else {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LinearGradient(colors: [Color(red: 0.35, green: 0.2, blue: 0.6), Color(red: 0.15, green: 0.08, blue: 0.3)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(Text("♿").font(.system(size: 22)).opacity(0.5))
                    .scaleEffect(x: -1, y: 1)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .rotation3DEffect(.degrees(up ? 0 : 180), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
        .animation(.spring(response: 0.4, dampingFraction: 0.75), value: up)
        .onTapGesture { tap(card) }
    }

    private func newGame() {
        let fallback = ["🥙", "🧅", "♿", "🦊", "🌶️", "🍅", "🎧", "💿"]
        var covers = player.playlists.compactMap(\.cover)
        covers.shuffle(using: &secureRandom)
        var deck: [Card] = []
        for i in 0..<8 {
            let img = i < covers.count ? covers[i] : nil
            let emoji = fallback[i]
            deck.append(Card(pair: i, image: img, emoji: emoji))
            deck.append(Card(pair: i, image: img, emoji: emoji))
        }
        deck.shuffle(using: &secureRandom)
        withAnimation(.easeInOut(duration: 0.25)) {
            cards = deck
            faceUp = []
            matched = []
            first = nil
            moves = 0
            busy = false
            done = false
        }
    }

    private func tap(_ card: Card) {
        guard !busy, !done, !matched.contains(card.id), !faceUp.contains(card.id) else { return }
        hapticTap()
        faceUp.insert(card.id)
        guard let firstID = first, let other = cards.first(where: { $0.id == firstID }) else {
            first = card.id
            return
        }
        moves += 1
        first = nil
        if other.pair == card.pair {
            matched.insert(card.id)
            matched.insert(other.id)
            hapticNote(.success)
            if matched.count == cards.count { finish() }
        } else {
            busy = true
            Task {
                await delay(0.8)
                faceUp.remove(card.id)
                faceUp.remove(other.id)
                busy = false
            }
        }
    }

    private func finish() {
        reward = max(10, 120 - (moves - 8) * 6) * GamePay.boost
        Economy.shared.earn(reward, .games, "Cover memory (\(moves) moves)")
        Economy.shared.played("Cover memory", won: moves <= 14)
        if moves <= 8 { Economy.shared.count("memoryPerfect") }
        best = best == 0 ? moves : min(best, moves)
        withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { done = true }
    }
}

// MARK: - Lock picker

@MainActor
final class LockModel: NSObject, ObservableObject {
    enum State { case ready, playing, won, lost }

    @Published var angle: Double = 0        // -90 … 90
    @Published var pins = 0
    @Published var hold: Double = 0         // progress on the current pin
    @Published var timeLeft: Double = 30
    @Published var state: State = .ready

    /// Set while the dial is dragged by finger (overrides tilting).
    var manual: Double?
    let pinCount = 3
    private var sweet: Double = 0
    private let motion = CMMotionManager()
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var nextBuzz: CFTimeInterval = 0

    var motionAvailable: Bool { motion.isDeviceMotionAvailable }
    var closeness: Double { max(0, 1 - abs(angle - sweet) / 30) }
    var reward: Int { (pins * 40 + (state == .won ? 50 + Int(timeLeft) * 3 : 0)) * GamePay.boost }

    func start() {
        pins = 0
        hold = 0
        timeLeft = 30
        newSweet()
        state = .playing
        if motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive {
            motion.deviceMotionUpdateInterval = 1.0 / 60
            motion.startDeviceMotionUpdates()
        }
        link?.invalidate()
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

    private func newSweet() {
        var s = Double.random(in: -70...70)
        while abs(s - angle) < 25 { s = Double.random(in: -70...70) }
        sweet = s
    }

    @objc private func step(_ link: CADisplayLink) {
        if last == 0 { last = link.timestamp; return }
        let dt = min(link.timestamp - last, 1.0 / 30)
        last = link.timestamp
        guard state == .playing else { return }

        if let m = manual {
            angle = m
        } else if let g = motion.deviceMotion?.gravity {
            let target = max(-90, min(90, g.x * 110))
            angle += (target - angle) * min(1, dt * 10)
        }

        timeLeft -= dt
        if timeLeft <= 0 {
            timeLeft = 0
            finish(won: false)
            return
        }

        if abs(angle - sweet) < 6 {
            hold += dt / 0.9
        } else {
            hold = max(0, hold - dt * 1.5)
        }
        if hold >= 1 {
            pins += 1
            hold = 0
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            if pins >= pinCount { finish(won: true); return }
            newSweet()
        }

        let c = closeness
        if c > 0, link.timestamp >= nextBuzz {
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: CGFloat(0.25 + 0.75 * c))
            nextBuzz = link.timestamp + 0.38 - 0.3 * c
        }
    }

    private func finish(won: Bool) {
        state = won ? .won : .lost
        stop()
        if !won { UINotificationFeedbackGenerator().notificationOccurred(.error) }
    }
}

struct LockPickerGame: View {
    let onBack: () -> Void
    @StateObject private var model = LockModel()
    @State private var dragStart: Double?

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 16) {
                HStack {
                    BackArrow { model.stop(); onBack() }
                    Spacer()
                    if model.state == .playing {
                        Text("⏱ \(Int(model.timeLeft.rounded(.up)))")
                            .font(.system(size: 18, weight: .heavy, design: .rounded).monospacedDigit())
                            .foregroundStyle(model.timeLeft < 8 ? Color.red : Color.primary)
                    }
                }
                VStack(spacing: 2) {
                    Text("lock picker").font(.system(size: 32, weight: .black, design: .rounded))
                    Text(model.motionAvailable ? "tilt the phone slowly. feel the clicks get stronger, then hold still."
                                               : "drag the dial slowly. feel the clicks get stronger, then hold still.")
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }

                HStack(spacing: 14) {
                    ForEach(0..<model.pinCount, id: \.self) { i in
                        Text(i < model.pins ? "🔓" : "🔒").font(.system(size: 30))
                    }
                }

                Spacer(minLength: 0)
                dial
                    .frame(width: 260, height: 260)
                    .gesture(
                        DragGesture()
                            .onChanged { v in
                                if dragStart == nil { dragStart = model.angle }
                                model.manual = max(-90, min(90, (dragStart ?? 0) + Double(v.translation.width) * 0.4))
                            }
                            .onEnded { _ in
                                dragStart = nil
                                if model.motionAvailable { model.manual = nil }
                            }
                    )
                Spacer(minLength: 0)

                Group {
                    switch model.state {
                    case .won:
                        RoundResult(won: true, amount: model.reward, text: "safe cracked!!!")
                    case .lost:
                        RoundResult(won: model.pins > 0, amount: model.reward, text: model.pins > 0 ? "time's up. \(model.pins) pins." : "time's up.")
                    default:
                        Color.clear
                    }
                }
                .frame(height: 60)

                if model.state != .playing {
                    GameButton(title: model.state == .ready ? "Crack a safe" : "Next safe", icon: "lock.open.fill") { model.start() }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .onDisappear { model.stop() }
        .onChange(of: model.state) { _, state in
            guard state == .won || state == .lost else { return }
            let coins = model.reward
            if coins > 0 { Economy.shared.earn(coins, .games, "Lock picker (\(model.pins) pins)") }
            if state == .won { Economy.shared.count("safesCracked") }
            Economy.shared.played("Lock picker", won: state == .won)
        }
    }

    private var dial: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color(white: 0.35), Color(white: 0.12)], center: .center, startRadius: 10, endRadius: 140))
                .overlay(Circle().strokeBorder(Color(white: 0.6), lineWidth: 6))
                .shadow(color: .yellow.opacity(model.state == .playing ? model.closeness * 0.35 : 0), radius: 24)
            Canvas { ctx, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                let r = size.width / 2 - 14
                for i in 0..<60 {
                    let a = Double(i) / 60 * 2 * .pi
                    let long = i % 5 == 0
                    var p = Path()
                    p.move(to: CGPoint(x: c.x + CGFloat(cos(a)) * r, y: c.y + CGFloat(sin(a)) * r))
                    p.addLine(to: CGPoint(x: c.x + CGFloat(cos(a)) * (r - (long ? 16 : 8)), y: c.y + CGFloat(sin(a)) * (r - (long ? 16 : 8))))
                    ctx.stroke(p, with: .color(.white.opacity(long ? 0.8 : 0.4)), lineWidth: long ? 2.5 : 1.2)
                }
            }
            .rotationEffect(.degrees(model.angle * 2))
            Circle()
                .trim(from: 0, to: model.hold)
                .stroke(Color.green, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 120, height: 120)
            Text("🔐").font(.system(size: 54))
            Image(systemName: "arrowtriangle.down.fill")
                .font(.system(size: 24))
                .foregroundStyle(.white)
                .offset(y: -142)
        }
    }
}

// MARK: - Basketball

@MainActor
final class HoopsModel: NSObject, ObservableObject {
    enum State { case ready, playing, over }

    @Published var state: State = .ready
    @Published var ball: CGPoint = .zero
    @Published var inFlight = false
    @Published var hoopX: CGFloat = 0
    @Published var score = 0
    @Published var streak = 0
    @Published var bestStreak = 0
    @Published var earned = 0
    @Published var timeLeft: Double = 45
    @Published var flash: String?

    var size: CGSize = .zero
    let ballR: CGFloat = 22
    let rimHalf: CGFloat = 40
    private var v = CGVector.zero
    private var clock: Double = 0
    private var scoredThisShot = false
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0

    var hoopY: CGFloat { size.height * 0.27 }
    var launch: CGPoint { CGPoint(x: size.width / 2, y: size.height * 0.82) }

    /// True while the ball is dropping through the rim (drawn behind the front of the rim).
    var behindRim: Bool {
        inFlight && v.dy > 0 && abs(ball.x - hoopX) < rimHalf + ballR && ball.y > hoopY - ballR && ball.y < hoopY + 60
    }

    var ballScale: CGFloat {
        let span = max(1, launch.y - hoopY)
        return 0.62 + 0.38 * max(0, min(1, (ball.y - hoopY) / span))
    }

    func reset() {
        stop()
        state = .ready
        ball = launch
        inFlight = false
        hoopX = size.width / 2
        score = 0
        streak = 0
        bestStreak = 0
        earned = 0
        timeLeft = 45
        clock = 0
        flash = nil
    }

    func shoot(_ fling: CGSize) {
        guard state != .over else { return }
        guard !inFlight, fling.height < -60 else { return }
        if state == .ready {
            state = .playing
            last = 0
            let l = CADisplayLink(target: self, selector: #selector(step(_:)))
            l.add(to: .main, forMode: .common)
            link = l
        }
        v = CGVector(dx: max(-900, min(900, fling.width * 1.1)), dy: max(-2400, min(-700, fling.height * 2.0)))
        ball = launch
        inFlight = true
        scoredThisShot = false
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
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
        timeLeft = max(0, timeLeft - dt)
        if timeLeft <= 0 && !inFlight { end(); return }

        if streak >= 3 {
            let amp = size.width * 0.28 * min(1, CGFloat(streak - 2) / 5)
            hoopX = size.width / 2 + CGFloat(sin(clock * 1.4)) * amp
        } else {
            hoopX += (size.width / 2 - hoopX) * min(1, CGFloat(dt) * 3)
        }

        guard inFlight else { return }
        let prev = ball
        v.dy += 2000 * CGFloat(dt)
        ball.x += v.dx * CGFloat(dt)
        ball.y += v.dy * CGFloat(dt)

        if !scoredThisShot && prev.y < hoopY && ball.y >= hoopY && v.dy > 0 {
            let dx = abs(ball.x - hoopX)
            if dx < rimHalf - 8 {
                scored()
            } else if dx < rimHalf + ballR * 0.6 {
                // off the rim
                let side: CGFloat = ball.x < hoopX ? -1 : 1
                v.dy = -v.dy * 0.35
                v.dx = side * (abs(v.dx) * 0.5 + 60)
                UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            }
        }
        if ball.y > size.height + 60 || ball.x < -60 || ball.x > size.width + 60 { endShot() }
    }

    private func scored() {
        scoredThisShot = true
        let points = (5 + 2 * streak) * GamePay.boost
        score += 1
        streak += 1
        bestStreak = max(bestStreak, streak)
        earned += points
        flash = streak >= 3 ? "🔥 +\(points)" : "+\(points)"
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func endShot() {
        inFlight = false
        if !scoredThisShot { streak = 0 }
        ball = launch
        if timeLeft <= 0 { end() }
    }

    private func end() {
        state = .over
        stop()
    }
}

struct BasketballGame: View {
    let onBack: () -> Void
    @StateObject private var model = HoopsModel()
    @AppStorage("hoops.best") private var best = 0

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            GeometryReader { geo in
                Canvas { ctx, size in
                    let hx = model.hoopX, hy = model.hoopY
                    // read everything up front: the helpers below can't touch the model directly
                    let ballPoint = model.ball
                    let ballSize = model.ballR * 2 * model.ballScale
                    let rimHalf = model.rimHalf
                    let behind = model.behindRim
                    // backboard
                    let board = CGRect(x: hx - 64, y: hy - 96, width: 128, height: 84)
                    ctx.fill(Path(roundedRect: board, cornerRadius: 6), with: .color(.white.opacity(0.12)))
                    ctx.stroke(Path(roundedRect: board, cornerRadius: 6), with: .color(.white.opacity(0.7)), lineWidth: 3)
                    ctx.stroke(Path(CGRect(x: hx - 24, y: hy - 52, width: 48, height: 36)), with: .color(.white.opacity(0.6)), lineWidth: 2)

                    func drawBall(_ c: inout GraphicsContext) {
                        c.draw(Text("🏀").font(.system(size: ballSize)), at: ballPoint)
                    }
                    func drawRim(_ c: inout GraphicsContext) {
                        let rim = CGRect(x: hx - rimHalf, y: hy - 7, width: rimHalf * 2, height: 14)
                        var net = Path()
                        for i in 0...6 {
                            let x = rim.minX + rim.width * CGFloat(i) / 6
                            net.move(to: CGPoint(x: x, y: hy))
                            net.addLine(to: CGPoint(x: hx + (x - hx) * 0.55, y: hy + 46))
                        }
                        c.stroke(net, with: .color(.white.opacity(0.55)), lineWidth: 1.5)
                        c.stroke(Path(ellipseIn: rim), with: .color(Color(red: 1, green: 0.45, blue: 0.1)), lineWidth: 4)
                    }
                    if behind {
                        drawBall(&ctx)
                        drawRim(&ctx)
                    } else {
                        drawRim(&ctx)
                        drawBall(&ctx)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 10).onEnded { v in
                        if model.state == .over { return }
                        model.shoot(v.predictedEndTranslation)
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
                    Text("🏀 \(model.score)")
                    Text("⏱ \(Int(model.timeLeft.rounded(.up)))")
                    if model.streak >= 2 { Text("🔥\(model.streak)") }
                }
                .font(.system(size: 22, weight: .heavy, design: .rounded).monospacedDigit())
                .padding(.top, 64)
                if let flash = model.flash, model.state == .playing {
                    Text(flash).font(.system(size: 24, weight: .heavy, design: .rounded)).foregroundStyle(.yellow)
                        .id(flash + "\(model.score)")
                        .transition(.scale.combined(with: .opacity))
                }
                if model.state == .ready {
                    Text("swipe up to shoot · 45 seconds")
                        .font(.system(size: 20, weight: .light, design: .serif)).italic()
                }
                if model.state == .over {
                    VStack(spacing: 8) {
                        Text("buzzer!").font(.system(size: 38, weight: .bold, design: .serif))
                        Text("\(model.score) baskets · best streak \(model.bestStreak)").font(.headline)
                        CoinAmount(amount: model.earned, size: 20, signed: true)
                        Text("best \(best) baskets").font(.caption).foregroundStyle(.secondary)
                        GameButton(title: "Again", icon: "arrow.clockwise") { model.reset() }
                            .frame(width: 200)
                    }
                    .padding(24)
                    .themedSurface(cornerRadius: 24)
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity)
            .animation(.spring(response: 0.35, dampingFraction: 0.6), value: model.state)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: model.score)

            BackArrow { model.stop(); onBack() }
                .padding(.leading, 16)
                .padding(.top, 8)
        }
        .onDisappear { model.stop() }
        .onChange(of: model.state) { _, state in
            guard state == .over else { return }
            if model.earned > 0 { Economy.shared.earn(model.earned, .games, "Basketball (\(model.score) baskets)") }
            Economy.shared.setMax("hoopStreak", Double(model.bestStreak))
            Economy.shared.played("Basketball", won: model.score >= 10)
            best = max(best, model.score)
        }
    }
}
