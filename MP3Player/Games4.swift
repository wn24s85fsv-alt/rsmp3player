import SwiftUI
import AVFoundation
import UIKit
import QuartzCore

// MARK: - Guess the song

struct GuessSongGame: View {
    let onBack: () -> Void
    @EnvironmentObject private var player: Player

    enum Phase { case listening, correct, revealed }

    @State private var clip: AVAudioPlayer?
    @State private var track: Track?
    @State private var answers: [String] = []
    @State private var displayTitle = ""
    /// Only set when the answer is shown, so the next song's title can never flash on screen
    @State private var revealedTitle = ""
    @State private var showPicker = false
    @AppStorage("guess.playlists") private var selectedRaw = ""
    @State private var start: TimeInterval = 30
    @State private var segment = 0
    @State private var guess = ""
    @State private var phase: Phase = .listening
    @State private var sad = false
    @State private var playing = false
    @State private var progress: CGFloat = 0
    @State private var stopTask: Task<Void, Never>?
    @State private var score = 0
    @State private var noSongs = false
    @FocusState private var typing: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()

            VStack(spacing: 22) {
                Spacer()
                Button { showPicker = true } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "music.note.list")
                        Text(sourceLabel).lineLimit(1)
                        Image(systemName: "chevron.down").font(.caption.weight(.bold))
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .themedSurface(cornerRadius: 18)
                }
                .buttonStyle(PlopButtonStyle())

                Text("score \(score)")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)

                if noSongs {
                    Text("Add some songs to your playlists first.")
                        .font(.system(size: 18, weight: .light, design: .serif)).italic()
                        .multilineTextAlignment(.center)
                } else {
                    // Clip button with a 5-second ring
                    ZStack {
                        Circle().stroke(Color.primary.opacity(0.15), lineWidth: 6)
                        Circle().trim(from: 0, to: progress)
                            .stroke(Color.primary, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Image(systemName: playing ? "waveform" : "play.fill")
                            .font(.system(size: 44, weight: .semibold))
                            .symbolEffect(.variableColor.iterative, isActive: playing)
                    }
                    .frame(width: 150, height: 150)
                    .themedSurface(cornerRadius: 75)

                    Text("part \(segment + 1)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    ZStack {
                        switch phase {
                        case .listening:
                            Text("😢")
                                .font(.system(size: 64))
                                .scaleEffect(sad ? 1 : 0.2)
                                .opacity(sad ? 1 : 0)
                        case .correct:
                            VStack(spacing: 6) {
                                Text("correct!")
                                    .font(.system(size: 36, weight: .bold, design: .serif))
                                    .foregroundStyle(.green)
                                Text(revealedTitle).font(.headline).multilineTextAlignment(.center)
                            }
                            .transition(.scale.combined(with: .opacity))
                        case .revealed:
                            VStack(spacing: 6) {
                                Text("it was").font(.subheadline).foregroundStyle(.secondary)
                                Text(revealedTitle).font(.title3.weight(.bold)).multilineTextAlignment(.center)
                            }
                            .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .frame(height: 90)
                    .padding(.horizontal, 24)

                    if phase == .listening {
                        HStack(spacing: 10) {
                            TextField("name the song", text: $guess)
                                .focused($typing)
                                .submitLabel(.done)
                                .onSubmit(submit)
                                .autocorrectionDisabled()
                                .padding(.horizontal, 16)
                                .frame(height: 52)
                                .themedSurface(cornerRadius: 16)
                            Button(action: submit) {
                                Image(systemName: "arrow.up")
                                    .font(.headline)
                                    .frame(width: 52, height: 52)
                                    .themedSurface(cornerRadius: 16)
                            }
                            .buttonStyle(PlopButtonStyle())
                        }
                        .padding(.horizontal, 24)

                        HStack(spacing: 10) {
                            GameButton(title: "Replay", icon: "gobackward.5") { playSegment() }
                            GameButton(title: "Give up", icon: "flag") { reveal() }
                        }
                        .padding(.horizontal, 24)
                    } else {
                        GameButton(title: "Next song", icon: "forward.fill") { newRound() }
                            .padding(.horizontal, 24)
                    }
                }
                Spacer()
                Spacer()
            }
            .frame(maxWidth: .infinity)

            BackArrow {
                clip?.stop()
                onBack()
            }
            .padding(.leading, 16)
            .padding(.top, 8)
        }
        .onAppear {
            player.pause()
            newRound()
        }
        .sheet(isPresented: $showPicker, onDismiss: { newRound() }) {
            GuessPlaylistPicker(selectedRaw: $selectedRaw)
        }
        .onDisappear {
            stopTask?.cancel()
            clip?.stop()
        }
    }

    private func newRound() {
        stopTask?.cancel()
        clip?.stop()
        // Hide the answer first, then load the next song
        withAnimation(.easeInOut(duration: 0.25)) { phase = .listening }
        let chosen = selectedPlaylists
        let pool = player.playlists.filter { chosen.isEmpty || chosen.contains($0.name) }
        let all = (pool.isEmpty ? player.playlists : pool).flatMap(\.tracks)
        guard let pick = all.randomElement(using: &secureRandom) else { noSongs = true; return }
        noSongs = false
        guard let newClip = try? AVAudioPlayer(contentsOf: pick.url) else { return }
        newClip.prepareToPlay()
        clip = newClip
        track = pick
        displayTitle = pick.title
        answers = GuessSongGame.candidates(pick.title)
        // the snippet starts 30 s into the song (earlier only for very short songs)
        start = newClip.duration >= 40 ? 30 : max(0, newClip.duration * 0.3)
        segment = 0
        guess = ""
        sad = false

        Task {
            let meta = await TrackMetadata.load(url: pick.url)
            if let title = meta.title, !title.isEmpty, track == pick {
                displayTitle = title
                answers += GuessSongGame.candidates(title)
            }
        }
        playSegment()
    }

    /// Plays the current 5-second part of the song.
    private func playSegment() {
        guard let clip else { return }
        stopTask?.cancel()
        try? AVAudioSession.sharedInstance().setActive(true)
        let from = start + Double(segment) * 5
        clip.currentTime = min(from, max(0, clip.duration - 5))
        clip.play()
        playing = true
        progress = 0
        withAnimation(.linear(duration: 5)) { progress = 1 }
        stopTask = Task {
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled else { return }
            clip.stop()
            playing = false
        }
    }

    private func submit() {
        guard phase == .listening else { return }
        let attempt = GuessSongGame.normalize(guess)
        guard !attempt.isEmpty else { return }
        if answers.contains(where: { GuessSongGame.similar(attempt, $0) }) {
            score += 1
            typing = false
            revealedTitle = displayTitle
            let coins = (5 + min(score, 20) * 2) * GamePay.boost
            Economy.shared.earn(coins, .games, "Guess the song (streak \(score))")
            Economy.shared.played("Guess the song", won: true)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { phase = .correct }
        } else {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            guess = ""
            withAnimation(.spring(response: 0.35, dampingFraction: 0.5)) { sad = true }
            Task {
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                withAnimation(.easeOut(duration: 0.3)) { sad = false }
            }
            // next 5 seconds of the song as a hint
            if let clip, start + Double(segment + 1) * 5 < clip.duration - 1 { segment += 1 }
            playSegment()
        }
    }

    private func reveal() {
        typing = false
        revealedTitle = displayTitle
        score = 0
        withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { phase = .revealed }
    }

    private var selectedPlaylists: Set<String> {
        Set(selectedRaw.split(separator: "\n").map(String.init))
    }

    private var sourceLabel: String {
        let names = player.playlists.map(\.name).filter { selectedPlaylists.contains($0) }
        if names.isEmpty { return "All songs" }
        if names.count == 1 { return names[0] }
        return "\(names.count) playlists"
    }

    // MARK: Answer matching

    static func candidates(_ title: String) -> [String] {
        var list = [title]
        let parts = title.components(separatedBy: " - ")
        if parts.count > 1 { list += parts }
        return list.map(normalize).filter { !$0.isEmpty }
    }

    static func normalize(_ s: String) -> String {
        var t = s.lowercased().folding(options: .diacriticInsensitive, locale: nil)
        t = t.replacingOccurrences(of: #"\([^)]*\)|\[[^\]]*\]"#, with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: #"\b(feat|ft)\b.*$"#, with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: #"^\s*\d+[\s.\-_]+"#, with: "", options: .regularExpression)
        t = String(t.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " })
        return t.split(separator: " ").joined(separator: " ")
    }

    /// Accepts small typos (about 1 wrong letter in 5).
    static func similar(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        let longest = max(a.count, b.count)
        guard longest > 0 else { return false }
        return Double(levenshtein(a, b)) / Double(longest) <= 0.2
    }

    static func levenshtein(_ a: String, _ b: String) -> Int {
        let x = Array(a), y = Array(b)
        if x.isEmpty { return y.count }
        if y.isEmpty { return x.count }
        var previous = Array(0...y.count)
        for i in 1...x.count {
            var row = [i] + Array(repeating: 0, count: y.count)
            for j in 1...y.count {
                let cost = x[i - 1] == y[j - 1] ? 0 : 1
                row[j] = min(previous[j] + 1, row[j - 1] + 1, previous[j - 1] + cost)
            }
            previous = row
        }
        return previous[y.count]
    }
}

struct GameButton: View {
    let title: String
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .themedSurface(cornerRadius: 16)
        }
        .buttonStyle(PlopButtonStyle())
    }
}

