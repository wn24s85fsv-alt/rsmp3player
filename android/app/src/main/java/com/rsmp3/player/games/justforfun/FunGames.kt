package com.rsmp3.player.games.justforfun

import com.rsmp3.player.ui.games.GameEntry

/**
 * Games without coins (123, 8-ball, magic mirror, tic-tac-toe, Döner clicker). Never touch the Economy here.
 * Add a tile: GameEntry("id", "Title", Section.…, icon = { … }) { onBack -> MyGame(onBack) }
 */
object FunGames {
    val list: List<GameEntry> = listOf()
}
