import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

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

    struct Graffiti: Identifiable, Equatable {
        let id = UUID()
        let word: String
        let mult: Double
        let amount: Int
        let tilt: Double
        let color: Color
    }

    private let rows = 10
    private let dropTime = 2.2
    private let autoInterval = 0.4
    private let holdTime = 3.0

    @ObservedObject private var style = PlinkoStyle.shared
    @State private var bet = 10
    @State private var risk: Risk = .medium
    @State private var balls: [Ball] = []
    @State private var hits: [Double] = []
    @State private var flash: Int?
    @State private var note: String?

    // auto drop
    @State private var auto = false
    @State private var autoTask: Task<Void, Never>?
    @State private var pressing = false
    @State private var holdFired = false
    @State private var holdTask: Task<Void, Never>?
    @State private var holdProgress: CGFloat = 0
    @State private var holdHint = false

    // big win
    @State private var shakes: CGFloat = 0
    @State private var graffiti: Graffiti?

    @State private var showThemes = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(spacing: 12) {
                HStack {
                    BackArrow(action: onBack)
                    Spacer()
                    Button {
                        hapticTap()
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { showThemes = true }
                    } label: {
                        Image(systemName: "paintpalette.fill")
                            .font(.title3.weight(.semibold))
                            .frame(width: 44, height: 44)
                            .themedSurface(cornerRadius: 22)
                    }
                    .buttonStyle(PlopButtonStyle())
                }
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
                    .background { PlinkoBoardBackground(style: style) }
                    .overlay {
                        if let g = graffiti {
                            GraffitiTag(tag: g)
                                .id(g.id)
                                .transition(.scale(scale: 1.8).combined(with: .opacity))
                                .allowsHitTesting(false)
                        }
                    }
                    .modifier(PlinkoShake(animatableData: shakes))

                Spacer(minLength: 0)
                if let note {
                    Text(note)
                        .font(.system(.subheadline, design: .serif).italic())
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .transition(.opacity)
                }
                HStack(spacing: 6) {
                    Text("risk").font(.caption).foregroundStyle(.secondary)
                    ForEach(Risk.allCases, id: \.self) { r in
                        OptionPill(title: r.name, selected: risk == r) { risk = r }
                    }
                    Spacer()
                }
                .disabled(auto)
                .opacity(auto ? 0.55 : 1)
                BetBar(bet: $bet, disabled: auto)
                dropButton
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)

            if showThemes {
                PlinkoThemesPanel(style: style) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { showThemes = false }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                .zIndex(2)
            }
        }
        .onDisappear { stopAuto(feedback: false) }
    }

    // MARK: Drop button (tap = drop, hold 3 s = auto drop, tap again = stop)

    private var dropButton: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return ZStack {
            if auto {
                LiquidGlassBackground(cornerRadius: 16, tint: .green, strong: true)
                shape.fill(Color.green.opacity(0.18))
            } else {
                Color.clear.themedSurface(cornerRadius: 16)
                GeometryReader { geo in
                    shape.fill(Color.green.opacity(0.4))
                        .frame(width: geo.size.width * holdProgress)
                }
                .clipShape(shape)
                .allowsHitTesting(false)
            }
            Label(auto ? "auto drop · tap to stop" : (holdHint ? "keep holding for auto…" : "Drop"),
                  systemImage: auto ? "arrow.triangle.2.circlepath" : "arrow.down.circle.fill")
                .font(.body.weight(.semibold))
                .foregroundStyle(auto ? Color.white : Color.primary)
                .symbolEffect(.pulse, isActive: auto)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 52)
        .contentShape(shape)
        .shadow(color: .green.opacity(auto ? 0.55 : 0), radius: 14)
        .scaleEffect(pressing ? 0.96 : 1)
        .animation(.spring(response: 0.25, dampingFraction: 0.6), value: pressing)
        .animation(.easeInOut(duration: 0.35), value: auto)
        .opacity(!auto && balls.count >= 10 ? 0.55 : 1)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in pressBegan() }
                .onEnded { _ in pressEnded() }
        )
    }

    private func pressBegan() {
        guard !pressing else { return }
        pressing = true
        holdFired = false
        guard !auto else { return }
        holdTask = Task {
            // a normal tap shouldn't flash the hold bar, so it starts a moment later
            await delay(0.35)
            guard !Task.isCancelled, pressing, !auto else { return }
            holdHint = true
            withAnimation(.linear(duration: holdTime - 0.35)) { holdProgress = 1 }
            await delay(holdTime - 0.35)
            guard !Task.isCancelled, pressing, !auto else { return }
            holdFired = true
            startAuto()
        }
    }

    private func pressEnded() {
        pressing = false
        holdTask?.cancel()
        holdTask = nil
        holdHint = false
        withAnimation(.easeOut(duration: 0.2)) { holdProgress = 0 }
        if holdFired { return }
        if auto {
            stopAuto(feedback: true)
        } else {
            drop()
        }
    }

    private func startAuto() {
        hapticNote(.success)
        withAnimation { note = "auto drop on. tap drop to stop." }
        auto = true
        holdHint = false
        holdProgress = 0
        autoTask?.cancel()
        autoTask = Task {
            while !Task.isCancelled && auto {
                if balls.count < 10 {
                    if !drop() {
                        stopAuto(feedback: true)
                        withAnimation { note = "out of coins. auto drop stopped." }
                        break
                    }
                }
                await delay(autoInterval)
            }
        }
    }

    private func stopAuto(feedback: Bool) {
        guard auto else { return }
        auto = false
        autoTask?.cancel()
        autoTask = nil
        if feedback {
            hapticTap(.medium)
            withAnimation { note = nil }
        }
    }

    // MARK: Board

    private var board: some View {
        let ballArt = PlinkoArt(look: style.look(.balls), image: style.artImage(.balls))
        let pinArt = PlinkoArt(look: style.look(.pins), image: style.artImage(.pins))
        let rows = self.rows
        let dropTime = self.dropTime
        let table = risk.table
        let balls = self.balls
        let flash = self.flash
        return TimelineView(.animation(paused: balls.isEmpty)) { timeline in
            Canvas { ctx, size in
                let spacing = (size.width - 20) / CGFloat(rows + 1)
                let top: CGFloat = 26
                let rowH = (size.height - top - 54) / CGFloat(rows)
                let cx = size.width / 2
                // pins
                let pinR: CGFloat = pinArt.isPicture ? 4.5 : 3
                let pinOrb = pinArt.resolve(in: ctx, radius: pinR)
                for r in 0..<rows {
                    for i in 0...r {
                        let x = cx + (CGFloat(i) - CGFloat(r) / 2) * spacing
                        let y = top + CGFloat(r) * rowH
                        pinOrb.draw(in: ctx, at: CGPoint(x: x, y: y), radius: pinR, hue: Double(r) / Double(rows))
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
                let ballR: CGFloat = 7
                let ballOrb = ballArt.resolve(in: ctx, radius: ballR)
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
                    ballOrb.draw(in: ctx, at: CGPoint(x: x, y: y), radius: ballR, hue: Double(ball.path.count % 7) / 7)
                }
            }
        }
    }

    // MARK: Game logic

    @discardableResult
    private func drop() -> Bool {
        guard balls.count < 10 else { return true }
        guard Economy.shared.bet(bet, game: "Plinko") else { return false }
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
            if k == 0 || k == n { bigWin(mult: m, amount: total) }
            withAnimation(.spring(response: 0.2, dampingFraction: 0.5)) { flash = k }
            await delay(0.25)
            withAnimation { if flash == k { flash = nil } }
        }
        return true
    }

    /// Far left / far right slot: the board shakes and a graffiti tag gets sprayed on it.
    private func bigWin(mult: Double, amount: Int) {
        hapticNote(.success)
        hapticTap(.heavy)
        withAnimation(.linear(duration: 0.6)) { shakes += 1 }
        let words = ["BIG WIN", "DÖNER TIME", "SHEESH", "JACKPOT", "ZWIEBEL!!", "GG EZ", "RICH ♿", "LET'S GO"]
        let colors: [Color] = [.green, .pink, .yellow, .cyan, .orange, .purple, .mint]
        let tag = Graffiti(word: words.randomElement() ?? "BIG WIN",
                           mult: mult, amount: amount,
                           tilt: Double.random(in: -12 ... -4) * (Bool.random() ? 1 : -0.6),
                           color: colors.randomElement() ?? .green)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) { graffiti = tag }
        Task {
            await delay(2.4)
            withAnimation(.easeOut(duration: 0.5)) { if graffiti?.id == tag.id { graffiti = nil } }
        }
    }
}