// MARK: - Döner spit drawing (used as the Flappy pipes)

enum DonerSpit {
    /// Draws a döner spit filling `rect`. The plate end faces the gap.
    static func draw(in ctx: inout GraphicsContext, rect: CGRect, plateAtBottom: Bool) {
        let w = rect.width
        let plateH: CGFloat = 10
        let rodW: CGFloat = 8

        // Skewer
        let rod = CGRect(x: rect.midX - rodW / 2, y: rect.minY, width: rodW, height: rect.height)
        ctx.fill(Path(roundedRect: rod, cornerRadius: 3), with: .color(Color(white: 0.7)))

        // Meat: wider at the plate, a little narrower further away
        let meatTop = plateAtBottom ? rect.minY : rect.minY + plateH
        let meatBottom = plateAtBottom ? rect.maxY - plateH : rect.maxY
        let wide: CGFloat = w * 0.5
        let narrow: CGFloat = w * 0.36
        let topHalf = plateAtBottom ? narrow : wide
        let bottomHalf = plateAtBottom ? wide : narrow
        var meat = Path()
        meat.move(to: CGPoint(x: rect.midX - topHalf, y: meatTop))
        meat.addLine(to: CGPoint(x: rect.midX + topHalf, y: meatTop))
        meat.addLine(to: CGPoint(x: rect.midX + bottomHalf, y: meatBottom))
        meat.addLine(to: CGPoint(x: rect.midX - bottomHalf, y: meatBottom))
        meat.closeSubpath()
        let meatGradient = Gradient(colors: [Color(red: 0.42, green: 0.2, blue: 0.07),
                                             Color(red: 0.82, green: 0.52, blue: 0.22),
                                             Color(red: 0.62, green: 0.34, blue: 0.12),
                                             Color(red: 0.36, green: 0.16, blue: 0.05)])
        ctx.fill(meat, with: .linearGradient(meatGradient,
                                             startPoint: CGPoint(x: rect.midX - wide, y: 0),
                                             endPoint: CGPoint(x: rect.midX + wide, y: 0)))

        // Layers and crispy bits
        var layer = ctx
        layer.clip(to: meat)
        var y = meatTop + 6
        var i = 0
        while y < meatBottom {
            var line = Path()
            line.move(to: CGPoint(x: rect.minX, y: y))
            line.addQuadCurve(to: CGPoint(x: rect.maxX, y: y + 2),
                              control: CGPoint(x: rect.midX, y: y + (i % 2 == 0 ? 4 : -2)))
            layer.stroke(line, with: .color(Color(red: 0.3, green: 0.12, blue: 0.03).opacity(0.55)), lineWidth: 1.4)
            if i % 3 == 0 {
                let dot = CGRect(x: rect.midX + CGFloat((i * 37) % 30) - 15, y: y + 1, width: 4, height: 3)
                layer.fill(Path(ellipseIn: dot), with: .color(Color(red: 0.2, green: 0.08, blue: 0.02).opacity(0.7)))
            }
            y += 9
            i += 1
        }

        // Plate facing the gap
        let plateY = plateAtBottom ? rect.maxY - plateH : rect.minY
        let plate = CGRect(x: rect.midX - wide - 4, y: plateY, width: (wide + 4) * 2, height: plateH)
        ctx.fill(Path(roundedRect: plate, cornerRadius: 4),
                 with: .linearGradient(Gradient(colors: [Color(white: 0.92), Color(white: 0.55)]),
                                       startPoint: CGPoint(x: 0, y: plate.minY), endPoint: CGPoint(x: 0, y: plate.maxY)))
    }
}

