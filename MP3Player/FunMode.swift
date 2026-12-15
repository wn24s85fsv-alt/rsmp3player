import SwiftUI

/// Hidden games screen reached by triple-tapping the home screen.
struct FunView: View {
    let onBack: () -> Void

    enum Game { case number, blackjack, coin, eightBall, roulette, russian, slots, mirror, guess, flappy, double, ticTacToe, doner, snake, fortune, wallet, shop, profile, pet, boss, diary, mines, crash, stack, stocks, bank, lottery, secret, estate, crypto, rival, trophies, heist,
                hilo, tower, limbo, dice, plinko, poker, shell, potato, wheel, pusher,
                rush, slicer, roller, memory, lockpick, hoops,
                sauce, juggle, maze, spinner, drop,
                quests, vip,
                derby, pachinko, craps, street, giantSlots, multiSlots,
                invaders, donerCatch, pour, twenty48, jumper,
                duel, selfBet }
    @State private var game: Game?
    @State private var shopStart = ShopCategory.pet
    @State private var shopReturn: Game?
    @ObservedObject private var eco = Economy.shared
    @ObservedObject private var quests = Quests.shared
    @ObservedObject private var duel = DuelStore.shared

    private let columns = Array(repeating: GridItem(.fixed(100), spacing: 18), count: 3)

