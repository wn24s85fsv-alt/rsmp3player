import SwiftUI
import UIKit

// MARK: - Bosses

struct BossInfo {
    let tier: Int
    let name: String
    let emoji: String
    let hp: Double
    let speed: CGFloat
    let coins: Int
    let xp: Int
    let taunt: String

    static let all: [BossInfo] = [
        BossInfo(tier: 1, name: "The Giant Onion", emoji: "🧅", hp: 900, speed: 1.0, coins: 600, xp: 300,
                 taunt: "I will make you cry."),
        BossInfo(tier: 2, name: "Garlic King", emoji: "🧄", hp: 2200, speed: 1.2, coins: 1800, xp: 800,
                 taunt: "Your breath will never recover."),
        BossInfo(tier: 3, name: "Zwiebel Supreme", emoji: "🧅", hp: 5000, speed: 1.4, coins: 6000, xp: 2000,
                 taunt: "Ohne Zwiebeln? NEVER.")
    ]
}

// MARK: - Game model

@MainActor
final class BossModel: NSObject, ObservableObject {
    enum State { case intro, fighting, won, lost }

    struct Bullet { var p: CGPoint; var v: CGVector; var r: CGFloat; var kind: Int }   // 0 ring, 1 tear, 2 fire
    struct Shot { var p: CGPoint; var v: CGVector; var damage: Double; var laser: Bool }
    struct Minion { var p: CGPoint; var v: CGVector; var hp: Int }
    struct Spark { var p: CGPoint; var v: CGVector; var life: Double; var color: Color }

    @Published private(set) var frame = 0
    @Published private(set) var state = State.intro

    let boss: BossInfo
    var size: CGSize = .zero

    private(set) var bossHP: Double
    private(set) var bossPos = CGPoint.zero
    private(set) var bossFlash = 0.0
    private(set) var player = CGPoint.zero
    private(set) var hearts: Int
    let maxHearts: Int
    private(set) var invulnerable = 0.0
    private(set) var bullets: [Bullet] = []
    private(set) var shots: [Shot] = []
    private(set) var minions: [Minion] = []
    private(set) var sparks: [Spark] = []
    private(set) var time = 0.0
    private(set) var slowUntil = 0.0
    private(set) var tookHit = false
    private(set) var rewardCoins = 0
    private(set) var shake: CGFloat = 0

    let weaponEmoji: String
    private let fireInterval: Double
    private let damage: Double
    private let spread: Int
    private let laser: Bool

    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var fireT = 0.0, aimT = 0.0, ringT = 0.0, spiralT = 0.0, spiralA = 0.0, tearT = 0.0, minionT = 0.0, fireRainT = 0.0

    init(boss: BossInfo) {
        self.boss = boss
        bossHP = boss.hp
        let eco = Economy.shared
        let armor: Int
        switch eco.equipped(.armor) {
        case "armor.shield"?: armor = 1
        case "armor.helmet"?: armor = 2
        case "armor.vest"?: armor = 3
        case "armor.angel"?: armor = 4
        default: armor = 0
        }
        maxHearts = 3 + armor
        hearts = maxHearts
        switch eco.equipped(.weapon) {
        case "weapon.sauce"?: weaponEmoji = "🧴"; fireInterval = 0.22; damage = 16; spread = 1; laser = false
        case "weapon.chili"?: weaponEmoji = "🌶️"; fireInterval = 0.26; damage = 11; spread = 3; laser = false
        case "weapon.ayran"?: weaponEmoji = "🥛"; fireInterval = 0.07; damage = 7; spread = 1; laser = true
        case "weapon.knife"?: weaponEmoji = "🔪"; fireInterval = 0.25; damage = 14; spread = 5; laser = false
        case "weapon.thunder"?: weaponEmoji = "⚡"; fireInterval = 0.2; damage = 15; spread = 7; laser = false
        default: weaponEmoji = "🥙"; fireInterval = 0.22; damage = 10; spread = 1; laser = false
        }
        super.init()
    }

    var phase: Int { bossHP > boss.hp * 0.66 ? 1 : (bossHP > boss.hp * 0.33 ? 2 : 3) }
    var bossSize: CGFloat { boss.tier == 3 ? 170 : 140 }