// MARK: - Shake

private struct PlinkoShake: GeometryEffect {
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        let fade = 1 - (animatableData - floor(animatableData))
        let x = sin(animatableData * .pi * 8) * 7 * fade
        let y = sin(animatableData * .pi * 10) * 3 * fade
        return ProjectionTransform(CGAffineTransform(translationX: x, y: y))
    }
}

// MARK: - Graffiti

private struct GraffitiTag: View {
    let tag: PlinkoGame.Graffiti
    @State private var drip: CGFloat = 0
    @State private var dots: [CGPoint] = []

    var body: some View {
        VStack(spacing: 2) {
            Text(tag.word)
                .font(.custom("MarkerFelt-Wide", size: 46))
                .foregroundStyle(LinearGradient(colors: [tag.color, .white, tag.color],
                                                startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: .black.opacity(0.9), radius: 0, x: 3, y: 3)
                .shadow(color: tag.color.opacity(0.9), radius: 16)
                .overlay(alignment: .bottom) { drips }
            CoinGlyph.text("\(String(format: "%g", tag.mult))× · +\(tag.amount.formatted()) 🪙", size: 20)
                .font(.custom("MarkerFelt-Thin", size: 22))
                .foregroundStyle(.white)
                .shadow(color: .black, radius: 0, x: 2, y: 2)
                .shadow(color: tag.color.opacity(0.8), radius: 10)
        }
        .padding(30)
        .background {
            Canvas { ctx, size in
                for p in dots {
                    let r = 1 + (p.x * 13 + p.y * 7).truncatingRemainder(dividingBy: 2.5)
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x * size.width - r, y: p.y * size.height - r, width: r * 2, height: r * 2)),
                             with: .color(tag.color.opacity(0.7)))
                }
            }
        }
        .rotationEffect(.degrees(tag.tilt))
        .onAppear {
            dots = (0..<70).map { _ in
                let a = Double.random(in: 0 ..< 2 * .pi)
                let d = Double.random(in: 0.25...0.5)
                return CGPoint(x: 0.5 + cos(a) * d, y: 0.5 + sin(a) * d * 0.8)
            }
            withAnimation(.easeIn(duration: 1.6)) { drip = 1 }
        }
    }

    private var drips: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(0..<6, id: \.self) { i in
                let len: CGFloat = [14, 26, 9, 32, 18, 12][i]
                Capsule()
                    .fill(tag.color.opacity(0.85))
                    .frame(width: i % 2 == 0 ? 4 : 3, height: 4 + len * drip)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .alignmentGuide(.bottom) { $0[.top] + 6 }
        .padding(.horizontal, 12)
    }
}

