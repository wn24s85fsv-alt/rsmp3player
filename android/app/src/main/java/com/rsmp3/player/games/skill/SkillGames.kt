package com.rsmp3.player.games.skill

import com.rsmp3.player.ui.games.EmojiIcon
import com.rsmp3.player.ui.games.GameEntry
import com.rsmp3.player.ui.games.Section

/**
 * Skill games: they pay through [com.rsmp3.player.games.SkillPay] (1,000,000 ♿ per point on the
 * Quest), which calls Economy.earn(…, CoinCategory.GAMES, "Name (…)") and Economy.played(name).
 * Keep the names exactly as on iOS: the rival duel matches on them.
 */
object SkillGames {
    val list: List<GameEntry> = listOf(
        GameEntry("flappy", "Flappy", Section.SKILL, icon = { EmojiIcon("♿") }) { FlappyGame(it) },
        GameEntry("stack", "Döner stack", Section.SKILL, icon = { EmojiIcon("🥞") }) { DonerStackGame(it) },
        GameEntry("roller", "Endless roller", Section.SKILL, icon = { EmojiIcon("💨") }) { EndlessRollerGame(it) },
        GameEntry("drop", "Döner drop", Section.SKILL, icon = { EmojiIcon("🧱") }) { DonerDropGame(it) },
        GameEntry("catch", "Döner catch", Section.SKILL, icon = { EmojiIcon("🫓") }) { DonerCatchGame(it) },
        GameEntry("snake", "Snake", Section.SKILL, icon = { EmojiIcon("🐍") }) { SnakeGame(it) },
        GameEntry("guess", "Guess the song", Section.SKILL, icon = { EmojiIcon("🎵") }) { GuessSongGame(it) },
        GameEntry("fortune", "Fortune cookie", Section.SKILL, icon = { EmojiIcon("🥠") }) { FortuneCookieGame(it) },
        GameEntry("rush", "Döner rush", Section.SKILL, icon = { EmojiIcon("🧑‍🍳") }) { DonerRushGame(it) },
        GameEntry("slicer", "Meat slicer", Section.SKILL, icon = { EmojiIcon("🔪") }) { MeatSlicerGame(it) },
        GameEntry("memory", "Cover memory", Section.SKILL, icon = { EmojiIcon("🃏") }) { CoverMemoryGame(it) },
        GameEntry("lockpick", "Lock picker", Section.SKILL, icon = { EmojiIcon("🔐") }) { LockPickerGame(it) },
        GameEntry("hoops", "Basketball", Section.SKILL, icon = { EmojiIcon("🏀") }) { BasketballGame(it) },
        GameEntry("sauce", "Sauce aim", Section.SKILL, icon = { EmojiIcon("🧴") }) { SauceAimGame(it) },
        GameEntry("juggle", "Onion juggling", Section.SKILL, icon = { EmojiIcon("🧅") }) { OnionJuggleGame(it) },
        GameEntry("maze", "Tilt maze", Section.SKILL, icon = { EmojiIcon("🌀") }) { TiltMazeGame(it) },
        GameEntry("spinner", "Spit spinner", Section.SKILL, icon = { EmojiIcon("🍢") }) { SpitSpinnerGame(it) },
        GameEntry("invaders", "Onion invaders", Section.SKILL, icon = { EmojiIcon("👾") }) { OnionInvadersGame(it) },
        GameEntry("pour", "Perfect pour", Section.SKILL, icon = { EmojiIcon("🥛") }) { PerfectPourGame(it) },
        GameEntry("2048", "Döner 2048", Section.SKILL, icon = { EmojiIcon("🔢") }) { Doner2048Game(it) },
        GameEntry("jumper", "Döner jumper", Section.SKILL, icon = { EmojiIcon("🦘") }) { DonerJumperGame(it) },
    )
}
