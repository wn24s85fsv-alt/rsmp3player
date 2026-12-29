import SwiftUI
import Combine
import UIKit

/// The Clawd theme's pet. He walks along the top of the mini player as the song plays (his place is the place in the
/// song, dragging him seeks), hops to the bass and watches your finger. A second one peeks over the big cover.
@MainActor
final class ClawdBrain: ObservableObject {
    static let shared = ClawdBrain()

    enum Mood { case fine, sleep, love, dizzy }
    @Published private(set) var mood = Mood.fine
    @Published private(set) var bubble: String?
    /// Where he is being carried to in the song (0 … 1). nil = nobody holds him.
    @Published var carriedTo: Double?
    @Published private(set) var jumps = 0

    /// The finger on the screen, in window coordinates. Read once per frame, so not published.
    private(set) var finger: CGPoint?
    var petCentre: CGPoint?
    /// Carrying him to the right must not count as the swipe that opens Settings.
    private var lastCarry = Date.distantPast
    var justCarried: Bool { carriedTo != nil || Date().timeIntervalSince(lastCarry) < 0.6 }

    private var active = false
    private var bag = Set<AnyCancellable>()
    private var moodTask: Task<Void, Never>?
    private var sayTask: Task<Void, Never>?
    private var napTask: Task<Void, Never>?
    private var fingerTask: Task<Void, Never>?
    private var spin = 0.0, angle: Double?, spinAt = Date.distantPast
    private var said = "", word = ""

    private static let lines = ["hey.", "that tickles.", "i'm walking here.", "döner break?", "no thoughts, just bass.",
                                "mit alles, bitte.", "one more song.", "sideways is the only way.",
                                "did you circle me? i get dizzy.", "♿", "🧅"]
    private static let words = ["vibing…", "noodling…", "scuttling…", "marinating…", "grooving…", "simmering…",
                                "crab-walking…", "döner-ing…", "bopping…", "percolating…"]

    func setActive(_ on: Bool, player: Player) {
        guard on != active else { return }
        active = on
        bag.removeAll()
        guard on else {
            napTask?.cancel(); moodTask?.cancel(); sayTask?.cancel()
            mood = .fine; bubble = nil; carriedTo = nil; finger = nil
            return
        }
        FingerWatcher.shared.install()
        player.$isPlaying.removeDuplicates().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.awake() }.store(in: &bag)
        player.$current.removeDuplicates().dropFirst().receive(on: DispatchQueue.main)
            .sink { [weak self] track in
                guard let self, track != nil else { return }
                self.word = Self.words.filter { $0 != self.word }.randomElement() ?? "vibing…"
                self.jumps += 1
                self.say("✻ " + self.word)
            }.store(in: &bag)
        player.$favourites.removeDuplicates().scan((0, 0)) { ($0.1, $1.count) }.dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self, weak player] before, now in
                guard let self, let current = player?.current, now > before, player?.isFavourite(current) == true else { return }
                self.set(.love, for: 2.4)
                self.say("good taste.")
            }.store(in: &bag)
    }

    func poke() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        set(.fine)
        jumps += 1
        said = Self.lines.filter { $0 != said }.randomElement() ?? "hey."
        say(said)
    }

    func carry(to place: Double, label: String) {
        if carriedTo == nil { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
        carriedTo = place
        lastCarry = Date()
        say(label)
    }

    func putDown() {
        lastCarry = Date()
        carriedTo = nil
    }

    private func set(_ new: Mood, for seconds: Double? = nil) {
        moodTask?.cancel()
        if mood != new { mood = new }
        guard let seconds else { return }
        moodTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.mood = .fine }
        }
    }

    private func say(_ text: String, for seconds: Double = 1.9) {
        bubble = text
        sayTask?.cancel()
        sayTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.bubble = nil }
        }
    }

    /// He naps when the music is off and nobody touches the screen.
    private func awake() {
        if mood == .sleep { set(.fine) }
        napTask?.cancel()
        guard active, Player.shared?.isPlaying != true else { return }
        napTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(20))
            guard !Task.isCancelled, let self, self.carriedTo == nil else { return }
            self.set(.sleep)
        }
    }

    fileprivate func touched(_ point: CGPoint) {
        guard active else { return }
        finger = point
        fingerTask?.cancel()
        // once per touch is enough for the nap timer, moving only matters when he sleeps
        if mood == .sleep || napTask == nil { awake() }
        if carriedTo == nil { circle(point) }
    }

    fileprivate func released() {
        guard active else { return }
        awake()
        fingerTask?.cancel()
        fingerTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { self?.finger = nil }
        }
    }

    /// Circling him with your finger makes him dizzy.
    private func circle(_ point: CGPoint) {
        guard let centre = petCentre else { return }
        let dx = point.x - centre.x, dy = point.y - centre.y, far = hypot(dx, dy)
        if far > 190 || far < 8 || Date().timeIntervalSince(spinAt) > 0.7 { spin = 0; angle = nil }
        spinAt = Date()
        let a = atan2(dy, dx)
        if let angle {
            var d = a - angle
            if d > .pi { d -= 2 * .pi }
            if d < -.pi { d += 2 * .pi }
            spin += d
        }
        angle = a
        if abs(spin) > .pi * 5 {
            spin = 0
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            set(.dizzy, for: 2.8)
            say("whoa…", for: 2.6)
        }
    }
}