// MARK: - Flappy ♿

@MainActor
final class FlappyModel: NSObject, ObservableObject {
    struct Pipe: Identifiable {
        let id = UUID()
        var x: CGFloat
        let gapY: CGFloat
        var passed = false
    }

    enum State { case ready, playing, over }

    @Published var state: State = .ready
    @Published var birdY: CGFloat = 0
    @Published var velocity: CGFloat = 0
    @Published var pipes: [Pipe] = []
    @Published var score = 0
    @Published var best = UserDefaults.standard.integer(forKey: "flappy.best")

    var size: CGSize = .zero
    let birdSize: CGFloat = 44
    let pipeWidth: CGFloat = 70
    let gap: CGFloat = 190
    private let gravity: CGFloat = 1700
    private let flapSpeed: CGFloat = -540
    private let speed: CGFloat = 165
    private let spacing: CGFloat = 230
    private var link: CADisplayLink?
    private var lastTime: CFTimeInterval = 0

    var birdX: CGFloat { size.width * 0.28 }

    func reset() {
        birdY = size.height * 0.45
        velocity = 0
        pipes = []
        score = 0
        state = .ready
    }

    func tap() {
        switch state {
        case .ready:
            state = .playing
            spawnPipes()
            start()
            flap()
        case .playing:
            flap()
        case .over:
            reset()
        }
    }