// MARK: - Themes: what can be changed

enum PlinkoPart: String, CaseIterable, Identifiable {
    case background, balls, pins
    var id: String { rawValue }
    var title: String {
        switch self {
        case .background: return "Background"
        case .balls: return "Balls"
        case .pins: return "Pins"
        }
    }
    var icon: String {
        switch self {
        case .background: return "rectangle.fill"
        case .balls: return "circle.fill"
        case .pins: return "circle.grid.3x3.fill"
        }
    }
    var defaultLook: PlinkoLook {
        switch self {
        case .background: return .preset("classic")
        case .balls: return .preset("gold")
        case .pins: return .preset("white")
        }
    }
    var presets: [(id: String, name: String)] {
        switch self {
        case .background: return PlinkoPresets.backgrounds
        case .balls: return PlinkoPresets.balls
        case .pins: return PlinkoPresets.pins
        }
    }
}

enum PlinkoLook: Equatable {
    case preset(String)
    case glass(String)
    case image

    init?(raw: String) {
        if raw == "image" { self = .image; return }
        let parts = raw.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        switch parts[0] {
        case "preset": self = .preset(parts[1])
        case "glass": self = .glass(parts[1])
        default: return nil
        }
    }

    var raw: String {
        switch self {
        case .preset(let id): return "preset:\(id)"
        case .glass(let hex): return "glass:\(hex)"
        case .image: return "image"
        }
    }
}

