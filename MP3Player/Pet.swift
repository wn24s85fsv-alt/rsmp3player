import SwiftUI

// MARK: - State

struct PetState: Codable {
    struct Poop: Codable, Identifiable { var id = UUID(); var x: Double; var y: Double }

    var name = "Foxy"
    var hunger = 80.0
    var fun = 80.0
    var energy = 85.0
    var hygiene = 90.0
    var health = 100.0
    var born = Date()
    var lastUpdate = Date()
    var asleep = false
    var poops: [Poop] = []
    var lastPoop = Date()
    var careXP = 0
    var ranAway = false
}

@MainActor
final class PetStore: ObservableObject {
    static let shared = PetStore()
    @Published private(set) var p: PetState
    @Published var bubble: String?
    @Published var eating: String?
    private var bubbleTask: Task<Void, Never>?
    private static let key = "pet.state"

    init() {
        p = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(PetState.self, from: $0) } ?? PetState()
        update()
    }

    var level: Int { 1 + p.careXP / 120 }

    struct Stage { let level: Int; let name: String; let scale: CGFloat; let decay: Double; let aura: [Color]; let orbit: String? }

    static let stages: [Stage] = [
        Stage(level: 1, name: "Kit", scale: 0.72, decay: 1.0, aura: [], orbit: nil),
        Stage(level: 5, name: "Fox", scale: 1.0, decay: 0.95, aura: [], orbit: nil),
        Stage(level: 10, name: "Royal fox", scale: 1.05, decay: 0.9, aura: [.yellow.opacity(0.5)], orbit: "✨"),
        Stage(level: 20, name: "Mystic fox", scale: 1.1, decay: 0.85, aura: [.purple.opacity(0.6), .blue.opacity(0.4)], orbit: "🌟"),
        Stage(level: 35, name: "Nine-tailed kitsune", scale: 1.15, decay: 0.75,
              aura: [.orange.opacity(0.7), .red.opacity(0.5), .yellow.opacity(0.4)], orbit: "🔥")
    ]

    var stage: Stage { Self.stages.last { level >= $0.level } ?? Self.stages[0] }
    var nextStage: Stage? { Self.stages.first { $0.level > level } }
    @Published var evolved: Stage?
    var ageDays: Int { max(0, Calendar.current.dateComponents([.day], from: p.born, to: Date()).day ?? 0) }
    var sick: Bool { p.health < 35 }
    var mood: Double { (p.hunger + p.fun + p.energy + p.hygiene) / 4 }

    var moodEmoji: String {
        if p.ranAway { return "💨" }
        if p.asleep { return "😴" }
        if sick { return "🤒" }
        switch mood {
        case 75...: return "😄"
        case 50..<75: return "🙂"
        case 25..<50: return "😕"
        default: return "😢"
        }
    }

    // MARK: Time passing

    func update(now: Date = Date(), musicPlaying: Bool = false) {
        guard !p.ranAway else { return }
        let dt = min(72, max(0, now.timeIntervalSince(p.lastUpdate) / 3600)) * stage.decay
        p.lastUpdate = now
        guard dt > 0 else { return }
        let bed = Economy.shared.owns("toy.bed") ? 2.0 : 1.0
        if p.asleep {
            p.hunger -= 2.5 * dt
            p.fun -= 1 * dt
            p.energy += 18 * bed * dt
            p.hygiene -= 1.5 * dt
            if p.energy >= 100 { p.asleep = false; say("Good morning! ☀️") }
        } else {
            p.hunger -= 5 * dt
            p.fun -= (musicPlaying ? -12 : 4) * dt
            p.energy -= 3.5 * dt
            p.hygiene -= (2.5 + Double(p.poops.count) * 1.5) * dt
            if now.timeIntervalSince(p.lastPoop) > 3 * 3600, p.poops.count < 4 {
                p.lastPoop = now
                p.poops.append(.init(x: Double.random(in: 0.12...0.88), y: Double.random(in: 0.62...0.82)))
            }
        }
        if p.hunger < 15 || p.hygiene < 15 || p.energy < 5 {
            p.health -= 4 * dt
        } else if p.hunger > 50 && p.hygiene > 50 {
            p.health += 2 * dt
        }
        clamp()
        if p.health <= 0 { p.ranAway = true; p.asleep = false }
        save()
    }

    private func clamp() {
        p.hunger = min(100, max(0, p.hunger))
        p.fun = min(100, max(0, p.fun))
        p.energy = min(100, max(0, p.energy))
        p.hygiene = min(100, max(0, p.hygiene))
        p.health = min(100, max(0, p.health))
    }

    // MARK: Care

    private func care(_ xp: Int) {
        let before = level
        let stageBefore = stage.name
        p.careXP += xp
        if level > before {
            say("I'm level \(level) now! 🎉")
            Economy.shared.earn(level * 30, .pet, "\(p.name) reached level \(level)")
            Economy.shared.addXP(40, "Pet")
        }
        if stage.name != stageBefore {
            let reward = stage.level * 100
            Economy.shared.earn(reward, .pet, "\(p.name) evolved into a \(stage.name)")
            Economy.shared.addXP(stage.level * 10, "Pet")
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { evolved = stage }
        }
    }

    func feed(_ id: String) {
        guard !p.ranAway else { return }
        if p.asleep { say("zzz… (I'm sleeping)"); return }
        guard let effect = Shop.foodEffects[id], let item = Shop.item(id) else { return }
        let medicine = id == "food.medicine" || id == "food.vitamins"
        if !medicine && effect.hunger > 0 && p.hunger >= 97 { say("I'm full! 🫃"); return }
        guard Economy.shared.consume(id) else { return }
        p.hunger += effect.hunger
        p.fun += effect.fun
        p.energy += effect.energy
        p.hygiene += effect.hygiene
        p.health += effect.health
        clamp()
        care(6)
        Economy.shared.addXP(3, "Pet")
        Economy.shared.count("petFeeds")
        withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { eating = item.emoji }
        Task {
            try? await Task.sleep(nanoseconds: 900_000_000)
            withAnimation(.easeOut(duration: 0.3)) { eating = nil }
        }
        say(["Yummy! 😋", "Mmm \(item.name.lowercased())!", "More please!", "Best owner ever ❤️"].randomElement()!)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        save()
    }

    func stroke() {
        guard !p.ranAway, !p.asleep else { return }
        let ball = Economy.shared.owns("toy.ball") ? 2.0 : 1.0
        p.fun += 2.5 * ball
        clamp()
        Economy.shared.count("petPets")
        if Int(Economy.shared.counters["petPets"] ?? 0) % 10 == 0 {
            care(3)
            Economy.shared.addXP(2, "Pet")
            say(["hehe ❤️", "that tickles!", "again again!", "I love you habibi"].randomElement()!)
        }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.5)
        save()
    }

    /// Scrubbing in the bath. True when it just became fully clean.
    @discardableResult
    func scrub() -> Bool {
        guard !p.ranAway, !p.asleep else { return false }
        let bath = Economy.shared.owns("toy.bath") ? 2.0 : 1.0
        let wasDirty = p.hygiene < 99
        p.hygiene += 1.6 * bath
        clamp()
        if wasDirty && p.hygiene >= 99.5 {
            care(5)
            Economy.shared.addXP(3, "Pet")
            Economy.shared.count("petWashes")
            say("Squeaky clean! ✨")
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            save()
            return true
        }
        return false
    }

    func clean(_ poop: PetState.Poop) {
        p.poops.removeAll { $0.id == poop.id }
        p.hygiene += 5
        clamp()
        care(2)
        Economy.shared.addXP(1, "Pet")
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        save()
    }

    func toggleSleep() {
        guard !p.ranAway else { return }
        if !p.asleep && p.energy > 90 { say("I'm not tired!"); return }
        withAnimation(.easeInOut(duration: 0.6)) { p.asleep.toggle() }
        if p.asleep {
            care(4)
            Economy.shared.addXP(3, "Pet")
            say("Good night… 🌙")
        } else {
            say("I'm up!")
        }
        save()
    }

    func sicken(_ amount: Double) {
        guard !p.ranAway else { return }
        p.health -= amount
        p.hygiene -= amount / 2
        clamp()
        save()
    }

    func rename(_ name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        p.name = String(clean.prefix(20))
        save()
    }

    func callBack() -> Bool {
        guard p.ranAway, Economy.shared.spend(345, .pet, "Bring \(p.name) home") else { return false }
        p.ranAway = false
        p.hunger = 60; p.fun = 60; p.energy = 60; p.hygiene = 60; p.health = 60
        p.poops = []
        p.lastUpdate = Date()
        say("I missed you… 🥺")
        save()
        return true
    }

    // MARK: Talking

    func say(_ text: String) {
        bubbleTask?.cancel()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { bubble = text }
        bubbleTask = Task {
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.3)) { bubble = nil }
        }
    }

    func idleThought(musicPlaying: Bool) -> String {
        if sick { return "I feel sick… 💊" }
        if p.hunger < 25 { return "I'm sooo hungry habibi 🥙" }
        if p.hygiene < 25 { return "I smell like onions 🧅" }
        if p.energy < 20 { return "so sleepy… 😪" }
        if !p.poops.isEmpty { return "uh… can you clean that? 💩" }
        if p.fun < 25 { return "play some music for me? 🎶" }
        if musicPlaying { return ["this song slaps 🎶", "*dances*", "turn it up!", "who sings this??"].randomElement()! }
        return ["I love you ❤️", "what are we listening to today?", "döner later?", "you're my favourite human",
                "*wags tail*", "habibi 🦊"].randomElement()!
    }

    func save() {
        CloudSync.shared.touch("pet")
        if let data = try? JSONEncoder().encode(p) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}