    private func flap() {
        velocity = flapSpeed
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func spawnPipes() {
        var x = size.width + 60
        for _ in 0..<3 {
            pipes.append(Pipe(x: x, gapY: randomGap()))
            x += spacing
        }
    }

    private func randomGap() -> CGFloat {
        let margin: CGFloat = 120
        return CGFloat.random(in: (margin + gap / 2)...(max(margin + gap / 2 + 1, size.height - margin - gap / 2)))
    }

    private func start() {
        link?.invalidate()
        lastTime = 0
        let displayLink = CADisplayLink(target: self, selector: #selector(step(_:)))
        displayLink.add(to: .main, forMode: .common)
        link = displayLink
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

        velocity += gravity * dt
        birdY += velocity * dt

        for i in pipes.indices { pipes[i].x -= speed * dt }
        if let first = pipes.first, first.x < -pipeWidth {
            pipes.removeFirst()
            let lastX = pipes.last?.x ?? size.width
            pipes.append(Pipe(x: lastX + spacing, gapY: randomGap()))
        }
        for i in pipes.indices where !pipes[i].passed && pipes[i].x + pipeWidth / 2 < birdX {
            pipes[i].passed = true
            score += 1
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        }

        // Collisions (a bit forgiving)
        let r = birdSize * 0.36
        if birdY + r > size.height || birdY - r < 0 { gameOver(); return }
        for pipe in pipes where abs(pipe.x - birdX) < pipeWidth / 2 + r {
            if birdY - r < pipe.gapY - gap / 2 || birdY + r > pipe.gapY + gap / 2 {
                gameOver()
                return
            }
        }
    }

    private func gameOver() {
        state = .over
        stop()
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        if score > best {
            best = score
            UserDefaults.standard.set(best, forKey: "flappy.best")
        }
    }
}

struct FlappyGame: View {
    let onBack: () -> Void
    @StateObject private var model = FlappyModel()
    private var birdEmoji: String { Economy.shared.skin(.flappy, default: "♿") }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()

            GeometryReader { geo in
                Canvas { ctx, size in
                    for pipe in model.pipes {
                        let left = pipe.x - model.pipeWidth / 2
                        let topRect = CGRect(x: left, y: -20, width: model.pipeWidth, height: pipe.gapY - model.gap / 2 + 20)
                        let bottomY = pipe.gapY + model.gap / 2
                        let bottomRect = CGRect(x: left, y: bottomY, width: model.pipeWidth, height: size.height - bottomY + 20)
                        DonerSpit.draw(in: &ctx, rect: topRect, plateAtBottom: true)
                        DonerSpit.draw(in: &ctx, rect: bottomRect, plateAtBottom: false)
                    }
                    var bird = ctx
                    bird.translateBy(x: model.birdX, y: model.birdY)
                    bird.rotate(by: .degrees(Double(max(-25, min(70, model.velocity / 9)))))
                    bird.draw(Text(birdEmoji).font(.system(size: model.birdSize)), at: .zero)
                }
                .contentShape(Rectangle())
                .onTapGesture { model.tap() }
                .onAppear {
                    model.size = geo.size
                    model.reset()
                }
            }
            .ignoresSafeArea()

            VStack(spacing: 10) {
                Text("\(model.score)")
                    .font(.system(size: 64, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.5), radius: 6, y: 3)
                    .padding(.top, 70)
                if model.state == .ready {
                    Text("tap to fly").font(.system(size: 22, weight: .light, design: .serif)).italic()
                }
                if model.state == .over {
                    VStack(spacing: 6) {
                        Text("ouch.").font(.system(size: 40, weight: .bold, design: .serif))
                        if model.score > 0 { CoinAmount(amount: model.score * GamePay.big, size: 20, signed: true) }
                        Text("best \(model.best)").font(.headline).foregroundStyle(.secondary)
                        Text("tap to try again").font(.system(size: 18, weight: .light, design: .serif)).italic()
                    }
                    .padding(24)
                    .themedSurface(cornerRadius: 24)
                    .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity)
            .allowsHitTesting(false)
            .animation(.spring(response: 0.4, dampingFraction: 0.6), value: model.state)

            BackArrow {
                model.stop()
                onBack()
            }
            .padding(.leading, 16)
            .padding(.top, 8)
        }
        .onDisappear { model.stop() }
        .onChange(of: model.state) { _, state in
            guard state == .over else { return }
            if model.score > 0 {
                Economy.shared.earn(model.score * GamePay.big, .games, "Flappy (\(model.score) pipes)")
                Economy.shared.count("flappyCoins", by: Double(model.score * GamePay.big))
            }
            Economy.shared.played("Flappy", won: model.score >= 10)
        }
    }
}

// MARK: - Double or nothing

struct DoubleOrNothingGame: View {
    let onBack: () -> Void
    @State private var value: Double = 1
    @State private var streak = 0
    @State private var lost = false
    @State private var rolling = false
    @State private var bump = false
    @State private var shake: CGFloat = 0
    @State private var stake = 50
    @State private var started = false
    @State private var cashed: Int?
    @AppStorage("double.best") private var best = 0

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()

