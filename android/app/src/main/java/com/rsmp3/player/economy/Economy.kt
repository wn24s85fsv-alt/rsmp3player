package com.rsmp3.player.economy

import com.rsmp3.player.data.AppleDate
import com.rsmp3.player.data.JsonFile
import com.rsmp3.player.data.Stores
import com.rsmp3.player.data.dayKey
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable

/**
 * The ♿ coin wallet, XP, levels, items and achievements. A port of Economy.swift.
 * Saved in `saves/economy.json` with the same field names as on iOS.
 *
 * Use it only from the main thread. Compose screens read [revision] (it changes on every
 * update) and then read the values they need; see `rememberEconomy()` in the UI package.
 *
 * Gambling games: `bet()`, then `payout()` or `lost()`, and use [Luck] for win chances.
 * Skill games: `earn(…, CoinCategory.GAMES, …)` and `played()`.
 */
object Economy {
    @Serializable
    data class Saved(
        var balance: Long = 500,
        var history: MutableList<CoinTransaction> = mutableListOf(),
        var xp: Int = 0,
        var items: MutableMap<String, Int> = mutableMapOf(),
        var equipped: MutableMap<String, String> = mutableMapOf(),
        var achievements: MutableList<String> = mutableListOf(),
        var counters: MutableMap<String, Double> = mutableMapOf(),
        var lastDaily: String? = null,
        var dailyStreak: Int = 0,
        var lastWelfare: Double? = null,
        var xpBoostUntil: Double? = null,
        var coinBoostUntil: Double? = null,
        var luckyWins: Int = 0,
        var bossBeaten: Int = 0,
        var listeningSeconds: Double = 0.0,
        var pendingFrenzy: Boolean = false,
    )

    private lateinit var file: JsonFile<Saved>
    private lateinit var s: Saved
    private val main = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var toastJob: Job? = null
    private val listeners = mutableListOf<EconomyListener>()

    private val _revision = MutableStateFlow(0L)
    /** Changes whenever anything in the economy changes. */
    val revision: StateFlow<Long> = _revision.asStateFlow()

    private val _toast = MutableStateFlow<String?>(null)
    val toast: StateFlow<String?> = _toast.asStateFlow()

    private val _levelUp = MutableStateFlow<Int?>(null)
    /** The new level while the level-up card should show; set back to null with [dismissLevelUp]. */
    val levelUp: StateFlow<Int?> = _levelUp.asStateFlow()

    fun init() {
        file = JsonFile("economy.json", Saved.serializer())
        s = file.load { fresh() }
        // a save from the iPhone/iPad (cloud sync) replaces the wallet live
        file.onRemote = { s = it; _revision.value += 1 }
        if (!file.exists()) save()
    }

    private fun fresh() = Saved().apply {
        history = mutableListOf(CoinTransaction(amount = 500, category = CoinCategory.BONUS, note = "Welcome gift"))
        items = mutableMapOf("food.doner" to 3, "food.apple" to 2)
    }

    fun addListener(listener: EconomyListener) { listeners += listener }

    // MARK: Reading

    val balance: Long get() = s.balance
    val history: List<CoinTransaction> get() = s.history
    val counters: Map<String, Double> get() = s.counters
    val unlocked: Set<String> get() = s.achievements.toSet()
    val totalXP: Int get() = s.xp

    /** Never change this: levels come from total XP. */
    fun xpNeeded(level: Int): Int = 100 + (level - 1) * 60
    /** Share of XP you actually get (v7.7: leveling is harder). */
    const val XP_RATE = 0.6

    val level: Int get() = levelAndRest().first

    /** XP inside the current level and how much the level needs. */
    val levelProgress: Pair<Int, Int> get() = levelAndRest().let { (lv, rest) -> rest to xpNeeded(lv) }

    private fun levelAndRest(): Pair<Int, Int> {
        var lv = 1
        var rest = s.xp
        while (rest >= xpNeeded(lv)) { rest -= xpNeeded(lv); lv += 1 }
        return lv to rest
    }

    val ranks: List<Triple<Int, String, String>> = listOf(
        Triple(1, "Imbiss trainee", "🧽"), Triple(5, "Sauce apprentice", "🧴"), Triple(10, "Döner cutter", "🔪"),
        Triple(15, "Spit master", "🍖"), Triple(20, "Imbiss owner", "🏪"), Triple(25, "Kebab baron", "🎩"),
        Triple(30, "Döner tycoon", "💼"), Triple(40, "Sauce sensei", "🥋"), Triple(50, "Döner god", "🔱"),
        Triple(75, "♿ Legend", "🐐"), Triple(100, "Eternal habibi", "♾️"),
    )

