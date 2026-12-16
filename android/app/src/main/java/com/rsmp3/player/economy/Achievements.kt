package com.rsmp3.player.economy

import java.text.NumberFormat

class AppAchievement(
    val id: String,
    val name: String,
    val desc: String,
    val emoji: String,
    val reward: Int,
    val check: (Economy) -> Boolean,
)

/** Achievements across the whole app (same ids as iOS). */
object AppAchievements {
    private val extra = mutableListOf<AppAchievement>()

    /** Features with their own achievements add them here at start-up. */
    fun register(more: List<AppAchievement>) {
        extra.removeAll { e -> more.any { it.id == e.id } }
        extra += more
    }

    val all: List<AppAchievement> get() = base + extra

    private val base: List<AppAchievement> = buildList {
        listOf(
            Triple(2, "Baby steps", "👶"), Triple(5, "Getting somewhere", "🚶"), Triple(10, "Double digits", "🔟"),
            Triple(15, "Regular", "🧍"), Triple(20, "Veteran", "🎖️"), Triple(25, "Quarter century", "🥈"),
            Triple(30, "Tycoon", "💼"), Triple(40, "Sensei", "🥋"), Triple(50, "Döner god", "🔱"),
            Triple(75, "Legend", "🐐"), Triple(100, "Eternal habibi", "♾️"),
        ).forEach { (lv, name, e) ->
            add(AppAchievement("lvl.$lv", name, "Reach level $lv.", e, lv * 40) { it.level >= lv })
        }
        listOf(
            Triple(1_000, "Pocket money", "💵"), Triple(10_000, "Saver", "🏦"),
            Triple(100_000, "Rich", "💰"), Triple(1_000_000, "Millionaire", "🤑"),
        ).forEach { (n, name, e) ->
            add(AppAchievement("rich.$n", name, "Have ${NumberFormat.getIntegerInstance().format(n)} ♿ coins at once.", e, n / 20) { it.balance >= n })
        }
        data class C(val key: String, val n: Double, val name: String, val desc: String, val emoji: String, val reward: Int)
        listOf(
            C("bets", 1.0, "First bet", "Place your first bet.", "🎲", 25),
            C("bets", 100.0, "Gambler", "Place 100 bets.", "🃏", 300),
            C("bets", 1000.0, "Addicted", "Place 1,000 bets. Maybe take a break.", "🎰", 1500),
            C("betWins", 50.0, "Lucky streak", "Win 50 bets.", "🍀", 400),
            C("bigWin", 1000.0, "Big win", "Win 1,000 coins in a single bet.", "💥", 500),
            C("bigWin", 10000.0, "Jackpot energy", "Win 10,000 coins in a single bet.", "🌟", 2000),
            C("bigLoss", 1000.0, "Ouch", "Lose 1,000 coins in a single bet.", "📉", 100),
            C("gamesPlayed", 50.0, "Player", "Play 50 rounds of anything.", "🕹️", 150),
            C("gamesPlayed", 500.0, "No life", "Play 500 rounds of anything.", "👾", 800),
            C("petFeeds", 10.0, "Fox feeder", "Feed your fox 10 times.", "🥙", 100),
            C("petFeeds", 100.0, "Personal chef", "Feed your fox 100 times.", "👨‍🍳", 600),
            C("petWashes", 20.0, "Squeaky clean", "Wash your fox 20 times.", "🧼", 200),
            C("petPets", 100.0, "Good boy", "Pet your fox 100 times.", "🫶", 250),
            C("bossKills", 1.0, "Onion slayer", "Beat the giant onion.", "🧅", 500),
            C("bossTier3", 1.0, "Zwiebel Supreme", "Beat the final boss.", "👑", 5000),
            C("bossNoHit", 1.0, "Untouchable", "Beat a boss without getting hit.", "🦸", 2500),
            C("diaryEntries", 1.0, "Dear diary", "Write your first diary entry.", "📔", 50),
            C("diaryEntries", 30.0, "Storyteller", "Write 30 diary entries.", "📚", 600),
            C("pinnedSongs", 10.0, "Soundtrack of my life", "Pin 10 songs in your diary.", "📌", 300),
            C("minutes", 600.0, "10 hours", "Listen to 10 hours of music.", "🎧", 300),
            C("minutes", 6000.0, "100 hours", "Listen to 100 hours of music.", "🎶", 2500),
            C("shopBuys", 10.0, "Customer", "Buy 10 things in the shop.", "🛒", 150),
            C("shopBuys", 100.0, "Shopaholic", "Buy 100 things in the shop.", "🛍️", 1000),
            C("dailyStreak", 7.0, "One week", "Claim the daily bonus 7 days in a row.", "📅", 500),
            C("dailyStreak", 30.0, "Loyal", "Claim the daily bonus 30 days in a row.", "💎", 3000),
            C("snakeCoins", 100.0, "Snake charmer", "Earn 100 coins in Snake.", "🐍", 200),
            C("flappyCoins", 100.0, "Frequent flyer", "Earn 100 coins in Flappy.", "✈️", 200),
            C("russianSurvived", 20.0, "Nine lives", "Survive Russian roulette 20 times.", "😮‍💨", 400),
            C("doubleStreak", 8.0, "Greedy", "Double 8 times in a row and cash out.", "🤑", 800),
            C("propertiesBought", 1.0, "Landlord", "Buy your first property.", "🏘️", 300),
            C("propertiesBought", 8.0, "Monopoly", "Own every kind of property.", "🎩", 25000),
            C("cryptoBest", 1000.0, "To the moon", "Make 1,000 coins on one crypto sale.", "🌕", 500),
            C("heists", 1.0, "Smooth criminal", "Pull off your first heist.", "🦹", 400),
            C("heists", 10.0, "Ocean's ten", "Pull off 10 heists.", "💼", 3000),
            C("duelsWon", 1.0, "Onion crusher", "Beat Zwiebel Zoran in a weekly duel.", "🥊", 800),
            C("keysFound", 5.0, "Treasure hunter", "Find the black market key 5 times.", "🗝️", 1000),
            C("towerTop", 1.0, "Top of the tower", "Reach the top of the onion tower.", "🗼", 500),
            C("royalFlush", 1.0, "Royal flush", "Hit a royal flush in video poker.", "👑", 3000),
            C("rushOrders", 100.0, "Döner chef", "Serve 100 orders in Döner rush.", "🧑‍🍳", 500),
            C("memoryPerfect", 1.0, "Photographic memory", "Clear cover memory in 8 moves.", "🧠", 800),
            C("safesCracked", 10.0, "Safecracker", "Crack 10 safes in the lock picker.", "🔐", 600),
            C("hoopStreak", 10.0, "On fire", "Score 10 baskets in a row.", "🏀", 600),
            C("dropLines", 100.0, "Line chef", "Clear 100 lines in Döner drop.", "🧱", 600),
            C("questsDone", 50.0, "Mission maniac", "Finish 50 missions or challenges.", "🎯", 2000),
        ).forEach { c ->
            add(AppAchievement("cnt.${c.key}.${c.n.toInt()}", c.name, c.desc, c.emoji, c.reward) { (it.counters[c.key] ?: 0.0) >= c.n })
        }
    }
}
