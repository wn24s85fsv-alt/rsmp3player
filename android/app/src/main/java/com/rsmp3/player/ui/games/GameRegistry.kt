package com.rsmp3.player.ui.games

import androidx.compose.runtime.Composable
import com.rsmp3.player.feature.AppTiles
import com.rsmp3.player.games.casino.CasinoGames
import com.rsmp3.player.games.justforfun.FunGames
import com.rsmp3.player.games.skill.SkillGames

/** The sections of the games screen, in order (like FunMode.swift). */
enum class Section(val title: String, val subtitle: String) {
    APPS("", ""),
    CASINO("🎰 casino", "bet your ♿ coins"),
    SKILL("🕹️ skill", "play to earn coins"),
    FUN("🎈 just for fun", "no coins, just fun"),
}

/**
 * One tile on the games screen.
 * @param id     unique, used in the route ("game/<id>")
 * @param coins  shows the small coin after the title (false for games that pay nothing)
 * @param icon   what the tile shows (an emoji, a little drawing …)
 * @param screen the full screen; call `onBack` to go back to the hub
 */
class GameEntry(
    val id: String,
    val title: String,
    val section: Section,
    val coins: Boolean = section != Section.FUN && section != Section.APPS,
    val icon: @Composable () -> Unit,
    val screen: @Composable (onBack: () -> Unit) -> Unit,
)

/**
 * Everything on the games screen. Each section lives in its own file, so a new game only
 * touches its section's list:
 *  - apps (wallet, shop, profile, pet, missions …): feature/AppTiles.kt
 *  - casino: games/casino/CasinoGames.kt
 *  - skill: games/skill/SkillGames.kt
 *  - just for fun: games/justforfun/FunGames.kt
 */
object GameRegistry {
    val all: List<GameEntry> get() = AppTiles.list + CasinoGames.list + SkillGames.list + FunGames.list
    fun find(id: String): GameEntry? = all.firstOrNull { it.id == id }
}
