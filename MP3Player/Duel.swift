import SwiftUI
import UIKit

// v7.9: Rival AI. Knoblauch Kevin 🧄 plays the same skill games as you every day.
// Each day he picks 3 of them and posts a score (the coins he made in that game today).
// His score grows through the day and is final at 8 pm. Beat 2 of his 3 → you win the duel.
// He gets stronger when you win and a bit weaker when you lose.
// Own store duel.json, so economy.json is never touched. Economy.earn(.games) reports into it.

struct DuelGame {
    let name: String          // exactly the game name used in earn(…, .games, "Name (…)")
    let emoji: String
    let base: Int             // his target when you've never played it
}

enum DuelCatalog {
    static let games: [DuelGame] = [
        DuelGame(name: "Snake", emoji: "🐍", base: 4_200),
        DuelGame(name: "Flappy", emoji: "🐦", base: 300_000),
        DuelGame(name: "Döner stack", emoji: "🥙", base: 375_000),
        DuelGame(name: "Döner rush", emoji: "🏃", base: 42_000),
        DuelGame(name: "Meat slicer", emoji: "🔪", base: 28_000),
        DuelGame(name: "Endless roller", emoji: "🛞", base: 200_000),
        DuelGame(name: "Lock picker", emoji: "🔐", base: 28_000),
        DuelGame(name: "Basketball", emoji: "🏀", base: 35_000),
        DuelGame(name: "Sauce aim", emoji: "🎯", base: 28_000),
        DuelGame(name: "Onion juggling", emoji: "🧅", base: 28_000),
        DuelGame(name: "Tilt maze", emoji: "🌀", base: 21_000),
        DuelGame(name: "Spit spinner", emoji: "🌪️", base: 28_000),
        DuelGame(name: "Döner drop", emoji: "🧱", base: 250_000),
        DuelGame(name: "Onion invaders", emoji: "👾", base: 42_000),
        DuelGame(name: "Döner catch", emoji: "🧺", base: 500_000),
        DuelGame(name: "Perfect pour", emoji: "🥤", base: 21_000),
        DuelGame(name: "Döner 2048", emoji: "🔢", base: 42_000),
        DuelGame(name: "Döner jumper", emoji: "🦘", base: 42_000)
    ]

    static func game(_ name: String) -> DuelGame? { games.first { $0.name == name } }

    static let rivalName = "Knoblauch Kevin"
    static let rivalEmoji = "🧄"

    static let openers = [
        "morning loser. i already warmed up. 🧄",
        "today's the day i take your coins. and your dignity.",
        "i ate 4 garlic bulbs for breakfast. i am unstoppable.",
        "you vs me again? cute.",
        "my grandma plays better than you and she's a clove.",
        "i trained all night. you slept. that's the difference."
    ]
    static let taunts = [
        "you smell like a döner left in the sun",
        "garlic is just onion's ugly cousin",
        "i'll beat you with my eyes closed",
        "is that your best? sad.",
        "i've seen onions with better reflexes",
        "go home kevin",
        "your score is a rounding error",
        "even zoran thinks you're mid"
    ]
    static let repliesWinning = [
        "says the guy who's losing 😂",
        "keep talking. scoreboard says otherwise.",
        "i'm not even trying today.",
        "ok and? look at the numbers habibi.",
        "cry about it."
    ]
    static let repliesLosing = [
        "...the sun was in my eyes.",
        "lag. it was lag. i swear.",
        "enjoy it while it lasts. 🧄",
        "i let you win. it's called charity.",
        "my phone was at 2 %. doesn't count."
    ]
    static let beatenLines = [
        "WHAT. who taught you %@??",
        "%@ is rigged. i'm calling the döner police.",
        "ok fine, %@ is yours. the others are mine.",
        "you got lucky in %@. that's all."
    ]
}

struct DuelLine: Codable, Identifiable {
    var id = UUID()
    var me: Bool
    var text: String
}

@MainActor
final class DuelStore: ObservableObject {
    static let shared = DuelStore()