    var body: some View {
        ZStack {
            switch game {
            case nil:
                hub.transition(.opacity)
            case .number?:
                RandomNumberGame { open(nil) }.transition(.opacity)
            case .blackjack?:
                BlackjackGame { open(nil) }.transition(.opacity)
            case .coin?:
                CoinFlipGame { open(nil) }.transition(.opacity)
            case .eightBall?:
                EightBallGame { open(nil) }.transition(.opacity)
            case .roulette?:
                RouletteGame { open(nil) }.transition(.opacity)
            case .russian?:
                RussianRouletteGame { open(nil) }.transition(.opacity)
            case .slots?:
                SlotsGame { open(nil) }.transition(.opacity)
            case .mirror?:
                MagicMirrorGame { open(nil) }.transition(.opacity)
            case .guess?:
                GuessSongGame { open(nil) }.transition(.opacity)
            case .flappy?:
                FlappyGame { open(nil) }.transition(.opacity)
            case .double?:
                DoubleOrNothingGame { open(nil) }.transition(.opacity)
            case .ticTacToe?:
                TicTacToeGame { open(nil) }.transition(.opacity)
            case .doner?:
                DonerClickerGame { open(nil) }.transition(.opacity)
            case .snake?:
                SnakeGame { open(nil) }.transition(.opacity)
            case .fortune?:
                FortuneCookieGame { open(nil) }.transition(.opacity)
            case .wallet?:
                WalletView { open(nil) }.transition(.opacity)
            case .shop?:
                ShopView(onBack: { open(shopReturn); shopReturn = nil }, start: shopStart).transition(.opacity)
            case .profile?:
                ProfileView { open(nil) }.transition(.opacity)
            case .pet?:
                PetView(onBack: { open(nil) }, onShop: { openShop(.pet, from: .pet) }).transition(.opacity)
            case .boss?:
                BossLobbyView(onBack: { open(nil) }, onShop: { openShop(.boss, from: .boss) }).transition(.opacity)
            case .diary?:
                DiaryView { open(nil) }.transition(.opacity)
            case .mines?:
                MinesGame { open(nil) }.transition(.opacity)
            case .crash?:
                CrashGame { open(nil) }.transition(.opacity)
            case .stack?:
                DonerStackGame { open(nil) }.transition(.opacity)
            case .stocks?:
                StocksView { open(nil) }.transition(.opacity)
            case .bank?:
                BankView { open(nil) }.transition(.opacity)
            case .lottery?:
                LotteryView { open(nil) }.transition(.opacity)
            case .secret?:
                SecretShopView { open(nil) }.transition(.opacity)
            case .estate?:
                RealEstateView { open(nil) }.transition(.opacity)
            case .crypto?:
                CryptoView { open(nil) }.transition(.opacity)
            case .rival?:
                RivalView { open(nil) }.transition(.opacity)
            case .trophies?:
                TrophyRoomView { open(nil) }.transition(.opacity)
            case .heist?:
                HeistView { open(nil) }.transition(.opacity)
            case .hilo?:
                HiLoGame { open(nil) }.transition(.opacity)
            case .tower?:
                OnionTowerGame { open(nil) }.transition(.opacity)
            case .limbo?:
                LimboGame { open(nil) }.transition(.opacity)
            case .dice?:
                DiceGame { open(nil) }.transition(.opacity)
            case .plinko?:
                PlinkoGame { open(nil) }.transition(.opacity)
            case .poker?:
                VideoPokerGame { open(nil) }.transition(.opacity)
            case .shell?:
                ShellGame { open(nil) }.transition(.opacity)
            case .potato?:
                HotPotatoGame { open(nil) }.transition(.opacity)
            case .wheel?:
                MultiplierWheelGame { open(nil) }.transition(.opacity)
            case .pusher?:
                CoinPusherGame { open(nil) }.transition(.opacity)
            case .rush?:
                DonerRushGame { open(nil) }.transition(.opacity)
            case .slicer?:
                MeatSlicerGame { open(nil) }.transition(.opacity)
            case .roller?:
                EndlessRollerGame { open(nil) }.transition(.opacity)
            case .memory?:
                CoverMemoryGame { open(nil) }.transition(.opacity)
            case .lockpick?:
                LockPickerGame { open(nil) }.transition(.opacity)
            case .hoops?:
                BasketballGame { open(nil) }.transition(.opacity)
            case .sauce?:
                SauceAimGame { open(nil) }.transition(.opacity)
            case .juggle?:
                OnionJuggleGame { open(nil) }.transition(.opacity)
            case .maze?:
                TiltMazeGame { open(nil) }.transition(.opacity)
            case .spinner?:
                SpitSpinnerGame { open(nil) }.transition(.opacity)
            case .drop?:
                DonerDropGame { open(nil) }.transition(.opacity)
            case .quests?:
                QuestsView { open(nil) }.transition(.opacity)
            case .vip?:
                VIPView { open(nil) }.transition(.opacity)
            case .derby?:
                DonerDerbyGame { open(nil) }.transition(.opacity)
            case .pachinko?:
                PachinkoGame { open(nil) }.transition(.opacity)
            case .craps?:
                CrapsGame { open(nil) }.transition(.opacity)
            case .street?:
                StreetCrossingGame { open(nil) }.transition(.opacity)
            case .giantSlots?:
                GiantSlotsGame { open(nil) }.transition(.opacity)
            case .multiSlots?:
                MultiSlotsGame { open(nil) }.transition(.opacity)
            case .invaders?:
                OnionInvadersGame { open(nil) }.transition(.opacity)
            case .donerCatch?:
                DonerCatchGame { open(nil) }.transition(.opacity)
            case .pour?:
                PerfectPourGame { open(nil) }.transition(.opacity)
            case .twenty48?:
                Doner2048Game { open(nil) }.transition(.opacity)
            case .jumper?:
                DonerJumperGame { open(nil) }.transition(.opacity)
            case .duel?:
                DuelView(onBack: { open(nil) }, onPlay: { name in open(Self.duelGame(name)) }).transition(.opacity)
            case .selfBet?:
                SelfBetView { open(nil) }.transition(.opacity)
            }
        }
        .overlay { EventOverlay() }
        .overlay { EconomyOverlay() }
        .overlay(alignment: .top) { FinanceNotice() }
        .onReceive(NotificationCenter.default.publisher(for: .openSecretShop)) { _ in open(.secret) }
        .onAppear {
            FinanceStore.shared.update()
            EmpireStore.shared.update()
            // one-time sorry gift: Döner drop didn't pay when you left mid-game (fixed in 7.6.1)
            if !UserDefaults.standard.bool(forKey: "gift.donerDrop.1") {
                UserDefaults.standard.set(true, forKey: "gift.donerDrop.1")
                eco.earn(5_000, .bonus, "Sorry gift: Döner drop payouts")
                eco.show("🎁 Sorry gift: +5,000 ♿ for the Döner drop bug")
            }
        }
        .onChange(of: game == nil) { _, home in
            // random events only pop up on the games screen itself
            if home { EmpireStore.shared.maybeEvent() }
        }
        .task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if game == nil { EmpireStore.shared.maybeEvent() }
        }
    }

    private func openShop(_ category: ShopCategory, from: Game?) {
        shopStart = category
        shopReturn = from
        open(.shop)
    }

    private func appTile(_ emoji: String, _ label: String, badge: Bool = false, action: @escaping () -> Void) -> some View {
        GameTile(action: action) {
            VStack(spacing: 4) {
                Text(emoji).font(.system(size: 38))
                Text(label).font(.system(size: 12, weight: .semibold, design: .rounded))
            }
            .overlay(alignment: .topTrailing) {
                if badge {
                    Circle().fill(Color.red).frame(width: 12, height: 12).offset(x: 16, y: -6)
                }
            }
        }
    }

    /// Rival duel rows open the game they're about.
    static func duelGame(_ name: String) -> Game? {
        switch name {
        case "Snake": return .snake
        case "Flappy": return .flappy
        case "Döner stack": return .stack
        case "Döner rush": return .rush
        case "Meat slicer": return .slicer
        case "Endless roller": return .roller
        case "Lock picker": return .lockpick
        case "Basketball": return .hoops
        case "Sauce aim": return .sauce
        case "Onion juggling": return .juggle
        case "Tilt maze": return .maze
        case "Spit spinner": return .spinner
        case "Döner drop": return .drop
        case "Onion invaders": return .invaders
        case "Döner catch": return .donerCatch
        case "Perfect pour": return .pour
        case "Döner 2048": return .twenty48
        case "Döner jumper": return .jumper
        default: return nil
        }
    }

    private func open(_ newGame: Game?) {
        withAnimation(.easeInOut(duration: 0.3)) { game = newGame }
    }

    private func memoryMini(_ mark: String) -> some View {
        Text(mark)
            .font(.system(size: 16, weight: .bold, design: .rounded))
            .frame(width: 30, height: 30)
            .background(Color(red: 0.35, green: 0.2, blue: 0.6).opacity(0.8), in: RoundedRectangle(cornerRadius: 6))
    }

    private func mini(_ mark: String) -> some View {
        Text(mark)
            .font(.system(size: 14))
            .frame(width: 22, height: 22)
            .background(Color.black.opacity(0.35))
    }

    private var hub: some View {
        ZStack(alignment: .topLeading) {
            ThemeBackground()
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    BackArrow(action: onBack)
                    Spacer()
                    Button { open(.profile) } label: {
                        HStack(spacing: 6) {
                            Text("\(eco.rank.emoji) \(eco.level)").font(.system(size: 15, weight: .heavy, design: .rounded))
                            Divider().frame(height: 16)
                            CoinAmount(amount: eco.balance, size: 15)
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 40)
                        .themedSurface(cornerRadius: 20)
                    }
                    .buttonStyle(PlopButtonStyle())
                }
                ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                Text("apps").font(.system(size: 15, weight: .light, design: .serif)).italic().foregroundStyle(.secondary)
                LazyVGrid(columns: columns, alignment: .leading, spacing: 18) {
                    GameTile { open(.wallet) } content: {
                        VStack(spacing: 4) {
                            CoinIcon(size: 44)
                            Text("Wallet").font(.system(size: 12, weight: .semibold, design: .rounded))
                        }
                        .overlay(alignment: .topTrailing) {
                            if eco.canClaimDaily {
                                Circle().fill(Color.red).frame(width: 12, height: 12).offset(x: 16, y: -6)
                            }
                        }
                    }
                    appTile("🛍️", "Shop") { openShop(.pet, from: nil) }
                    appTile("🎯", "Missions", badge: quests.anyClaimable) { open(.quests) }
                    appTile(quests.tier.emoji, "VIP") { open(.vip) }
                    appTile("🧄", "Duel", badge: !duel.s.wonToday && duel.s.beaten.count == 1) { open(.duel) }
                    appTile("🤞", "Bet on me") { open(.selfBet) }
                    appTile("⭐", "Level \(eco.level)") { open(.profile) }
                    appTile("🦊", PetStore.shared.p.name, badge: PetStore.shared.mood < 30 || PetStore.shared.p.ranAway) { open(.pet) }
                    appTile("🧅", "Boss") { open(.boss) }
                    appTile("📔", "Diary") { open(.diary) }
                    appTile("📈", "Stocks") { open(.stocks) }
                    appTile("🏦", "Bank") { open(.bank) }
                    appTile("🎟️", "Lotto") { open(.lottery) }
                    appTile("🏘️", "Estate") { open(.estate) }
                    appTile("💹", "Crypto") { open(.crypto) }
                    appTile("😈", "Rivals") { open(.rival) }
                    appTile("🏆", "Trophies") { open(.trophies) }
                    appTile("🦹", "Heist") { open(.heist) }
                }
                .frame(maxWidth: .infinity)
                section("🎰 casino", "bet your coins")
                LazyVGrid(columns: columns, alignment: .leading, spacing: 18) { casinoTiles }
                    .frame(maxWidth: .infinity)
                section("🕹️ skill", "play to earn coins")
                LazyVGrid(columns: columns, alignment: .leading, spacing: 18) { skillTiles }
                    .frame(maxWidth: .infinity)
                section("🎈 just for fun", "no coins, just fun")
                LazyVGrid(columns: columns, alignment: .leading, spacing: 18) { funTiles }
                    .frame(maxWidth: .infinity)
                SecretKey(spot: .hub)
                    .padding(.bottom, 30)
                }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
    }

    /// Betting games (bet → payout).
    @ViewBuilder private var casinoTiles: some View {
        GameTile("Blackjack") { open(.blackjack) } content: {
            ZStack {
                MiniCard(label: "K", suit: "♥").rotationEffect(.degrees(-12)).offset(x: -10)
                MiniCard(label: "A", suit: "♠").rotationEffect(.degrees(10)).offset(x: 10)
            }
        }
        GameTile("Coin flip") { open(.coin) } content: {
            CoinFace(heads: false, size: 62)
        }
        GameTile("Roulette") { open(.roulette) } content: {
            RouletteWheel(size: 68)
        }
        GameTile("Russian roulette") { open(.russian) } content: {
            // Apple's 🔫 points left; mirrored so it points right
            Text("🔫").font(.system(size: 50)).scaleEffect(x: -1, y: 1)
        }
        GameTile("Slots") { open(.slots) } content: {
            Text("🎰").font(.system(size: 50))
        }
        GameTile("Giant slots") { open(.giantSlots) } content: {
            Text("🎰").font(.system(size: 66))
        }
        GameTile("Multi slots") { open(.multiSlots) } content: {
            ZStack {
                Text("🎰").font(.system(size: 30)).offset(x: -16, y: -14)
                Text("🎰").font(.system(size: 30)).offset(x: 16, y: -14)
                Text("🎰").font(.system(size: 30)).offset(y: 16)
            }
        }
        GameTile("Double or nothing") { open(.double) } content: {
            Text("2x/🖕").font(.system(size: 22, weight: .black, design: .rounded))
        }
        GameTile("Mines") { open(.mines) } content: {
            VStack(spacing: 2) {
                HStack(spacing: 2) { Text("🥙"); Text("💣") }
                HStack(spacing: 2) { Text("💣"); Text("🥙") }
            }
            .font(.system(size: 26))
        }
        GameTile("Crash") { open(.crash) } content: {
            ZStack {
                Text("📈").font(.system(size: 44)).opacity(0.5)
                Text("🚀").font(.system(size: 34)).offset(x: 18, y: -18)
            }
        }
        GameTile("Hi-Lo") { open(.hilo) } content: {
            ZStack {
                MiniCard(label: "7", suit: "♦")
                VStack(spacing: 30) {
                    Image(systemName: "arrowtriangle.up.fill")
                    Image(systemName: "arrowtriangle.down.fill")
                }
                .font(.system(size: 14))
                .offset(x: 30)
            }
        }
        GameTile("Onion tower") { open(.tower) } content: {
            VStack(spacing: 3) {
                ForEach(0..<4, id: \.self) { row in
                    HStack(spacing: 3) {
                        ForEach(0..<3, id: \.self) { col in
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color.white.opacity(0.18))
                                .frame(width: 18, height: 12)
                                .overlay { if row == 0 && col == 1 { Text("🧅").font(.system(size: 10)) } }
                        }
                    }
                }
            }
        }
        GameTile("Limbo") { open(.limbo) } content: {
            Text("×2.00").font(.system(size: 26, weight: .black, design: .rounded)).foregroundStyle(.green)
        }
        GameTile("Dice") { open(.dice) } content: {
            Text("🎲").font(.system(size: 50))
        }
        GameTile("Plinko") { open(.plinko) } content: {
            VStack(spacing: 5) {
                ForEach(1..<5, id: \.self) { n in
                    HStack(spacing: 9) {
                        ForEach(0..<n, id: \.self) { _ in Circle().fill(Color.white.opacity(0.7)).frame(width: 5, height: 5) }
                    }
                }
            }
            .overlay(alignment: .top) {
                Circle().fill(Color(red: 1, green: 0.82, blue: 0.3)).frame(width: 11, height: 11).offset(x: 5, y: -12)
            }
        }
        GameTile("Video poker") { open(.poker) } content: {
            ZStack {
                MiniCard(label: "J", suit: "♠").rotationEffect(.degrees(-14)).offset(x: -14)
                MiniCard(label: "Q", suit: "♥").rotationEffect(.degrees(0))
                MiniCard(label: "K", suit: "♠").rotationEffect(.degrees(14)).offset(x: 14)
            }
        }
        GameTile("Shell game") { open(.shell) } content: {
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { _ in
                    CupShape().fill(Color(red: 0.8, green: 0.18, blue: 0.18)).frame(width: 24, height: 30)
                }
            }
            .overlay(alignment: .bottom) { Text("🥙").font(.system(size: 14)).offset(y: 16) }
        }
        GameTile("Hot potato") { open(.potato) } content: {
            ZStack {
                Text("🧅").font(.system(size: 46))
                Text("🔥").font(.system(size: 24)).offset(y: -26)
            }
        }
        GameTile("Wheel") { open(.wheel) } content: {
            MultiplierWheel(size: 70, labels: false)
        }
        GameTile("Coin pusher") { open(.pusher) } content: {
            ZStack {
                CoinIcon(size: 30).offset(x: -13, y: 9)
                CoinIcon(size: 30).offset(x: 13, y: 9)
                CoinIcon(size: 30).offset(y: -11)
            }
        }
        GameTile("Döner derby") { open(.derby) } content: {
            VStack(alignment: .leading, spacing: 3) {
                Text("🥙").font(.system(size: 20)).offset(x: 24)
                Text("🥙").font(.system(size: 20)).offset(x: 6)
                Text("🥙").font(.system(size: 20)).offset(x: 14)
            }
            .overlay(alignment: .trailing) { Rectangle().fill(Color.white.opacity(0.7)).frame(width: 2).offset(x: 34) }
        }
        GameTile("Pachinko") { open(.pachinko) } content: {
            ZStack {
                VStack(spacing: 7) {
                    ForEach(0..<4, id: \.self) { r in
                        HStack(spacing: 10) {
                            ForEach(0..<(r % 2 == 0 ? 4 : 3), id: \.self) { _ in Circle().fill(Color(white: 0.85)).frame(width: 4, height: 4) }
                        }
                    }
                }
                Circle().fill(RadialGradient(colors: [.white, Color(white: 0.55)], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 7))
                    .frame(width: 12, height: 12).offset(x: 6, y: -8)
                Text("🌷").font(.system(size: 14)).offset(y: 26)
            }
        }
        GameTile("Craps") { open(.craps) } content: {
            HStack(spacing: 4) {
                Text("⚂").font(.system(size: 40)).rotationEffect(.degrees(-12))
                Text("⚃").font(.system(size: 40)).rotationEffect(.degrees(10))
            }
        }
        GameTile("Street crossing") { open(.street) } content: {
            ZStack {
                HStack(spacing: 14) {
                    ForEach(0..<3, id: \.self) { _ in
                        VStack(spacing: 6) { ForEach(0..<4, id: \.self) { _ in Rectangle().fill(Color.white.opacity(0.5)).frame(width: 2, height: 8) } }
                    }
                }
                Text("♿").font(.system(size: 26)).offset(x: -24, y: 12)
                Text("🚗").font(.system(size: 22)).rotationEffect(.degrees(-90)).offset(x: 8, y: -16)
            }
        }
    }

    /// Games that pay coins for playing well.
    @ViewBuilder private var skillTiles: some View {
        GameTile("Flappy") { open(.flappy) } content: {
            ZStack {
                Canvas { ctx, size in
                    DonerSpit.draw(in: &ctx, rect: CGRect(x: size.width - 30, y: -10, width: 26, height: 34), plateAtBottom: true)
                    DonerSpit.draw(in: &ctx, rect: CGRect(x: size.width - 30, y: size.height - 28, width: 26, height: 38), plateAtBottom: false)
                }
                Text("♿").font(.system(size: 34)).offset(x: -14)
            }
            .frame(width: 84, height: 84)
            .clipped()
        }
        GameTile("Döner stack") { open(.stack) } content: {
            VStack(spacing: 2) {
                RoundedRectangle(cornerRadius: 4).fill(Color(red: 0.9, green: 0.25, blue: 0.2)).frame(width: 44, height: 10)
                RoundedRectangle(cornerRadius: 4).fill(Color(red: 0.35, green: 0.75, blue: 0.3)).frame(width: 52, height: 10).offset(x: 4)
                RoundedRectangle(cornerRadius: 4).fill(Color(red: 0.55, green: 0.32, blue: 0.15)).frame(width: 56, height: 10)
                RoundedRectangle(cornerRadius: 4).fill(Color(red: 0.93, green: 0.78, blue: 0.5)).frame(width: 60, height: 12)
            }
        }
        GameTile("Endless roller") { open(.roller) } content: {
            HStack(spacing: 0) {
                Text("💨").font(.system(size: 20))
                Text("♿").font(.system(size: 40))
                Text("🧅").font(.system(size: 18)).offset(y: 10)
            }
        }
        GameTile("Döner drop") { open(.drop) } content: {
            VStack(spacing: 2) {
                HStack(spacing: 2) { dropMini(2); dropMini(2); dropMini(2); Color.clear.frame(width: 12, height: 12) }
                HStack(spacing: 2) { Color.clear.frame(width: 12, height: 12); dropMini(2); Color.clear.frame(width: 12, height: 12); dropMini(6) }
                HStack(spacing: 2) { dropMini(0); dropMini(3); dropMini(3); dropMini(6) }
                HStack(spacing: 2) { dropMini(0); dropMini(4); dropMini(4); dropMini(6) }
            }
        }
        GameTile("Döner catch") { open(.donerCatch) } content: {
            ZStack {
                Text("🍅").font(.system(size: 22)).offset(x: -14, y: -24)
                Text("🥩").font(.system(size: 22)).offset(x: 16, y: -8)
                Text("🫓").font(.system(size: 40)).offset(y: 20)
            }
        }
        GameTile("Snake") { open(.snake) } content: {
            HStack(spacing: 2) {
                ForEach(0..<2, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 4).fill(Color(red: 0.16, green: 0.42, blue: 0.86)).frame(width: 14, height: 14)
                }
                Text("♿").font(.system(size: 20))
                Text("🥙").font(.system(size: 18)).padding(.leading, 4)
            }
        }
        GameTile("Guess the song") { open(.guess) } content: {
            ZStack {
                Text("🎵").font(.system(size: 40)).offset(x: -8, y: 4)
                Text("?").font(.system(size: 34, weight: .black, design: .rounded)).offset(x: 20, y: -14)
            }
        }
        GameTile("Fortune cookie") { open(.fortune) } content: {
            Text("🥠").font(.system(size: 50))
        }
        GameTile("Döner rush") { open(.rush) } content: {
            ZStack {
                Text("🧑‍🍳").font(.system(size: 42)).offset(x: -10, y: -4)
                Text("🥙").font(.system(size: 26)).offset(x: 20, y: 18)
            }
        }
        GameTile("Meat slicer") { open(.slicer) } content: {
            ZStack {
                Text("🍖").font(.system(size: 42)).offset(x: -10, y: 6)
                Text("🔪").font(.system(size: 30)).offset(x: 20, y: -16)
            }
        }
        GameTile("Cover memory") { open(.memory) } content: {
            VStack(spacing: 4) {
                HStack(spacing: 4) { memoryMini("?"); memoryMini("🥙") }
                HStack(spacing: 4) { memoryMini("🥙"); memoryMini("?") }
            }
        }
        GameTile("Lock picker") { open(.lockpick) } content: {
            Text("🔐").font(.system(size: 50))
        }
        GameTile("Basketball") { open(.hoops) } content: {
            ZStack {
                Ellipse().stroke(Color(red: 1, green: 0.45, blue: 0.1), lineWidth: 3).frame(width: 44, height: 10).offset(y: -14)
                Text("🏀").font(.system(size: 36)).offset(x: 8, y: 12)
            }
        }
        GameTile("Sauce aim") { open(.sauce) } content: {
            ZStack {
                Capsule().fill(Color(red: 0.93, green: 0.78, blue: 0.5)).frame(width: 70, height: 30).offset(y: 14)
                Path { p in
                    p.move(to: CGPoint(x: 4, y: 16))
                    p.addCurve(to: CGPoint(x: 62, y: 14), control1: CGPoint(x: 22, y: 2), control2: CGPoint(x: 42, y: 28))
                }
                .stroke(Color.white, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .frame(width: 66, height: 30)
                .offset(y: 14)
                Text("🧴").font(.system(size: 30)).offset(x: -18, y: -20)
            }
        }
        GameTile("Onion juggling") { open(.juggle) } content: {
            ZStack {
                Text("🧅").font(.system(size: 30)).offset(x: -18, y: 10)
                Text("🧅").font(.system(size: 30)).offset(x: 18, y: -14)
                Text("🧅").font(.system(size: 22)).offset(x: 4, y: -30).opacity(0.8)
            }
        }
        GameTile("Tilt maze") { open(.maze) } content: {
            ZStack {
                Path { p in
                    p.addRect(CGRect(x: 0, y: 0, width: 60, height: 60))
                    p.move(to: CGPoint(x: 20, y: 0)); p.addLine(to: CGPoint(x: 20, y: 40))
                    p.move(to: CGPoint(x: 40, y: 20)); p.addLine(to: CGPoint(x: 40, y: 60))
                }
                .stroke(Color.white.opacity(0.85), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .frame(width: 60, height: 60)
                Text("♿").font(.system(size: 14)).offset(x: -20, y: -20)
                Text("🥙").font(.system(size: 14)).offset(x: 20, y: 20)
            }
        }
        GameTile("Spit spinner") { open(.spinner) } content: {
            ZStack {
                Text("🍢").font(.system(size: 44)).rotationEffect(.degrees(-45))
                Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 16, weight: .bold)).offset(x: 24, y: -24)
            }
        }
        GameTile("Onion invaders") { open(.invaders) } content: {
            VStack(spacing: 4) {
                HStack(spacing: 4) { Text("🧅"); Text("🧅"); Text("🧅") }.font(.system(size: 16))
                HStack(spacing: 4) { Text("🧅"); Text("🧅") }.font(.system(size: 16))
                Text("🧴").font(.system(size: 24)).padding(.top, 6)
            }
        }
        GameTile("Perfect pour") { open(.pour) } content: {
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 6).fill(Color(white: 0.95)).frame(width: 40, height: 34)
                RoundedRectangle(cornerRadius: 6).strokeBorder(Color.white.opacity(0.8), lineWidth: 2).frame(width: 40, height: 56)
                Rectangle().fill(Color.red).frame(width: 48, height: 2).offset(y: -38)
            }
        }
        GameTile("Döner 2048") { open(.twenty48) } content: {
            VStack(spacing: 3) {
                HStack(spacing: 3) { memoryMini("🍅"); memoryMini("🥩") }
                HStack(spacing: 3) { memoryMini("🥬"); memoryMini("🥙") }
            }
        }
        GameTile("Döner jumper") { open(.jumper) } content: {
            ZStack {
                Capsule().fill(Color(red: 0.36, green: 0.78, blue: 0.32)).frame(width: 40, height: 8).offset(x: -14, y: 26)
                Capsule().fill(Color(red: 0.55, green: 0.36, blue: 0.2)).frame(width: 40, height: 8).offset(x: 16, y: -2)
                Text("🥙").font(.system(size: 34)).offset(x: -10, y: -14)
            }
        }
    }

    /// No coins, just fun.
    @ViewBuilder private var funTiles: some View {
        GameTile("123", coins: false) { open(.number) } content: {
            Text("123").font(.system(size: 30, weight: .bold, design: .rounded))
        }
        GameTile("8-ball", coins: false) { open(.eightBall) } content: {
            ZStack {
                Circle().fill(Color.white.opacity(0.18))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.4), lineWidth: 1))
                Circle().fill(RadialGradient(colors: [.white.opacity(0.5), .clear],
                                             center: UnitPoint(x: 0.3, y: 0.25), startRadius: 0, endRadius: 30))
                Circle().fill(Color.white).frame(width: 26, height: 26)
                    .overlay(Text("8").font(.system(size: 17, weight: .heavy, design: .rounded)).foregroundStyle(.black))
            }
            .frame(width: 62, height: 62)
        }
        GameTile("Magic mirror", coins: false) { open(.mirror) } content: {
            UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 5,
                                   bottomTrailingRadius: 5, topTrailingRadius: 20, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.2, green: 0.25, blue: 0.33), Color(red: 0.06, green: 0.07, blue: 0.12)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(
                    UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 5,
                                           bottomTrailingRadius: 5, topTrailingRadius: 20, style: .continuous)
                        .strokeBorder(LinearGradient(colors: [Color(red: 1, green: 0.88, blue: 0.5), Color(red: 0.62, green: 0.42, blue: 0.1)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 4)
                )
                .frame(width: 40, height: 66)
        }
        GameTile("Tic-tac-toe", coins: false) { open(.ticTacToe) } content: {
            VStack(spacing: 1) {
                HStack(spacing: 1) { mini("♿"); mini(""); mini("🥙") }
                HStack(spacing: 1) { mini(""); mini("♿"); mini("") }
                HStack(spacing: 1) { mini("🥙"); mini(""); mini("♿") }
            }
            .background(Color.primary.opacity(0.35))
        }
        GameTile("Döner clicker", coins: false) { open(.doner) } content: {
            ZStack {
                Text("🥙").font(.system(size: 50))
                Text("+1")
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .shadow(color: .black.opacity(0.6), radius: 2)
                    .offset(x: 26, y: -26)
            }
        }
    }

    private func section(_ title: String, _ hint: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(.system(size: 17, weight: .light, design: .serif)).italic()
            Text(hint).font(.system(size: 12, weight: .light, design: .serif)).italic().foregroundStyle(.secondary)
        }
        .padding(.top, 10)
    }
    private func dropMini(_ kind: Int) -> some View {
        RoundedRectangle(cornerRadius: 2).fill(DropModel.colors[kind]).frame(width: 12, height: 12)
    }
}