    /** (name, emoji) */
    val rank: Pair<String, String> get() = (ranks.lastOrNull { level >= it.first } ?: ranks[0]).let { it.second to it.third }
    /** (level, name) of the next rank, or null at the top. */
    val nextRank: Pair<Int, String>? get() = ranks.firstOrNull { it.first > level }?.let { it.first to it.second }

    val xpBoosted: Boolean get() = (s.xpBoostUntil ?: AppleDate.DISTANT_PAST) > AppleDate.now()
    val coinBoosted: Boolean get() = (s.coinBoostUntil ?: AppleDate.DISTANT_PAST) > AppleDate.now()

    fun quantity(id: String): Int = s.items[id] ?: 0
    fun owns(id: String): Boolean = quantity(id) > 0
    fun equipped(slot: EquipSlot): String? = s.equipped[slot.key]
    fun equippedItem(slot: EquipSlot): ShopItem? = equipped(slot)?.let(Shop::item)
    /** Emoji for a skin slot, or the default. */
    fun skin(slot: EquipSlot, default: String): String = equippedItem(slot)?.emoji ?: default
    val ownedTints: List<ShopItem> get() = Shop.everything.filter { it.hex != null && owns(it.id) }

    val canClaimDaily: Boolean get() = s.lastDaily != dayKey()
    val nextDailyAmount: Int get() {
        val streak = if (s.lastDaily == yesterday()) s.dailyStreak + 1 else 1
        return minOf(300, 50 + (streak - 1) * 25)
    }
    val dailyStreak: Int get() = s.dailyStreak
    val canClaimWelfare: Boolean
        get() = balance < 25 && (s.lastWelfare ?: AppleDate.DISTANT_PAST) + 6 * 3600 < AppleDate.now()
    val bossBeaten: Int get() = s.bossBeaten
    val luckyWinsLeft: Int get() = s.luckyWins

    private fun yesterday() = dayKey(System.currentTimeMillis() - 24 * 3600 * 1000L)

    // MARK: Money

    fun earn(amount: Int, category: CoinCategory, note: String) = earn(amount.toLong(), category, note)

    /** Long version: rent and VIP gifts go far past 2 billion. */
    fun earn(amount: Long, category: CoinCategory, note: String) {
        if (amount <= 0) return
        s.balance += amount
        record(amount, category, note)
        if (category == CoinCategory.GAMES) listeners.forEach { it.skillCoins(amount.coerceAtMost(Int.MAX_VALUE.toLong()).toInt(), note) }
        checkAchievements()
        save()
    }

    fun spend(amount: Int, category: CoinCategory, note: String): Boolean = spend(amount.toLong(), category, note)

    fun spend(amount: Long, category: CoinCategory, note: String): Boolean {
        if (amount <= 0) return true
        if (s.balance < amount) { show("Not enough ♿ coins"); return false }
        s.balance -= amount
        record(-amount, category, note)
        save()
        return true
    }

    private fun record(amount: Long, category: CoinCategory, note: String) {
        // listening income is kept as one line per day
        if (category == CoinCategory.LISTENING) {
            val today = dayKey()
            val i = s.history.take(60).indexOfFirst {
                it.category == CoinCategory.LISTENING && dayKey(AppleDate.toMillis(it.date)) == today
            }
            if (i >= 0) {
                val tx = s.history.removeAt(i)
                tx.amount += amount
                tx.date = AppleDate.now()
                s.history.add(0, tx)
                return
            }
        }
        s.history.add(0, CoinTransaction(amount = amount, category = category, note = note))
        while (s.history.size > 1500) s.history.removeAt(s.history.lastIndex)
    }

    /** Takes the stake for a gambling round. False if you can't afford it. */
    fun bet(amount: Int, game: String): Boolean {
        if (!spend(amount, CoinCategory.GAMBLING, "$game bet")) return false
        listeners.forEach { it.betPlaced(amount, game) }
        count("bets")
        count("gamesPlayed")
        addXP(2 + minOf(20, amount / 100), "Gambling")
        return true
    }

