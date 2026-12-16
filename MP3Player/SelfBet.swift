import SwiftUI
import UIKit

// v7.9: Bet on yourself. Put coins on your own goal for today ("listen 1 hour", "win the duel").
// Make it before midnight and you get your stake back times 1.5, 2 or 3. Miss it and the coins are gone.
// Up to 3 bets a day, one per goal. Own store selfbets.json.
// Progress comes from Quests (today's totals) and DuelStore. Quests.add calls check() after every event.

enum SelfGoal: String, Codable, CaseIterable, Identifiable {
    case minutes, rounds, skillCoins, gambleWins, distinctGames, dropLines, duel
    var id: String { rawValue }

    var emoji: String {
        switch self {
        case .minutes: return "🎧"
        case .rounds: return "🎮"
        case .skillCoins: return "🕹️"
        case .gambleWins: return "🎰"
        case .distinctGames: return "🎲"
        case .dropLines: return "🧱"
        case .duel: return "🧄"
        }
    }

    var title: String {
        switch self {
        case .minutes: return "Listen to music"
        case .rounds: return "Play rounds"
        case .skillCoins: return "Earn in skill games"
        case .gambleWins: return "Win gambling rounds"
        case .distinctGames: return "Play different games"
        case .dropLines: return "Clear Döner drop lines"
        case .duel: return "Beat Kevin today"
        }
    }

    /// Targets for easy / normal / hard.
    var targets: [Double] {
        switch self {
        case .minutes: return [30, 60, 120]
        case .rounds: return [10, 25, 50]
        case .skillCoins: return [100_000, 300_000, 700_000]
        case .gambleWins: return [3, 8, 20]
        case .distinctGames: return [4, 8, 15]
        case .dropLines: return [10, 25, 60]
        case .duel: return [1]
        }
    }

    var metric: QuestMetric? {
        switch self {
        case .minutes: return .minutes
        case .rounds: return .rounds
        case .skillCoins: return .skillCoins
        case .gambleWins: return .gambleWins
        case .distinctGames: return .distinctGames
        case .dropLines: return .dropLines
        case .duel: return nil
        }
    }

    func text(_ target: Double) -> String {
        let n = Int(target).formatted()
        switch self {
        case .minutes: return target >= 60 && Int(target) % 60 == 0 ? "Listen to music for \(Int(target) / 60) h" : "Listen to music for \(n) min"
        case .rounds: return "Play \(n) more rounds"
        case .skillCoins: return "Earn \(n) coins in skill games"
        case .gambleWins: return "Win \(n) gambling rounds"
        case .distinctGames: return "Play \(n) more different games"
        case .dropLines: return "Clear \(n) lines in Döner drop"
        case .duel: return "Win today's duel against Kevin"
        }
    }
}

enum SelfLevel: Int, CaseIterable {
    case easy, normal, hard
    var name: String { ["easy", "normal", "hard"][rawValue] }
    var multiplier: Double { [1.5, 2, 3][rawValue] }
}

struct SelfBet: Codable, Identifiable {
    enum State: String, Codable { case open, won, lost }
    var id = UUID()
    var goal: SelfGoal
    var target: Double
    var start: Double            // the metric's value when the bet was made
    var stake: Int
    var multiplier: Double
    var day: String
    var state = State.open

    var payout: Int { Int((Double(stake) * multiplier).rounded()) }
}

@MainActor
final class SelfBetStore: ObservableObject {
    static let shared = SelfBetStore()

    struct Saved: Codable {
        var bets: [SelfBet] = []        // today's and older ones (last 30 kept)
        var won = 0
        var lost = 0
        var profit = 0
        var lastSummary = ""
    }

    @Published private(set) var s: Saved
    static let perDay = 3