struct BackArrow: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.left")
                .font(.title3.weight(.semibold))
                .frame(width: 44, height: 44)
                .themedSurface(cornerRadius: 22)
        }
        .buttonStyle(.plain)
    }
}

private struct GameTile<Content: View>: View {
    let title: String?
    /// Games that win or pay ♿ coins get a little coin after their title.
    let coins: Bool
    let action: () -> Void
    let content: () -> Content
    /// Colour of the small game titles (Settings › Games screen). Hex, default white.
    @AppStorage("games.titleColor") private var titleHex = "FFFFFF"

    init(_ title: String? = nil, coins: Bool = true, action: @escaping () -> Void, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.coins = coins
        self.action = action
        self.content = content
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                content()
                    .frame(width: 100, height: 100)
                    .themedSurface(cornerRadius: 24)
                if let title {
                    HStack(spacing: 3) {
                        // same look as the "have fun!!!" intro: light serif italic
                        Text(title.lowercased())
                            .font(.system(size: 14, weight: .light, design: .serif))
                            .italic()
                            .tracking(0.3)
                            .foregroundStyle(Color(hex: titleHex) ?? .white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        if coins { CoinIcon(size: 12) }
                    }
                    .frame(width: 108)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PlopButtonStyle())
    }
}

/// Small squash-and-pop when pressed.
struct PlopButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.5), value: configuration.isPressed)
    }
}