enum PlinkoPresets {
    static let backgrounds: [(id: String, name: String)] = [
        ("classic", "Classic"), ("neon", "Neon night"), ("sunset", "Sunset"), ("ocean", "Ocean"),
        ("doner", "Döner shop"), ("space", "Space"), ("casino", "Casino felt"), ("candy", "Candy")
    ]
    static let balls: [(id: String, name: String)] = [
        ("gold", "Gold"), ("silver", "Silver"), ("neon", "Neon pink"), ("fire", "Fire"), ("ice", "Ice"),
        ("eight", "8-ball"), ("rainbow", "Rainbow"), ("coin", "♿ coin"), ("onion", "Onion"), ("doner", "Döner")
    ]
    static let pins: [(id: String, name: String)] = [
        ("white", "White"), ("gold", "Gold"), ("neon", "Neon"), ("red", "Red"), ("rainbow", "Rainbow"),
        ("onion", "Onion"), ("star", "Stars"), ("chili", "Chili")
    ]
}

// MARK: - Themes: store (UserDefaults + pictures in Application Support)

@MainActor
final class PlinkoStyle: ObservableObject {
    static let shared = PlinkoStyle()

    @Published private var looks: [String: String] = [:]
    @Published private var images: [String: UIImage] = [:]

    private init() {
        for part in PlinkoPart.allCases {
            if let raw = UserDefaults.standard.string(forKey: Self.key(part)) { looks[part.rawValue] = raw }
            if let image = UIImage(contentsOfFile: Self.url(part).path) { images[part.rawValue] = image }
        }
    }

    private static func key(_ part: PlinkoPart) -> String { "plinko.look.\(part.rawValue)" }

    private static func url(_ part: PlinkoPart) -> URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(part == .background ? "plinko-background.jpg" : "plinko-\(part.rawValue).png")
    }

    func look(_ part: PlinkoPart) -> PlinkoLook {
        guard let look = looks[part.rawValue].flatMap(PlinkoLook.init(raw:)) else { return part.defaultLook }
        if look == .image && images[part.rawValue] == nil { return part.defaultLook }
        return look
    }

    func set(_ part: PlinkoPart, _ look: PlinkoLook) {
        looks[part.rawValue] = look.raw
        UserDefaults.standard.set(look.raw, forKey: Self.key(part))
    }

    func image(_ part: PlinkoPart) -> UIImage? { images[part.rawValue] }

    /// The picture the board draws for balls or pins: your own picture, or the ♿ coin preset.
    func artImage(_ part: PlinkoPart) -> Image? {
        switch look(part) {
        case .image: return images[part.rawValue].map { Image(uiImage: $0) }
        case .preset("coin"): return Image(uiImage: CoinGlyph.image(28))
        default: return nil
        }
    }

    func setImage(_ part: PlinkoPart, data: Data) {
        let isBackground = part == .background
        guard let image = ImageTools.downsample(data: data, maxPixel: isBackground ? 1600 : 240) else { return }
        let encoded = isBackground ? image.jpegData(compressionQuality: 0.88) : image.pngData()
        guard let encoded else { return }
        try? encoded.write(to: Self.url(part), options: .atomic)
        images[part.rawValue] = image
        set(part, .image)
    }

    func setImage(_ part: PlinkoPart, url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        if let data = try? Data(contentsOf: url) { setImage(part, data: data) }
    }

    func name(_ part: PlinkoPart) -> String {
        switch look(part) {
        case .preset(let id): return part.presets.first { $0.id == id }?.name ?? "Classic"
        case .glass(let hex): return "Glass · " + (ThemeStore.glassPresets.first { $0.hex == hex }?.name ?? "Clear")
        case .image: return "Your picture"
        }
    }
}

// MARK: - Themes: drawing balls and pins

/// A look plus the picture it needs, copied out of the store so the Canvas can use it.
struct PlinkoArt {
    let look: PlinkoLook
    let image: Image?

    var isPicture: Bool { image != nil }