/// Sees every touch without ever taking one away from the app.
@MainActor
private final class FingerWatcher: NSObject, UIGestureRecognizerDelegate {
    static let shared = FingerWatcher()
    private weak var window: UIWindow?

    func install() {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        guard let target = windows.first(where: \.isKeyWindow) ?? windows.first else {
            // the window isn't there yet right after the start
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.install() }
            return
        }
        guard target !== window else { return }
        let watcher = FingerRecognizer()
        watcher.cancelsTouchesInView = false
        watcher.delaysTouchesBegan = false
        watcher.delaysTouchesEnded = false
        watcher.delegate = self
        target.addGestureRecognizer(watcher)
        window = target
    }

    func gestureRecognizer(_ g: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}

/// Never recognizes anything, it only reports where the finger is.
private final class FingerRecognizer: UIGestureRecognizer {
    private func report(_ touches: Set<UITouch>) {
        guard let touch = touches.first else { return }
        ClawdBrain.shared.touched(touch.location(in: nil))
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) { report(touches) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) { report(touches) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { finish(event) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { finish(event) }
    private func finish(_ event: UIEvent) {
        let down = event.touches(for: self)?.contains { $0.phase != .ended && $0.phase != .cancelled } ?? false
        guard !down else { return }
        ClawdBrain.shared.released()
        state = .failed
    }
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }
    override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
}

// MARK: - The strip above the mini player

struct ClawdStrip: View {
    @EnvironmentObject private var player: Player
    @ObservedObject private var brain = ClawdBrain.shared
    @GestureState private var pressing = false
    @State private var lift: CGFloat = 0

    private let size: CGFloat = 60
    private var height: CGFloat { size * 14 / 18 }

    private var place: Double {
        if let to = brain.carriedTo { return to }
        guard player.current != nil else { return 0.5 }
        return player.duration > 0 ? min(max(player.currentTime / player.duration, 0), 1) : 0
    }

    var body: some View {
        GeometryReader { geo in
            let way = max(geo.size.width - size, 1), at = place
            ZStack(alignment: .bottomLeading) {
                if player.current != nil {
                    Footprints()
                        .fill(Color.clawdClay.opacity(0.55))
                        .frame(width: size / 2 + at * way, height: 3)
                        .padding(.bottom, 2)
                }
                ClawdFigure(playing: player.isPlaying, isPet: true)
                    .frame(width: size, height: height)
                    .offset(y: lift)
                    .contentShape(Rectangle())
                    .gesture(drag(way: way))
                    .overlay(alignment: .bottom) { speech(at: at) }
                    .offset(x: at * way, y: 3)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .animation(brain.carriedTo == nil ? .linear(duration: 0.3) : nil, value: at)
        }
        .frame(height: height)
        .padding(.horizontal, 20)
        .accessibilityHidden(true)
        .onChange(of: brain.jumps) { _, _ in jump() }
        // the system can take a touch away without ending it
        .onChange(of: pressing) { _, down in
            if !down { DispatchQueue.main.async { if brain.carriedTo != nil { brain.putDown() } } }
        }
    }

    @ViewBuilder private func speech(at: Double) -> some View {
        ZStack {
            if let text = brain.bubble {
                Text(text)
                    .font(.system(size: 17, design: .serif))
                    .italic()
                    .monospacedDigit()
                    .foregroundStyle(Color.clawdInk)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 5)
                    .background(PixelCorners(step: 3).fill(Color.clawdCream))
                    .transition(.opacity)
            }
        }
        .fixedSize()
        .alignmentGuide(HorizontalAlignment.center) { $0.width * (0.2 + 0.6 * at) }
        .offset(y: -height - 12)
        .animation(.easeOut(duration: 0.15), value: brain.bubble == nil)
        .allowsHitTesting(false)
    }

