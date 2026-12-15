import SwiftUI
import UIKit
import CoreMotion
import QuartzCore

// v7.4 games: Sauce aim, Onion juggling, Tilt maze, Spit spinner, Döner drop.
// All of them pay coins with earn(…, .games, …) when a round ends.

/// Round-over card used by the v7.4 games.
private struct OverCard: View {
    let title: String
    let coins: Int
    var detail: String?
    var hint = "tap to play again"

    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(.system(size: 36, weight: .bold, design: .serif))
            if let detail { Text(detail).font(.headline) }
            CoinAmount(amount: coins, size: 20, signed: true)
            Text(hint).font(.system(size: 17, weight: .light, design: .serif)).italic()
        }
        .padding(24)
        .themedSurface(cornerRadius: 24)
        .transition(.scale.combined(with: .opacity))
    }
}

// MARK: - Sauce aim

@MainActor
final class SauceModel: NSObject, ObservableObject {
    enum State { case ready, playing, over }
    struct Drop { let time: Double; let y: CGFloat }

    @Published var state: State = .ready
    @Published var t: Double = 0
    @Published var nozzleY: CGFloat = 0.5
    @Published var trail: [Drop] = []
    @Published var hits = 0
    @Published var samples = 0

    var touching = false
    let duration = 12.0
    let speed: CGFloat = 120          // points per second the döner slides left
    private var seed = Double.random(in: 0...10)
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0

    var accuracy: Double { samples == 0 ? 0 : Double(hits) / Double(samples) }
    var coins: Int { (Int(accuracy * 40) + (accuracy >= 0.9 ? 10 : 0)) * GamePay.boost }

    /// Where the sauce should go (0 top … 1 bottom of the wrap) at a moment of the round.
    func target(_ time: Double) -> CGFloat {
        let wobble = 0.12 * sin(time * 4.3 + seed * 2) * min(1, max(0, time) / 4)
        return CGFloat(0.5 + 0.26 * sin(time * 1.7 + seed) + wobble)
    }

    func reset() {
        stop()
        seed = Double.random(in: 0...10)
        t = 0
        trail = []
        hits = 0
        samples = 0
        nozzleY = target(0)
        state = .ready
    }

    func touch(_ y: CGFloat) {
        nozzleY = min(1, max(0, y))
        touching = true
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
        t += dt
        samples += 1
        if touching {
            trail.append(Drop(time: t, y: nozzleY))
            if abs(nozzleY - target(t)) < 0.06 { hits += 1 }
        }
        if t >= duration {
            state = .over
            stop()
            UINotificationFeedbackGenerator().notificationOccurred(accuracy >= 0.7 ? .success : .warning)
        }
    }
}

struct SauceAimGame: View {
    let onBack: () -> Void
    @StateObject private var model = SauceModel()
    @AppStorage("sauce.best") private var best = 0

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 12) {
                HStack {
                    BackArrow { model.stop(); onBack() }
                    Spacer()
                    Text("\(Int(model.accuracy * 100)) %")
                        .font(.system(size: 20, weight: .heavy, design: .rounded).monospacedDigit())
                }
                VStack(spacing: 2) {
                    Text("sauce aim").font(.system(size: 32, weight: .black, design: .rounded))
                    Text("hold and slide your finger up and down to follow the dotted line")
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }

                GeometryReader { geo in
                    let w = geo.size.width, h = geo.size.height
                    let top = h * 0.12, lane = h * 0.76
                    let nozzleX = w * 0.3
                    Canvas { ctx, _ in
                        let now = model.t
                        let speed = model.speed
                        // nested helpers can't touch the model, so they only use locals
                        func x(_ time: Double) -> CGFloat { nozzleX + CGFloat(time - now) * speed }
                        // the wrap
                        let wrap = CGRect(x: x(0) - 20, y: top - 14, width: CGFloat(model.duration) * model.speed + 40, height: lane + 28)
                        ctx.fill(Path(roundedRect: wrap, cornerRadius: 22), with: .color(Color(red: 0.93, green: 0.78, blue: 0.5)))
                        ctx.fill(Path(roundedRect: wrap.insetBy(dx: 10, dy: 10), cornerRadius: 16),
                                 with: .color(Color(red: 0.6, green: 0.34, blue: 0.14).opacity(0.85)))
                        // target line
                        var dots = Path()
                        var time = max(0, now - Double(nozzleX / model.speed))
                        let end = min(model.duration, now + Double((w - nozzleX) / model.speed))
                        while time <= end {
                            let p = CGPoint(x: x(time), y: top + model.target(time) * lane)
                            dots.addEllipse(in: CGRect(x: p.x - 2, y: p.y - 2, width: 4, height: 4))
                            time += 0.05
                        }
                        ctx.fill(dots, with: .color(.white.opacity(0.75)))
                        // sauce
                        var sauce = Path()
                        var previous: SauceModel.Drop?
                        for d in model.trail where x(d.time) > -10 {
                            let p = CGPoint(x: x(d.time), y: top + d.y * lane)
                            if let pr = previous, d.time - pr.time < 0.06 {
                                sauce.addLine(to: p)
                            } else {
                                sauce.move(to: p)
                            }
                            previous = d
                        }
                        ctx.stroke(sauce, with: .color(Color(red: 0.98, green: 0.97, blue: 0.92)),
                                   style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                        // bottle
                        let ny = top + model.nozzleY * lane
                        ctx.draw(Text("🧴").font(.system(size: 40)), at: CGPoint(x: nozzleX, y: ny - 34))
                    }
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { v in
                                if model.state == .over { return }
                                model.touch((v.location.y - top) / lane)
                            }
                            .onEnded { _ in
                                model.touching = false
                                if model.state == .over { model.reset() }
                            }
                    )
                    .overlay {
                        if model.state == .ready {
                            Text("touch to start squirting").font(.system(size: 20, weight: .light, design: .serif)).italic()
                                .allowsHitTesting(false)
                        }
                        if model.state == .over {
                            OverCard(title: model.accuracy >= 0.9 ? "chef's kiss." : "sauced.", coins: model.coins,
                                     detail: "\(Int(model.accuracy * 100)) % on the line · best \(best) %")
                                .allowsHitTesting(false)
                        }
                    }
                }
                .frame(height: 360)
                .themedSurface(cornerRadius: 24)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .onAppear { model.reset() }
        .onDisappear { model.stop() }
        .animation(.spring(response: 0.4, dampingFraction: 0.6), value: model.state)
        .onChange(of: model.state) { _, state in
            guard state == .over else { return }
            if model.coins > 0 { Economy.shared.earn(model.coins, .games, "Sauce aim (\(Int(model.accuracy * 100)) %)") }
            Economy.shared.played("Sauce aim", won: model.accuracy >= 0.8)
            best = max(best, Int(model.accuracy * 100))
        }
    }
}