    /** Pays out a gambling win (total returned, including the stake). */
    fun payout(total: Int, bet: Int, game: String) {
        var t = total
        // house luck: every win pays 5 % more (refunds stay the same)
        if (t > bet) t = Math.round(t * Luck.PAY_BOOST).toInt()
        if (t > bet && s.luckyWins > 0) {
            t += ((t - bet) * 0.1).toInt()
            s.luckyWins -= 1
        }
        if (t > 0) earn(t, CoinCategory.GAMBLING, if (t > bet) "$game win" else "$game refund")
        listeners.forEach { it.paidOut(t, bet) }
        val profit = t - bet
        if (profit > 0) {
            count("betWins")
            setMax("bigWin", profit.toDouble())
            addXP(5 + minOf(50, profit / 50), "Gambling")
        }
    }

    fun lost(bet: Int) {
        setMax("bigLoss", bet.toDouble())
        val nets = Stores.prefs.getInt("safetyNet", 0)
        if (nets > 0 && bet >= 2) {
            Stores.prefs.edit().putInt("safetyNet", nets - 1).apply()
            earn(bet / 2, CoinCategory.GAMBLING, "Safety net (half back)")
            show("🪂 Safety net: ${bet / 2} coins back")
        }
    }

    // MARK: XP

    fun addXP(amount: Int, source: String) {
        if (amount <= 0) return
        val before = level
        // harder leveling (v7.7): 40 % less XP; the leftover fraction carries over
        val raw = amount * (if (xpBoosted) 2 else 1) * XP_RATE + (s.counters["xp.carry"] ?: 0.0)
        val gained = raw.toInt()
        s.counters["xp.carry"] = raw - gained
        s.xp += gained
        s.counters["xp.$source"] = (s.counters["xp.$source"] ?: 0.0) + amount
        val after = level
        if (after > before) {
            var reward = 0
            for (lv in (before + 1)..after) reward += lv * 50
            s.balance += reward
            record(reward.toLong(), CoinCategory.LEVELS, "Reached level $after")
            _levelUp.value = after
        }
        checkAchievements()
        save()
    }

    fun dismissLevelUp() { _levelUp.value = null }

    /** One round of any game played. */
    fun played(game: String, won: Boolean = false) {
        listeners.forEach { it.round(game) }
        count("gamesPlayed")
        addXP(if (won) 15 else 5, "Games")
    }

    // MARK: Counters & achievements

    fun count(key: String, by: Double = 1.0) {
        s.counters[key] = (s.counters[key] ?: 0.0) + by
        listeners.forEach { it.counter(key, by) }
        checkAchievements()
        save()
    }

    fun setMax(key: String, value: Double) {
        if (value > (s.counters[key] ?: 0.0)) s.counters[key] = value
        checkAchievements()
        save()
    }

    fun checkAchievements() {
        val have = s.achievements.toMutableSet()
        var reward = 0
        var newest: AppAchievement? = null
        for (a in AppAchievements.all) {
            if (a.id in have || !a.check(this)) continue
            have += a.id
            s.achievements += a.id
            reward += a.reward
            newest = a
            s.history.add(0, CoinTransaction(amount = a.reward.toLong(), category = CoinCategory.ACHIEVEMENTS, note = a.name))
        }
        if (newest != null) {
            s.balance += reward
            show("${newest.emoji} ${newest.name}  +$reward ♿")
        }
    }

    // MARK: Daily & welfare

    fun claimDaily() {
        if (!canClaimDaily) return
        val amount = nextDailyAmount
        s.dailyStreak = if (s.lastDaily == yesterday()) s.dailyStreak + 1 else 1
        s.lastDaily = dayKey()
        setMax("dailyStreak", s.dailyStreak.toDouble())
        earn(amount, CoinCategory.BONUS, "Daily bonus (day ${s.dailyStreak})")
        addXP(20, "Daily")
    }

    fun claimWelfare() {
        if (!canClaimWelfare) return
        s.lastWelfare = AppleDate.now()
        earn(150, CoinCategory.BONUS, "Emergency döner fund")
    }

    // MARK: Listening (called by the playback service every few seconds)

    fun listened(seconds: Double) {
        s.listeningSeconds += seconds
        if (s.listeningSeconds < 60) { saveQuietly(); return }
        val minutes = (s.listeningSeconds / 60).toInt()
        s.listeningSeconds -= minutes * 60.0
        val coins = minutes * (if (coinBoosted) 2 else 1)
        s.balance += coins
        record(coins.toLong(), CoinCategory.LISTENING, "Listening to music")
        s.counters["minutes"] = (s.counters["minutes"] ?: 0.0) + minutes
        listeners.forEach { it.listenedMinutes(minutes) }
        addXP(minutes * 2, "Listening")
    }

