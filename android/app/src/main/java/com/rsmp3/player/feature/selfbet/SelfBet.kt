package com.rsmp3.player.feature.selfbet

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.data.JsonFile
import com.rsmp3.player.data.dayKey
import com.rsmp3.player.economy.CoinCategory
import com.rsmp3.player.economy.Economy
import com.rsmp3.player.economy.EconomyListener
import com.rsmp3.player.feature.duel.DuelStore
import com.rsmp3.player.games.GameButton
import com.rsmp3.player.games.GameFrame
import com.rsmp3.player.games.StatusLine
import com.rsmp3.player.games.casino.BetChips
import com.rsmp3.player.ui.components.CoinAmount
import com.rsmp3.player.ui.components.glass
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.components.rememberEconomy
import com.rsmp3.player.ui.theme.Palette
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.text.NumberFormat
import java.util.UUID

// Bet on yourself (iOS v7.9). Put coins on your own goal for today ("listen 1 hour", "win the duel").
// Make it before midnight and you get your stake back times 1.5, 2 or 3. Miss it and the coins are gone.
// Up to 3 bets a day, one per goal. Own store selfbets.json.
// On iOS the progress comes from Quests; here this store keeps its own daily tally from the economy
// events, so it works on its own.

@Serializable
enum class SelfGoal(val emoji: String, val title: String, val targets: List<Double>) {
    @SerialName("minutes") MINUTES("🎧", "Listen to music", listOf(30.0, 60.0, 120.0)),
    @SerialName("rounds") ROUNDS("🎮", "Play rounds", listOf(10.0, 25.0, 50.0)),
    // skill games pay 1,000,000 per point on the Quest, so this goal is 100× the iOS one
    @SerialName("skillCoins") SKILL_COINS("🕹️", "Earn in skill games", listOf(10_000_000.0, 30_000_000.0, 70_000_000.0)),
    @SerialName("gambleWins") GAMBLE_WINS("🎰", "Win gambling rounds", listOf(3.0, 8.0, 20.0)),
    @SerialName("distinctGames") DISTINCT_GAMES("🎲", "Play different games", listOf(4.0, 8.0, 15.0)),
    @SerialName("dropLines") DROP_LINES("🧱", "Clear Döner drop lines", listOf(10.0, 25.0, 60.0)),
    @SerialName("duel") DUEL("🧄", "Beat Kevin today", listOf(1.0));

    fun text(target: Double): String {
        val t = target.toLong()
        val n = NumberFormat.getIntegerInstance().format(t)
        return when (this) {
            MINUTES -> if (t >= 60 && t % 60 == 0L) "Listen to music for ${t / 60} h" else "Listen to music for $n min"
            ROUNDS -> "Play $n more rounds"
            SKILL_COINS -> "Earn $n coins in skill games"
            GAMBLE_WINS -> "Win $n gambling rounds"
            DISTINCT_GAMES -> "Play $n more different games"
            DROP_LINES -> "Clear $n lines in Döner drop"
            DUEL -> "Win today's duel against Kevin"
        }
    }
}

private val LEVELS = listOf("easy" to 1.5, "normal" to 2.0, "hard" to 3.0)

@Serializable
data class SelfBet(
    val id: String = UUID.randomUUID().toString(),
    val goal: SelfGoal,
    val target: Double,
    val start: Double,
    val stake: Int,
    val multiplier: Double,
    val day: String,
    var state: String = "open",          // open, won, lost
) {
    val payout: Int get() = Math.round(stake * multiplier).toInt()
}

object SelfBetStore : EconomyListener {
    @Serializable
    data class Saved(
        var bets: MutableList<SelfBet> = mutableListOf(),
        var won: Int = 0,
        var lost: Int = 0,
        var profit: Long = 0,
        var lastSummary: String = "",
        // today's tally (reset every day)
        var tallyDay: String = "",
        var tally: MutableMap<String, Double> = mutableMapOf(),
        var gamesToday: MutableList<String> = mutableListOf(),
    )

