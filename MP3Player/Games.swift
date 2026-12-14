import SwiftUI
import UIKit

/// All game randomness comes from the system's secure random generator.
var secureRandom = SystemRandomNumberGenerator()

func delay(_ seconds: Double) async {
    try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
}

// MARK: - 123: random number

struct RandomNumberGame: View {
    let onBack: () -> Void
    @State private var number: Int?
    @State private var showNumber = false
    @State private var pressed = false
    @State private var rollTask: Task<Void, Never>?
    @State private var upper = 1000

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()

            VStack(spacing: 30) {
                Spacer()
                Text(number.map(String.init) ?? " ")
                    .font(.system(size: 76, weight: .bold, design: .rounded).monospacedDigit())
                    .scaleEffect(showNumber ? 1 : 0.3)
                    .opacity(showNumber ? 1 : 0)
                    .frame(height: 100)

                Text("♿")
                    .font(.system(size: 130))
                    .scaleEffect(pressed ? 0.8 : 1)
                    .onTapGesture(perform: roll)
                Spacer()

                // Range
                HStack(spacing: 12) {
                    ForEach([10, 100, 1000], id: \.self) { value in
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { upper = value }
                        } label: {
                            Text("1-\(value)")
                                .font(.system(size: 18, weight: .bold, design: .rounded))
                                .frame(maxWidth: .infinity)
                                .frame(height: 64)
                                .themedSurface(cornerRadius: 18)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .strokeBorder(Color.primary.opacity(upper == value ? 0.9 : 0), lineWidth: 2)
                                }
                                .scaleEffect(upper == value ? 1.04 : 1)
                        }
                        .buttonStyle(PlopButtonStyle())
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .frame(maxWidth: .infinity)

            BackArrow(action: onBack)
                .padding(.leading, 16)
                .padding(.top, 8)
        }
    }

    private func roll() {
        Economy.shared.addXP(1, "Games")
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        // plop
        withAnimation(.spring(response: 0.15, dampingFraction: 0.6)) { pressed = true }
        withAnimation(.easeOut(duration: 0.15)) { showNumber = false }

        let range = 1...upper
        rollTask?.cancel()
        rollTask = Task {
            await delay(0.13)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.45)) { pressed = false }
            await delay(0.87)            // number appears 1 s after the tap
            guard !Task.isCancelled else { return }
            number = Int.random(in: range, using: &secureRandom)
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            withAnimation(.spring(response: 0.4, dampingFraction: 0.55)) { showNumber = true }
        }
    }
}

// MARK: - Blackjack

struct PlayingCard: Identifiable, Equatable {
    enum Suit: CaseIterable {
        case spades, hearts, diamonds, clubs
        var symbol: String {
            switch self {
            case .spades: return "♠"
            case .hearts: return "♥"
            case .diamonds: return "♦"
            case .clubs: return "♣"
            }
        }
        var isRed: Bool { self == .hearts || self == .diamonds }
    }

    let id = UUID()
    let rank: Int        // 1 = Ace … 13 = King
    let suit: Suit

    var label: String {
        switch rank {
        case 1: return "A"
        case 11: return "J"
        case 12: return "Q"
        case 13: return "K"
        default: return "\(rank)"
        }
    }

    var value: Int { rank == 1 ? 11 : min(rank, 10) }

    static func freshDeck() -> [PlayingCard] {
        var deck: [PlayingCard] = []
        for suit in Suit.allCases { for rank in 1...13 { deck.append(PlayingCard(rank: rank, suit: suit)) } }
        return deck.shuffled(using: &secureRandom)
    }
}

/// Best blackjack total of a hand; soft = an Ace still counts as 11.
func blackjackTotal(_ cards: [PlayingCard]) -> (total: Int, soft: Bool) {
    var total = cards.reduce(0) { $0 + $1.value }
    var aces = cards.filter { $0.rank == 1 }.count
    while total > 21 && aces > 0 {
        total -= 10
        aces -= 1
    }
    return (total, aces > 0)
}

struct BlackjackGame: View {
    let onBack: () -> Void

    enum Outcome { case win, lose, push }

    @State private var deck: [PlayingCard] = []
    @State private var player: [PlayingCard] = []
    @State private var dealer: [PlayingCard] = []
    @State private var holeHidden = true
    @State private var outcome: Outcome?
    @State private var note: String?
    @State private var busy = false
    @State private var bet = 50
    @State private var stake = 0