    private func drag(way: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($pressing) { _, down, _ in down = true }
            .onChanged { g in
                guard player.current != nil, brain.carriedTo != nil || abs(g.translation.width) > 6 else { return }
                let start = player.duration > 0 ? player.currentTime / player.duration : 0
                if grabbed == nil { grabbed = start }
                let to = min(max((grabbed ?? start) + g.translation.width / way, 0), 1)
                let s = Int(to * player.duration / max(player.playbackRate, 0.1))
                brain.carry(to: to, label: String(format: "%d:%02d", s / 60, s % 60))
            }
            .onEnded { g in
                grabbed = nil
                if let to = brain.carriedTo {
                    player.seek(to: to * player.duration)
                    brain.putDown()
                } else if hypot(g.translation.width, g.translation.height) < 12 {
                    brain.poke()
                }
            }
    }
    /// Where he stood when he was picked up.
    @State private var grabbed: Double?

    private func jump() {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        withAnimation(.easeOut(duration: 0.17)) { lift = -20 }
        withAnimation(.easeIn(duration: 0.17).delay(0.17)) { lift = 0 }
    }
}

private struct Footprints: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for x in stride(from: rect.minX, to: rect.maxX, by: 12) {
            path.addRect(CGRect(x: x, y: rect.minY, width: min(4, rect.maxX - x), height: rect.height))
        }
        return path
    }
}

// MARK: - Clawd himself

struct ClawdFigure: View {
    let playing: Bool
    var isPet = false
    @ObservedObject private var brain = ClawdBrain.shared

    var body: some View {
        GeometryReader { geo in
            let frame = geo.frame(in: .global)
            TimelineView(.animation(minimumInterval: playing ? nil : 1.0 / 30)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let hop = currentHop()
                let held = isPet && brain.carriedTo != nil
                Canvas { context, size in
                    draw(in: context, unit: size.width / 18, t: t, look: look(from: frame), held: held)
                }
                .scaleEffect(y: 1 + hop * 0.07 + (asleep ? sin(t * 1.85) * 0.035 - 0.035 : 0), anchor: .bottom)
                .rotationEffect(.degrees(brain.mood == .dizzy ? sin(t * 6.3) * 9 : held ? -4 : 0), anchor: .bottom)
                .offset(y: -hop * 9 - (held ? 12 : 0))
                .overlay(alignment: .topTrailing) {
                    if asleep {
                        let phase = (t / 3.4).truncatingRemainder(dividingBy: 1)
                        Text("z z")
                            .font(.system(size: 16, weight: .light, design: .serif)).italic()
                            .foregroundStyle(Color.clawdCream.opacity(0.7 * sin(phase * .pi)))
                            .offset(x: 14, y: -6 - phase * 14)
                    }
                }
            }
            .onAppear { if isPet { brain.petCentre = CGPoint(x: frame.midX, y: frame.midY) } }
            .onChange(of: frame) { _, f in if isPet { brain.petCentre = CGPoint(x: f.midX, y: f.midY) } }
        }
    }

    private var asleep: Bool { brain.mood == .sleep }

    private func currentHop() -> Double {
        guard playing else { return 0 }
        MusicPulse.shared.step()
        return Double(MusicPulse.shared.hop)
    }

    /// The eyes move in half-pixel steps towards the finger.
    private func look(from frame: CGRect) -> CGSize {
        guard let finger = brain.finger else { return .zero }
        let dx = finger.x - frame.midX, dy = finger.y - (frame.minY + frame.height * 0.45)
        let far = max(hypot(dx, dy), 1), k = min(1, far / 60)
        return CGSize(width: (dx / far * k * 4).rounded() / 2, height: (dy / far * k * 3).rounded() / 2)
    }