    private static let url: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("selfbets.json")
    }()

    init() {
        if let data = try? Data(contentsOf: Self.url), let saved = try? JSONDecoder().decode(Saved.self, from: data) {
            s = saved
        } else {
            s = Saved()
        }
    }

    private func save() {
        CloudSync.shared.touch("selfbets")
        if let data = try? JSONEncoder().encode(s) { try? data.write(to: Self.url, options: .atomic) }
    }

    // MARK: Queries

    var today: [SelfBet] { s.bets.filter { $0.day == Quests.dayKey() } }
    var placedToday: Int { today.count }
    func hasBet(_ goal: SelfGoal) -> Bool { today.contains { $0.goal == goal } }

    /// Biggest stake allowed: grows with your level.
    var maxStake: Int { min(Economy.shared.balance, max(5_000, Economy.shared.level * 2_000)) }

    func value(_ goal: SelfGoal) -> Double {
        if let m = goal.metric { return Quests.shared.today(m) }
        return duelWonToday ? 1 : 0
    }

    private var duelWonToday: Bool {
        DuelStore.shared.s.day == Quests.dayKey() && DuelStore.shared.s.wonToday
    }

    func progress(_ bet: SelfBet) -> Double {
        if bet.goal == .duel { return value(.duel) }
        return max(0, value(bet.goal) - bet.start)
    }

    func canPlace(_ goal: SelfGoal) -> Bool {
        if goal == .duel && duelWonToday { return false }
        return placedToday < Self.perDay && !hasBet(goal)
    }

    // MARK: Actions

    func place(_ goal: SelfGoal, level: SelfLevel, stake: Int) {
        expire()
        guard canPlace(goal), stake >= 10, stake <= maxStake else { return }
        let targets = goal.targets
        let target = targets[min(level.rawValue, targets.count - 1)]
        let mult = goal == .duel ? 2.5 : level.multiplier
        guard Economy.shared.spend(stake, .gambling, "Bet on yourself: \(goal.text(target))") else { return }
        let start = goal == .duel ? 0 : value(goal)
        s.bets.insert(SelfBet(goal: goal, target: target, start: start, stake: stake, multiplier: mult, day: Quests.dayKey()), at: 0)
        if s.bets.count > 30 { s.bets.removeLast(s.bets.count - 30) }
        save()
        hapticTap(.medium)
    }

    /// Pays bets that reached their goal and closes yesterday's open ones as lost.
    func check() {
        expire()
        var changed = false
        for i in s.bets.indices where s.bets[i].state == .open && s.bets[i].day == Quests.dayKey() {
            let bet = s.bets[i]
            if progress(bet) >= bet.target {
                s.bets[i].state = .won
                s.won += 1
                s.profit += bet.payout - bet.stake
                changed = true
                save()
                Economy.shared.earn(bet.payout, .gambling, "Bet on yourself won: \(bet.goal.text(bet.target))")
                Economy.shared.addXP(30, "Bet on yourself")
                Economy.shared.show("🤞 You believed in yourself: +\(bet.payout.formatted()) ♿")
                hapticNote(.success)
            }
        }
        if changed { save() }
    }

    private func expire() {
        let today = Quests.dayKey()
        var lostCoins = 0, lostCount = 0
        for i in s.bets.indices where s.bets[i].state == .open && s.bets[i].day != today {
            s.bets[i].state = .lost
            s.lost += 1
            s.profit -= s.bets[i].stake
            lostCoins += s.bets[i].stake
            lostCount += 1
        }
        if lostCount > 0 {
            s.lastSummary = "you missed \(lostCount) bet\(lostCount == 1 ? "" : "s") and lost \(lostCoins.formatted()) coins. believe harder."
            save()
        }
    }
}

// MARK: - Screen

struct SelfBetView: View {
    let onBack: () -> Void
    @ObservedObject private var store = SelfBetStore.shared
    @ObservedObject private var eco = Economy.shared
    @ObservedObject private var quests = Quests.shared
    @ObservedObject private var duel = DuelStore.shared

    @State private var goal = SelfGoal.minutes
    @State private var level = SelfLevel.normal
    @State private var stake = 500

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
                    Text("bet on yourself").font(.system(size: 34, weight: .light, design: .serif)).italic()

                    if !store.today.isEmpty {
                        VStack(spacing: 10) {
                            ForEach(store.today) { row($0) }
                        }
                    }
                    if !store.s.lastSummary.isEmpty {
                        Text(store.s.lastSummary).font(.system(size: 14, weight: .light, design: .serif)).italic().foregroundStyle(.secondary)
                    }

                    if store.placedToday < SelfBetStore.perDay {
                        newBet
                    } else {
                        Text("that's 3 bets for today. now go do it.")
                            .font(.system(size: 18, weight: .light, design: .serif)).italic()
                    }

                    record