// MARK: - UI

struct PetView: View {
    let onBack: () -> Void
    let onShop: () -> Void
    @ObservedObject private var pet = PetStore.shared
    @ObservedObject private var eco = Economy.shared
    @EnvironmentObject private var player: Player

    enum Room: String, CaseIterable { case kitchen = "Kitchen", bath = "Bath", bedroom = "Bedroom", wardrobe = "Wardrobe"
        var emoji: String {
            switch self {
            case .kitchen: return "🍳"
            case .bath: return "🛁"
            case .bedroom: return "🛏️"
            case .wardrobe: return "👗"
            }
        }
    }

    @State private var room = Room.kitchen
    @State private var breathe = false
    @State private var dance = false
    @State private var strokeDistance: CGFloat = 0
    @State private var lastDrag: CGPoint?
    @State private var particles: [Particle] = []
    @State private var renaming = false
    @State private var newName = ""
    private let ticker = Timer.publish(every: 5, on: .main, in: .common).autoconnect()
    private let thinker = Timer.publish(every: 14, on: .main, in: .common).autoconnect()

    struct Particle: Identifiable { let id = UUID(); let emoji: String; let point: CGPoint }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                roomBackground.ignoresSafeArea()
                if pet.p.asleep {
                    Color.black.opacity(0.55).ignoresSafeArea().allowsHitTesting(false)
                }