private struct MiniCard: View {
    let label: String
    let suit: String
    var body: some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(Color.white)
            .frame(width: 34, height: 48)
            .overlay {
                VStack(spacing: 0) {
                    Text(label).font(.system(size: 14, weight: .bold, design: .serif))
                    Text(suit).font(.system(size: 14))
                }
                .foregroundStyle(suit == "♥" || suit == "♦" ? Color.red : Color.black)
            }
            .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
    }
}

// MARK: - Intro: knocked out → hearts → "have fun!!!"

/// "Knocked out" → darkness → heart confetti → "have fun!!!" → wake up.
struct KnockoutIntro: View {
    /// Blur applied to the app behind the overlay.
    @Binding var backgroundBlur: CGFloat
    /// Called while the screen is fully black: swap in the new screen behind it.
    let onDark: () -> Void
    let onFinish: () -> Void

    @State private var lids: CGFloat = 0          // 0 = eyes open, 1 = closed
    @State private var dim: Double = 0
    @State private var showConfetti = false
    @State private var reveal: CGFloat = 0
    @State private var textOpacity: Double = 0

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            ZStack {
                Color.black.opacity(dim)

                // Eyelids with soft edges
                VStack(spacing: 0) {
                    Rectangle().fill(Color.black)
                        .frame(height: max(0, h / 2 * lids) + 60)
                        .offset(y: -60)
                    Spacer(minLength: 0)
                    Rectangle().fill(Color.black)
                        .frame(height: max(0, h / 2 * lids) + 60)
                        .offset(y: 60)
                }
                .blur(radius: 28)

                if showConfetti {
                    HeartConfetti()
                }

                Text("have fun!!!")
                    .font(.system(size: 42, weight: .light, design: .serif))
                    .italic()
                    .tracking(1.5)
                    .foregroundStyle(
                        LinearGradient(colors: [.pink, .orange, .yellow, .mint, .cyan, .purple],
                                       startPoint: .leading, endPoint: .trailing)
                    )
                    .mask(alignment: .leading) {
                        GeometryReader { g in
                            LinearGradient(stops: [.init(color: .black, location: 0),
                                                   .init(color: .black, location: 0.75),
                                                   .init(color: .clear, location: 1)],
                                           startPoint: .leading, endPoint: .trailing)
                                .frame(width: g.size.width * 1.4 * reveal)
                        }
                    }
                    .opacity(textOpacity)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .task { await run() }
    }