    struct Saved: Codable {
        var day = ""
        var games: [String] = []              // today's 3 duel games
        var targets: [String: Int] = [:]      // Kevin's final score per game today
        var mine: [String: Int] = [:]         // your coins per game today
        var best: [String: Int] = [:]         // your best day per game, ever
        var beaten: [String] = []             // duel games you beat today
        var wonToday = false
        var sweptToday = false
        var wins = 0
        var losses = 0
        var streak = 0
        var bestStreak = 0
        var strength = 1.0
        var chat: [DuelLine] = []
        var lastResult = ""
    }

    @Published private(set) var s: Saved

    private static let url: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("duel.json")
    }()

    init() {
        if let data = try? Data(contentsOf: Self.url), let saved = try? JSONDecoder().decode(Saved.self, from: data) {
            s = saved
        } else {
            s = Saved()
        }
        roll()
    }

    private func save() {
        CloudSync.shared.touch("duel")
        if let data = try? JSONEncoder().encode(s) { try? data.write(to: Self.url, options: .atomic) }
    }

    // MARK: Days

    /// Starts a new duel when the day changed. An unfinished duel counts as a loss.
    func roll() {
        let today = Quests.dayKey()
        guard s.day != today else { return }
        if !s.day.isEmpty {
            if s.wonToday {
                s.lastResult = s.sweptToday ? "yesterday: you swept all 3. kevin is still crying." : "yesterday: you won the duel."
            } else {
                s.losses += 1
                s.streak = 0
                s.strength = max(0.6, s.strength - 0.05)
                s.lastResult = s.beaten.isEmpty ? "yesterday: kevin won. you didn't even show up." : "yesterday: kevin won \(3 - s.beaten.count)–\(s.beaten.count)."
            }
        }
        s.day = today
        var rng = SeededRandom(seed: "duel." + today)
        s.games = Array(DuelCatalog.games.shuffled(using: &rng).prefix(3)).map(\.name)
        s.targets = [:]
        for name in s.games {
            let base = max(DuelCatalog.game(name)?.base ?? 500, s.best[name] ?? 0)
            let factor = Double.random(in: 0.7...1.2, using: &rng) * s.strength
            s.targets[name] = max(10, Int((Double(base) * factor / 10).rounded()) * 10)
        }
        s.mine = [:]
        s.beaten = []
        s.wonToday = false
        s.sweptToday = false
        s.chat = [DuelLine(me: false, text: DuelCatalog.openers.randomElement(using: &rng) ?? "hi.")]
        save()
    }

    // MARK: Kevin's score

    /// How much of his final score he has "played" so far: 15 % at 7 am, all of it at 8 pm.
    static func revealed(_ now: Date = Date()) -> Double {
        let c = Calendar.current.dateComponents([.hour, .minute], from: now)
        let h = Double(c.hour ?? 0) + Double(c.minute ?? 0) / 60
        return min(1, max(0.15, 0.15 + (h - 7) / 13 * 0.85))
    }

    static var isFinal: Bool { revealed() >= 1 }

    func target(_ game: String) -> Int { s.targets[game] ?? 0 }
    func mine(_ game: String) -> Int { s.mine[game] ?? 0 }
    func beaten(_ game: String) -> Bool { s.beaten.contains(game) }

    /// What Kevin shows right now (his final once you beat him or after 8 pm).
    func shown(_ game: String) -> Int {
        let t = target(game)
        if beaten(game) || Self.isFinal { return t }
        return Int((Double(t) * Self.revealed() / 10).rounded()) * 10
    }

    var reward: Int { 2_000 + 300 * min(s.streak, 10) }
    static let sweepBonus = 1_000

    // MARK: Tracking (called from Economy.earn for .games)

    func earned(_ amount: Int, note: String) {
        guard amount > 0 else { return }
        roll()
        let game = note.components(separatedBy: " (").first ?? note
        s.mine[game, default: 0] += amount
        s.best[game] = max(s.best[game] ?? 0, s.mine[game] ?? 0)
        if s.games.contains(game), !s.beaten.contains(game), mine(game) > target(game) {
            s.beaten.append(game)
            let line = DuelCatalog.beatenLines.randomElement() ?? "%@?!"
            s.chat.append(DuelLine(me: false, text: line.replacingOccurrences(of: "%@", with: game)))
            Economy.shared.show("🧄 You beat Kevin in \(game)!")
            hapticNote(.success)
            if s.beaten.count >= 2, !s.wonToday { win() }
            if s.beaten.count == 3, !s.sweptToday {
                s.sweptToday = true
                Economy.shared.earn(Self.sweepBonus, .bonus, "Duel sweep vs Kevin")
                s.chat.append(DuelLine(me: false, text: "3–0?? i'm deleting my account."))
            }
        }
        save()
    }

    private func win() {
        let pay = reward
        s.wonToday = true
        s.wins += 1
        s.streak += 1
        s.bestStreak = max(s.bestStreak, s.streak)
        s.strength = min(1.8, s.strength + 0.06)
        save()
        Economy.shared.earn(pay, .bonus, "Won the duel vs Kevin")
        Economy.shared.addXP(100, "Duel")
        Economy.shared.setMax("duelStreak", Double(s.streak))
        Economy.shared.show("🧄 Duel won! +\(pay.formatted()) ♿")
        s.chat.append(DuelLine(me: false, text: "fine. you win today. tomorrow i come back with MORE garlic."))
        SelfBetStore.shared.check()
    }

    // MARK: Trash talk

    var tauntChoices: [String] {
        var rng = SeededRandom(seed: "taunt.\(s.day).\(s.chat.count)")
        return Array(DuelCatalog.taunts.shuffled(using: &rng).prefix(3))
    }

    var canTalk: Bool { s.chat.filter(\.me).count < 15 }

    /// You're ahead when you've beaten more games than he still leads.
    var youLead: Bool { s.beaten.count >= 2 || (s.beaten.count == 1 && s.games.allSatisfy { beaten($0) || mine($0) * 2 > shown($0) }) }

    func say(_ text: String) {
        guard canTalk else { return }
        roll()
        s.chat.append(DuelLine(me: true, text: text))
        save()
        hapticTap()
        let lines = youLead ? DuelCatalog.repliesLosing : DuelCatalog.repliesWinning
        let reply = lines.randomElement() ?? "..."
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            self.s.chat.append(DuelLine(me: false, text: reply))
            self.save()
            hapticTap(.soft)
        }
    }
}