    func resolve(in ctx: GraphicsContext, radius r: CGFloat) -> PlinkoOrb {
        if let image { return .picture(ctx.resolve(image)) }
        switch look {
        case .glass(let hex):
            return .glass(Color(hex: hex) ?? .white)
        case .image:
            return .sphere([.white, Color(white: 0.7)], glow: nil)
        case .preset(let id):
            func emoji(_ s: String) -> PlinkoOrb {
                .emoji(ctx.resolve(Text(s).font(.system(size: r * 2.3))))
            }
            switch id {
            case "gold": return .sphere([Color(red: 1, green: 0.93, blue: 0.6), Color(red: 1, green: 0.78, blue: 0.2), Color(red: 0.75, green: 0.5, blue: 0.05)], glow: nil)
            case "silver": return .sphere([.white, Color(white: 0.78), Color(white: 0.45)], glow: nil)
            case "neon": return .sphere([.white, Color(red: 1, green: 0.3, blue: 0.75), Color(red: 0.75, green: 0, blue: 0.5)], glow: Color(red: 1, green: 0.2, blue: 0.7))
            case "fire": return .sphere([Color(red: 1, green: 0.95, blue: 0.5), .orange, .red], glow: .orange)
            case "ice": return .sphere([.white, Color(red: 0.7, green: 0.92, blue: 1), Color(red: 0.25, green: 0.6, blue: 0.95)], glow: Color(red: 0.6, green: 0.9, blue: 1))
            case "eight": return .eightBall
            case "rainbow": return .rainbow
            case "onion": return emoji("🧅")
            case "doner": return emoji("🥙")
            case "star": return emoji("⭐️")
            case "chili": return emoji("🌶️")
            case "white": return .sphere([.white, Color(white: 0.85)], glow: nil)
            case "red": return .sphere([Color(red: 1, green: 0.6, blue: 0.6), .red, Color(red: 0.55, green: 0, blue: 0)], glow: .red)
            default: return .sphere([.white, Color(white: 0.8)], glow: nil)
            }
        }
    }
}

enum PlinkoOrb {
    case sphere([Color], glow: Color?)
    case glass(Color)
    case emoji(GraphicsContext.ResolvedText)
    case picture(GraphicsContext.ResolvedImage)
    case eightBall
    case rainbow

    func draw(in ctx: GraphicsContext, at p: CGPoint, radius r: CGFloat, hue: Double) {
        let rect = CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)
        let circle = Path(ellipseIn: rect)
        let light = CGPoint(x: p.x - r * 0.35, y: p.y - r * 0.4)
        switch self {
        case .sphere(let colors, let glow):
            if let glow {
                ctx.fill(Path(ellipseIn: rect.insetBy(dx: -r * 0.8, dy: -r * 0.8)),
                         with: .radialGradient(Gradient(colors: [glow.opacity(0.55), glow.opacity(0)]),
                                               center: p, startRadius: r * 0.5, endRadius: r * 1.8))
            }
            ctx.fill(circle, with: .radialGradient(Gradient(colors: colors), center: light, startRadius: 0, endRadius: r * 1.6))
        case .glass(let tint):
            ctx.fill(Path(ellipseIn: rect.insetBy(dx: -r * 0.6, dy: -r * 0.6)),
                     with: .radialGradient(Gradient(colors: [tint.opacity(0.45), tint.opacity(0)]),
                                           center: p, startRadius: r * 0.6, endRadius: r * 1.6))
            ctx.fill(circle, with: .radialGradient(Gradient(colors: [tint.opacity(0.25), tint.opacity(0.75)]),
                                                   center: p, startRadius: 0, endRadius: r))
            let shine = CGRect(x: p.x - r * 0.62, y: p.y - r * 0.72, width: r * 0.9, height: r * 0.6)
            ctx.fill(Path(ellipseIn: shine), with: .color(.white.opacity(0.75)))
            ctx.stroke(circle, with: .color(.white.opacity(0.6)), lineWidth: max(0.6, r * 0.12))
        case .emoji(let text):
            ctx.draw(text, at: p)
        case .picture(let image):
            var clipped = ctx
            clipped.clip(to: circle)
            let s = image.size
            let scale = max(rect.width / max(s.width, 1), rect.height / max(s.height, 1))
            let w = s.width * scale, h = s.height * scale
            clipped.draw(image, in: CGRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h))
            ctx.stroke(circle, with: .color(.white.opacity(0.35)), lineWidth: 0.6)
        case .eightBall:
            ctx.fill(circle, with: .radialGradient(Gradient(colors: [Color(white: 0.45), .black]), center: light, startRadius: 0, endRadius: r * 1.5))
            let dot = r * 0.5
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - dot, y: p.y - dot, width: dot * 2, height: dot * 2)), with: .color(.white))
            if r > 5 {
                ctx.draw(Text("8").font(.system(size: r * 0.7, weight: .black, design: .rounded)).foregroundColor(.black), at: p)
            }
        case .rainbow:
            let c = Color(hue: hue, saturation: 0.75, brightness: 1)
            ctx.fill(Path(ellipseIn: rect.insetBy(dx: -r * 0.6, dy: -r * 0.6)),
                     with: .radialGradient(Gradient(colors: [c.opacity(0.5), c.opacity(0)]), center: p, startRadius: r * 0.5, endRadius: r * 1.6))
            ctx.fill(circle, with: .radialGradient(Gradient(colors: [.white, c]), center: light, startRadius: 0, endRadius: r * 1.4))
        }
    }
}