    private func draw(in context: GraphicsContext, unit: CGFloat, t: Double, look: CGSize, held: Bool) {
        func px(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: Color) {
            context.fill(Path(CGRect(x: x * unit, y: y * unit, width: w * unit, height: h * unit)),
                         with: .color(color), style: FillStyle(antialiased: false))
        }
        let calm = UIAccessibility.isReduceMotionEnabled
        let pace = held ? 0.16 : 0.5
        let step = (playing || held) && !calm ? (t / pace).truncatingRemainder(dividingBy: 1) >= 0.5 : nil
        let clay = Color.clawdClay, leg = Color(hex: "B85C3F")!, ink = Color(hex: "191817")!
        for x in [4.0, 11] { px(x, 11, 1, step == true ? 1 : 2, leg) }
        for x in [6.0, 13] { px(x, 11, 1, step == false ? 1 : 2, leg) }
        px(3, 3, 12, 8, clay)
        let arm = held ? 5.0 : 7
        px(1, arm, 2, 2, clay)
        px(15, arm, 2, 2, clay)

        let ex = look.width / 3.5, ey = look.height / 3.5   // the look is in points of a 63 pt Clawd
        for x in [5.0 + ex, 12 + ex] {
            switch brain.mood {
            case .fine:
                let blink = !calm && t.truncatingRemainder(dividingBy: 5.2) > 5.08
                px(x, (blink ? 6 : 5) + ey, 1, blink ? 0.3 : 2, ink)
            case .sleep:
                px(x - 0.5, 6.5, 2, 0.5, ink)
            case .love:
                let pink = Color(hex: "FFE3D6")!
                px(x - 1, 4.5, 1, 1, pink); px(x + 1, 4.5, 1, 1, pink); px(x - 1, 5.5, 3, 1, pink); px(x, 6.5, 1, 1, pink)
            case .dizzy:
                px(x - 1, 4.5, 1, 1, ink); px(x + 1, 4.5, 1, 1, ink); px(x, 5.5, 1, 1, ink)
                px(x - 1, 6.5, 1, 1, ink); px(x + 1, 6.5, 1, 1, ink)
            }
        }
        if playing {
            let band = Color.clawdCream, cup = Color(hex: "E8E4D8")!
            px(3, 2, 12, 1, band); px(2, 3, 1, 1, band); px(15, 3, 1, 1, band)
            px(1, 4, 2, 3, cup); px(15, 4, 2, 3, cup)
        }
    }
}

// MARK: - Look

extension Color {
    static let clawdClay = Color(red: 217 / 255, green: 119 / 255, blue: 87 / 255)
    static let clawdCream = Color(red: 250 / 255, green: 249 / 255, blue: 245 / 255)
    static let clawdInk = Color(red: 31 / 255, green: 30 / 255, blue: 28 / 255)
    static let clawdSurface = Color(red: 47 / 255, green: 45 / 255, blue: 41 / 255)
}

/// A rectangle with corners made of little steps.
struct PixelCorners: Shape {
    var step: CGFloat = 4

    func path(in r: CGRect) -> Path {
        let s = min(step, min(r.width, r.height) / 5)
        var path = Path()
        path.addRect(CGRect(x: r.minX + 2 * s, y: r.minY, width: r.width - 4 * s, height: r.height))
        // no overlaps, so see-through fills stay even
        for (inset, top, height) in [(s, s, s), (0, 2 * s, r.height - 4 * s), (s, r.height - 2 * s, s)] as [(CGFloat, CGFloat, CGFloat)] {
            path.addRect(CGRect(x: r.minX + inset, y: r.minY + top, width: 2 * s - inset, height: height))
            path.addRect(CGRect(x: r.maxX - 2 * s, y: r.minY + top, width: 2 * s - inset, height: height))
        }
        return path
    }
}

struct ClawdBackground: View {
    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.clawdInk
                EllipticalGradient(colors: [Color.clawdClay.opacity(0.3), .clear],
                                   center: UnitPoint(x: 0.5, y: 1.15), startRadiusFraction: 0, endRadiusFraction: 0.75)
                Canvas { context, size in
                    var dots = Path()
                    for x in stride(from: 11.0, to: size.width, by: 22) {
                        for y in stride(from: 11.0, to: size.height, by: 22) {
                            dots.addEllipse(in: CGRect(x: x - 1, y: y - 1, width: 2, height: 2))
                        }
                    }
                    context.fill(dots, with: .color(.clawdCream.opacity(0.05)))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}