    private func wait(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    private func run() async {
        // Getting knocked out: heavy blinking, vision blurs, then darkness
        withAnimation(.easeIn(duration: 0.8)) { lids = 0.6; dim = 0.35; backgroundBlur = 6 }
        await wait(0.85)
        withAnimation(.easeOut(duration: 0.4)) { lids = 0.25; dim = 0.15 }
        await wait(0.45)
        withAnimation(.easeIn(duration: 0.5)) { lids = 0.85; dim = 0.55; backgroundBlur = 12 }
        await wait(0.55)
        withAnimation(.easeOut(duration: 0.35)) { lids = 0.55; dim = 0.4 }
        await wait(0.4)
        withAnimation(.easeIn(duration: 1.0)) { lids = 1.1; dim = 1; backgroundBlur = 20 }
        await wait(1.3)

        // Darkness: swap the screen behind, then the hearts
        onDark()
        backgroundBlur = 0
        showConfetti = true
        await wait(1.0)

        // "have fun!!!" sweeps in from left to right, then fades away
        textOpacity = 1
        withAnimation(.easeInOut(duration: 1.4)) { reveal = 1 }
        await wait(2.6)
        withAnimation(.easeInOut(duration: 0.9)) { textOpacity = 0 }
        await wait(1.0)

        // Waking up into the new screen
        withAnimation(.easeInOut(duration: 1.3)) { lids = 0; dim = 0 }
        await wait(1.4)
        onFinish()
    }
}

/// Small colourful hearts bursting from the bottom corners.
struct HeartConfetti: View {
    private struct Particle {
        let x, y, vx, vy, spin, rotation, size, delay: Double
        let color: Color
    }