    func start(in size: CGSize) {
        self.size = size
        bossPos = CGPoint(x: size.width / 2, y: size.height * 0.2)
        player = CGPoint(x: size.width / 2, y: size.height * 0.78)
        stop()
        let link = CADisplayLink(target: self, selector: #selector(step(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
        last = 0
        Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if state == .intro { state = .fighting }
        }
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    func move(by delta: CGSize) {
        guard state == .fighting else { return }
        player.x = min(size.width - 20, max(20, player.x + delta.width * 1.25))
        player.y = min(size.height - 90, max(size.height * 0.38, player.y + delta.height * 1.25))
    }

    // MARK: Items

    func usePotion() {
        guard state == .fighting, hearts < maxHearts, Economy.shared.consume("boss.potion") else { return }
        hearts = min(maxHearts, hearts + 2)
        burst(at: player, color: .green, count: 18)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    func useBomb() {
        guard state == .fighting, Economy.shared.consume("boss.bomb") else { return }
        for b in bullets { burst(at: b.p, color: .white, count: 2) }
        bullets.removeAll()
        for m in minions { burst(at: m.p, color: .yellow, count: 8) }
        minions.removeAll()
        hitBoss(boss.hp * 0.08)
        shake = 14
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
    }

    func useSlow() {
        guard state == .fighting, Economy.shared.consume("boss.slow") else { return }
        slowUntil = time + 6
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
    }

    // MARK: Loop

    @objc private func step(_ link: CADisplayLink) {
        if last == 0 { last = link.timestamp; return }
        let dt = min(1.0 / 30, link.timestamp - last)
        last = link.timestamp
        time += dt
        update(dt)
        frame &+= 1
    }

    private func update(_ dt: Double) {
        let enemyDT = time < slowUntil ? dt * 0.4 : dt
        let s = Double(boss.speed)

        // boss drifts side to side, faster when angry
        let sway = phase == 3 ? 1.6 : 1.0
        bossPos.x = size.width / 2 + sin(time * 0.7 * sway) * (size.width / 2 - bossSize * 0.55)
        bossPos.y = size.height * 0.2 + sin(time * 1.3) * 18
        bossFlash = max(0, bossFlash - dt * 4)
        shake = max(0, shake - CGFloat(dt) * 60)
        invulnerable = max(0, invulnerable - dt)

        // sparks
        for i in sparks.indices {
            sparks[i].p.x += sparks[i].v.dx * dt
            sparks[i].p.y += sparks[i].v.dy * dt
            sparks[i].life -= dt
        }
        sparks.removeAll { $0.life <= 0 }

        guard state == .fighting else { return }

        // player shooting
        fireT -= dt
        if fireT <= 0 {
            fireT = fireInterval
            let speed: CGFloat = laser ? 900 : 620
            for k in 0..<spread {
                let angle = spread == 1 ? 0 : (Double(k) - Double(spread - 1) / 2) * 0.16
                shots.append(Shot(p: CGPoint(x: player.x, y: player.y - 26),
                                  v: CGVector(dx: sin(angle) * speed, dy: -cos(angle) * speed),
                                  damage: damage, laser: laser))
            }
        }
        for i in shots.indices {
            shots[i].p.x += shots[i].v.dx * dt
            shots[i].p.y += shots[i].v.dy * dt
        }

        // attacks
        let p = phase
        aimT -= enemyDT
        if aimT <= 0 {
            aimT = (p == 1 ? 1.1 : (p == 2 ? 0.9 : 0.7)) / s
            let count = p == 1 ? 1 : (p == 2 ? 3 : 5)
            let base = atan2(player.y - bossPos.y, player.x - bossPos.x)
            for k in 0..<count {
                let a = base + (Double(k) - Double(count - 1) / 2) * 0.22
                fire(a, speed: 230 * s, kind: 2, r: 8)
            }
        }
        ringT -= enemyDT
        if ringT <= 0 {
            ringT = 2.8 / s
            let n = p == 1 ? 12 : (p == 2 ? 16 : 22)
            let offset = Double.random(in: 0..<(2 * .pi))
            for k in 0..<n { fire(offset + Double(k) / Double(n) * 2 * .pi, speed: 150 * s, kind: 0, r: 9) }
        }
        if p >= 2 {
            spiralT -= enemyDT
            if spiralT <= 0 {
                spiralT = (p == 2 ? 0.12 : 0.08) / s
                spiralA += 0.38
                fire(spiralA, speed: 170 * s, kind: 0, r: 7)
                if p == 3 { fire(spiralA + .pi, speed: 170 * s, kind: 0, r: 7) }
            }
            tearT -= enemyDT
            if tearT <= 0 {
                tearT = (p == 2 ? 0.45 : 0.3) / s
                bullets.append(Bullet(p: CGPoint(x: CGFloat.random(in: 10...(size.width - 10)), y: -10),
                                      v: CGVector(dx: 0, dy: CGFloat(210 * s)), r: 6, kind: 1))
            }
        }
        if p == 3 {
            minionT -= enemyDT
            if minionT <= 0 {
                minionT = 3.5 / s
                minions.append(Minion(p: bossPos, v: .zero, hp: 3))
            }
        }

        // move bullets
        for i in bullets.indices {
            bullets[i].p.x += bullets[i].v.dx * enemyDT
            bullets[i].p.y += bullets[i].v.dy * enemyDT
        }
        bullets.removeAll { $0.p.x < -30 || $0.p.x > size.width + 30 || $0.p.y < -40 || $0.p.y > size.height + 30 }

        // minions chase the player
        for i in minions.indices {
            let dx = player.x - minions[i].p.x, dy = player.y - minions[i].p.y
            let d = max(1, hypot(dx, dy))
            let speed = 150 * s
            minions[i].v = CGVector(dx: dx / d * speed, dy: dy / d * speed)
            minions[i].p.x += minions[i].v.dx * enemyDT
            minions[i].p.y += minions[i].v.dy * enemyDT
        }

        // shots hit things
        var keep: [Shot] = []
        for shot in shots {
            var used = false
            if hypot(shot.p.x - bossPos.x, shot.p.y - bossPos.y) < bossSize * 0.42 {
                hitBoss(shot.damage)
                used = !shot.laser
                if Int.random(in: 0..<3) == 0 { burst(at: shot.p, color: .yellow, count: 2) }
            }
            if !used, let mi = minions.firstIndex(where: { hypot($0.p.x - shot.p.x, $0.p.y - shot.p.y) < 24 }) {
                minions[mi].hp -= 1
                if minions[mi].hp <= 0 {
                    burst(at: minions[mi].p, color: .white, count: 10)
                    minions.remove(at: mi)
                }
                used = !shot.laser
            }
            if shot.laser {
                // the ayran laser also melts bullets
                bullets.removeAll { hypot($0.p.x - shot.p.x, $0.p.y - shot.p.y) < $0.r + 6 }
            }
            if !used && shot.p.y > -20 && shot.p.x > -20 && shot.p.x < size.width + 20 { keep.append(shot) }
        }
        shots = keep

        // player gets hit (tiny hitbox, like a real bullet hell)
        if invulnerable <= 0 {
            let hitByBullet = bullets.firstIndex { hypot($0.p.x - player.x, $0.p.y - player.y) < $0.r + 7 }
            let hitByMinion = minions.firstIndex { hypot($0.p.x - player.x, $0.p.y - player.y) < 26 }
            if hitByBullet != nil || hitByMinion != nil {
                if let i = hitByBullet { bullets.remove(at: i) }
                if let i = hitByMinion { minions.remove(at: i) }
                hearts -= 1
                tookHit = true
                invulnerable = 1.4
                shake = 10
                burst(at: player, color: .red, count: 16)
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                if hearts <= 0 { lose() }
            }
        }
    }

    private func fire(_ angle: Double, speed: Double, kind: Int, r: CGFloat) {
        bullets.append(Bullet(p: bossPos, v: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed), r: r, kind: kind))
    }

    private func hitBoss(_ amount: Double) {
        guard state == .fighting else { return }
        let before = phase
        bossHP = max(0, bossHP - amount)
        bossFlash = 1
        if phase != before {
            shake = 16
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            bullets.removeAll()
        }
        if bossHP <= 0 { win() }
    }

    private func burst(at point: CGPoint, color: Color, count: Int) {
        for _ in 0..<count {
            let a = Double.random(in: 0..<(2 * .pi)), sp = Double.random(in: 60...260)
            sparks.append(Spark(p: point, v: CGVector(dx: cos(a) * sp, dy: sin(a) * sp),
                                life: Double.random(in: 0.3...0.8), color: color))
        }
        if sparks.count > 400 { sparks.removeFirst(sparks.count - 400) }
    }

    private func win() {
        state = .won
        bullets.removeAll()
        minions.removeAll()
        for _ in 0..<6 { burst(at: bossPos, color: [.yellow, .orange, .white, .purple].randomElement()!, count: 30) }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        rewardCoins = boss.tier > Economy.shared.bossBeaten ? boss.coins : boss.coins / 3
        Economy.shared.bossWon(tier: boss.tier, reward: boss.coins, xp: boss.xp)
        if !tookHit { Economy.shared.count("bossNoHit") }
    }

    private func lose() {
        state = .lost
        Economy.shared.played("Boss fight")
    }
}

// MARK: - Lobby

struct BossLobbyView: View {
    let onBack: () -> Void
    let onShop: () -> Void
    @ObservedObject private var eco = Economy.shared
    @State private var fighting: BossInfo?
    private let unlockLevel = 5