            VStack(spacing: 24) {
                Spacer()
                Text("streak \(streak) · best \(best)")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)

                Text(lost ? "0" : (started ? formatted(value) : formatted(Double(stake))))
                    .font(.system(size: 84, weight: .black, design: .rounded))
                    .foregroundStyle(lost ? Color.red : (bump ? Color.green : Color.primary))
                    .minimumScaleFactor(0.3)
                    .lineLimit(1)
                    .scaleEffect(bump ? 1.18 : 1)
                    .offset(x: shake)
                    .padding(.horizontal, 20)
                    .contentTransition(.numericText())

                CoinIcon(size: 34).opacity(lost ? 0.3 : 1)
                Text(rolling ? "…" : (lost ? "nothing." : (cashed != nil ? "cashed out." : "double or nothing?")))
                    .font(.system(size: 20, weight: .light, design: .serif)).italic()
                Spacer()

                if lost || cashed != nil {
                    GameButton(title: "Again", icon: "arrow.clockwise") { restart() }
                        .padding(.horizontal, 24)
                } else if !started {
                    BetBar(bet: $stake)
                        .padding(.horizontal, 16)
                    GameButton(title: "Start with \(stake.formatted())", icon: "play.fill") { start() }
                        .padding(.horizontal, 24)
                } else {
                    HStack(spacing: 10) {
                        GameButton(title: "Double", icon: "multiply") { double() }
                        GameButton(title: "Cash out", icon: "banknote") { cashOut() }
                    }
                    .padding(.horizontal, 24)
                    .disabled(rolling)
                    .opacity(rolling ? 0.5 : 1)
                }
                Spacer().frame(height: 30)
            }
            .frame(maxWidth: .infinity)