    // MARK: Shop

    fun buy(item: ShopItem): Boolean {
        if (level < item.minLevel) { show("Unlocks at level ${item.minLevel}"); return false }
        if (!item.isConsumable && owns(item.id)) return false
        if (!spend(item.price, CoinCategory.SHOP, item.name)) return false
        s.items[item.id] = quantity(item.id) + 1
        count("shopBuys")
        addXP(maxOf(2, item.price / 100), "Shop")
        item.slot?.let { s.equipped[it.key] = item.id }
        save()
        return true
    }

    fun equip(item: ShopItem?, slot: EquipSlot) {
        if (item != null) {
            if (!owns(item.id)) return
            s.equipped[slot.key] = item.id
        } else {
            s.equipped.remove(slot.key)
        }
        save()
    }

    /** Free items (events, rewards). */
    fun grant(id: String, n: Int = 1) {
        s.items[id] = quantity(id) + n
        save()
    }

    fun addLuckyWins(n: Int) {
        s.luckyWins += n
        save()
    }

    /** Uses up one consumable. False if you have none. */
    fun consume(id: String): Boolean {
        if (quantity(id) <= 0) return false
        s.items[id] = quantity(id) - 1
        save()
        return true
    }

    fun useBoost(id: String) {
        if (!consume(id)) return
        val now = AppleDate.now()
        when (id) {
            "boost.xp" -> s.xpBoostUntil = maxOf(s.xpBoostUntil ?: now, now) + 30 * 60
            "boost.coins" -> s.coinBoostUntil = maxOf(s.coinBoostUntil ?: now, now) + 3600
            "boost.lucky" -> s.luckyWins += 10
            "boost.golden" -> s.luckyWins += 25
            "boost.megaxp" -> s.xpBoostUntil = maxOf(s.xpBoostUntil ?: now, now) + 3 * 3600
            "boost.safety" -> Stores.prefs.edit().putInt("safetyNet", Stores.prefs.getInt("safetyNet", 0) + 5).apply()
        }
        show("Boost active!")
        save()
    }

    // MARK: Boss

    fun bossWon(tier: Int, reward: Int, xp: Int) {
        val first = tier > s.bossBeaten
        if (first) s.bossBeaten = tier
        count("bossKills")
        if (tier >= 3) count("bossTier3")
        earn(if (first) reward else reward / 3, CoinCategory.BOSS, if (first) "Beat boss tier $tier" else "Beat boss tier $tier again")
        addXP(if (first) xp else xp / 3, "Boss")
    }

    // MARK: UI helpers

    /** A short message at the top of the screen for 2.6 s. */
    fun show(message: String) {
        toastJob?.cancel()
        _toast.value = message
        toastJob = main.launch {
            delay(2600)
            _toast.value = null
        }
    }

    fun save() {
        _revision.value += 1
        saveQuietly()
    }

    /** Saves without telling the UI (nothing visible changed). */
    private fun saveQuietly() {
        // a deep copy, so the background write never sees a half-changed list
        file.save(s.copy(
            history = s.history.map { it.copy() }.toMutableList(),
            items = s.items.toMutableMap(), equipped = s.equipped.toMutableMap(),
            achievements = s.achievements.toMutableList(), counters = s.counters.toMutableMap(),
        ))
    }

    // MARK: Stats for the wallet

    fun income(sinceMillis: Long): Long {
        val since = AppleDate.fromMillis(sinceMillis)
        return s.history.filter { it.date >= since && it.amount > 0 }.sumOf { it.amount }
    }

    fun spending(sinceMillis: Long): Long {
        val since = AppleDate.fromMillis(sinceMillis)
        return -s.history.filter { it.date >= since && it.amount < 0 }.sumOf { it.amount }
    }

    /** Totals per category, biggest first. */
    fun totals(income: Boolean): List<Pair<CoinCategory, Long>> =
        s.history.filter { if (income) it.amount > 0 else it.amount < 0 }
            .groupBy { it.category }
            .map { (cat, txs) -> cat to txs.sumOf { kotlin.math.abs(it.amount) } }
            .sortedByDescending { it.second }

    val gamblingNet: Long get() = s.history.filter { it.category == CoinCategory.GAMBLING }.sumOf { it.amount }
}