// MARK: - Themes: board background

private struct PlinkoBoardBackground: View {
    @ObservedObject var style: PlinkoStyle
    var cornerRadius: CGFloat = 24

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        switch style.look(.background) {
        case .preset("classic"):
            Color.clear.themedSurface(cornerRadius: cornerRadius)
        case .preset(let id):
            PlinkoBackdrop(id: id)
                .clipShape(shape)
                .overlay(shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        case .glass(let hex):
            PlinkoGlassBackdrop(tint: hex == "FFFFFF" ? nil : Color(hex: hex), cornerRadius: cornerRadius)
        case .image:
            if let image = style.image(.background) {
                Color.clear
                    .overlay { Image(uiImage: image).resizable().scaledToFill() }
                    .overlay(Color.black.opacity(0.3))
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
            } else {
                Color.clear.themedSurface(cornerRadius: cornerRadius)
            }
        }
    }
}

/// Coloured Liquid Glass, like the home screen's glass theme: soft colour blobs under real glass.
private struct PlinkoGlassBackdrop: View {
    let tint: Color?
    let cornerRadius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let c = tint ?? .white
        ZStack {
            ZStack {
                Circle().fill(c).frame(width: 220).offset(x: -90, y: -110)
                Circle().fill(c.opacity(0.6)).frame(width: 200).offset(x: 100, y: 30)
                Circle().fill(c.opacity(0.85)).frame(width: 180).offset(x: -40, y: 150)
            }
            .blur(radius: 50)
            .opacity(tint == nil ? 0.25 : 0.7)
            .clipShape(shape)
            LiquidGlassBackground(cornerRadius: cornerRadius, tint: tint, strong: true)
        }
    }
}

/// The preset backgrounds.
private struct PlinkoBackdrop: View {
    let id: String

