package com.rsmp3.player.feature.quests

import androidx.compose.ui.graphics.Color
import com.rsmp3.player.data.JsonFile
import com.rsmp3.player.data.dayKey
import com.rsmp3.player.economy.CoinCategory
import com.rsmp3.player.economy.Economy
import com.rsmp3.player.economy.EconomyListener
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.Serializable
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.temporal.IsoFields
import java.time.temporal.TemporalAdjusters
import kotlin.random.Random

// Port of Quests.swift: daily missions, daily / weekly / monthly challenges and the casino
// VIP card. Everything lives in quests.json (its own store, economy.json is never touched).
// The economy reports what happens through [EconomyListener].

/** What a quest can track. The names are the iOS raw values. */
enum class QuestMetric(val key: String) {
    ROUNDS("rounds"),               // any game round (skill games + gambling bets)
    GAMBLE_WINS("gambleWins"),      // gambling rounds that made a profit
    SKILL_COINS("skillCoins"),      // coins earned from skill games
    WAGERED("wagered"),             // coins bet in gambling games
    MINUTES("minutes"),             // minutes of music listened
    DISTINCT_GAMES("distinctGames"),// different games played
    DROP_LINES("dropLines"),        // lines cleared in Döner drop
}

data class QuestDef(val id: String, val metric: QuestMetric, val goal: Double, val text: String, val emoji: String)

enum class QuestPeriod(val title: String, val reward: Int, val xp: Int) {
    MISSIONS("Today's missions", 0, 25),   // each mission has its own reward
    DAILY("Daily challenge", 1_500, 100),
    WEEKLY("Weekly challenge", 10_000, 400),
    MONTHLY("Monthly challenge", 50_000, 1_500),
}

object QuestCatalog {
    private fun q(id: String, m: QuestMetric, goal: Number, text: String, emoji: String) = QuestDef(id, m, goal.toDouble(), text, emoji)

    /** Small daily missions: quest to coins. */
    val missions: List<Pair<QuestDef, Int>> = listOf(
        q("m.win2", QuestMetric.GAMBLE_WINS, 2, "Win 2 gambling rounds", "🎰") to 200,
        q("m.play5", QuestMetric.ROUNDS, 5, "Play 5 rounds of anything", "🎮") to 150,
        q("m.listen20", QuestMetric.MINUTES, 20, "Listen to music for 20 minutes", "🎧") to 200,
        q("m.skill300", QuestMetric.SKILL_COINS, 300, "Earn 300 coins in skill games", "🕹️") to 250,
        q("m.three", QuestMetric.DISTINCT_GAMES, 3, "Play 3 different games", "🎲") to 200,
        q("m.bet500", QuestMetric.WAGERED, 500, "Bet 500 coins in total", "💸") to 200,
        q("m.lines5", QuestMetric.DROP_LINES, 5, "Clear 5 lines in Döner drop", "🧱") to 250,
        q("m.play12", QuestMetric.ROUNDS, 12, "Play 12 rounds of anything", "🔁") to 300,
        q("m.listen45", QuestMetric.MINUTES, 45, "Listen to music for 45 minutes", "🎵") to 350,
    )

    val daily = listOf(
        q("d.lines20", QuestMetric.DROP_LINES, 20, "Clear 20 lines in Döner drop", "🧱"),
        q("d.win8", QuestMetric.GAMBLE_WINS, 8, "Win 8 gambling rounds", "🎰"),
        q("d.skill2k", QuestMetric.SKILL_COINS, 2_000, "Earn 2,000 coins in skill games", "🕹️"),
        q("d.listen60", QuestMetric.MINUTES, 60, "Listen to music for 1 hour", "🎧"),
        q("d.six", QuestMetric.DISTINCT_GAMES, 6, "Play 6 different games", "🎲"),
        q("d.play25", QuestMetric.ROUNDS, 25, "Play 25 rounds of anything", "🎮"),
    )

    val weekly = listOf(
        q("w.lines120", QuestMetric.DROP_LINES, 120, "Clear 120 lines in Döner drop", "🧱"),
        q("w.win50", QuestMetric.GAMBLE_WINS, 50, "Win 50 gambling rounds", "🎰"),
        q("w.skill15k", QuestMetric.SKILL_COINS, 15_000, "Earn 15,000 coins in skill games", "🕹️"),
        q("w.listen6h", QuestMetric.MINUTES, 360, "Listen to music for 6 hours", "🎧"),
        q("w.fifteen", QuestMetric.DISTINCT_GAMES, 15, "Play 15 different games", "🎲"),
        q("w.bet25k", QuestMetric.WAGERED, 25_000, "Bet 25,000 coins in total", "💸"),
    )

    val monthly = listOf(
        q("mo.lines500", QuestMetric.DROP_LINES, 500, "Clear 500 lines in Döner drop", "🧱"),
        q("mo.win200", QuestMetric.GAMBLE_WINS, 200, "Win 200 gambling rounds", "🎰"),
        q("mo.skill60k", QuestMetric.SKILL_COINS, 60_000, "Earn 60,000 coins in skill games", "🕹️"),
        q("mo.listen25h", QuestMetric.MINUTES, 1_500, "Listen to music for 25 hours", "🎧"),
        q("mo.twentyfive", QuestMetric.DISTINCT_GAMES, 25, "Play 25 different games", "🎲"),
        q("mo.play600", QuestMetric.ROUNDS, 600, "Play 600 rounds of anything", "🎮"),
    )
}