    private var playerTotal: (total: Int, soft: Bool) { blackjackTotal(player) }
    private var dealerShown: Int {
        if holeHidden { return dealer.first.map { $0.value } ?? 0 }
        return blackjackTotal(dealer).total
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()

            VStack(spacing: 14) {
                // Table, seen from above
                ZStack {
                    RoundedRectangle(cornerRadius: 60, style: .continuous)
                        .fill(RadialGradient(colors: [Color(red: 0.07, green: 0.42, blue: 0.22),
                                                      Color(red: 0.02, green: 0.24, blue: 0.12)],
                                             center: .center, startRadius: 20, endRadius: 420))
                        .overlay(
                            RoundedRectangle(cornerRadius: 60, style: .continuous)
                                .strokeBorder(LinearGradient(colors: [Color(red: 0.45, green: 0.26, blue: 0.12),
                                                                      Color(red: 0.25, green: 0.13, blue: 0.05)],
                                                             startPoint: .top, endPoint: .bottom),
                                              lineWidth: 12)
                        )
                        .shadow(color: .black.opacity(0.5), radius: 20, y: 10)

                    VStack {
                        // Dealer
                        VStack(spacing: 8) {
                            Text(dealer.isEmpty ? "Dealer" : "Dealer · \(dealerShown)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.8))
                            HandView(cards: dealer, hideSecond: holeHidden)
                        }
                        .padding(.top, 34)

                        Spacer()

                        // Middle of the table
                        Group {
                            if let outcome {
                                VStack(spacing: 4) {
                                    Text(resultText(outcome))
                                        .font(.system(size: 34, weight: .bold, design: .serif))
                                        .foregroundStyle(resultColor(outcome))
                                        .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
                                    if let note {
                                        Text(note).font(.caption).foregroundStyle(.white.opacity(0.75))
                                    }
                                }
                                .transition(.scale(scale: 0.5).combined(with: .opacity))
                            } else if player.isEmpty {
                                Text("PLACE YOUR BET")
                                    .font(.system(size: 13, weight: .semibold, design: .serif))
                                    .tracking(3)
                                    .foregroundStyle(.white.opacity(0.5))
                            } else {
                                Text("DEALER STANDS ON 17")
                                    .font(.system(size: 11, weight: .semibold, design: .serif))
                                    .tracking(3)
                                    .foregroundStyle(.white.opacity(0.35))
                            }
                        }

                        Spacer()

                        // Player
                        VStack(spacing: 8) {
                            HandView(cards: player, hideSecond: false)
                            Text(player.isEmpty ? "You" : "You · \(playerTotal.total)\(playerTotal.soft && playerTotal.total < 21 ? " (soft)" : "")")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.8))
                        }
                        .padding(.bottom, 34)
                    }
                }
                .padding(.top, 60)

                // Controls
                if outcome == nil && !player.isEmpty {
                    HStack(spacing: 12) {
                        ActionButton(title: "Hit", icon: "plus") { hit() }
                            .disabled(busy || player.count < 2)
                        ActionButton(title: "Stand", icon: "hand.raised") { stand() }
                            .disabled(busy || player.count < 2)
                    }
                    .frame(height: 56)
                } else {
                    VStack(spacing: 10) {
                        BetBar(bet: $bet, disabled: busy)
                        ActionButton(title: player.isEmpty ? "Deal" : "Deal again", icon: "suit.spade.fill") { newRound() }
                            .disabled(busy)
                            .frame(height: 56)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)

            BackArrow(action: onBack)
                .padding(.leading, 16)
                .padding(.top, 8)
        }
    }

    private func resultText(_ o: Outcome) -> String {
        switch o {
        case .win: return "you won!!!"
        case .lose: return "you lost."
        case .push: return "push."
        }
    }

    private func resultColor(_ o: Outcome) -> Color {
        switch o {
        case .win: return .green
        case .lose: return .red
        case .push: return .white
        }
    }

    private func draw() -> PlayingCard {
        if deck.isEmpty { deck = PlayingCard.freshDeck() }
        return deck.removeLast()
    }