// MARK: - Onion juggling

@MainActor
final class JuggleModel: NSObject, ObservableObject {
    enum State { case ready, playing, over }
    struct Onion: Identifiable {
        let id = UUID()
        var p: CGPoint
        var v: CGVector
        var angle: Double = 0
        var spin: Double = 0
    }

    @Published var state: State = .ready
    @Published var onions: [Onion] = []
    @Published var juggles = 0

    var size: CGSize = .zero
    let radius: CGFloat = 34
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0

    var coins: Int { juggles * 2 * GamePay.boost }

    func reset() {
        stop()
        juggles = 0
        onions = [Onion(p: CGPoint(x: size.width / 2, y: size.height * 0.45), v: .zero)]
        state = .ready
    }

    func tap(at point: CGPoint) {
        guard state != .over else { return }
        guard let i = onions.indices.min(by: { dist(onions[$0].p, point) < dist(onions[$1].p, point) }),
              dist(onions[i].p, point) < radius + 34 else { return }
        if state == .ready {
            state = .playing
            last = 0
            let l = CADisplayLink(target: self, selector: #selector(step(_:)))
            l.add(to: .main, forMode: .common)
            link = l
        }
        onions[i].v = CGVector(dx: (onions[i].p.x - point.x) * 7 + CGFloat.random(in: -70...70),
                               dy: -700 - CGFloat.random(in: 0...90))
        onions[i].spin = Double.random(in: -8...8)
        juggles += 1
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if juggles % 8 == 0 && onions.count < 4 {
            onions.append(Onion(p: CGPoint(x: CGFloat.random(in: radius...(max(radius + 1, size.width - radius))), y: -radius),
                                v: CGVector(dx: CGFloat.random(in: -60...60), dy: 60)))
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
    }

    private func dist(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func step(_ link: CADisplayLink) {
        if last == 0 { last = link.timestamp; return }
        let dt = CGFloat(min(link.timestamp - last, 1.0 / 30))
        last = link.timestamp
        guard state == .playing else { return }
        let g: CGFloat = 900 + CGFloat(min(juggles, 60)) * 6
        for i in onions.indices {
            onions[i].v.dy += g * dt
            onions[i].p.x += onions[i].v.dx * dt
            onions[i].p.y += onions[i].v.dy * dt
            onions[i].angle += onions[i].spin * Double(dt)
            if onions[i].p.x < radius { onions[i].p.x = radius; onions[i].v.dx = abs(onions[i].v.dx) * 0.8 }
            if onions[i].p.x > size.width - radius { onions[i].p.x = size.width - radius; onions[i].v.dx = -abs(onions[i].v.dx) * 0.8 }
            if onions[i].p.y < radius && onions[i].v.dy < 0 { onions[i].v.dy = abs(onions[i].v.dy) * 0.4 }
            if onions[i].p.y > size.height + radius {
                state = .over
                stop()
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                return
            }
        }
    }
}

struct OnionJuggleGame: View {
    let onBack: () -> Void
    @StateObject private var model = JuggleModel()
    @AppStorage("juggle.best") private var best = 0
    @State private var fingerDown = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            GeometryReader { geo in
                Canvas { ctx, _ in
                    for o in model.onions {
                        var c = ctx
                        c.translateBy(x: o.p.x, y: o.p.y)
                        c.rotate(by: .radians(o.angle))
                        c.draw(Text("🧅").font(.system(size: model.radius * 1.9)), at: .zero)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0).onChanged { v in
                        // react on touch-down, once per touch
                        if !fingerDown {
                            fingerDown = true
                            model.tap(at: v.location)
                        }
                    }
                    .onEnded { _ in
                        fingerDown = false
                        if model.state == .over { model.reset() }
                    }
                )
                .onAppear {
                    model.size = geo.size
                    model.reset()
                }
            }
            .ignoresSafeArea(edges: .bottom)

            VStack(spacing: 8) {
                Text("\(model.juggles)")
                    .font(.system(size: 60, weight: .black, design: .rounded))
                    .contentTransition(.numericText())
                    .padding(.top, 54)
                Text("best \(best) · 2 coins per juggle").font(.caption).foregroundStyle(.secondary)
                if model.state == .ready {
                    Text("tap the onion to keep it in the air.\nmore onions join every 8 juggles.")
                        .font(.system(size: 18, weight: .light, design: .serif)).italic()
                        .multilineTextAlignment(.center)
                }
                if model.state == .over {
                    OverCard(title: "dropped.", coins: model.coins, detail: "\(model.juggles) juggles")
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
            if model.coins > 0 { Economy.shared.earn(model.coins, .games, "Onion juggling (\(model.juggles))") }
            Economy.shared.played("Onion juggling", won: model.juggles >= 30)
            best = max(best, model.juggles)
        }
    }
}

// MARK: - Tilt maze

@MainActor
final class MazeModel: NSObject, ObservableObject {
    enum State { case ready, playing, won }

    let cols = 8
    let rows = 12
    let r: CGFloat = 0.27                      // ball radius in cells

    @Published var state: State = .ready
    @Published var rightWall: [[Bool]] = []    // [x][y]
    @Published var bottomWall: [[Bool]] = []
    @Published var ball = CGPoint(x: 0.5, y: 0.5)
    @Published var elapsed: Double = 0

    /// Finger "tilt" when the phone has no motion sensor (or while dragging).
    var manualTilt: CGVector?
    private var v = CGVector.zero
    private let motion = CMMotionManager()
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var lastBump: CFTimeInterval = 0

    var motionAvailable: Bool { motion.isDeviceMotionAvailable }
    var coins: Int { max(10, 90 - Int(elapsed) * 2) * GamePay.boost }

    func newMaze() {
        stop()
        rightWall = Array(repeating: Array(repeating: true, count: rows), count: cols)
        bottomWall = Array(repeating: Array(repeating: true, count: rows), count: cols)
        var visited = Array(repeating: Array(repeating: false, count: rows), count: cols)
        var stack = [(0, 0)]
        visited[0][0] = true
        while let top = stack.last {
            let (x, y) = top
            var options: [(Int, Int)] = []
            if x > 0, !visited[x - 1][y] { options.append((x - 1, y)) }
            if x < cols - 1, !visited[x + 1][y] { options.append((x + 1, y)) }
            if y > 0, !visited[x][y - 1] { options.append((x, y - 1)) }
            if y < rows - 1, !visited[x][y + 1] { options.append((x, y + 1)) }
            guard let pick = options.randomElement() else { stack.removeLast(); continue }
            let (nx, ny) = pick
            if nx > x { rightWall[x][y] = false }
            if nx < x { rightWall[nx][ny] = false }
            if ny > y { bottomWall[x][y] = false }
            if ny < y { bottomWall[nx][ny] = false }
            visited[nx][ny] = true
            stack.append((nx, ny))
        }
        ball = CGPoint(x: 0.5, y: 0.5)
        v = .zero
        elapsed = 0
        state = .ready
    }

    func start() {
        guard state == .ready else { return }
        state = .playing
        if motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive {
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

    func wallRight(_ x: Int, _ y: Int) -> Bool { x >= cols - 1 || rightWall[x][y] }
    func wallLeft(_ x: Int, _ y: Int) -> Bool { x <= 0 || rightWall[x - 1][y] }
    func wallDown(_ x: Int, _ y: Int) -> Bool { y >= rows - 1 || bottomWall[x][y] }
    func wallUp(_ x: Int, _ y: Int) -> Bool { y <= 0 || bottomWall[x][y - 1] }

    private func cell(_ value: CGFloat, _ count: Int) -> Int { max(0, min(count - 1, Int(value))) }

    @objc private func step(_ link: CADisplayLink) {
        if last == 0 { last = link.timestamp; return }
        let dt = CGFloat(min(link.timestamp - last, 1.0 / 30))
        last = link.timestamp
        guard state == .playing, !rightWall.isEmpty else { return }
        elapsed += Double(dt)

        var a = CGVector.zero
        if let m = manualTilt {
            a = m
        } else if let g = motion.deviceMotion?.gravity {
            a = CGVector(dx: g.x, dy: -g.y)
        }
        v.dx += a.dx * 26 * dt
        v.dy += a.dy * 26 * dt
        v.dx *= 1 - 1.2 * dt
        v.dy *= 1 - 1.2 * dt
        let maxSpeed: CGFloat = 7
        v.dx = max(-maxSpeed, min(maxSpeed, v.dx))
        v.dy = max(-maxSpeed, min(maxSpeed, v.dy))

        var bumped = false
        // x
        let cx = cell(ball.x, cols)
        let rowsCovered = cell(ball.y - r + 0.001, rows)...cell(ball.y + r - 0.001, rows)
        var nx = ball.x + v.dx * dt
        if v.dx > 0, nx > CGFloat(cx + 1) - r, rowsCovered.contains(where: { wallRight(cx, $0) }) {
            nx = CGFloat(cx + 1) - r; bumped = abs(v.dx) > 2; v.dx = -v.dx * 0.25
        } else if v.dx < 0, nx < CGFloat(cx) + r, rowsCovered.contains(where: { wallLeft(cx, $0) }) {
            nx = CGFloat(cx) + r; bumped = abs(v.dx) > 2; v.dx = -v.dx * 0.25
        }
        ball.x = nx
        // y
        let cy = cell(ball.y, rows)
        let colsCovered = cell(ball.x - r + 0.001, cols)...cell(ball.x + r - 0.001, cols)
        var ny = ball.y + v.dy * dt
        if v.dy > 0, ny > CGFloat(cy + 1) - r, colsCovered.contains(where: { wallDown($0, cy) }) {
            ny = CGFloat(cy + 1) - r; bumped = bumped || abs(v.dy) > 2; v.dy = -v.dy * 0.25
        } else if v.dy < 0, ny < CGFloat(cy) + r, colsCovered.contains(where: { wallUp($0, cy) }) {
            ny = CGFloat(cy) + r; bumped = bumped || abs(v.dy) > 2; v.dy = -v.dy * 0.25
        }
        ball.y = ny
        // keep clear of the walls of the cell the ball is in (corner posts)
        let fx = cell(ball.x, cols), fy = cell(ball.y, rows)
        if ball.x - r < CGFloat(fx), wallLeft(fx, fy) { ball.x = CGFloat(fx) + r }
        if ball.x + r > CGFloat(fx + 1), wallRight(fx, fy) { ball.x = CGFloat(fx + 1) - r }
        if ball.y - r < CGFloat(fy), wallUp(fx, fy) { ball.y = CGFloat(fy) + r }
        if ball.y + r > CGFloat(fy + 1), wallDown(fx, fy) { ball.y = CGFloat(fy + 1) - r }

        if bumped, link.timestamp - lastBump > 0.1 {
            lastBump = link.timestamp
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        if fx == cols - 1 && fy == rows - 1 {
            state = .won
            stop()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }
}

struct TiltMazeGame: View {
    let onBack: () -> Void
    @StateObject private var model = MazeModel()
    @AppStorage("maze.best") private var best = 0.0

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 12) {
                HStack {
                    BackArrow { model.stop(); onBack() }
                    Spacer()
                    Text(String(format: "⏱ %.1f s", model.elapsed))
                        .font(.system(size: 18, weight: .heavy, design: .rounded).monospacedDigit())
                }
                VStack(spacing: 2) {
                    Text("tilt maze").font(.system(size: 32, weight: .black, design: .rounded))
                    Text(model.motionAvailable ? "tilt the phone to roll ♿ to the döner. faster = more coins"
                                               : "drag on the maze to roll ♿ to the döner. faster = more coins")
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }

                GeometryReader { geo in
                    let cs = min(geo.size.width / CGFloat(model.cols), geo.size.height / CGFloat(model.rows))
                    let ox = (geo.size.width - cs * CGFloat(model.cols)) / 2
                    let oy = (geo.size.height - cs * CGFloat(model.rows)) / 2
                    Canvas { ctx, _ in
                        guard !model.rightWall.isEmpty else { return }
                        var walls = Path()
                        walls.addRect(CGRect(x: ox, y: oy, width: cs * CGFloat(model.cols), height: cs * CGFloat(model.rows)))
                        for x in 0..<model.cols {
                            for y in 0..<model.rows {
                                if x < model.cols - 1, model.rightWall[x][y] {
                                    walls.move(to: CGPoint(x: ox + CGFloat(x + 1) * cs, y: oy + CGFloat(y) * cs))
                                    walls.addLine(to: CGPoint(x: ox + CGFloat(x + 1) * cs, y: oy + CGFloat(y + 1) * cs))
                                }
                                if y < model.rows - 1, model.bottomWall[x][y] {
                                    walls.move(to: CGPoint(x: ox + CGFloat(x) * cs, y: oy + CGFloat(y + 1) * cs))
                                    walls.addLine(to: CGPoint(x: ox + CGFloat(x + 1) * cs, y: oy + CGFloat(y + 1) * cs))
                                }
                            }
                        }
                        ctx.stroke(walls, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        ctx.draw(Text("🥙").font(.system(size: cs * 0.7)),
                                 at: CGPoint(x: ox + (CGFloat(model.cols) - 0.5) * cs, y: oy + (CGFloat(model.rows) - 0.5) * cs))
                        ctx.draw(Text("♿").font(.system(size: cs * 0.58)),
                                 at: CGPoint(x: ox + model.ball.x * cs, y: oy + model.ball.y * cs))
                    }
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { v in
                                model.start()
                                if !model.motionAvailable {
                                    let c = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                                    model.manualTilt = CGVector(dx: max(-1, min(1, (v.location.x - c.x) / 120)),
                                                                dy: max(-1, min(1, (v.location.y - c.y) / 120)))
                                }
                            }
                            .onEnded { _ in model.manualTilt = nil }
                    )
                    .overlay {
                        if model.state == .ready {
                            Text("tap to start").font(.system(size: 22, weight: .light, design: .serif)).italic()
                                .padding(12).themedSurface(cornerRadius: 16)
                                .allowsHitTesting(false)
                        }
                        if model.state == .won {
                            OverCard(title: "döner reached.", coins: model.coins,
                                     detail: String(format: "%.1f s", model.elapsed) + (best > 0 ? String(format: " · best %.1f s", best) : ""),
                                     hint: "new maze below")
                                .allowsHitTesting(false)
                        }
                    }
                }

                GameButton(title: "New maze", icon: "arrow.triangle.2.circlepath") { model.newMaze() }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .onAppear { model.newMaze() }
        .onDisappear { model.stop() }
        .animation(.spring(response: 0.4, dampingFraction: 0.6), value: model.state)
        .onChange(of: model.state) { _, state in
            guard state == .won else { return }
            Economy.shared.earn(model.coins, .games, String(format: "Tilt maze (%.1f s)", model.elapsed))
            Economy.shared.played("Tilt maze", won: true)
            if best == 0 || model.elapsed < best { best = model.elapsed }
        }
    }
}

// MARK: - Spit spinner

@MainActor
final class SpinnerModel: NSObject, ObservableObject {
    enum State { case ready, playing, over }

    @Published var state: State = .ready
    @Published var speed: Double = 0          // 0 … 1
    @Published var angle: Double = 0
    @Published var zone: Double = 0.5         // centre of the green zone
    @Published var inZone: Double = 0         // seconds spent in the zone
    @Published var timeLeft: Double = 30

    var holding = false
    let zoneWidth = 0.16
    private var clock: Double = 0
    private var seed = Double.random(in: 0...10)
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var nextTick: CFTimeInterval = 0

    var inside: Bool { abs(speed - zone) < zoneWidth / 2 }
    var coins: Int { Int(inZone * 2) * GamePay.boost }

    func reset() {
        stop()
        speed = 0
        angle = 0
        inZone = 0
        timeLeft = 30
        clock = 0
        seed = Double.random(in: 0...10)
        zone = 0.5
        state = .ready
    }

    func press(_ down: Bool) {
        holding = down
        if down, state == .ready {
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
        timeLeft -= dt
        speed = max(0, min(1, speed + (holding ? 0.55 : -0.4) * dt))
        angle += speed * 14 * dt
        zone = 0.5 + 0.28 * sin(clock * 0.6 + seed) + 0.1 * sin(clock * 1.7 + seed * 3)
        if inside {
            inZone += dt
            if link.timestamp >= nextTick {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                nextTick = link.timestamp + 0.5
            }
        }
        if timeLeft <= 0 {
            timeLeft = 0
            state = .over
            stop()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }
}

struct SpitSpinnerGame: View {
    let onBack: () -> Void
    @StateObject private var model = SpinnerModel()
    @AppStorage("spinner.best") private var best = 0

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 12) {
                HStack {
                    BackArrow { model.stop(); onBack() }
                    Spacer()
                    Text("⏱ \(Int(model.timeLeft.rounded(.up)))")
                        .font(.system(size: 18, weight: .heavy, design: .rounded).monospacedDigit())
                }
                VStack(spacing: 2) {
                    Text("spit spinner").font(.system(size: 32, weight: .black, design: .rounded))
                    Text("hold to spin faster, let go to slow down. stay in the green zone")
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }

                HStack(spacing: 16) {
                    Canvas { ctx, size in
                        let cx = size.width / 2
                        let top: CGFloat = 20, bottom = size.height - 30
                        let wTop: CGFloat = size.width * 0.26, wBottom: CGFloat = size.width * 0.38
                        // skewer
                        ctx.fill(Path(roundedRect: CGRect(x: cx - 4, y: 0, width: 8, height: size.height), cornerRadius: 3),
                                 with: .color(Color(white: 0.7)))
                        var meat = Path()
                        meat.move(to: CGPoint(x: cx - wTop, y: top))
                        meat.addLine(to: CGPoint(x: cx + wTop, y: top))
                        meat.addLine(to: CGPoint(x: cx + wBottom, y: bottom))
                        meat.addLine(to: CGPoint(x: cx - wBottom, y: bottom))
                        meat.closeSubpath()
                        ctx.fill(meat, with: .linearGradient(Gradient(colors: [Color(red: 0.42, green: 0.2, blue: 0.07),
                                                                               Color(red: 0.85, green: 0.55, blue: 0.24),
                                                                               Color(red: 0.42, green: 0.2, blue: 0.07)]),
                                                             startPoint: CGPoint(x: cx - wBottom, y: 0), endPoint: CGPoint(x: cx + wBottom, y: 0)))
                        // stripes turning around the spit
                        var layer = ctx
                        layer.clip(to: meat)
                        for k in 0..<12 {
                            let a = model.angle + Double(k) * .pi / 6
                            guard cos(a) > 0 else { continue }
                            let s = CGFloat(sin(a))
                            var line = Path()
                            line.move(to: CGPoint(x: cx + s * wTop, y: top))
                            line.addLine(to: CGPoint(x: cx + s * wBottom, y: bottom))
                            layer.stroke(line, with: .color(Color(red: 0.3, green: 0.12, blue: 0.03).opacity(0.6)), lineWidth: 3)
                        }
                        // flame glow when spinning in the zone
                        if model.inside && model.state == .playing {
                            ctx.draw(Text("🔥").font(.system(size: 34)), at: CGPoint(x: cx, y: bottom + 12))
                        }
                    }
                    .frame(maxWidth: .infinity)

                    // speed meter
                    GeometryReader { geo in
                        let h = geo.size.height
                        ZStack(alignment: .bottom) {
                            Capsule().fill(Color.white.opacity(0.1))
                            Rectangle().fill(Color.green.opacity(0.6))
                                .frame(height: h * model.zoneWidth)
                                .offset(y: -h * (model.zone - model.zoneWidth / 2))
                            Capsule().fill(model.inside ? Color.yellow : Color.white)
                                .frame(height: 6)
                                .offset(y: -h * model.speed + 3)
                        }
                        .clipShape(Capsule())
                    }
                    .frame(width: 34)
                }
                .frame(height: 360)
                .padding(16)
                .themedSurface(cornerRadius: 24)

                Text(String(format: "%.1f s in the zone", model.inZone))
                    .font(.system(size: 20, weight: .light, design: .serif)).italic()

                Spacer(minLength: 0)
                if model.state == .over {
                    VStack(spacing: 8) {
                        CoinAmount(amount: model.coins, size: 20, signed: true)
                        Text("best \(best) coins").font(.caption).foregroundStyle(.secondary)
                        GameButton(title: "Again", icon: "arrow.clockwise") { model.reset() }
                    }
                } else {
                    Text(model.holding ? "spinning…" : "hold")
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .frame(height: 90)
                        .themedSurface(cornerRadius: 22)
                        .scaleEffect(model.holding ? 0.95 : 1)
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { _ in if !model.holding { model.press(true) } }
                                .onEnded { _ in model.press(false) }
                        )
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .onAppear { model.reset() }
        .onDisappear { model.stop() }
        .onChange(of: model.state) { _, state in
            guard state == .over else { return }
            if model.coins > 0 { Economy.shared.earn(model.coins, .games, String(format: "Spit spinner (%.0f s in the zone)", model.inZone)) }
            Economy.shared.played("Spit spinner", won: model.inZone >= 20)
            best = max(best, model.coins)
        }
    }
}

// MARK: - Döner drop (falling blocks, handheld-style rules)

@MainActor
final class DropModel: NSObject, ObservableObject {
    enum State { case ready, playing, over }

    struct Piece {
        var kind: Int
        var rot: Int
        var x: Int
        var y: Int
    }

    // nonisolated so the drawing helpers (which run off the main actor) can read them
    nonisolated static let cols = 10
    nonisolated static let rows = 22          // the top 2 rows are hidden
    nonisolated static let hidden = 2

    /// Ingredient colours: pita, salad, meat, tomato, onion, sauce, chili.
    nonisolated static let colors: [Color] = [
        Color(red: 0.95, green: 0.82, blue: 0.52),   // I
        Color(red: 0.98, green: 0.96, blue: 0.88),   // O
        Color(red: 0.62, green: 0.35, blue: 0.85),   // T
        Color(red: 0.38, green: 0.78, blue: 0.32),   // S
        Color(red: 0.9, green: 0.24, blue: 0.2),     // Z
        Color(red: 0.55, green: 0.3, blue: 0.13),    // J
        Color(red: 0.98, green: 0.55, blue: 0.15)    // L
    ]

    // spawn shapes in y-down coordinates inside an n×n box
    nonisolated private static let base: [(n: Int, cells: [(Int, Int)])] = [
        (4, [(0, 1), (1, 1), (2, 1), (3, 1)]),   // I
        (2, [(0, 0), (1, 0), (0, 1), (1, 1)]),   // O
        (3, [(1, 0), (0, 1), (1, 1), (2, 1)]),   // T
        (3, [(1, 0), (2, 0), (0, 1), (1, 1)]),   // S
        (3, [(0, 0), (1, 0), (1, 1), (2, 1)]),   // Z
        (3, [(0, 0), (0, 1), (1, 1), (2, 1)]),   // J
        (3, [(2, 0), (0, 1), (1, 1), (2, 1)])    // L
    ]

    /// shapes[kind][rotation] = cells
    nonisolated static let shapes: [[[(Int, Int)]]] = base.map { b in
        var states: [[(Int, Int)]] = [b.cells]
        for _ in 0..<3 {
            states.append(states.last!.map { (b.n - 1 - $0.1, $0.0) })
        }
        return states
    }

    // wall kicks (x right, y up, as in the usual tables), keyed by from*4+to
    private static let kicksJLSTZ: [Int: [(Int, Int)]] = [
        0 * 4 + 1: [(0, 0), (-1, 0), (-1, 1), (0, -2), (-1, -2)],
        1 * 4 + 0: [(0, 0), (1, 0), (1, -1), (0, 2), (1, 2)],
        1 * 4 + 2: [(0, 0), (1, 0), (1, -1), (0, 2), (1, 2)],
        2 * 4 + 1: [(0, 0), (-1, 0), (-1, 1), (0, -2), (-1, -2)],
        2 * 4 + 3: [(0, 0), (1, 0), (1, 1), (0, -2), (1, -2)],
        3 * 4 + 2: [(0, 0), (-1, 0), (-1, -1), (0, 2), (-1, 2)],
        3 * 4 + 0: [(0, 0), (-1, 0), (-1, -1), (0, 2), (-1, 2)],
        0 * 4 + 3: [(0, 0), (1, 0), (1, 1), (0, -2), (1, -2)]
    ]
    private static let kicksI: [Int: [(Int, Int)]] = [
        0 * 4 + 1: [(0, 0), (-2, 0), (1, 0), (-2, -1), (1, 2)],
        1 * 4 + 0: [(0, 0), (2, 0), (-1, 0), (2, 1), (-1, -2)],
        1 * 4 + 2: [(0, 0), (-1, 0), (2, 0), (-1, 2), (2, -1)],
        2 * 4 + 1: [(0, 0), (1, 0), (-2, 0), (1, -2), (-2, 1)],
        2 * 4 + 3: [(0, 0), (2, 0), (-1, 0), (2, 1), (-1, -2)],
        3 * 4 + 2: [(0, 0), (-2, 0), (1, 0), (-2, -1), (1, 2)],
        3 * 4 + 0: [(0, 0), (1, 0), (-2, 0), (1, -2), (-2, 1)],
        0 * 4 + 3: [(0, 0), (-1, 0), (2, 0), (-1, 2), (2, -1)]
    ]

    @Published var state: State = .ready
    @Published var board: [[Int]] = Array(repeating: Array(repeating: 0, count: DropModel.cols), count: DropModel.rows)
    @Published var piece: Piece?
    @Published var hold: Int?
    @Published var holdUsed = false
    @Published var queue: [Int] = []
    @Published var score = 0
    @Published var lines = 0
    @Published var level = 1
    @Published var flash: String?

    var softDropping = false
    private var bag: [Int] = []
    private var fallTimer = 0.0
    private var lockTimer = 0.0
    private var lastWasRotation = false
    private var backToBack = false
    private var combo = -1
    private var dasDir = 0
    private var dasTimer = 0.0
    private var dasCharged = false
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var flashTask: Task<Void, Never>?

    /// 100 coins for every line cleared: a single = 100, a 4-line clear = 400.
    /// Coins paid this game (already in the wallet).
    @Published var earned = 0
    var coins: Int { earned }

    /// Seconds per row at the current level.
    private var gravity: Double { pow(max(0.05, 0.8 - Double(level - 1) * 0.007), Double(level - 1)) }

    func cells(_ p: Piece) -> [(Int, Int)] {
        Self.shapes[p.kind][p.rot].map { (p.x + $0.0, p.y + $0.1) }
    }

    func fits(_ p: Piece) -> Bool {
        for (x, y) in cells(p) {
            if x < 0 || x >= Self.cols || y < 0 || y >= Self.rows { return false }
            if board[y][x] != 0 { return false }
        }
        return true
    }

    var ghost: Piece? {
        guard var g = piece else { return nil }
        while fits(Piece(kind: g.kind, rot: g.rot, x: g.x, y: g.y + 1)) { g.y += 1 }
        return g
    }

    // MARK: Game flow

    func start() {
        stop()
        board = Array(repeating: Array(repeating: 0, count: Self.cols), count: Self.rows)
        bag = []
        queue = []
        hold = nil
        holdUsed = false
        score = 0
        lines = 0
        earned = 0
        level = 1
        backToBack = false
        combo = -1
        flash = nil
        refill()
        state = .playing
        spawn(nil)
        last = 0
        let l = CADisplayLink(target: self, selector: #selector(step(_:)))
        l.add(to: .main, forMode: .common)
        link = l
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    func endGame() {
        guard state == .playing else { return }
        state = .over
        piece = nil
        stop()
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }

    private func refill() {
        while queue.count < 7 {
            if bag.isEmpty { bag = Array(0..<7).shuffled() }
            queue.append(bag.removeFirst())
        }
    }

    private func spawn(_ kind: Int?) {
        let k: Int
        if let kind {
            k = kind
        } else {
            k = queue.removeFirst()
            refill()
        }
        let p = Piece(kind: k, rot: 0, x: k == 1 ? 4 : 3, y: 1)
        fallTimer = 0
        lockTimer = 0
        lastWasRotation = false
        if fits(p) {
            piece = p
        } else {
            piece = nil
            endGame()
        }
    }

    // MARK: Input

    @discardableResult
    func shift(_ dx: Int) -> Bool {
        guard state == .playing, var p = piece else { return false }
        p.x += dx
        guard fits(p) else { return false }
        piece = p
        lastWasRotation = false
        lockTimer = 0
        return true
    }

    func rotate(_ dir: Int) {
        guard state == .playing, let p = piece else { return }
        let to = (p.rot + dir + 4) % 4
        let kicks: [(Int, Int)]
        switch p.kind {
        case 1: kicks = [(0, 0)]
        case 0: kicks = Self.kicksI[p.rot * 4 + to] ?? [(0, 0)]
        default: kicks = Self.kicksJLSTZ[p.rot * 4 + to] ?? [(0, 0)]
        }
        for (kx, ky) in kicks {
            let test = Piece(kind: p.kind, rot: to, x: p.x + kx, y: p.y - ky)
            if fits(test) {
                piece = test
                lastWasRotation = true
                lockTimer = 0
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                return
            }
        }
    }

    func hardDrop() {
        guard state == .playing, var p = piece else { return }
        var dropped = 0
        while fits(Piece(kind: p.kind, rot: p.rot, x: p.x, y: p.y + 1)) { p.y += 1; dropped += 1 }
        if dropped > 0 { lastWasRotation = false }
        piece = p
        score += dropped * 2
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
        lock()
    }

    func holdPiece() {
        guard state == .playing, !holdUsed, let p = piece else { return }
        let swapped = hold
        hold = p.kind
        holdUsed = true
        spawn(swapped)
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    func pressHorizontal(_ dir: Int) {
        dasDir = dir
        dasTimer = 0
        dasCharged = false
        if dir != 0 { shift(dir) }
    }

    func releaseHorizontal(_ dir: Int) {
        if dasDir == dir { dasDir = 0 }
    }

    // MARK: Loop

    @objc private func step(_ link: CADisplayLink) {
        if last == 0 { last = link.timestamp; return }
        let dt = min(link.timestamp - last, 1.0 / 20)
        last = link.timestamp
        guard state == .playing, var p = piece else { return }

        // auto-repeat while a direction is held
        if dasDir != 0 {
            dasTimer += dt
            if !dasCharged, dasTimer >= 0.17 {
                dasCharged = true
                dasTimer = 0
                shift(dasDir)
            } else if dasCharged {
                while dasTimer >= 0.05 {
                    dasTimer -= 0.05
                    if !shift(dasDir) { break }
                }
            }
            guard let moved = piece else { return }
            p = moved
        }

        let below = Piece(kind: p.kind, rot: p.rot, x: p.x, y: p.y + 1)
        if fits(below) {
            lockTimer = 0
            let interval = softDropping ? min(gravity / 20, 0.05) : gravity
            fallTimer += dt
            while fallTimer >= interval {
                fallTimer -= interval
                let next = Piece(kind: p.kind, rot: p.rot, x: p.x, y: p.y + 1)
                guard fits(next) else { break }
                p = next
                lastWasRotation = false
                if softDropping { score += 1 }
            }
            piece = p
        } else {
            fallTimer = 0
            lockTimer += dt
            if lockTimer >= 0.5 { lock() }
        }
    }

    private func lock() {
        guard let p = piece else { return }
        // T-spin: a T that last rotated with 3 of its 4 box corners filled
        var tSpin = false
        if p.kind == 2 && lastWasRotation {
            let corners = [(p.x, p.y), (p.x + 2, p.y), (p.x, p.y + 2), (p.x + 2, p.y + 2)]
            let filled = corners.filter { x, y in x < 0 || x >= Self.cols || y >= Self.rows || (y >= 0 && board[y][x] != 0) }.count
            tSpin = filled >= 3
        }
        let placed = cells(p)
        for (x, y) in placed { board[y][x] = p.kind + 1 }
        piece = nil
        if placed.allSatisfy({ $0.1 < Self.hidden }) {
            endGame()
            return
        }

        let full = (0..<Self.rows).filter { y in board[y].allSatisfy { $0 != 0 } }
        let n = full.count
        if n > 0 {
            var kept = board.enumerated().filter { !full.contains($0.offset) }.map(\.element)
            while kept.count < Self.rows { kept.insert(Array(repeating: 0, count: Self.cols), at: 0) }
            board = kept
        }

        var points = tSpin ? [400, 800, 1200, 1600][min(n, 3)] : [0, 100, 300, 500, 800][min(n, 4)]
        var label: String?
        if tSpin { label = ["T-SPIN", "T-SPIN SINGLE", "T-SPIN DOUBLE", "T-SPIN TRIPLE"][min(n, 3)] }
        if n == 4 { label = "DÖNER!" }
        if n > 0 {
            let difficult = n == 4 || tSpin
            if difficult && backToBack {
                points = points * 3 / 2
                label = "B2B " + (label ?? "")
            }
            backToBack = difficult
            combo += 1
            if combo > 0 {
                points += 50 * combo
                if label == nil { label = "COMBO \(combo)" }
            }
            lines += n
            level = min(20, 1 + lines / 10)
            UIImpactFeedbackGenerator(style: n >= 4 ? .heavy : .medium).impactOccurred()
            if n >= 4 || tSpin { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        } else {
            combo = -1
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        }
        score += points * level
        if n > 0 {
            // 25,000 per line, +2,500 per line for every clear in a row (combo 1 = 27,500, combo 2 = 30,000 …)
            let perLine = GamePay.big + GamePay.big / 10 * max(0, combo)
            let pay = n * perLine
            earned += pay
            // paid right away, so leaving mid-game never loses coins
            Economy.shared.earn(pay, .games, "Döner drop (\(n) line\(n == 1 ? "" : "s")\(combo > 0 ? ", combo \(combo)" : ""))")
            Economy.shared.count("dropLines", by: Double(n))
            show((label.map { $0 + "  " } ?? "") + "+\(pay) ♿")
        } else if let label {
            show(label)
        }
        holdUsed = false
        spawn(nil)
    }

    private func show(_ text: String) {
        flash = text
        flashTask?.cancel()
        flashTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            if !Task.isCancelled { flash = nil }
        }
    }
}

/// A pad button that reports press and release (for held directions).
private struct PadButton<Label: View>: View {
    let onPress: () -> Void
    var onRelease: () -> Void = {}
    @ViewBuilder let label: () -> Label
    @State private var down = false

    var body: some View {
        label()
            .scaleEffect(down ? 0.88 : 1)
            .opacity(down ? 0.75 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: down)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if !down { down = true; onPress() }
                    }
                    .onEnded { _ in
                        down = false
                        onRelease()
                    }
            )
    }
}

struct DonerDropGame: View {
    let onBack: () -> Void
    @StateObject private var model = DropModel()
    @AppStorage("drop.best") private var best = 0

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 10) {
                HStack {
                    BackArrow { model.stop(); onBack() }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("\(model.score)").font(.system(size: 22, weight: .black, design: .rounded).monospacedDigit())
                        Text("level \(model.level) · lines \(model.lines)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }

                // game screen
                GeometryReader { geo in
                    let side: CGFloat = 58
                    let cell = max(8, min((geo.size.width - side * 2 - 16) / CGFloat(DropModel.cols),
                                          geo.size.height / CGFloat(DropModel.rows - DropModel.hidden)))
                    HStack(alignment: .top, spacing: 8) {
                        VStack(spacing: 4) {
                            Text("hold").font(.system(size: 12, weight: .light, design: .serif)).italic()
                            miniPiece(model.hold, size: side - 10)
                                .opacity(model.holdUsed ? 0.35 : 1)
                        }
                        .frame(width: side)
                        board(cell: cell)
                            .frame(width: cell * CGFloat(DropModel.cols), height: cell * CGFloat(DropModel.rows - DropModel.hidden))
                        VStack(spacing: 6) {
                            Text("next").font(.system(size: 12, weight: .light, design: .serif)).italic()
                            ForEach(Array(model.queue.prefix(5).enumerated()), id: \.offset) { i, k in
                                miniPiece(k, size: i == 0 ? side - 10 : side - 22)
                            }
                        }
                        .frame(width: side)
                    }
                    .frame(maxWidth: .infinity)
                }
                .layoutPriority(1)

                controls
                    .frame(height: 170)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 14)
        }
        .onDisappear { model.stop() }
        .onChange(of: model.state) { _, state in
            guard state == .over else { return }
            // the coins were already paid line by line
            Economy.shared.played("Döner drop", won: model.lines >= 40)
            best = max(best, model.score)
        }
    }

    private func board(cell: CGFloat) -> some View {
        Canvas { ctx, size in
            ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 6), with: .color(.black.opacity(0.55)))
            // faint grid
            var grid = Path()
            for x in 1..<DropModel.cols {
                grid.move(to: CGPoint(x: CGFloat(x) * cell, y: 0)); grid.addLine(to: CGPoint(x: CGFloat(x) * cell, y: size.height))
            }
            for y in 1..<(DropModel.rows - DropModel.hidden) {
                grid.move(to: CGPoint(x: 0, y: CGFloat(y) * cell)); grid.addLine(to: CGPoint(x: size.width, y: CGFloat(y) * cell))
            }
            ctx.stroke(grid, with: .color(.white.opacity(0.05)), lineWidth: 1)

            func block(_ x: Int, _ y: Int, _ kind: Int, ghost: Bool = false) {
                let vy = y - DropModel.hidden
                guard vy >= 0 else { return }
                let r = CGRect(x: CGFloat(x) * cell + 1, y: CGFloat(vy) * cell + 1, width: cell - 2, height: cell - 2)
                if ghost {
                    ctx.stroke(Path(roundedRect: r.insetBy(dx: 1, dy: 1), cornerRadius: 3), with: .color(DropModel.colors[kind].opacity(0.55)), lineWidth: 1.5)
                } else {
                    ctx.fill(Path(roundedRect: r, cornerRadius: 3), with: .color(DropModel.colors[kind]))
                    ctx.fill(Path(roundedRect: CGRect(x: r.minX + 2, y: r.minY + 2, width: r.width - 4, height: max(1, r.height * 0.22)), cornerRadius: 1.5),
                             with: .color(.white.opacity(0.3)))
                }
            }
            for y in 0..<DropModel.rows {
                for x in 0..<DropModel.cols where model.board[y][x] != 0 {
                    block(x, y, model.board[y][x] - 1)
                }
            }
            if let g = model.ghost {
                for (x, y) in model.cells(g) { block(x, y, g.kind, ghost: true) }
            }
            if let p = model.piece {
                for (x, y) in model.cells(p) { block(x, y, p.kind) }
            }
        }
        .overlay {
            VStack(spacing: 8) {
                if let flash = model.flash {
                    Text(flash)
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .foregroundStyle(.yellow)
                        .shadow(radius: 4)
                        .transition(.scale.combined(with: .opacity))
                }
                if model.state == .ready {
                    Text("döner drop").font(.system(size: 28, weight: .bold, design: .serif))
                    Text("press any button").font(.system(size: 16, weight: .light, design: .serif)).italic()
                }
                if model.state == .over {
                    Text("stacked out.").font(.system(size: 28, weight: .bold, design: .serif))
                    Text("\(model.lines) lines · best \(best)").font(.subheadline)
                    CoinAmount(amount: model.coins, size: 18, signed: true)
                    Text("press any button").font(.system(size: 15, weight: .light, design: .serif)).italic()
                }
            }
            .padding(model.state == .playing ? 0 : 18)
            .background {
                if model.state != .playing { RoundedRectangle(cornerRadius: 18).fill(.black.opacity(0.6)) }
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: model.flash)
            .allowsHitTesting(false)
        }
    }

    private func miniPiece(_ kind: Int?, size: CGFloat) -> some View {
        Canvas { ctx, s in
            guard let kind else { return }
            let cells = DropModel.shapes[kind][0]
            let minX = cells.map(\.0).min() ?? 0, maxX = cells.map(\.0).max() ?? 0
            let minY = cells.map(\.1).min() ?? 0, maxY = cells.map(\.1).max() ?? 0
            let w = CGFloat(maxX - minX + 1), h = CGFloat(maxY - minY + 1)
            let c = min(s.width / 4.4, s.height / 2.6)
            let ox = (s.width - w * c) / 2, oy = (s.height - h * c) / 2
            for (x, y) in cells {
                let r = CGRect(x: ox + CGFloat(x - minX) * c + 0.5, y: oy + CGFloat(y - minY) * c + 0.5, width: c - 1, height: c - 1)
                ctx.fill(Path(roundedRect: r, cornerRadius: 2), with: .color(DropModel.colors[kind]))
            }
        }
        .frame(width: size, height: size * 0.6)
        .padding(4)
        .themedSurface(cornerRadius: 10)
    }

    /// Wakes the game from "press any button", otherwise runs the action.
    private func act(_ action: @escaping () -> Void) -> () -> Void {
        {
            if model.state != .playing {
                model.start()
            } else {
                action()
            }
        }
    }

    private var controls: some View {
        HStack(alignment: .center) {
            // d-pad: up = hard drop, down = soft drop
            ZStack {
                padKey("arrowtriangle.up.fill", onPress: act { model.hardDrop() })
                    .offset(y: -54)
                padKey("arrowtriangle.down.fill", onPress: act { model.softDropping = true }, onRelease: { model.softDropping = false })
                    .offset(y: 54)
                padKey("arrowtriangle.left.fill", onPress: act { model.pressHorizontal(-1) }, onRelease: { model.releaseHorizontal(-1) })
                    .offset(x: -54)
                padKey("arrowtriangle.right.fill", onPress: act { model.pressHorizontal(1) }, onRelease: { model.releaseHorizontal(1) })
                    .offset(x: 54)
            }
            .frame(width: 160, height: 160)

            Spacer(minLength: 0)

            VStack(spacing: 14) {
                PadButton(onPress: act { model.holdPiece() }) {
                    Text("HOLD")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .frame(width: 110, height: 34)
                        .themedSurface(cornerRadius: 17)
                }
                ZStack {
                    roundKey("B", onPress: act { model.rotate(-1) }).offset(x: -30, y: 22)
                    roundKey("A", onPress: act { model.rotate(1) }).offset(x: 30, y: -14)
                }
                .frame(width: 140, height: 100)
            }
        }
    }

    private func padKey(_ icon: String, onPress: @escaping () -> Void, onRelease: @escaping () -> Void = {}) -> some View {
        PadButton(onPress: onPress, onRelease: onRelease) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .frame(width: 52, height: 52)
                .themedSurface(cornerRadius: 12)
        }
    }

    private func roundKey(_ letter: String, onPress: @escaping () -> Void) -> some View {
        PadButton(onPress: onPress) {
            Text(letter)
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .frame(width: 62, height: 62)
                .themedSurface(cornerRadius: 31)
        }
    }
}