/** Casino VIP tiers (by lifetime coins bet). */
data class VIPTier(
    val name: String,
    val emoji: String,
    val wagered: Long,
    /** Share of net gambling losses you get back. */
    val cashback: Double,
    val dailyGift: Long,
    val colors: List<Color>,
)

private fun rgb(r: Double, g: Double, b: Double) = Color(r.toFloat(), g.toFloat(), b.toFloat())

object Quests : EconomyListener {
    @Serializable
    data class Period(
        var key: String = "",
        var progress: MutableMap<String, Double> = mutableMapOf(),
        var games: MutableList<String> = mutableListOf(),
        var claimed: MutableList<String> = mutableListOf(),
    )

    @Serializable
    data class Saved(
        var day: Period = Period(),
        var week: Period = Period(),
        var month: Period = Period(),
        var vipWagered: Long = 0,
        /** Net gambling loss since the last cashback. */
        var vipLossPool: Long = 0,
        var vipGiftDay: String? = null,
    )

    val tiers: List<VIPTier> = listOf(
        VIPTier("Bronze", "🥉", 0, 0.01, 0, listOf(rgb(0.55, 0.33, 0.18), rgb(0.85, 0.58, 0.36))),
        VIPTier("Silver", "🥈", 5_000, 0.03, 100, listOf(rgb(0.45, 0.48, 0.53), rgb(0.85, 0.87, 0.9))),
        VIPTier("Gold", "🥇", 25_000, 0.05, 300, listOf(rgb(0.62, 0.45, 0.08), rgb(1.0, 0.84, 0.35))),
        VIPTier("Platinum", "💠", 100_000, 0.07, 750, listOf(rgb(0.25, 0.4, 0.48), rgb(0.7, 0.9, 0.95))),
        VIPTier("Diamond", "💎", 500_000, 0.10, 2_000, listOf(rgb(0.3, 0.2, 0.65), rgb(0.55, 0.85, 1.0))),
        VIPTier("Ruby", "❤️‍🔥", 2_500_000, 0.12, 25_000, listOf(rgb(0.5, 0.05, 0.12), rgb(1.0, 0.3, 0.4))),
        VIPTier("Emerald", "🟢", 10_000_000, 0.15, 100_000, listOf(rgb(0.04, 0.35, 0.2), rgb(0.35, 0.95, 0.6))),
        VIPTier("Black card", "🖤", 50_000_000, 0.18, 500_000, listOf(rgb(0.05, 0.05, 0.07), rgb(0.35, 0.35, 0.4))),
        VIPTier("Royal döner", "👑", 250_000_000, 0.22, 2_500_000, listOf(rgb(0.45, 0.1, 0.5), rgb(1.0, 0.8, 0.3))),
        VIPTier("♿ Legend", "♿", 1_000_000_000, 0.25, 10_000_000, listOf(rgb(0.75, 0.55, 0.05), rgb(1.0, 0.95, 0.6))),
    )

    private lateinit var file: JsonFile<Saved>
    private var s = Saved()

    private val _revision = MutableStateFlow(0L)
    /** Changes whenever something changed; collect it to recompose. */
    val revision: StateFlow<Long> = _revision.asStateFlow()

    fun init() {
        file = JsonFile("quests.json", Saved.serializer())
        s = file.load { Saved() }
        Economy.addListener(this)
        roll()
    }

    private fun save() {
        file.save(s.copy())
        _revision.value++
    }

    // MARK: Period keys (ISO weeks, like iOS)

    fun weekKey(d: LocalDate = LocalDate.now()) =
        "%04d-W%02d".format(d.get(IsoFields.WEEK_BASED_YEAR), d.get(IsoFields.WEEK_OF_WEEK_BASED_YEAR))

    fun monthKey(d: LocalDate = LocalDate.now()) = "%04d-%02d".format(d.year, d.monthValue)

    /** When the current period of this kind ends. */
    fun ends(period: QuestPeriod): LocalDateTime {
        val today = LocalDate.now()
        return when (period) {
            QuestPeriod.MISSIONS, QuestPeriod.DAILY -> today.plusDays(1)
            QuestPeriod.WEEKLY -> today.with(TemporalAdjusters.next(DayOfWeek.MONDAY))
            QuestPeriod.MONTHLY -> today.withDayOfMonth(1).plusMonths(1)
        }.atStartOfDay()
    }

    /** Starts fresh periods when a day, week or month has passed. */
    private fun roll() {
        val d = dayKey(); val w = weekKey(); val m = monthKey()
        var changed = false
        if (s.day.key != d) { s.day = Period(key = d); changed = true }
        if (s.week.key != w) { s.week = Period(key = w); changed = true }
        if (s.month.key != m) { s.month = Period(key = m); changed = true }
        if (changed) save()
    }

