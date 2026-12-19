package com.rsmp3.player.games.casino

import androidx.compose.runtime.Composable
import com.rsmp3.player.ui.games.EmojiIcon
import com.rsmp3.player.ui.games.GameEntry
import com.rsmp3.player.ui.games.Section

/**
 * Gambling games: Casino.take() (Economy.bet), then Casino.win() or Casino.lose(), and Luck for
 * win chances. Same order as the iOS casino section.
 */
object CasinoGames {
    private fun g(id: String, title: String, emoji: String, screen: @Composable (() -> Unit) -> Unit) =
        GameEntry(id, title, Section.CASINO, icon = { EmojiIcon(emoji) }, screen = screen)

    val list: List<GameEntry> = listOf(
        g("blackjack", "Blackjack", "🃏") { BlackjackGame(it) },
        g("coin", "Coin flip", "♿") { CoinFlipGame(it) },
        g("roulette", "Roulette", "🎡") { RouletteGame(it) },
        g("russian", "Russian roulette", "🔫") { RussianRouletteGame(it) },
        g("slots", "Slots", "🎰") { SlotsGame(it) },
        g("giantSlots", "Giant slots", "💎") { GiantSlotsGame(it) },
        g("multiSlots", "Multi slots", "🍒") { MultiSlotsGame(it) },
        g("double", "Double or nothing", "✌️") { DoubleOrNothingGame(it) },
        g("mines", "Mines", "💣") { MinesGame(it) },
        g("crash", "Crash", "🚀") { CrashGame(it) },
        g("hilo", "Hi-Lo", "↕️") { HiLoGame(it) },
        g("tower", "Onion tower", "🗼") { OnionTowerGame(it) },
        g("limbo", "Limbo", "📈") { LimboGame(it) },
        g("dice", "Dice", "🎲") { DiceGame(it) },
        g("plinko", "Plinko", "🔻") { PlinkoGame(it) },
        g("poker", "Video poker", "♠️") { VideoPokerGame(it) },
        g("shell", "Shell game", "🥤") { ShellGame(it) },
        g("potato", "Hot potato", "🥔") { HotPotatoGame(it) },
        g("wheel", "Wheel", "🎯") { WheelGame(it) },
        g("pusher", "Coin pusher", "🪜") { CoinPusherGame(it) },
        g("derby", "Döner derby", "🏁") { DonerDerbyGame(it) },
        g("pachinko", "Pachinko", "📍") { PachinkoGame(it) },
        g("craps", "Craps", "🎲") { CrapsGame(it) },
        g("street", "Street crossing", "🚦") { StreetCrossingGame(it) },
    )
}