    var body: some View {
        switch id {
        case "neon":
            ZStack {
                LinearGradient(colors: [Color(hex: "1A0033")!, Color(hex: "05000F")!], startPoint: .top, endPoint: .bottom)
                Canvas { ctx, size in
                    var x: CGFloat = 0
                    while x <= size.width {
                        ctx.stroke(Path { $0.move(to: CGPoint(x: x, y: 0)); $0.addLine(to: CGPoint(x: x, y: size.height)) },
                                   with: .color(Color(hex: "FF2BD6")!.opacity(0.22)), lineWidth: 1)
                        x += 26
                    }
                    var y: CGFloat = 0
                    while y <= size.height {
                        ctx.stroke(Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: size.width, y: y)) },
                                   with: .color(Color(hex: "00E5FF")!.opacity(0.18)), lineWidth: 1)
                        y += 26
                    }
                }
            }
        case "sunset":
            ZStack {
                LinearGradient(colors: [Color(hex: "FF9A3C")!, Color(hex: "FF4E7A")!, Color(hex: "4B1F78")!],
                               startPoint: .top, endPoint: .bottom)
                Circle().fill(Color(hex: "FFE08A")!).frame(width: 140).blur(radius: 18).offset(y: -60).opacity(0.7)
                Color.black.opacity(0.18)
            }
        case "ocean":
            ZStack {
                LinearGradient(colors: [Color(hex: "0B8793")!, Color(hex: "1D2B64")!], startPoint: .top, endPoint: .bottom)
                SpeckleLayer(count: 26, seed: 3, color: .white, sizes: 3...12, opacity: 0.12, filled: false)
            }
        case "doner":
            ZStack {
                LinearGradient(colors: [Color(hex: "8A4A22")!, Color(hex: "2B1408")!], startPoint: .top, endPoint: .bottom)
                Canvas { ctx, size in
                    let t = ctx.resolve(Text("🥙").font(.system(size: 22)))
                    var row = 0
                    var y: CGFloat = 20
                    while y < size.height {
                        var x: CGFloat = row % 2 == 0 ? 20 : 50
                        while x < size.width {
                            ctx.draw(t, at: CGPoint(x: x, y: y))
                            x += 60
                        }
                        y += 48
                        row += 1
                    }
                }
                .opacity(0.13)
            }
        case "space":
            ZStack {
                LinearGradient(colors: [Color(hex: "0B0B2B")!, .black], startPoint: .top, endPoint: .bottom)
                Circle().fill(Color.purple).frame(width: 180).blur(radius: 60).offset(x: 80, y: -90).opacity(0.45)
                SpeckleLayer(count: 90, seed: 11, color: .white, sizes: 0.8...2.4, opacity: 0.85, filled: true)
            }
        case "casino":
            ZStack {
                RadialGradient(colors: [Color(hex: "1F8A45")!, Color(hex: "0A3318")!], center: .center, startRadius: 10, endRadius: 260)
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color(hex: "E8C25A")!.opacity(0.7), lineWidth: 2)
                    .padding(6)
            }
        case "candy":
            ZStack {
                LinearGradient(colors: [Color(hex: "FF9ACB")!, Color(hex: "B39DFF")!, Color(hex: "8EF0D0")!],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Color.black.opacity(0.25)
            }
        default:
            Color.white.opacity(0.08)
        }
    }
}

/// Stars or bubbles at fixed, seeded places.
private struct SpeckleLayer: View {
    let count: Int
    let seed: UInt64
    let color: Color
    let sizes: ClosedRange<CGFloat>
    let opacity: Double
    let filled: Bool

    var body: some View {
        Canvas { ctx, size in
            var s = seed &* 6364136223846793005 &+ 1442695040888963407
            func next() -> CGFloat {
                s = s &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat((s >> 33) % 10_000) / 10_000
            }
            for _ in 0..<count {
                let x = next() * size.width, y = next() * size.height
                let d = sizes.lowerBound + next() * (sizes.upperBound - sizes.lowerBound)
                let path = Path(ellipseIn: CGRect(x: x - d / 2, y: y - d / 2, width: d, height: d))
                if filled {
                    ctx.fill(path, with: .color(color.opacity(opacity * Double(0.4 + next() * 0.6))))
                } else {
                    ctx.stroke(path, with: .color(color.opacity(opacity * 2)), lineWidth: 1)
                    ctx.fill(path, with: .color(color.opacity(opacity)))
                }
            }
        }
    }
}

// MARK: - Themes panel

private struct PlinkoThemesPanel: View {
    @ObservedObject var style: PlinkoStyle
    let onClose: () -> Void
    @State private var open: PlinkoPart? = .background

    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)
            VStack(spacing: 14) {
                HStack {
                    Text("themes")
                        .font(.system(size: 26, weight: .light, design: .serif).italic())
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.headline)
                            .frame(width: 36, height: 36)
                            .background(Color.white.opacity(0.1), in: Circle())
                    }
                    .buttonStyle(PlopButtonStyle())
                }
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 10) {
                        ForEach(PlinkoPart.allCases) { part in
                            PlinkoThemeSection(part: part, style: style, open: open == part) {
                                hapticTap()
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                    open = open == part ? nil : part
                                }
                            }
                        }
                    }
                    .padding(.bottom, 6)
                }
            }
            .padding(18)
            .frame(maxHeight: 620)
            .themedSurface(cornerRadius: 28)
            .padding(.horizontal, 14)
            .padding(.vertical, 40)
        }
    }
}