    private func newRound() {
        guard !busy, Economy.shared.bet(bet, game: "Blackjack") else { return }
        stake = bet
        busy = true
        withAnimation(.easeInOut(duration: 0.25)) {
            outcome = nil
            note = nil
            player = []
            dealer = []
        }
        holeHidden = true
        deck = PlayingCard.freshDeck()

        Task {
            await delay(0.35)
            // Real dealing order: player, dealer, player, dealer (face down)
            for step in 0..<4 {
                let card = draw()
                withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
                    if step % 2 == 0 { player.append(card) } else { dealer.append(card) }
                }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                await delay(0.35)
            }
            checkNaturals()
            busy = false
        }
    }

    private func checkNaturals() {
        let playerBJ = blackjackTotal(player).total == 21
        let dealerBJ = blackjackTotal(dealer).total == 21
        // Dealer peeks for blackjack when showing an Ace or a ten-value card
        let dealerPeeks = (dealer.first?.value ?? 0) >= 10
        if dealerPeeks && dealerBJ {
            reveal()
            finish(playerBJ ? .push : .lose, note: "Dealer has blackjack")
        } else if playerBJ {
            reveal()
            finish(dealerBJ ? .push : .win, note: dealerBJ ? "Both blackjack" : "Blackjack!")
        }
    }

    private func hit() {
        guard outcome == nil, !busy else { return }
        var card = draw()
        // house luck: a card that would bust you sometimes goes back under the deck
        if blackjackTotal(player + [card]).total > 21, Luck.retry(0.43), !deck.isEmpty {
            deck.insert(card, at: 0)
            card = draw()
        }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { player.append(card) }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let total = playerTotal.total
        if total > 21 {
            reveal()
            finish(.lose, note: "Bust")
        } else if total == 21 {
            stand()
        }
    }

    private func stand() {
        guard outcome == nil, !busy else { return }
        busy = true
        Task {
            await delay(0.2)
            reveal()
            await delay(0.7)
            // Dealer draws to 17 and stands on all 17s
            while blackjackTotal(dealer).total < 17 {
                var card = draw()
                // house luck: now and then a card that would beat you goes back under the deck
                let after = blackjackTotal(dealer + [card]).total
                if after >= 17, after <= 21, after > playerTotal.total, Luck.retry(0.43), !deck.isEmpty {
                    deck.insert(card, at: 0)
                    card = draw()
                }
                withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { dealer.append(card) }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                await delay(0.65)
            }
            let p = playerTotal.total
            let d = blackjackTotal(dealer).total
            if d > 21 {
                finish(.win, note: "Dealer busts")
            } else if p > d {
                finish(.win, note: "\(p) beats \(d)")
            } else if p < d {
                finish(.lose, note: "\(d) beats \(p)")
            } else {
                finish(.push, note: "Both \(p)")
            }
            busy = false
        }
    }

    private func reveal() {
        withAnimation(.easeInOut(duration: 0.45)) { holeHidden = false }
    }

    private func finish(_ result: Outcome, note: String) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.6)) {
            outcome = result
            self.note = note
        }
        UINotificationFeedbackGenerator().notificationOccurred(result == .win ? .success : (result == .lose ? .error : .warning))
        switch result {
        case .win:
            let natural = note == "Blackjack!"
            Economy.shared.payout(natural ? stake * 5 / 2 : stake * 2, bet: stake, game: "Blackjack")
        case .push:
            Economy.shared.payout(stake, bet: stake, game: "Blackjack")
        case .lose:
            Economy.shared.lost(stake)
        }
    }
}

private struct ActionButton: View {
    let title: String
    let icon: String
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .themedSurface(cornerRadius: 16)
                .opacity(isEnabled ? 1 : 0.45)
        }
        .buttonStyle(PlopButtonStyle())
    }
}

private struct HandView: View {
    let cards: [PlayingCard]
    let hideSecond: Bool

    var body: some View {
        HStack(spacing: cards.count > 4 ? -44 : -30) {
            ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                FlipCard(card: card, angle: (hideSecond && index == 1) ? 180 : 0)
                    .rotationEffect(.degrees(Double(index - cards.count / 2) * 3))
                    .transition(.offset(y: -400).combined(with: .opacity))
            }
        }
        .frame(height: 112)
    }
}

/// A card that turns over (0° = face up, 180° = face down).
private struct FlipCard: View, Animatable {
    let card: PlayingCard
    var angle: Double
    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        Group {
            if angle < 90 {
                CardFace(card: card)
            } else {
                CardBack().scaleEffect(x: -1, y: 1)
            }
        }
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
    }
}

struct CardFace: View {
    let card: PlayingCard