    const val PER_DAY = 3
    private lateinit var file: JsonFile<Saved>
    lateinit var s: Saved
        private set
    var revision by mutableIntStateOf(0)
        private set

    fun init() {
        file = JsonFile("selfbets.json", Saved.serializer())
        s = file.load { Saved() }
        Economy.addListener(this)
    }

    private fun save() { revision++; file.save(s) }

    // MARK: Daily tally from the economy

    private fun freshDay() {
        val today = dayKey()
        if (s.tallyDay != today) { s.tallyDay = today; s.tally = mutableMapOf(); s.gamesToday = mutableListOf() }
    }

    private fun add(goal: SelfGoal, by: Double) {
        freshDay()
        s.tally[goal.name] = (s.tally[goal.name] ?: 0.0) + by
        save()
        check()
    }

    override fun skillCoins(amount: Int, note: String) = add(SelfGoal.SKILL_COINS, amount.toDouble())
    override fun paidOut(total: Int, bet: Int) { if (total > bet) add(SelfGoal.GAMBLE_WINS, 1.0) }
    override fun listenedMinutes(minutes: Int) = add(SelfGoal.MINUTES, minutes.toDouble())
    override fun counter(key: String, amount: Double) { if (key == "dropLines") add(SelfGoal.DROP_LINES, amount) }
    override fun round(game: String) {
        freshDay()
        if (game !in s.gamesToday) { s.gamesToday.add(game); add(SelfGoal.DISTINCT_GAMES, 1.0) }
        add(SelfGoal.ROUNDS, 1.0)
    }

    // MARK: Queries

    val today: List<SelfBet> get() = s.bets.filter { it.day == dayKey() }
    fun hasBet(goal: SelfGoal) = today.any { it.goal == goal }

    /** Biggest stake allowed: grows with your level. */
    val maxStake: Int
        get() = minOf(Economy.balance.toLong(), maxOf(5_000L, Economy.level * 2_000L)).toInt()

    fun value(goal: SelfGoal): Double {
        if (goal == SelfGoal.DUEL) return if (DuelStore.wonToday) 1.0 else 0.0
        freshDay()
        return s.tally[goal.name] ?: 0.0
    }

    fun progress(bet: SelfBet): Double = if (bet.goal == SelfGoal.DUEL) value(SelfGoal.DUEL) else maxOf(0.0, value(bet.goal) - bet.start)

    fun canPlace(goal: SelfGoal): Boolean {
        if (goal == SelfGoal.DUEL && DuelStore.wonToday) return false
        return today.size < PER_DAY && !hasBet(goal)
    }

    // MARK: Actions

    fun place(goal: SelfGoal, level: Int, stake: Int) {
        expire()
        if (!canPlace(goal) || stake < 10 || stake > maxStake) return
        val target = goal.targets[minOf(level, goal.targets.size - 1)]
        val mult = if (goal == SelfGoal.DUEL) 2.5 else LEVELS[level].second
        if (!Economy.spend(stake, CoinCategory.GAMBLING, "Bet on yourself: ${goal.text(target)}")) return
        val start = if (goal == SelfGoal.DUEL) 0.0 else value(goal)
        s.bets.add(0, SelfBet(goal = goal, target = target, start = start, stake = stake, multiplier = mult, day = dayKey()))
        while (s.bets.size > 30) s.bets.removeAt(s.bets.lastIndex)
        save()
    }

    /** Pays bets that reached their goal and closes yesterday's open ones as lost. */
    fun check() {
        expire()
        val today = dayKey()
        for (bet in s.bets) {
            if (bet.state != "open" || bet.day != today) continue
            if (progress(bet) >= bet.target) {
                bet.state = "won"
                s.won++
                s.profit += bet.payout - bet.stake
                save()
                Economy.earn(bet.payout, CoinCategory.GAMBLING, "Bet on yourself won: ${bet.goal.text(bet.target)}")
                Economy.addXP(30, "Bet on yourself")
                Economy.show("🤞 You believed in yourself: +${NumberFormat.getIntegerInstance().format(bet.payout)} ♿")
            }
        }
    }