                VStack(spacing: 10) {
                    header
                    needs
                    SecretKey(spot: .pet)
                    Spacer(minLength: 0)
                    stage(size: geo.size)
                    Spacer(minLength: 0)
                    roomControls
                    roomTabs
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 12)

                if let evo = pet.evolved {
                    ZStack {
                        Color.white.opacity(0.85).ignoresSafeArea()
                        VStack(spacing: 12) {
                            Text("✨ EVOLUTION ✨").font(.system(size: 16, weight: .heavy, design: .rounded)).tracking(3)
                            Text("🦊").font(.system(size: 120))
                            Text("\(pet.p.name) became a").font(.headline)
                            Text(evo.name).font(.system(size: 32, weight: .black, design: .rounded))
                            Text("needs drop slower now").font(.caption)
                            Button("Amazing") { withAnimation { pet.evolved = nil } }
                                .font(.headline)
                                .padding(.horizontal, 30).frame(height: 46)
                                .background(Color.black, in: Capsule())
                                .foregroundStyle(.white)
                        }
                        .foregroundStyle(.black)
                    }
                    .transition(.opacity)
                    .zIndex(5)
                }

                // poop on the floor
                if !pet.p.ranAway {
                    ForEach(pet.p.poops) { poop in
                        Text("💩")
                            .font(.system(size: 34))
                            .position(x: poop.x * geo.size.width, y: poop.y * geo.size.height)
                            .onTapGesture { withAnimation(.spring) { pet.clean(poop) } }
                            .transition(.scale.combined(with: .opacity))
                    }
                }
            }
        }
        .onAppear {
            pet.update(musicPlaying: player.isPlaying)
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { breathe = true }
            withAnimation(.easeInOut(duration: 0.45).repeatForever(autoreverses: true)) { dance = true }
            pet.say(pet.idleThought(musicPlaying: player.isPlaying))
        }
        .onReceive(ticker) { _ in pet.update(musicPlaying: player.isPlaying) }
        .onReceive(thinker) { _ in
            if pet.bubble == nil, !pet.p.asleep, !pet.p.ranAway { pet.say(pet.idleThought(musicPlaying: player.isPlaying)) }
        }
        .alert("Rename your fox", isPresented: $renaming) {
            TextField("Name", text: $newName)
            Button("Save") { pet.rename(newName) }
            Button("Cancel", role: .cancel) {}
        }
    }

    // MARK: Pieces

    private var roomBackground: some View {
        let colors: [Color]
        switch eco.equipped(.petRoom) {
        case "room.sunset"?: colors = [Color(red: 1, green: 0.55, blue: 0.35), Color(red: 0.55, green: 0.2, blue: 0.45)]
        case "room.forest"?: colors = [Color(red: 0.2, green: 0.45, blue: 0.25), Color(red: 0.07, green: 0.2, blue: 0.1)]
        case "room.night"?: colors = [Color(red: 0.08, green: 0.08, blue: 0.3), Color(red: 0.02, green: 0.02, blue: 0.08)]
        case "room.beach"?: colors = [Color(red: 0.45, green: 0.8, blue: 0.95), Color(red: 0.95, green: 0.85, blue: 0.6)]
        case "room.imbiss"?: colors = [Color(red: 0.75, green: 0.25, blue: 0.15), Color(red: 0.35, green: 0.18, blue: 0.08)]
        case "room.gold"?: colors = [Color(red: 0.95, green: 0.8, blue: 0.35), Color(red: 0.55, green: 0.38, blue: 0.08)]
        case "room.void"?: colors = [Color(red: 0.12, green: 0.0, blue: 0.2), .black]
        case "room.matrix"?: colors = [Color(red: 0.0, green: 0.25, blue: 0.05), .black]
        default:
            switch room {
            case .kitchen: colors = [Color(red: 0.98, green: 0.78, blue: 0.55), Color(red: 0.75, green: 0.45, blue: 0.3)]
            case .bath: colors = [Color(red: 0.6, green: 0.85, blue: 0.95), Color(red: 0.3, green: 0.55, blue: 0.75)]
            case .bedroom: colors = [Color(red: 0.45, green: 0.4, blue: 0.7), Color(red: 0.2, green: 0.17, blue: 0.4)]
            case .wardrobe: colors = [Color(red: 0.95, green: 0.65, blue: 0.75), Color(red: 0.6, green: 0.35, blue: 0.55)]
            }
        }
        return ZStack(alignment: .bottom) {
            LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
            // floor
            Rectangle().fill(Color.black.opacity(0.18)).frame(height: 230)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            BackArrow(action: onBack)
            Button {
                newName = pet.p.name
                renaming = true
            } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(pet.p.name) \(pet.moodEmoji)").font(.headline)
                    Text("\(pet.stage.name) · level \(pet.level) · \(pet.ageDays) days old").font(.caption).foregroundStyle(.white.opacity(0.75))
                    if let next = pet.nextStage {
                        Text("evolves at level \(next.level)").font(.caption2).foregroundStyle(.white.opacity(0.55))
                    }
                }
            }
            .buttonStyle(.plain)
            Spacer()
            Button(action: onShop) {
                HStack(spacing: 6) {
                    CoinAmount(amount: eco.balance, size: 14)
                    Image(systemName: "cart.fill").font(.caption)
                }
                .padding(.horizontal, 12)
                .frame(height: 40)
                .themedSurface(cornerRadius: 20)
            }
            .buttonStyle(PlopButtonStyle())
        }
    }

    private var needs: some View {
        HStack(spacing: 8) {
            need("🍗", pet.p.hunger)
            need("🎉", pet.p.fun)
            need("⚡", pet.p.energy)
            need("🧼", pet.p.hygiene)
            need("❤️", pet.p.health)
        }
        .padding(10)
        .themedSurface(cornerRadius: 18)
    }

    private func need(_ emoji: String, _ value: Double) -> some View {
        VStack(spacing: 4) {
            Text(emoji).font(.system(size: 18))
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.15))
                    Capsule()
                        .fill(value > 60 ? Color.green : (value > 30 ? Color.yellow : Color.red))
                        .frame(width: g.size.width * value / 100)
                }
            }
            .frame(height: 6)
        }
        .frame(maxWidth: .infinity)
        .animation(.easeInOut(duration: 0.4), value: value)
    }

    @ViewBuilder
    private func stage(size: CGSize) -> some View {
        let fox: CGFloat = min(190, size.width * 0.48)
        if pet.p.ranAway {
            VStack(spacing: 14) {
                Text("📝").font(.system(size: 80))
                Text("\(pet.p.name) ran away.")
                    .font(.system(size: 26, weight: .bold, design: .serif))
                Text("You didn't take care of them. The note says: \"I'll come back if you really want me.\"")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.8))
                Button { _ = pet.callBack() } label: {
                    HStack(spacing: 6) {
                        Text("Bring \(pet.p.name) home")
                        CoinAmount(amount: 345, size: 14)
                    }
                    .font(.headline)
                    .padding(.horizontal, 20)
                    .frame(height: 50)
                    .background { LiquidGlassBackground(cornerRadius: 25, tint: .orange, strong: true) }
                }
                .buttonStyle(PlopButtonStyle())
            }
            .padding(24)
        } else {
            ZStack {
                if let bubble = pet.bubble {
                    Text(bubble)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .shadow(color: .black.opacity(0.2), radius: 6, y: 3)
                        .offset(y: -fox * 0.95)
                        .transition(.scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
                        .zIndex(2)
                }
                foxBody(fox)
                ForEach(particles) { part in
                    PetParticle(emoji: part.emoji).position(part.point)
                }
                if pet.p.asleep {
                    Text("💤").font(.system(size: 44)).offset(x: fox * 0.45, y: -fox * 0.55)
                        .opacity(breathe ? 1 : 0.4)
                }
                if let food = pet.eating {
                    Text(food).font(.system(size: 60)).offset(x: fox * 0.42, y: fox * 0.1)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(width: size.width - 32, height: fox * 1.6)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        if let last = lastDrag {
                            strokeDistance += hypot(g.location.x - last.x, g.location.y - last.y)
                        }
                        lastDrag = g.location
                        let step: CGFloat = room == .bath ? 22 : 55
                        if strokeDistance > step {
                            strokeDistance = 0
                            if room == .bath {
                                pet.scrub()
                                emit("🫧", at: g.location)
                            } else {
                                pet.stroke()
                                emit("❤️", at: g.location)
                            }
                        }
                    }
                    .onEnded { _ in lastDrag = nil }
            )
        }
    }

    private func foxBody(_ size: CGFloat) -> some View {
        let musicDance = player.isPlaying && !pet.p.asleep && !pet.sick
        let sad = pet.mood < 30 && !pet.p.asleep
        let st = pet.stage
        return ZStack {
            if !st.aura.isEmpty {
                Circle()
                    .fill(RadialGradient(colors: st.aura + [.clear], center: .center, startRadius: 0, endRadius: size * 0.75))
                    .frame(width: size * 1.6, height: size * 1.6)
                    .scaleEffect(breathe ? 1.08 : 0.92)
                    .blur(radius: 6)
            }
            if let orbit = st.orbit {
                TimelineView(.animation(minimumInterval: 1 / 30)) { tl in
                    let t = tl.date.timeIntervalSinceReferenceDate
                    ZStack {
                        ForEach(0..<(st.level >= 35 ? 9 : 4), id: \.self) { i in
                            let n = Double(st.level >= 35 ? 9 : 4)
                            let a = t * 0.9 + Double(i) / n * 2 * .pi
                            Text(orbit)
                                .font(.system(size: size * 0.13))
                                .offset(x: cos(a) * size * 0.72, y: sin(a) * size * 0.32 - size * 0.05)
                        }
                    }
                }
                .allowsHitTesting(false)
            }
            // shadow
            Ellipse().fill(Color.black.opacity(0.25))
                .frame(width: size * 0.8, height: size * 0.14)
                .offset(y: size * 0.55)
                .blur(radius: 4)
            ZStack {
                Text("🦊")
                    .font(.system(size: size))
                    .colorMultiply(pet.sick ? Color(red: 0.75, green: 1, blue: 0.7) : .white)
                    .saturation(sad ? 0.5 : 1)
                if let hat = eco.equippedItem(.petHead) {
                    Text(hat.emoji).font(.system(size: size * 0.42)).offset(y: -size * 0.5)
                }
                if let face = eco.equippedItem(.petFace) {
                    Text(face.emoji).font(.system(size: size * 0.36)).offset(y: -size * 0.04)
                }
                if sad {
                    Text("💧").font(.system(size: size * 0.14))
                        .offset(x: -size * 0.16, y: breathe ? size * 0.12 : size * 0.02)
                        .opacity(breathe ? 0 : 1)
                }
            }
            .scaleEffect(pet.p.asleep ? 0.95 : (breathe ? 1.03 : 0.98))
            .rotationEffect(.degrees(musicDance ? (dance ? 9 : -9) : (pet.p.asleep ? 12 : 0)))
            .offset(y: musicDance ? (dance ? -10 : 0) : 0)
            .scaleEffect(pet.eating != nil ? 1.08 : 1)
            .scaleEffect(st.scale)
        }
    }

    private func emit(_ emoji: String, at point: CGPoint) {
        let part = Particle(emoji: emoji, point: point)
        particles.append(part)
        if particles.count > 20 { particles.removeFirst() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { particles.removeAll { $0.id == part.id } }
    }

    @ViewBuilder
    private var roomControls: some View {
        Group {
            switch room {
            case .kitchen: kitchen
            case .bath:
                hint("Rub \(pet.p.name) to wash them 🫧" + (eco.owns("toy.bath") ? " (bubble bath: 2× faster)" : ""))
            case .bedroom:
                Button { pet.toggleSleep() } label: {
                    Label(pet.p.asleep ? "Wake up" : "Lights out", systemImage: pet.p.asleep ? "sun.max.fill" : "moon.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .themedSurface(cornerRadius: 18)
                }
                .buttonStyle(PlopButtonStyle())
            case .wardrobe: wardrobe
            }
        }
        .disabled(pet.p.ranAway)
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .themedSurface(cornerRadius: 18)
    }

    private var kitchen: some View {
        let foods = Shop.everything.filter { Shop.foodEffects[$0.id] != nil && eco.quantity($0.id) > 0 }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                if foods.isEmpty {
                    Button(action: onShop) {
                        Text("No food left · go to the shop 🛒")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 16)
                            .frame(height: 64)
                            .themedSurface(cornerRadius: 18)
                    }
                    .buttonStyle(PlopButtonStyle())
                }
                ForEach(foods) { food in
                    Button { pet.feed(food.id) } label: {
                        VStack(spacing: 2) {
                            Text(food.emoji).font(.system(size: 34))
                            Text("×\(eco.quantity(food.id))").font(.caption2.weight(.bold))
                        }
                        .frame(width: 64, height: 72)
                        .themedSurface(cornerRadius: 18)
                    }
                    .buttonStyle(PlopButtonStyle())
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var wardrobe: some View {
        let wearables = Shop.everything.filter { ($0.slot == .petHead || $0.slot == .petFace || $0.slot == .petRoom) && eco.owns($0.id) }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                if wearables.isEmpty {
                    Button(action: onShop) {
                        Text("No outfits yet · visit the shop 🎩")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 16)
                            .frame(height: 64)
                            .themedSurface(cornerRadius: 18)
                    }
                    .buttonStyle(PlopButtonStyle())
                }
                ForEach(wearables) { item in
                    let slot = item.slot ?? .petHead
                    let on = eco.equipped(slot) == item.id
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { eco.equip(on ? nil : item, slot: slot) }
                    } label: {
                        Text(item.emoji)
                            .font(.system(size: 32))
                            .frame(width: 64, height: 64)
                            .themedSurface(cornerRadius: 18)
                            .overlay {
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(Color.white.opacity(on ? 0.9 : 0), lineWidth: 2)
                            }
                    }
                    .buttonStyle(PlopButtonStyle())
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var roomTabs: some View {
        HStack(spacing: 8) {
            ForEach(Room.allCases, id: \.self) { r in
                Button {
                    withAnimation(.easeInOut(duration: 0.35)) { room = r }
                } label: {
                    VStack(spacing: 2) {
                        Text(r.emoji).font(.system(size: 22))
                        Text(r.rawValue).font(.caption2.weight(room == r ? .bold : .regular))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .themedSurface(cornerRadius: 16)
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.white.opacity(room == r ? 0.85 : 0), lineWidth: 1.5)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct PetParticle: View {
    let emoji: String
    @State private var go = false
    var body: some View {
        Text(emoji)
            .font(.system(size: 26))
            .offset(y: go ? -70 : 0)
            .scaleEffect(go ? 1.3 : 0.6)
            .opacity(go ? 0 : 1)
            .onAppear { withAnimation(.easeOut(duration: 0.9)) { go = true } }
            .allowsHitTesting(false)
    }
}

// MARK: - Cloud sync (CloudSync.swift)

extension PetStore {
    func syncData() -> Data? { try? JSONEncoder().encode(p) }

    /// Takes over the save from another device. Returns it re-encoded, or nil if it doesn't decode.
    func applySynced(_ data: Data) -> Data? {
        guard let new = try? JSONDecoder().decode(PetState.self, from: data) else { return nil }
        p = new
        save()
        return try? JSONEncoder().encode(new)
    }
}