    var body: some View {
        let color: Color = card.suit.isRed ? Color(red: 0.8, green: 0.08, blue: 0.12) : .black
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color.white)
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.black.opacity(0.15), lineWidth: 0.5))
            .overlay(alignment: .topLeading) { corner.padding(5) }
            .overlay(alignment: .bottomTrailing) { corner.rotationEffect(.degrees(180)).padding(5) }
            .overlay {
                if card.rank > 10 {
                    // Face cards: framed letter
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(color.opacity(0.5), lineWidth: 1)
                        .padding(EdgeInsets(top: 20, leading: 14, bottom: 20, trailing: 14))
                        .overlay {
                            VStack(spacing: -2) {
                                Text(card.label).font(.system(size: 26, weight: .bold, design: .serif))
                                Text(card.suit.symbol).font(.system(size: 16))
                            }
                        }
                } else {
                    Text(card.suit.symbol).font(.system(size: card.rank == 1 ? 40 : 30))
                }
            }
            .foregroundStyle(color)
            .frame(width: 72, height: 104)
            .shadow(color: .black.opacity(0.35), radius: 4, y: 3)
    }

    private var corner: some View {
        VStack(spacing: -3) {
            Text(card.label).font(.system(size: 15, weight: .bold, design: .serif))
            Text(card.suit.symbol).font(.system(size: 12))
        }
    }
}

struct CardBack: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color.white)
            .overlay {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color(red: 0.62, green: 0.08, blue: 0.12))
                    .overlay {
                        Canvas { ctx, size in
                            var path = Path()
                            let step: CGFloat = 8
                            var x: CGFloat = -size.height
                            while x < size.width {
                                path.move(to: CGPoint(x: x, y: 0))
                                path.addLine(to: CGPoint(x: x + size.height, y: size.height))
                                path.move(to: CGPoint(x: x + size.height, y: 0))
                                path.addLine(to: CGPoint(x: x, y: size.height))
                                x += step
                            }
                            ctx.stroke(path, with: .color(.white.opacity(0.22)), lineWidth: 1)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    }
                    .padding(5)
            }
            .frame(width: 72, height: 104)
            .shadow(color: .black.opacity(0.35), radius: 4, y: 3)
    }
}

// MARK: - Coin flip

/// Golden $7 coin. Heads: the wheelchair symbol stamped in. Tails: a big 7.
struct CoinFace: View {
    let heads: Bool
    let size: CGFloat

    private let light = Color(red: 1.0, green: 0.88, blue: 0.45)
    private let mid = Color(red: 0.88, green: 0.66, blue: 0.2)
    private let dark = Color(red: 0.55, green: 0.36, blue: 0.08)

    var body: some View {
        ZStack {
            // Metal
            Circle().fill(AngularGradient(colors: [light, mid, dark, mid, light, mid, dark, mid, light],
                                          center: .center))
            Circle().fill(RadialGradient(colors: [mid.opacity(0.0), mid.opacity(0.9)],
                                         center: .center, startRadius: 0, endRadius: size * 0.5))
            Circle().fill(RadialGradient(colors: [.white.opacity(0.45), .clear],
                                         center: UnitPoint(x: 0.3, y: 0.25), startRadius: 0, endRadius: size * 0.6))

            // Raised rim
            Circle().strokeBorder(LinearGradient(colors: [light, dark], startPoint: .topLeading, endPoint: .bottomTrailing),
                                  lineWidth: size * 0.07)
            Circle().inset(by: size * 0.07)
                .strokeBorder(dark.opacity(0.6), lineWidth: max(1, size * 0.008))

            // Bead ring
            ForEach(0..<44, id: \.self) { i in
                Circle()
                    .fill(dark.opacity(0.45))
                    .frame(width: size * 0.022, height: size * 0.022)
                    .offset(y: -size * 0.385)
                    .rotationEffect(.degrees(Double(i) / 44 * 360))
            }

            // Stamp
            Group {
                if heads {
                    Text("♿")
                        .font(.system(size: size * 0.42))
                        .grayscale(1)
                        .colorMultiply(mid)
                        .contrast(1.15)
                } else {
                    VStack(spacing: -size * 0.03) {
                        Text("7")
                            .font(.system(size: size * 0.5, weight: .black, design: .serif))
                            .foregroundStyle(LinearGradient(colors: [mid, dark], startPoint: .top, endPoint: .bottom))
                        Text("DOLLARS")
                            .font(.system(size: max(5, size * 0.065), weight: .bold, design: .serif))
                            .tracking(size * 0.02)
                            .foregroundStyle(dark.opacity(0.85))
                    }
                }
            }
            // Pressed-in look: light edge on the top-left, shadow on the bottom-right
            .shadow(color: .white.opacity(0.55), radius: 0, x: -size * 0.006, y: -size * 0.006)
            .shadow(color: dark.opacity(0.9), radius: 0, x: size * 0.008, y: size * 0.008)
        }
        .frame(width: size, height: size)
        .compositingGroup()
    }
}

