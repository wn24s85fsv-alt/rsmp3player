package com.rsmp3.player.economy

/**
 * Hooks for features that react to the economy (Quests, VIP card, rival duels …).
 * On iOS, Economy calls `Quests.shared.…` directly. Here a feature registers a listener
 * once (e.g. in its `init()`, called from App) with [Economy.addListener].
 * Every method has an empty default, so a listener only overrides what it needs.
 */
interface EconomyListener {
    /** Coins earned in a skill game (`earn(…, GAMES, …)`). */
    fun skillCoins(amount: Int, note: String) {}
    fun betPlaced(amount: Int, game: String) {}
    fun paidOut(total: Int, bet: Int) {}
    /** One round of any game. */
    fun round(game: String) {}
    fun counter(key: String, amount: Double) {}
    fun listenedMinutes(minutes: Int) {}
}