    @State private var particles: [Particle] = []
    @State private var start = Date()
    private let gravity = 900.0
    private let colors: [Color] = [.pink, .red, .orange, .yellow, .mint, .cyan, .blue, .purple]

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation) { timeline in
                Canvas { ctx, _ in
                    let t = timeline.date.timeIntervalSince(start)
                    let heart = ctx.resolve(Image(systemName: "heart.fill"))
                    for p in particles {
                        let age = t - p.delay
                        guard age >= 0 else { continue }
                        let x = p.x + p.vx * age
                        let y = p.y + p.vy * age + 0.5 * gravity * age * age
                        let alpha = min(1, max(0, 3.6 - age))
                        guard alpha > 0 else { continue }
                        ctx.drawLayer { layer in
                            layer.opacity = alpha
                            layer.translateBy(x: x, y: y)
                            layer.rotate(by: .radians(p.rotation + p.spin * age))
                            var tinted = heart
                            tinted.shading = .color(p.color)
                            layer.draw(tinted, in: CGRect(x: -p.size / 2, y: -p.size / 2, width: p.size, height: p.size))
                        }
                    }
                }
            }
            .onAppear {
                start = Date()
                particles = makeParticles(in: geo.size)
            }
        }
        .allowsHitTesting(false)
    }

    private func makeParticles(in size: CGSize) -> [Particle] {
        var result: [Particle] = []
        for side in [0.0, 1.0] {
            for _ in 0..<80 {
                // Left corner shoots up-right, right corner up-left, with a wide spread
                let angle = Double.random(in: 15...80) * .pi / 180
                let speed = Double.random(in: 650...1400)
                let direction = side == 0 ? 1.0 : -1.0
                result.append(Particle(
                    x: side * size.width,
                    y: size.height + 10,
                    vx: cos(angle) * speed * direction,
                    vy: -sin(angle) * speed,
                    spin: Double.random(in: -6...6),
                    rotation: Double.random(in: -0.6...0.6),
                    size: Double.random(in: 9...18),
                    delay: Double.random(in: 0...0.7),
                    color: colors.randomElement() ?? .pink))
            }
        }
        return result
    }
}


/// Dividends, matured deposits, lotto wins: shown once when you come back.
private struct FinanceNotice: View {
    @ObservedObject private var fin = FinanceStore.shared

    var body: some View {
        if let notice = fin.notice {
            Text(notice)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .themedSurface(cornerRadius: 20)
                .padding(.top, 110)
                .padding(.horizontal, 30)
                .transition(.move(edge: .top).combined(with: .opacity))
                .onTapGesture { withAnimation { fin.notice = nil } }
                .task {
                    try? await Task.sleep(nanoseconds: 4_500_000_000)
                    withAnimation { fin.notice = nil }
                }
        }
    }
}