            // the giant 🖕
            if lost {
                Text("🖕")
                    .font(.system(size: 260))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .transition(.scale(scale: 0.1).combined(with: .opacity))
                    .allowsHitTesting(false)
            }

            BackArrow(action: onBack)
                .padding(.leading, 16)
                .padding(.top, 8)
        }
    }

    private func formatted(_ v: Double) -> String {
        v < 1e15 ? Int64(v).formatted() : v.formatted(.number.notation(.scientific))
    }

    private func start() {
        guard Economy.shared.bet(stake, game: "Double or nothing") else { return }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
            value = Double(stake)
            started = true
        }
    }

    private func cashOut() {
        guard started, !lost, !rolling, cashed == nil else { return }
        let total = Int(min(value, 9e15))
        Economy.shared.payout(total, bet: stake, game: "Double or nothing")
        Economy.shared.setMax("doubleStreak", Double(streak))
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { cashed = total }
    }

    private func double() {
        guard !rolling, !lost, started, cashed == nil else { return }
        rolling = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        Task {
            // suspense
            for i in 0..<6 {
                withAnimation(.linear(duration: 0.06)) { shake = i % 2 == 0 ? 6 : -6 }
                try? await Task.sleep(nanoseconds: 90_000_000)
            }
            withAnimation(.spring(response: 0.2, dampingFraction: 0.5)) { shake = 0 }

            if Luck.win(0.5) {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) {
                    value *= 2
                    streak += 1
                    bump = true
                }
                if streak > best { best = streak }
                try? await Task.sleep(nanoseconds: 350_000_000)
                withAnimation(.easeOut(duration: 0.3)) { bump = false }
            } else {
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
                withAnimation(.spring(response: 0.45, dampingFraction: 0.5)) { lost = true }
                Economy.shared.lost(Int(min(value, 9e15)))
            }
            rolling = false
        }
    }

    private func restart() {
        withAnimation(.easeInOut(duration: 0.3)) {
            lost = false
            value = 1
            streak = 0
            started = false
            cashed = nil
        }
    }
}

// MARK: - Tic-tac-toe (2 players)

struct TicTacToeGame: View {
    let onBack: () -> Void
    private let marks = ["♿", "🥙"]
    private static let lines = [[0, 1, 2], [3, 4, 5], [6, 7, 8], [0, 3, 6], [1, 4, 7], [2, 5, 8], [0, 4, 8], [2, 4, 6]]

    @State private var cells: [Int?] = Array(repeating: nil, count: 9)
    @State private var turn = 0
    @State private var starter = 0
    @State private var winner: Int?
    @State private var winLine: [Int] = []
    @State private var draw = false
    @State private var wins = [0, 0]

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()

