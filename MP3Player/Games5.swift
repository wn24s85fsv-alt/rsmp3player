import SwiftUI

// MARK: - Snake: ♿ eats 🥙

struct SnakeGame: View {
    let onBack: () -> Void

    private struct P: Hashable { var x: Int; var y: Int }
    private enum Dir { case up, down, left, right
        var delta: (Int, Int) {
            switch self {
            case .up: return (0, -1)
            case .down: return (0, 1)
            case .left: return (-1, 0)
            case .right: return (1, 0)
            }
        }
        func isOpposite(_ o: Dir) -> Bool {
            let a = delta, b = o.delta
            return a.0 == -b.0 && a.1 == -b.1
        }
    }
    private enum Phase { case ready, running, dead }

    private let cols = 15
    private let rows = 21
    private var headEmoji: String { Economy.shared.skin(.snakeHead, default: "♿") }
    private var foodEmoji: String { Economy.shared.skin(.snakeFood, default: "🥙") }

    @State private var snake: [P] = []
    @State private var dir = Dir.right
    @State private var queued: [Dir] = []
    @State private var food = P(x: 10, y: 10)
    @State private var score = 0
    @State private var phase = Phase.ready
    @State private var loop: Task<Void, Never>?
    @State private var prevSnake: [P] = []
    @State private var lastStep = Date()
    @State private var stepInterval = 0.14
    @State private var dragAnchor: CGPoint?
    @AppStorage("snake.best") private var best = 0

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 14) {
                HStack {
                    BackArrow { stop(); onBack() }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("\(score)")
                            .font(.system(size: 30, weight: .heavy, design: .rounded))
                            .contentTransition(.numericText())
                        Text("best \(best)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                board
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { g in
                    let anchor = dragAnchor ?? g.startLocation
                    let dx = g.location.x - anchor.x, dy = g.location.y - anchor.y
                    guard max(abs(dx), abs(dy)) > 16 else { return }
                    let d: Dir = abs(dx) > abs(dy) ? (dx > 0 ? .right : .left) : (dy > 0 ? .down : .up)
                    turn(d)
                    dragAnchor = g.location   // keep swiping without lifting the finger
                }
                .onEnded { _ in dragAnchor = nil }
        )
        .onAppear(perform: reset)
        .onDisappear(perform: stop)
    }

    private var board: some View {
        GeometryReader { geo in
            let cell = floor(min(geo.size.width / CGFloat(cols), geo.size.height / CGFloat(rows)))
            let w = cell * CGFloat(cols), h = cell * CGFloat(rows)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white.opacity(0.04))
                    .themedSurface(cornerRadius: 18)
                Canvas { ctx, _ in
                    for y in 0..<rows {
                        for x in 0..<cols where (x + y) % 2 == 0 {
                            ctx.fill(Path(CGRect(x: CGFloat(x) * cell, y: CGFloat(y) * cell, width: cell, height: cell)),
                                     with: .color(.white.opacity(0.035)))
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                // smooth: everything glides between cells, drawn 60–120× a second
                TimelineView(.animation) { timeline in
                    Canvas { ctx, _ in
                        draw(in: &ctx, cell: cell, now: timeline.date)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .allowsHitTesting(false)

                if phase != .running {
                    VStack(spacing: 14) {
                        if phase == .dead {
                            Text("you crashed.")
                                .font(.system(size: 30, weight: .bold, design: .rounded))
                                .foregroundStyle(.red)
                            Text("\(score) eaten").foregroundStyle(.secondary)
                            if score > 0 { CoinAmount(amount: score * GamePay.boost, size: 16, signed: true) }
                            GameButton(title: "Again", icon: "arrow.counterclockwise") { reset() }
                                .frame(width: 200)
                        } else {
                            Text("swipe to start")
                                .font(.system(size: 24, weight: .semibold, design: .rounded))
                            Text("eat the döner, go through the walls, don't bite yourself")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(24)
                    .themedSurface(cornerRadius: 24)
                    .frame(width: w, height: h)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
                }
            }
            .frame(width: w, height: h)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func draw(in ctx: inout GraphicsContext, cell: CGFloat, now: Date) {
        let t = phase == .running ? min(1, max(0, now.timeIntervalSince(lastStep) / stepInterval)) : 1
        func center(_ i: Int) -> CGPoint {
            let cur = snake[i]
            var from = i < prevSnake.count ? prevSnake[i] : (prevSnake.last ?? cur)
            // wrapped through a wall: slide in from the opposite edge
            if cur.x - from.x > 1 { from.x += cols } else if from.x - cur.x > 1 { from.x -= cols }
            if cur.y - from.y > 1 { from.y += rows } else if from.y - cur.y > 1 { from.y -= rows }
            let x = CGFloat(from.x) + CGFloat(cur.x - from.x) * t
            let y = CGFloat(from.y) + CGFloat(cur.y - from.y) * t
            return CGPoint(x: (x + 0.5) * cell, y: (y + 0.5) * cell)
        }

        // food, gently pulsing
        let pulse = 0.9 + 0.12 * sin(now.timeIntervalSinceReferenceDate * 5)
        let foodAt = CGPoint(x: (CGFloat(self.food.x) + 0.5) * cell, y: (CGFloat(self.food.y) + 0.5) * cell)
        if foodEmoji == "🪙" {
            // the "♿ coin" food skin: draw the real ♿ coin, never the emoji
            let s = cell * 0.85 * pulse
            ctx.draw(Image(uiImage: CoinGlyph.image(cell)), in: CGRect(x: foodAt.x - s / 2, y: foodAt.y - s / 2, width: s, height: s))
        } else {
            let food = ctx.resolve(Text(foodEmoji).font(.system(size: cell * 0.85 * pulse)))
            ctx.draw(food, at: foodAt)
        }

        guard !snake.isEmpty else { return }
        let blue = Color(red: 0.16, green: 0.42, blue: 0.86)
        let size = cell * 0.86
        for i in stride(from: snake.count - 1, through: 1, by: -1) {
            let c = center(i)
            let rect = CGRect(x: c.x - size / 2, y: c.y - size / 2, width: size, height: size)
            let fade = max(0.45, 1 - Double(i) / Double(snake.count) * 0.55)
            ctx.fill(Path(roundedRect: rect, cornerRadius: cell * 0.3), with: .color(blue.opacity(fade)))
        }
        let head = center(0)
        var h = ctx
        h.translateBy(x: head.x, y: head.y)
        if dir == .left { h.scaleBy(x: -1, y: 1) }
        h.draw(h.resolve(Text(headEmoji).font(.system(size: cell * 0.95))), at: .zero)
    }

    private func reset() {
        stop()
        let mid = rows / 2
        snake = [P(x: 5, y: mid), P(x: 4, y: mid), P(x: 3, y: mid)]
        prevSnake = snake
        dir = .right
        queued = []
        score = 0
        placeFood()
        withAnimation(.easeInOut(duration: 0.25)) { phase = .ready }
    }

    private func turn(_ d: Dir) {
        if phase == .dead { return }
        let last = queued.last ?? dir
        if d != last, !d.isOpposite(last), queued.count < 2 { queued.append(d) }
        if phase == .ready {
            withAnimation(.easeInOut(duration: 0.2)) { phase = .running }
            start()
        }
    }

    private func start() {
        loop?.cancel()
        loop = Task { @MainActor in
            lastStep = Date()
            stepInterval = interval
            while !Task.isCancelled && phase == .running {
                let wait = lastStep.addingTimeInterval(stepInterval).timeIntervalSinceNow
                if wait > 0 { try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)) }
                if Task.isCancelled { break }
                step()
            }
        }
    }

    private var interval: Double { max(0.065, 0.14 - Double(score) * 0.0025) }

    private func stop() {
        loop?.cancel()
        loop = nil
    }

    private func step() {
        if !queued.isEmpty { dir = queued.removeFirst() }
        guard let head = snake.first else { return }
        let next = P(x: (head.x + dir.delta.0 + cols) % cols,
                     y: (head.y + dir.delta.1 + rows) % rows)
        let eats = next == food
        let bodyToCheck = eats ? snake : Array(snake.dropLast())
        if bodyToCheck.contains(next) {
            die()
            return
        }
        prevSnake = snake
        lastStep = Date()
        stepInterval = interval
        snake.insert(next, at: 0)
        if eats {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) { score += 1 }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            placeFood()
        } else {
            snake.removeLast()
        }
    }

    private func die() {
        stop()
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        if score > best { best = score }
        if score > 0 {
            Economy.shared.earn(score * GamePay.boost, .games, "Snake (\(score) eaten)")
            Economy.shared.count("snakeCoins", by: Double(score * GamePay.boost))
        }
        Economy.shared.played("Snake", won: score >= 15)
        withAnimation(.easeInOut(duration: 0.3)) { phase = .dead }
    }

    private func placeFood() {
        let taken = Set(snake)
        var free: [P] = []
        for y in 0..<rows { for x in 0..<cols { let p = P(x: x, y: y); if !taken.contains(p) { free.append(p) } } }
        food = free.randomElement(using: &secureRandom) ?? P(x: 0, y: 0)
    }
}

// MARK: - Daily fortune 🥠

struct FortuneCookieGame: View {
    let onBack: () -> Void
    @EnvironmentObject private var player: Player

    struct Fortune: Codable {
        var day: String
        var text: String
        var songID: String?
        var songTitle: String?
        var number: Int
    }

    @State private var fortune: Fortune?
    @State private var cracking = false
    @State private var showSlip = false
    @State private var wobble = false

    private static let key = "fortune.today"

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 24) {
                HStack { BackArrow(action: onBack); Spacer() }
                Text("daily fortune")
                    .font(.system(size: 30, weight: .light, design: .serif))
                    .italic()
                Spacer()
                if showSlip, let f = fortune {
                    slip(f).transition(.scale(scale: 0.3).combined(with: .opacity))
                } else {
                    cookie
                }
                Spacer()
                if showSlip {
                    TimelineView(.periodic(from: .now, by: 30)) { _ in
                        Text("next fortune in \(timeToMidnight())")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("tap the cookie").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 30)
        }
        .onAppear(perform: loadToday)
    }

    private var cookie: some View {
        GeometryReader { g in
            let half = g.size.width / 2
            ZStack {
                Text("🥠").font(.system(size: 140))
                    .mask(Rectangle().frame(width: half).offset(x: -half / 2))
                    .offset(x: cracking ? -70 : 0, y: cracking ? 30 : 0)
                    .rotationEffect(.degrees(cracking ? -35 : 0))
                Text("🥠").font(.system(size: 140))
                    .mask(Rectangle().frame(width: half).offset(x: half / 2))
                    .offset(x: cracking ? 70 : 0, y: cracking ? 30 : 0)
                    .rotationEffect(.degrees(cracking ? 35 : 0))
            }
            .frame(width: g.size.width, height: g.size.height)
            .opacity(cracking ? 0 : 1)
            .rotationEffect(.degrees(wobble && !cracking ? 6 : -6))
            .contentShape(Rectangle())
            .onTapGesture(perform: crack)
        }
        .frame(width: 220, height: 200)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { wobble = true }
        }
    }

    private func slip(_ f: Fortune) -> some View {
        VStack(spacing: 16) {
            Text(f.text)
                .font(.system(size: 21, weight: .regular, design: .serif))
                .multilineTextAlignment(.center)
                .foregroundStyle(.black)
            Divider().overlay(Color.black.opacity(0.2))
            if let title = f.songTitle {
                Button { play(f) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "play.circle.fill").font(.title2)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("song of the day").font(.caption2).foregroundStyle(.black.opacity(0.55))
                            Text(title).font(.subheadline.weight(.semibold)).lineLimit(1)
                        }
                    }
                    .foregroundStyle(.black)
                }
                .buttonStyle(PlopButtonStyle())
            }
            HStack(spacing: 6) {
                Text("lucky number: \(f.number)")
                Text("·").foregroundStyle(.black.opacity(0.3))
                CoinAmount(amount: 25 + f.number, size: 13, signed: true).foregroundStyle(.black)
            }
                .font(.system(size: 14, weight: .medium, design: .serif))
                .foregroundStyle(.red.opacity(0.8))
        }
        .padding(24)
        .frame(maxWidth: 360)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color(red: 0.99, green: 0.97, blue: 0.92))
                .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
        )
        .rotationEffect(.degrees(-1.5))
    }

    // MARK: Logic

    private func loadToday() {
        let today = StatsStore.dayKey(Date())
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode(Fortune.self, from: data),
           saved.day == today {
            fortune = saved
            showSlip = true
        }
    }

    private func crack() {
        guard !cracking else { return }
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        let f = Self.make(stats: player.stats, player: player)
        fortune = f
        if let data = try? JSONEncoder().encode(f) { UserDefaults.standard.set(data, forKey: Self.key) }
        withAnimation(.easeOut(duration: 0.5)) { cracking = true }
        Economy.shared.earn(25 + f.number, .bonus, "Fortune cookie")
        Economy.shared.addXP(10, "Daily")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { showSlip = true }
        }
    }

    private func play(_ f: Fortune) {
        guard let id = f.songID else { return }
        let path = player.root.appendingPathComponent(id).resolvingSymlinksInPath()
        guard let playlist = player.playlists.first(where: { $0.tracks.contains { $0.url == path } }),
              let track = playlist.tracks.first(where: { $0.url == path }) else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        player.play(track, in: playlist)
    }

    private func timeToMidnight() -> String {
        let cal = Calendar.current
        let midnight = cal.startOfDay(for: Date()).addingTimeInterval(24 * 3600)
        let mins = max(0, Int(midnight.timeIntervalSinceNow / 60))
        return mins >= 60 ? "\(mins / 60)h \(mins % 60)m" : "\(mins)m"
    }

    /// Same day → same seed, built from what you've been listening to.
    @MainActor
    static func make(stats: StatsStore, player: Player) -> Fortune {
        let today = StatsStore.dayKey(Date())
        var rng = SeededRandom(seed: today)

        let weekAgo = Date().addingTimeInterval(-7 * 24 * 3600)
        let recent = stats.data.songs.values
            .filter { ($0.lastPlayed ?? .distantPast) > weekAgo }
            .sorted { $0.plays > $1.plays }
        let forgotten = stats.forgottenFavourites
        let topArtist = stats.topArtists.first?.name
        let topPlaylist = stats.topPlaylists.first?.name
        let yesterday = StatsStore.dayKey(Date().addingTimeInterval(-24 * 3600))
        let minutesYesterday = Int((stats.data.daily[yesterday] ?? 0) / 60)
        let nightOwl = stats.data.hourly.indices.filter { $0 < 5 || $0 >= 23 }.reduce(0.0) { $0 + stats.data.hourly[$1] }
            > stats.data.hourly.reduce(0, +) * 0.25

        // song of the day
        var songID: String?
        var songTitle: String?
        var usedForgotten = false
        if !forgotten.isEmpty, Int.random(in: 0..<3, using: &rng) == 0 {
            let s = forgotten[Int.random(in: 0..<min(forgotten.count, 5), using: &rng)]
            songID = s.id; songTitle = s.title; usedForgotten = true
        } else if !recent.isEmpty {
            let s = recent[Int.random(in: 0..<min(recent.count, 10), using: &rng)]
            songID = s.id; songTitle = s.title
        } else {
            let all = player.playlists.flatMap(\.tracks)
            if !all.isEmpty {
                let t = all[Int.random(in: 0..<all.count, using: &rng)]
                songID = player.statsKey(t); songTitle = t.title
            }
        }

        var lines = [
            "Big things are coming your way. Probably a döner.",
            "Trust the shuffle today. It knows.",
            "The next song that plays is a sign. Listen closely.",
            "Someone thinks about you more than you think.",
            "Today you are the main character. Act like it.",
            "Say yes to the extra sauce. Say yes to life.",
            "A small risk today brings a big smile tomorrow.",
            "Don't text them. Put your headphones on instead.",
            "Your vibe attracts your tribe. Turn it up.",
            "Good news travels fast. Wait for it.",
            "Skip less, live more."
        ]
        if let song = songTitle {
            lines += ["\(song) knows something about you. Play it twice.",
                      "Today's soundtrack: \(song). No skipping.",
                      "When \(song) plays, make a wish."]
        }
        if usedForgotten, let song = songTitle {
            lines += ["An old friend returns today: \(song).", "You forgot \(song). It didn't forget you."]
        }
        if let artist = topArtist {
            lines += ["\(artist) would be proud of you today.", "The universe has \(artist) on repeat. So should you."]
        }
        if let pl = topPlaylist {
            lines += ["Your aura today: \(pl) energy."]
        }
        if minutesYesterday >= 10 {
            lines += ["You listened \(minutesYesterday) minutes yesterday. Today: beat it."]
        }
        if nightOwl {
            lines += ["Go to bed earlier. The music will still be there tomorrow.",
                      "Avoid sad songs after midnight. You know why."]
        }
        let text = lines[Int.random(in: 0..<lines.count, using: &rng)]
        let number = Int.random(in: 1...99, using: &rng)
        return Fortune(day: today, text: text, songID: songID, songTitle: songTitle, number: number)
    }
}

/// Repeatable random numbers from a text seed (SplitMix64).
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64
    init(seed: String) {
        var h: UInt64 = 1469598103934665603
        for b in seed.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        state = h
    }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