                    Text("every goal counts from the moment you bet until midnight. make it and you get your stake back times 1.5, 2 or 3. miss it and kevin laughs at you.")
                        .font(.system(size: 14, weight: .light, design: .serif)).italic()
                        .foregroundStyle(.secondary)
                        .padding(.bottom, 30)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
        }
        .onAppear {
            store.check()
            if !store.canPlace(goal), let free = SelfGoal.allCases.first(where: { store.canPlace($0) }) { goal = free }
        }
    }

    private func row(_ bet: SelfBet) -> some View {
        let have = min(store.progress(bet), bet.target)
        let tint: Color = bet.state == .won ? .green : (bet.state == .lost ? .red : .yellow)
        return HStack(spacing: 12) {
            Text(bet.goal.emoji).font(.system(size: 30))
            VStack(alignment: .leading, spacing: 6) {
                Text(bet.goal.text(bet.target)).font(.headline)
                ProgressView(value: have, total: bet.target).tint(tint)
                HStack(spacing: 6) {
                    if bet.goal != .duel {
                        Text("\(Int(have).formatted()) / \(Int(bet.target).formatted())").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    Spacer()
                    CoinAmount(amount: bet.stake, size: 12)
                    Text("→").font(.caption).foregroundStyle(.secondary)
                    CoinAmount(amount: bet.payout, size: 12)
                }
            }
            if bet.state == .won {
                Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(.green)
            }
        }
        .padding(14)
        .themedSurface(cornerRadius: 20)
    }

    private var newBet: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("new bet · \(SelfBetStore.perDay - store.placedToday) left today")
                .font(.system(size: 17, weight: .light, design: .serif)).italic()

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(SelfGoal.allCases) { g in
                        OptionPill(title: "\(g.emoji) \(g.title)", selected: goal == g) { goal = g }
                            .opacity(store.canPlace(g) ? 1 : 0.35)
                            .disabled(!store.canPlace(g))
                    }
                }
            }

            if goal != .duel {
                HStack(spacing: 6) {
                    ForEach(SelfLevel.allCases, id: \.rawValue) { l in
                        OptionPill(title: "\(l.name) ×\(l.multiplier.formatted())", selected: level == l) { level = l }
                    }
                }
            }

            let target = goal.targets[min(level.rawValue, goal.targets.count - 1)]
            let mult = goal == .duel ? 2.5 : level.multiplier
            Text(goal.text(target)).font(.title3.weight(.semibold))
            if goal == .duel {
                Text("kevin today: \(duel.s.beaten.count) of 2 beaten. pays ×2.5.").font(.caption).foregroundStyle(.secondary)
            }

            stakePicker

            Button {
                store.place(goal, level: level, stake: stake)
                if let free = SelfGoal.allCases.first(where: { store.canPlace($0) }) { goal = free }
            } label: {
                HStack(spacing: 8) {
                    Text("I can do this").font(.headline)
                    Text("· win").font(.subheadline).foregroundStyle(.secondary)
                    CoinAmount(amount: Int((Double(stake) * mult).rounded()), size: 15)
                }
                .frame(maxWidth: .infinity).frame(height: 50)
                .background { LiquidGlassBackground(cornerRadius: 25, tint: .yellow, strong: true) }
            }
            .buttonStyle(PlopButtonStyle())
            .disabled(!store.canPlace(goal) || stake > store.maxStake || stake < 10)
            .opacity(store.canPlace(goal) && stake <= store.maxStake && stake >= 10 ? 1 : 0.5)
        }
        .padding(16)
        .themedSurface(cornerRadius: 22)
    }

    private var stakePicker: some View {
        let cap = store.maxStake
        let chips = [100, 500, 1_000, 5_000, 10_000, 50_000, 100_000].filter { $0 <= cap }
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("stake").font(.caption).foregroundStyle(.secondary)
                CoinAmount(amount: stake, size: 15)
                Spacer()
                Text("max").font(.caption).foregroundStyle(.secondary)
                CoinAmount(amount: cap, size: 12)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(chips, id: \.self) { c in
                        OptionPill(title: c >= 1000 ? "\(c / 1000)k" : "\(c)", selected: stake == c) { stake = c }
                    }
                    OptionPill(title: "max", selected: stake == cap) { stake = max(10, cap) }
                }
            }
        }
        .onAppear { stake = min(stake, max(10, cap)) }
        .onChange(of: cap) { _, new in stake = min(stake, max(10, new)) }
    }

    private var record: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("won \(store.s.won) · lost \(store.s.lost)").font(.subheadline.weight(.semibold))
                Text("all time").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            CoinAmount(amount: store.s.profit, size: 15, signed: true)
        }
        .padding(16)
        .themedSurface(cornerRadius: 22)
    }
}

// MARK: - Cloud sync (CloudSync.swift)

extension SelfBetStore {
    func syncData() -> Data? { try? JSONEncoder().encode(s) }

    /// Takes over the save from another device. Returns it re-encoded, or nil if it doesn't decode.
    func applySynced(_ data: Data) -> Data? {
        guard let new = try? JSONDecoder().decode(Saved.self, from: data) else { return nil }
        s = new
        save()
        return try? JSONEncoder().encode(new)
    }
}