/// Coin turning over its horizontal axis (0° = heads, 180° = tails).
private struct FlippingCoin: View, Animatable {
    var angle: Double
    let size: CGFloat
    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        let turned = angle.truncatingRemainder(dividingBy: 360)
        let normal = turned < 0 ? turned + 360 : turned
        let showHeads = normal < 90 || normal > 270
        CoinFace(heads: showHeads, size: size)
            .scaleEffect(x: 1, y: showHeads ? 1 : -1)
            .rotation3DEffect(.degrees(angle), axis: (x: 1, y: 0, z: 0), perspective: 0.35)
    }
}

struct CoinFlipGame: View {
    let onBack: () -> Void
    @State private var angle: Double = 0
    @State private var lift: CGFloat = 0
    @State private var landScale: CGFloat = 1
    @State private var flipping = false
    @State private var result: Bool?
    @State private var bet = 50
    @State private var call: Bool?
    @State private var won: Bool?

    private let coinSize: CGFloat = 220

    var body: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()

            VStack(spacing: 34) {
                Spacer()
                ZStack {
                    // Shadow on the "table"
                    Ellipse()
                        .fill(Color.black.opacity(0.45))
                        .frame(width: coinSize * 0.85, height: coinSize * 0.16)
                        .blur(radius: 10)
                        .scaleEffect(1 + lift / 500)
                        .opacity(Double(1 + lift / 400))
                        .offset(y: coinSize * 0.56)

                    FlippingCoin(angle: angle, size: coinSize)
                        .scaleEffect(landScale * (1 - lift / 1200))
                        .offset(y: lift)
                        .onTapGesture { flip(calling: nil) }
                }

                VStack(spacing: 4) {
                    Text(result.map { $0 ? "heads" : "tails" } ?? " ")
                        .font(.system(size: 30, weight: .light, design: .serif))
                        .italic()
                        .tracking(1.5)
                    if let won {
                        Text(won ? "you won!!!" : "you lost.")
                            .font(.system(size: 22, weight: .bold, design: .serif))
                            .foregroundStyle(won ? Color.green : Color.red)
                    }
                }
                .opacity(result == nil ? 0 : 1)
                Spacer()
                VStack(spacing: 10) {
                    BetBar(bet: $bet, disabled: flipping)
                    HStack(spacing: 10) {
                        GameButton(title: "Bet heads ♿", icon: "arrow.up.circle") { flip(calling: true) }
                        GameButton(title: "Bet tails 7", icon: "arrow.down.circle") { flip(calling: false) }
                    }
                    .disabled(flipping)
                    Text("wins pay ×1.95 · tap the coin for a free flip")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 20)
            }
            .frame(maxWidth: .infinity)

            BackArrow(action: onBack)
                .padding(.leading, 16)
                .padding(.top, 8)
        }
    }

    private func flip(calling: Bool?) {
        guard !flipping else { return }
        if let calling {
            guard Economy.shared.bet(bet, game: "Coin flip") else { return }
            call = calling
        } else {
            call = nil
        }
        let stake = bet
        flipping = true
        withAnimation(.easeOut(duration: 0.2)) { result = nil; won = nil }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()

        var heads = Bool.random(using: &secureRandom)
        if let call { heads = Luck.win(0.5) ? call : !call }   // house luck
        let currentlyHeads = Int((angle / 180).rounded()) % 2 == 0
        // Three full flips, plus half a flip if the side has to change
        let target = angle + 1080 + (heads == currentlyHeads ? 0 : 180)

        withAnimation(.timingCurve(0.3, 0.6, 0.4, 1, duration: 1.35)) { angle = target }
        withAnimation(.easeOut(duration: 0.65)) { lift = -190 }

        Task {
            await delay(0.65)
            withAnimation(.easeIn(duration: 0.6)) { lift = 0 }
            await delay(0.65)
            // Landing
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            withAnimation(.spring(response: 0.12, dampingFraction: 0.5)) { landScale = 0.94 }
            await delay(0.1)
            withAnimation(.spring(response: 0.3, dampingFraction: 0.45)) { landScale = 1 }
            withAnimation(.easeOut(duration: 0.3)) {
                result = heads
                if let call { won = call == heads }
            }
            if let call {
                if call == heads {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    Economy.shared.payout(stake * 195 / 100, bet: stake, game: "Coin flip")
                } else {
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                    Economy.shared.lost(stake)
                }
            } else {
                Economy.shared.addXP(1, "Games")
            }
            flipping = false
        }
    }
}
