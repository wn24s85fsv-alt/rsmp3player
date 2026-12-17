package com.rsmp3.player.games.casino

import com.rsmp3.player.ui.games.EmojiIcon
import com.rsmp3.player.ui.games.GameEntry
import com.rsmp3.player.ui.games.Section

/**
 * Gambling games: call Economy.bet(), then payout() or lost(), and use Luck for win chances.
 * Add a tile: GameEntry("id", "Title", Section.…, icon = { … }) { onBack -> MyGame(onBack) }
 */
object CasinoGames {
    val list: List<GameEntry> = listOf(
        GameEntry("plinko", "Plinko", Section.CASINO, icon = { EmojiIcon("🔻") }) { PlinkoGame(it) },
    )
}