    var body: some View {
        ZStack {
            if let boss = fighting {
                BossFightView(boss: boss) { withAnimation(.easeInOut(duration: 0.3)) { fighting = nil } }
                    .transition(.opacity)
            } else {
                lobby.transition(.opacity)
            }
        }
    }

    private var lobby: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(red: 0.18, green: 0.05, blue: 0.2), .black], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    HStack {
                        BackArrow(action: onBack)
                        Spacer()
                        CoinAmount(amount: eco.balance)
                            .padding(.horizontal, 12)
                            .frame(height: 40)
                            .themedSurface(cornerRadius: 20)
                    }
                    Text("🧅").font(.system(size: 90)).shadow(color: .purple, radius: 30)
                    Text("BOSS FIGHT")
                        .font(.system(size: 34, weight: .black, design: .rounded))
                        .tracking(4)
                    Text("Drag to dodge. You shoot by yourself. Only the tiny dot in the middle of you can get hit.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    if eco.level < unlockLevel {
                        Text("🔒 Unlocks at level \(unlockLevel). You're level \(eco.level).")
                            .font(.headline)
                            .padding(20)
                            .frame(maxWidth: .infinity)
                            .themedSurface(cornerRadius: 20)
                    }

                    ForEach(BossInfo.all, id: \.tier) { boss in
                        bossRow(boss)
                    }