            VStack(spacing: 26) {
                Spacer()
                Text("\(marks[0]) \(wins[0])   –   \(wins[1]) \(marks[1])")
                    .font(.system(size: 22, weight: .bold, design: .rounded))

                Group {
                    if let winner {
                        Text("\(marks[winner]) Won!!!")
                            .font(.system(size: 40, weight: .bold, design: .serif))
                            .transition(.scale.combined(with: .opacity))
                    } else if draw {
                        Text("Draw.")
                            .font(.system(size: 40, weight: .bold, design: .serif))
                            .transition(.scale.combined(with: .opacity))
                    } else {
                        Text("\(marks[turn])'s turn")
                            .font(.system(size: 22, weight: .light, design: .serif)).italic()
                    }
                }
                .frame(height: 50)

                LazyVGrid(columns: Array(repeating: GridItem(.fixed(96), spacing: 12), count: 3), spacing: 12) {
                    ForEach(0..<9, id: \.self) { i in
                        Button { place(i) } label: {
                            ZStack {
                                if let mark = cells[i] {
                                    Text(marks[mark])
                                        .font(.system(size: 54))
                                        .transition(.scale(scale: 0.2).combined(with: .opacity))
                                }
                            }
                            .frame(width: 96, height: 96)
                            .themedSurface(cornerRadius: 20)
                            .overlay {
                                RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .strokeBorder(Color.green.opacity(winLine.contains(i) ? 0.9 : 0), lineWidth: 3)
                            }
                            .scaleEffect(winLine.contains(i) ? 1.06 : 1)
                        }
                        .buttonStyle(PlopButtonStyle())
                    }
                }

                Spacer()
                if winner != nil || draw {
                    GameButton(title: "Play again", icon: "arrow.clockwise") { restart() }
                        .padding(.horizontal, 24)
                }
                Spacer().frame(height: 30)
            }
            .frame(maxWidth: .infinity)

            BackArrow(action: onBack)
                .padding(.leading, 16)
                .padding(.top, 8)
        }
    }

    private func place(_ i: Int) {
        guard cells[i] == nil, winner == nil, !draw else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) { cells[i] = turn }

        if let line = Self.lines.first(where: { line in line.allSatisfy { index in cells[index] == turn } }) {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) {
                winner = turn
                winLine = line
                wins[turn] += 1
            }
            Economy.shared.played("Tic-tac-toe", won: true)
        } else if cells.allSatisfy({ $0 != nil }) {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) { draw = true }
        } else {
            turn = 1 - turn
        }
    }

    private func restart() {
        starter = 1 - starter           // take turns starting
        withAnimation(.easeInOut(duration: 0.3)) {
            cells = Array(repeating: nil, count: 9)
            winner = nil
            winLine = []
            draw = false
            turn = starter
        }
    }
}


/// Choose which playlists Guess the song picks from.
private struct GuessPlaylistPicker: View {
    @Binding var selectedRaw: String
    @EnvironmentObject private var player: Player
    @Environment(\.dismiss) private var dismiss

    private var selected: Set<String> { Set(selectedRaw.split(separator: "\n").map(String.init)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Play songs from").font(.title3.weight(.bold))
                Spacer()
                Button("Done") { dismiss() }.font(.body.weight(.semibold))
            }

            ScrollView {
                VStack(spacing: 8) {
                    row(title: "All songs", cover: nil, icon: "music.note.list", checked: selected.isEmpty) {
                        selectedRaw = ""
                    }
                    ForEach(player.playlists) { playlist in
                        row(title: playlist.name, cover: playlist.cover, icon: nil,
                            checked: selected.contains(playlist.name),
                            detail: "\(playlist.tracks.count) songs") {
                            var set = selected
                            if set.contains(playlist.name) { set.remove(playlist.name) } else { set.insert(playlist.name) }
                            selectedRaw = set.sorted().joined(separator: "\n")
                        }
                    }
                }
            }
        }
        .padding(22)
        .background(ThemeBackground())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func row(title: String, cover: UIImage?, icon: String?, checked: Bool,
                     detail: String? = nil, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { action() }
        } label: {
            HStack(spacing: 12) {
                if let icon {
                    Image(systemName: icon)
                        .font(.title3)
                        .frame(width: 44, height: 44)
                        .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                } else {
                    ArtworkView(image: cover, cornerRadius: 10).frame(width: 44, height: 44)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.semibold)).lineLimit(1)
                    if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(checked ? Color.green : Color.secondary)
            }
            .padding(10)
            .themedSurface(cornerRadius: 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