    private fun expire() {
        val today = dayKey()
        var coins = 0L
        var count = 0
        for (bet in s.bets) if (bet.state == "open" && bet.day != today) {
            bet.state = "lost"; s.lost++; s.profit -= bet.stake; coins += bet.stake; count++
        }
        if (count > 0) {
            s.lastSummary = "you missed $count bet${if (count == 1) "" else "s"} and lost ${NumberFormat.getIntegerInstance().format(coins)} coins. believe harder."
            save()
        }
    }
}

@Composable
fun SelfBetScreen(onBack: () -> Unit) {
    SelfBetStore.revision
    rememberEconomy()
    var goal by remember { mutableStateOf<SelfGoal?>(null) }
    var level by remember { mutableIntStateOf(1) }
    var stake by remember { mutableIntStateOf(100) }
    LaunchedEffect(Unit) { SelfBetStore.check() }
    val s = SelfBetStore.s
    GameFrame("bet on me", onBack, hint = "bet on your own goal for today. make it before midnight: ×1.5 / ×2 / ×3. miss it: the coins are gone.") {
        Row(Modifier.weight(1f).fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(24.dp)) {
            LazyColumn(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                if (s.lastSummary.isNotEmpty()) item { StatusLine(s.lastSummary, Palette.secondary, 16) }
                item { Text("today (${SelfBetStore.today.size} / ${SelfBetStore.PER_DAY})", color = Palette.secondary) }
                items(SelfBetStore.today, key = { it.id }) { bet ->
                    val p = SelfBetStore.progress(bet)
                    Row(Modifier.fillMaxWidth().glass(16.dp).padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(bet.goal.emoji, fontSize = 28.sp)
                        Column(Modifier.weight(1f).padding(horizontal = 12.dp)) {
                            Text(bet.goal.text(bet.target), color = Palette.text, fontWeight = FontWeight.SemiBold)
                            Text("${NumberFormat.getIntegerInstance().format(minOf(p, bet.target).toLong())} / ${NumberFormat.getIntegerInstance().format(bet.target.toLong())}", color = Palette.secondary, fontSize = 13.sp)
                        }
                        when (bet.state) {
                            "won" -> Text("won ✅", color = Color(0xFF34C759))
                            "lost" -> Text("lost", color = Color(0xFFFF3B30))
                            else -> CoinAmount(bet.payout, size = 15.dp)
                        }
                    }
                }
                item { Text("won ${s.won} · lost ${s.lost}", color = Palette.secondary, fontSize = 13.sp) }
            }
            Column(Modifier.width(460.dp).fillMaxHeight(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("new bet", color = Palette.secondary)
                for (g in SelfGoal.entries) {
                    val ok = SelfBetStore.canPlace(g)
                    Row(Modifier.fillMaxWidth().glass(14.dp).plop { if (ok) goal = g }.padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(g.emoji, fontSize = 22.sp)
                        Text("  ${g.title}", color = when { goal == g -> Palette.goldLight; ok -> Palette.text; else -> Palette.secondary })
                    }
                }
                val g = goal
                if (g != null && SelfBetStore.canPlace(g)) {
                    if (g != SelfGoal.DUEL) Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        LEVELS.forEachIndexed { i, (name, mult) ->
                            GameButton("$name ×$mult", color = if (level == i) Palette.goldLight else Palette.text) { level = i }
                        }
                    }
                    val target = g.targets[minOf(level, g.targets.size - 1)]
                    StatusLine(g.text(target), size = 18)
                    BetChips(minOf(stake, maxOf(10, SelfBetStore.maxStake))) { stake = minOf(it, maxOf(10, SelfBetStore.maxStake)) }
                    Text("max stake today: ${NumberFormat.getIntegerInstance().format(SelfBetStore.maxStake)}", color = Palette.secondary, fontSize = 12.sp)
                    GameButton("Place bet") { SelfBetStore.place(g, if (g == SelfGoal.DUEL) 0 else level, minOf(stake, SelfBetStore.maxStake)); goal = null }
                }
            }
        }
    }
}