// MARK: - Duel screen

struct DuelView: View {
    let onBack: () -> Void
    let onPlay: (String) -> Void
    @ObservedObject private var duel = DuelStore.shared
    @ObservedObject private var eco = Economy.shared

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        BackArrow(action: onBack)
                        Spacer()
                        CoinAmount(amount: eco.balance).padding(.horizontal, 12).frame(height: 40).themedSurface(cornerRadius: 20)
                    }
                    Text("duel").font(.system(size: 34, weight: .light, design: .serif)).italic()

                    header
                    TimelineView(.periodic(from: .now, by: 60)) { _ in
                        VStack(spacing: 10) {
                            ForEach(duel.s.games, id: \.self) { row($0) }
                        }
                    }
                    status
                    chat

                    Text("kevin plays the same games as you. his scores grow through the day and are final at 8 pm. beat 2 of his 3 to win. every win makes him stronger.")
                        .font(.system(size: 14, weight: .light, design: .serif)).italic()
                        .foregroundStyle(.secondary)
                        .padding(.bottom, 30)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
        }
        .onAppear { duel.roll() }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Text(DuelCatalog.rivalEmoji).font(.system(size: 54))
            VStack(alignment: .leading, spacing: 4) {
                Text(DuelCatalog.rivalName).font(.headline)
                Text("strength \(Int(duel.s.strength * 100)) %").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Text("you \(duel.s.wins)").foregroundStyle(.green)
                    Text("kevin \(duel.s.losses)").foregroundStyle(.red)
                    if duel.s.streak > 0 { Text("🔥 \(duel.s.streak)") }
                }
                .font(.subheadline.weight(.heavy).monospacedDigit())
            }
            Spacer()
        }
        .padding(16)
        .themedSurface(cornerRadius: 22)
    }

    private func row(_ name: String) -> some View {
        let game = DuelCatalog.game(name)
        let mine = duel.mine(name)
        let his = duel.shown(name)
        let beat = duel.beaten(name)
        let settled = beat || DuelStore.isFinal
        return Button { onPlay(name) } label: {
            HStack(spacing: 12) {
                Text(game?.emoji ?? "🎮").font(.system(size: 30))
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(name).font(.headline)
                        Spacer()
                        if beat {
                            Text("beaten").font(.caption.weight(.heavy)).foregroundStyle(.green)
                        } else {
                            Text("play ›").font(.caption.weight(.heavy)).foregroundStyle(.secondary)
                        }
                    }
                    HStack(spacing: 6) {
                        Text("you").font(.caption).foregroundStyle(.secondary)
                        CoinAmount(amount: mine, size: 13)
                        Spacer()
                        Text(settled ? "kevin" : "kevin so far").font(.caption).foregroundStyle(.secondary)
                        CoinAmount(amount: his, size: 13)
                    }
                    ProgressView(value: Double(min(mine, max(his, 1))), total: Double(max(his, 1)))
                        .tint(beat ? .green : .yellow)
                }
            }
            .padding(14)
            .themedSurface(cornerRadius: 20)
        }
        .buttonStyle(PlopButtonStyle())
    }

    private var status: some View {
        VStack(alignment: .leading, spacing: 6) {
            if duel.s.wonToday {
                Text(duel.s.sweptToday ? "3–0. you destroyed him today." : "you won today's duel!!!")
                    .font(.system(size: 20, weight: .light, design: .serif)).italic()
                if !duel.s.sweptToday {
                    HStack(spacing: 6) {
                        Text("beat the third one too for").font(.caption).foregroundStyle(.secondary)
                        CoinAmount(amount: DuelStore.sweepBonus, size: 12)
                    }
                }
            } else {
                HStack(spacing: 6) {
                    Text("win the duel:").font(.subheadline.weight(.semibold))
                    CoinAmount(amount: duel.reward, size: 14)
                    Text("· 100 XP").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
                Text("\(duel.s.beaten.count) of 2 beaten · new duel in \(QuestsView.left(until: Quests.ends(.daily)))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !duel.s.lastResult.isEmpty {
                Text(duel.s.lastResult).font(.system(size: 14, weight: .light, design: .serif)).italic().foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .themedSurface(cornerRadius: 22)
    }

    private var chat: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("trash talk").font(.system(size: 17, weight: .light, design: .serif)).italic()
            VStack(spacing: 6) {
                ForEach(duel.s.chat.suffix(12)) { line in
                    HStack {
                        if line.me { Spacer(minLength: 40) }
                        Text(line.me ? line.text : "\(DuelCatalog.rivalEmoji) \(line.text)")
                            .font(.subheadline)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(line.me ? Color.blue.opacity(0.55) : Color.white.opacity(0.1),
                                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        if !line.me { Spacer(minLength: 40) }
                    }
                }
            }
            if duel.canTalk {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(duel.tauntChoices, id: \.self) { t in
                            OptionPill(title: t, selected: false) { duel.say(t) }
                        }
                    }
                }
            } else {
                Text("kevin muted you for today.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .themedSurface(cornerRadius: 22)
    }
}

// MARK: - Cloud sync (CloudSync.swift)

extension DuelStore {
    func syncData() -> Data? { try? JSONEncoder().encode(s) }

    /// Takes over the save from another device. Returns it re-encoded, or nil if it doesn't decode.
    func applySynced(_ data: Data) -> Data? {
        guard let new = try? JSONDecoder().decode(Saved.self, from: data) else { return nil }
        s = new
        save()
        return try? JSONEncoder().encode(new)
    }
}