private struct PlinkoThemeSection: View {
    let part: PlinkoPart
    @ObservedObject var style: PlinkoStyle
    let open: Bool
    let toggle: () -> Void
    @State private var photoItem: PhotosPickerItem?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: toggle) {
                HStack(spacing: 12) {
                    preview(style.look(part))
                        .frame(width: 34, height: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(part.title).font(.body.weight(.semibold))
                        Text(style.name(part)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if open {
                Text("presets").font(.caption).foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 70), spacing: 8)], spacing: 10) {
                    ForEach(part.presets, id: \.id) { preset in
                        let look = PlinkoLook.preset(preset.id)
                        Button {
                            hapticTap()
                            style.set(part, look)
                        } label: {
                            VStack(spacing: 5) {
                                preview(look)
                                    .frame(width: 46, height: 46)
                                    .overlay(selectedRing(style.look(part) == look))
                                Text(preset.name)
                                    .font(.system(size: 11, weight: .medium))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                        }
                        .buttonStyle(PlopButtonStyle())
                    }
                }

                Text("liquid glass").font(.caption).foregroundStyle(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        glassChip(name: "Clear", hex: "FFFFFF", color: nil)
                        ForEach(ThemeStore.glassPresets, id: \.hex) { p in
                            glassChip(name: p.name, hex: p.hex, color: Color(hex: p.hex))
                        }
                    }
                    .padding(4)
                }

                HStack(spacing: 10) {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label("Photos", systemImage: "photo.on.rectangle")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    Button {
                        Importer.shared.present(types: [.image]) { urls in
                            if let url = urls.first { style.setImage(part, url: url) }
                        }
                    } label: {
                        Label("Files", systemImage: "folder")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
                .buttonStyle(.plain)
                .font(.subheadline.weight(.semibold))

                if style.image(part) != nil, style.look(part) != .image {
                    Button {
                        hapticTap()
                        style.set(part, .image)
                    } label: {
                        Label("Use my picture again", systemImage: "arrow.uturn.backward")
                            .font(.footnote.weight(.semibold))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    style.setImage(part, data: data)
                }
                photoItem = nil
            }
        }
    }

    private func selectedRing(_ on: Bool) -> some View {
        Group {
            if part == .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.primary, lineWidth: on ? 2 : 0)
            } else {
                Circle().stroke(Color.primary, lineWidth: on ? 2 : 0)
            }
        }
    }

    private func glassChip(name: String, hex: String, color: Color?) -> some View {
        let look = PlinkoLook.glass(hex)
        let selected = style.look(part) == look
        return Button {
            hapticTap()
            style.set(part, look)
        } label: {
            LiquidGlassBackground(cornerRadius: 17, tint: color, strong: true)
                .frame(width: 34, height: 34)
                .padding(3)
                .overlay(Circle().stroke(Color.primary, lineWidth: selected ? 2 : 0))
                .scaleEffect(selected ? 1.08 : 1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
    }

    /// Small preview of a look, drawn the same way the board draws it.
    @ViewBuilder
    private func preview(_ look: PlinkoLook) -> some View {
        if part == .background {
            PlinkoLookPreview(look: look, image: style.image(.background))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        } else {
            let image: Image? = {
                switch look {
                case .image: return style.image(part).map { Image(uiImage: $0) }
                case .preset("coin"): return Image(uiImage: CoinGlyph.image(28))
                default: return nil
                }
            }()
            let art = PlinkoArt(look: look, image: image)
            Canvas { ctx, size in
                let r = min(size.width, size.height) * 0.3
                let orb = art.resolve(in: ctx, radius: r)
                orb.draw(in: ctx, at: CGPoint(x: size.width / 2, y: size.height / 2), radius: r, hue: 0.9)
            }
            .background(Color.black.opacity(0.35), in: Circle())
        }
    }
}

private struct PlinkoLookPreview: View {
    let look: PlinkoLook
    let image: UIImage?

    var body: some View {
        switch look {
        case .preset("classic"):
            Color.white.opacity(0.1)
        case .preset(let id):
            PlinkoBackdrop(id: id)
        case .glass(let hex):
            PlinkoGlassBackdrop(tint: hex == "FFFFFF" ? nil : Color(hex: hex), cornerRadius: 10)
        case .image:
            if let image {
                Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill() }
            } else {
                Color.white.opacity(0.1)
            }
        }
    }
}