                    gear
                    SecretKey(spot: .boss)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
        }
    }

    private func bossRow(_ boss: BossInfo) -> some View {
        let open = eco.level >= unlockLevel && boss.tier <= eco.bossBeaten + 1
        let beaten = boss.tier <= eco.bossBeaten
        return HStack(spacing: 14) {
            ZStack {
                Text(boss.emoji).font(.system(size: 46))
                if boss.tier >= 2 { Text("👑").font(.system(size: 20)).offset(y: -28) }
            }
            .frame(width: 64)
            .grayscale(open ? 0 : 1)
            VStack(alignment: .leading, spacing: 3) {
                Text("Tier \(boss.tier) · \(boss.name)").font(.headline)
                Text("\"\(boss.taunt)\"").font(.caption).italic().foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    CoinAmount(amount: beaten ? boss.coins / 3 : boss.coins, size: 13, signed: true)
                    Text("· \(beaten ? boss.xp / 3 : boss.xp) XP").font(.caption.weight(.semibold))
                    if beaten { Text("· beaten ✓").font(.caption).foregroundStyle(.green) }
                }
            }
            Spacer()
            Button {
                UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
                withAnimation(.easeInOut(duration: 0.3)) { fighting = boss }
            } label: {
                Text(open ? "Fight" : "🔒")
                    .font(.subheadline.weight(.heavy))
                    .padding(.horizontal, 16)
                    .frame(height: 40)
                    .background { LiquidGlassBackground(cornerRadius: 20, tint: open ? .red : nil, strong: open) }
            }
            .buttonStyle(PlopButtonStyle())
            .disabled(!open)
        }
        .padding(14)
        .themedSurface(cornerRadius: 20)
        .opacity(open ? 1 : 0.6)
    }

    private var gear: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Your gear").font(.headline)
            HStack(spacing: 10) {
                gearSlot(eco.equippedItem(.weapon)?.emoji ?? "🥙", eco.equippedItem(.weapon)?.name ?? "Döner blaster")
                gearSlot(eco.equippedItem(.armor)?.emoji ?? "👕", eco.equippedItem(.armor)?.name ?? "T-shirt")
            }
            HStack(spacing: 10) {
                gearSlot("🧪", "×\(eco.quantity("boss.potion"))")
                gearSlot("💣", "×\(eco.quantity("boss.bomb"))")
                gearSlot("⏱️", "×\(eco.quantity("boss.slow"))")
            }
            Button(action: onShop) {
                Text("Buy gear in the shop ⚔️")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .themedSurface(cornerRadius: 14)
            }
            .buttonStyle(PlopButtonStyle())
        }
        .padding(16)
        .themedSurface(cornerRadius: 20)
    }

    private func gearSlot(_ emoji: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(emoji).font(.system(size: 28))
            Text(label).font(.caption2).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - Fight

struct BossFightView: View {
    let onExit: () -> Void
    @StateObject private var model: BossModel
    @ObservedObject private var eco = Economy.shared
    @State private var lastDrag: CGPoint?

    init(boss: BossInfo, onExit: @escaping () -> Void) {
        self.onExit = onExit
        _model = StateObject(wrappedValue: BossModel(boss: boss))
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                background
                Canvas { ctx, size in draw(&ctx, size) }
                    .offset(x: model.shake > 0 ? CGFloat.random(in: -model.shake...model.shake) : 0,
                            y: model.shake > 0 ? CGFloat.random(in: -model.shake...model.shake) : 0)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { g in
                                if let last = lastDrag {
                                    model.move(by: CGSize(width: g.location.x - last.x, height: g.location.y - last.y))
                                }
                                lastDrag = g.location
                            }
                            .onEnded { _ in lastDrag = nil }
                    )
                hud
                overlays
            }
            .onAppear { model.start(in: geo.size) }
            .onDisappear { model.stop() }
        }
        .ignoresSafeArea()
    }

    private var background: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.12, green: 0.04, blue: 0.16), Color(red: 0.02, green: 0.01, blue: 0.05)],
                           startPoint: .top, endPoint: .bottom)
            if model.phase == 3 {
                RadialGradient(colors: [.clear, Color.red.opacity(0.35)], center: .center, startRadius: 120, endRadius: 520)
            }
        }
        .ignoresSafeArea()
    }

    private func draw(_ ctx: inout GraphicsContext, _ size: CGSize) {
        _ = model.frame
        // boss
        if model.state != .won {
            var b = ctx
            b.translateBy(x: model.bossPos.x, y: model.bossPos.y)
            if model.bossFlash > 0 {
                b.fill(Path(ellipseIn: CGRect(x: -model.bossSize * 0.45, y: -model.bossSize * 0.45,
                                              width: model.bossSize * 0.9, height: model.bossSize * 0.9)),
                       with: .color(.white.opacity(model.bossFlash * 0.35)))
            }
            let rage = model.phase == 3
            b.draw(b.resolve(Text(model.boss.emoji).font(.system(size: model.bossSize))
                .foregroundStyle(rage ? Color.red : Color.white)), at: .zero)
            if model.boss.tier >= 2 {
                b.draw(b.resolve(Text("👑").font(.system(size: model.bossSize * 0.35))), at: CGPoint(x: 0, y: -model.bossSize * 0.55))
            }
            if rage {
                b.draw(b.resolve(Text("💢").font(.system(size: 34))), at: CGPoint(x: model.bossSize * 0.38, y: -model.bossSize * 0.35))
            }
        }
        // minions
        let garlic = ctx.resolve(Text("🧄").font(.system(size: 34)))
        for m in model.minions { ctx.draw(garlic, at: m.p) }
        // enemy bullets
        for bullet in model.bullets {
            let rect = CGRect(x: bullet.p.x - bullet.r, y: bullet.p.y - bullet.r, width: bullet.r * 2, height: bullet.r * 2)
            switch bullet.kind {
            case 0:
                ctx.stroke(Path(ellipseIn: rect), with: .color(Color(red: 0.85, green: 0.6, blue: 1)), lineWidth: 3)
                ctx.fill(Path(ellipseIn: rect.insetBy(dx: 2.5, dy: 2.5)), with: .color(.white.opacity(0.6)))
            case 1:
                ctx.fill(Path(ellipseIn: rect), with: .color(Color(red: 0.4, green: 0.75, blue: 1)))
            default:
                ctx.fill(Path(ellipseIn: rect), with: .color(.orange))
                ctx.fill(Path(ellipseIn: rect.insetBy(dx: 3, dy: 3)), with: .color(.yellow))
            }
        }
        // player shots
        let shotSymbol = ctx.resolve(Text(model.weaponEmoji).font(.system(size: 18)))
        for s in model.shots {
            if s.laser {
                ctx.fill(Path(roundedRect: CGRect(x: s.p.x - 2.5, y: s.p.y - 14, width: 5, height: 28), cornerRadius: 2.5),
                         with: .color(.white))
            } else {
                ctx.draw(shotSymbol, at: s.p)
            }
        }
        // sparks
        for spark in model.sparks {
            let r = 2.5 * spark.life + 1
            ctx.fill(Path(ellipseIn: CGRect(x: spark.p.x - r, y: spark.p.y - r, width: r * 2, height: r * 2)),
                     with: .color(spark.color.opacity(min(1, spark.life * 2))))
        }
        // player
        if model.state != .lost {
            let blink = model.invulnerable > 0 && Int(model.time * 14) % 2 == 0
            if !blink {
                ctx.draw(ctx.resolve(Text("♿").font(.system(size: 40))), at: model.player)
            }
            ctx.fill(Path(ellipseIn: CGRect(x: model.player.x - 4, y: model.player.y - 4, width: 8, height: 8)),
                     with: .color(.white))
            ctx.stroke(Path(ellipseIn: CGRect(x: model.player.x - 4, y: model.player.y - 4, width: 8, height: 8)),
                       with: .color(.red), lineWidth: 1.5)
        }
    }

    private var hud: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Button {
                    model.stop()
                    onExit()
                } label: {
                    Image(systemName: "xmark")
                        .font(.headline)
                        .frame(width: 40, height: 40)
                        .themedSurface(cornerRadius: 20)
                }
                .buttonStyle(.plain)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(model.boss.name.uppercased())
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .tracking(2)
                        Spacer()
                        Text("phase \(model.phase)").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                    }
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.15))
                            Capsule()
                                .fill(LinearGradient(colors: [.red, .orange], startPoint: .leading, endPoint: .trailing))
                                .frame(width: g.size.width * CGFloat(model.bossHP / model.boss.hp))
                            ForEach([0.33, 0.66], id: \.self) { mark in
                                Rectangle().fill(Color.white.opacity(0.5)).frame(width: 2)
                                    .offset(x: g.size.width * mark)
                            }
                        }
                    }
                    .frame(height: 10)
                }
            }
            HStack(spacing: 3) {
                ForEach(0..<model.maxHearts, id: \.self) { i in
                    Text(i < model.hearts ? "❤️" : "🖤").font(.system(size: 18))
                }
                Spacer()
            }
            Spacer()
            if model.state == .fighting {
                HStack(spacing: 12) {
                    itemButton("🧪", eco.quantity("boss.potion")) { model.usePotion() }
                    itemButton("💣", eco.quantity("boss.bomb")) { model.useBomb() }
                    itemButton("⏱️", eco.quantity("boss.slow")) { model.useSlow() }
                    Spacer()
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 58)
        .padding(.bottom, 34)
    }

    private func itemButton(_ emoji: String, _ count: Int, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                Text(emoji).font(.system(size: 26))
                    .frame(width: 54, height: 54)
                    .themedSurface(cornerRadius: 27)
                Text("\(count)")
                    .font(.caption2.weight(.heavy))
                    .padding(4)
                    .background(Color.black.opacity(0.7), in: Circle())
            }
            .opacity(count > 0 ? 1 : 0.35)
        }
        .buttonStyle(PlopButtonStyle())
        .disabled(count == 0)
    }

    @ViewBuilder
    private var overlays: some View {
        switch model.state {
        case .intro:
            VStack(spacing: 10) {
                Text(model.boss.emoji).font(.system(size: 80))
                Text(model.boss.name.uppercased())
                    .font(.system(size: 32, weight: .black, design: .rounded))
                    .tracking(3)
                    .multilineTextAlignment(.center)
                Text("\"\(model.boss.taunt)\"").font(.system(size: 18, design: .serif)).italic()
            }
            .padding(30)
            .transition(.scale.combined(with: .opacity))
        case .won:
            result(title: "YOU WON!!!", color: .green, sub: "The \(model.boss.name.lowercased()) has been chopped.") {
                CoinAmount(amount: model.rewardCoins, size: 20, signed: true)
                if !model.tookHit { Text("🦸 No hit!").font(.headline).foregroundStyle(.yellow) }
            }
        case .lost:
            result(title: "you lost.", color: .red, sub: "the onion made you cry. 😭") { EmptyView() }
        case .fighting:
            EmptyView()
        }
    }

    private func result<Extra: View>(title: String, color: Color, sub: String, @ViewBuilder extra: () -> Extra) -> some View {
        VStack(spacing: 14) {
            Text(title).font(.system(size: 40, weight: .black, design: .serif)).foregroundStyle(color)
            Text(sub).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            extra()
            HStack(spacing: 10) {
                GameButton(title: "Leave", icon: "arrow.left") { model.stop(); onExit() }
            }
        }
        .padding(28)
        .themedSurface(cornerRadius: 28)
        .padding(24)
        .transition(.scale.combined(with: .opacity))
    }
}