    // MARK: Which quests are live

    private fun <T> pick(list: List<T>, key: String, count: Int): List<T> =
        list.shuffled(Random(("quests.$key").hashCode())).take(count)

    val missions: List<Pair<QuestDef, Int>> get() = pick(QuestCatalog.missions, "m." + s.day.key, 3)
    val daily: QuestDef get() = pick(QuestCatalog.daily, "d." + s.day.key, 1)[0]
    val weekly: QuestDef get() = pick(QuestCatalog.weekly, s.week.key, 1)[0]
    val monthly: QuestDef get() = pick(QuestCatalog.monthly, s.month.key, 1)[0]

    private fun period(p: QuestPeriod): Period = when (p) {
        QuestPeriod.MISSIONS, QuestPeriod.DAILY -> s.day
        QuestPeriod.WEEKLY -> s.week
        QuestPeriod.MONTHLY -> s.month
    }

    fun progress(q: QuestDef, p: QuestPeriod): Double {
        val per = period(p)
        if (q.metric == QuestMetric.DISTINCT_GAMES) return per.games.size.toDouble()
        return per.progress[q.metric.key] ?: 0.0
    }

    /** Today's total for a metric (for Bet on yourself). */
    fun today(metric: QuestMetric): Double {
        if (s.day.key != dayKey()) return 0.0
        if (metric == QuestMetric.DISTINCT_GAMES) return s.day.games.size.toDouble()
        return s.day.progress[metric.key] ?: 0.0
    }

    fun done(q: QuestDef, p: QuestPeriod) = progress(q, p) >= q.goal
    fun claimed(q: QuestDef, p: QuestPeriod) = q.id in period(p).claimed

    /** Something finished and waiting to be claimed. */
    val anyClaimable: Boolean get() {
        val all = missions.map { it.first to QuestPeriod.MISSIONS } +
            listOf(daily to QuestPeriod.DAILY, weekly to QuestPeriod.WEEKLY, monthly to QuestPeriod.MONTHLY)
        return all.any { done(it.first, it.second) && !claimed(it.first, it.second) } || vipClaimable
    }

    // MARK: Claiming

    fun claim(q: QuestDef, p: QuestPeriod, coins: Int) {
        roll()
        if (!done(q, p) || claimed(q, p)) return
        period(p).claimed += q.id
        save()
        Economy.earn(coins, CoinCategory.BONUS, "${p.title}: ${q.text}")
        Economy.addXP(p.xp, "Challenges")
        Economy.count("questsDone")
    }

    // MARK: Tracking (from the economy)

    private fun add(metric: QuestMetric, amount: Double) {
        if (amount <= 0) return
        roll()
        for (per in listOf(s.day, s.week, s.month)) per.progress[metric.key] = (per.progress[metric.key] ?: 0.0) + amount
        save()
    }

    private fun playedGame(name: String) {
        roll()
        val game = name.replace(" JACKPOT", "")
        for (per in listOf(s.day, s.week, s.month)) if (game !in per.games) per.games += game
        add(QuestMetric.ROUNDS, 1.0)
    }

    override fun round(game: String) = playedGame(game)

    override fun betPlaced(amount: Int, game: String) {
        s.vipWagered += amount
        s.vipLossPool += amount
        add(QuestMetric.WAGERED, amount.toDouble())
        playedGame(game)
    }

    override fun paidOut(total: Int, bet: Int) {
        s.vipLossPool -= total
        if (total > bet) add(QuestMetric.GAMBLE_WINS, 1.0) else save()
    }

    override fun skillCoins(amount: Int, note: String) = add(QuestMetric.SKILL_COINS, amount.toDouble())
    override fun listenedMinutes(minutes: Int) = add(QuestMetric.MINUTES, minutes.toDouble())
    override fun counter(key: String, amount: Double) {
        if (key == "dropLines") add(QuestMetric.DROP_LINES, amount)
    }

    // MARK: VIP (the VIP screen lives with the shop)

    val tierIndex: Int get() = tiers.indexOfLast { s.vipWagered >= it.wagered }.coerceAtLeast(0)
    val tier: VIPTier get() = tiers[tierIndex]
    val nextTier: VIPTier? get() = tiers.getOrNull(tierIndex + 1)
    val wagered: Long get() = s.vipWagered
    val cashbackReady: Int get() = (maxOf(0L, s.vipLossPool) * tier.cashback).toLong().coerceAtMost(Int.MAX_VALUE.toLong()).toInt()
    val giftReady: Boolean get() = tier.dailyGift > 0 && s.vipGiftDay != dayKey()
    val vipClaimable: Boolean get() = cashbackReady >= 10 || giftReady

    fun claimCashback() {
        val n = cashbackReady
        if (n <= 0) return
        s.vipLossPool = 0
        save()
        Economy.earn(n, CoinCategory.BONUS, "VIP cashback (${tier.name})")
    }

    fun claimGift() {
        if (!giftReady) return
        s.vipGiftDay = dayKey()
        save()
        Economy.earn(tier.dailyGift.toInt(), CoinCategory.BONUS, "VIP daily gift (${tier.name})")
    }
}
