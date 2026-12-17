package com.rsmp3.player.feature.duel

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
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
import com.rsmp3.player.feature.selfbet.SelfBetStore
import com.rsmp3.player.games.GameButton
import com.rsmp3.player.games.GameFrame
import com.rsmp3.player.games.SeededRandom
import com.rsmp3.player.games.SkillPay
import com.rsmp3.player.games.StatusLine
import com.rsmp3.player.ui.components.CoinAmount
import com.rsmp3.player.ui.components.glass
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.games.GameRegistry
import com.rsmp3.player.ui.theme.Palette
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import java.text.NumberFormat
import java.util.Calendar
import java.util.UUID

// Rival AI (iOS v7.9): Knoblauch Kevin 🧄 plays the same skill games as you every day.
// Each day he picks 3 of them and posts a score (the coins he made in that game today).
// His score grows through the day and is final at 8 pm. Beat 2 of his 3 → you win the duel.
// He gets stronger when you win and a bit weaker when you lose. Own store duel.json.
// On the Quest skill games pay 1,000,000 ♿ per point, so his scores and the rewards are scaled up.

private class DuelGame(val name: String, val emoji: String, val basePoints: Int)

private object DuelCatalog {
    val games = listOf(
        DuelGame("Snake", "🐍", 10), DuelGame("Flappy", "🐦", 10), DuelGame("Döner stack", "🥙", 12),
        DuelGame("Döner rush", "🏃", 12), DuelGame("Meat slicer", "🔪", 18), DuelGame("Endless roller", "🛞", 8),
        DuelGame("Lock picker", "🔐", 10), DuelGame("Basketball", "🏀", 6), DuelGame("Sauce aim", "🎯", 7),
        DuelGame("Onion juggling", "🧅", 6), DuelGame("Tilt maze", "🌀", 6), DuelGame("Spit spinner", "🌪️", 6),
        DuelGame("Döner drop", "🧱", 10), DuelGame("Onion invaders", "👾", 25), DuelGame("Döner catch", "🧺", 20),
        DuelGame("Perfect pour", "🥤", 10), DuelGame("Döner 2048", "🔢", 15), DuelGame("Döner jumper", "🦘", 15),
    )
    fun game(name: String) = games.firstOrNull { it.name == name }

    const val NAME = "Knoblauch Kevin"
    const val EMOJI = "🧄"
    val openers = listOf(
        "morning loser. i already warmed up. 🧄",
        "today's the day i take your coins. and your dignity.",
        "i ate 4 garlic bulbs for breakfast. i am unstoppable.",
        "you vs me again? cute.",
        "my grandma plays better than you and she's a clove.",
        "i trained all night. you slept. that's the difference.",
    )
    val taunts = listOf(
        "you smell like a döner left in the sun", "garlic is just onion's ugly cousin",
        "i'll beat you with my eyes closed", "is that your best? sad.",
        "i've seen onions with better reflexes", "go home kevin",
        "your score is a rounding error", "even zoran thinks you're mid",
    )
    val repliesWinning = listOf(
        "says the guy who's losing 😂", "keep talking. scoreboard says otherwise.",
        "i'm not even trying today.", "ok and? look at the numbers habibi.", "cry about it.",
    )
    val repliesLosing = listOf(
        "...the sun was in my eyes.", "lag. it was lag. i swear.", "enjoy it while it lasts. 🧄",
        "i let you win. it's called charity.", "my headset was at 2 %. doesn't count.",
    )
    val beatenLines = listOf(
        "WHAT. who taught you %s??", "%s is rigged. i'm calling the döner police.",
        "ok fine, %s is yours. the others are mine.", "you got lucky in %s. that's all.",
    )
}

@Serializable
data class DuelLine(val id: String = UUID.randomUUID().toString(), val me: Boolean, val text: String)

object DuelStore : EconomyListener {
    @Serializable
    data class Saved(
        var day: String = "",
        var games: MutableList<String> = mutableListOf(),
        var targets: MutableMap<String, Int> = mutableMapOf(),
        var mine: MutableMap<String, Int> = mutableMapOf(),
        var best: MutableMap<String, Int> = mutableMapOf(),
        var beaten: MutableList<String> = mutableListOf(),
        var wonToday: Boolean = false,
        var sweptToday: Boolean = false,
        var wins: Int = 0,
        var losses: Int = 0,
        var streak: Int = 0,
        var bestStreak: Int = 0,
        var strength: Double = 1.0,
        var chat: MutableList<DuelLine> = mutableListOf(),
        var lastResult: String = "",
    )

    private lateinit var file: JsonFile<Saved>
    lateinit var s: Saved
        private set
    private val main = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    /** Changes whenever the duel changes (read it in a composable to redraw). */
    var revision by mutableIntStateOf(0)
        private set

    fun init() {
        file = JsonFile("duel.json", Saved.serializer())
        s = file.load { Saved() }
        Economy.addListener(this)
        roll()
    }

    private fun save() { revision++; file.save(s) }

    /** Starts a new duel when the day changed. An unfinished duel counts as a loss. */
    fun roll() {
        val today = dayKey()
        if (s.day == today) return
        if (s.day.isNotEmpty()) {
            if (s.wonToday) {
                s.lastResult = if (s.sweptToday) "yesterday: you swept all 3. kevin is still crying." else "yesterday: you won the duel."
            } else {
                s.losses++; s.streak = 0
                s.strength = maxOf(0.6, s.strength - 0.05)
                s.lastResult = if (s.beaten.isEmpty()) "yesterday: kevin won. you didn't even show up."
                else "yesterday: kevin won ${3 - s.beaten.size}–${s.beaten.size}."
            }
        }
        s.day = today
        val rng = SeededRandom("duel.$today")
        s.games = DuelCatalog.games.shuffled(rng).take(3).map { it.name }.toMutableList()
        s.targets = mutableMapOf()
        for (name in s.games) {
            val base = maxOf((DuelCatalog.game(name)?.basePoints ?: 5).toLong() * SkillPay.PER_POINT, (s.best[name] ?: 0).toLong())
            val factor = (0.7 + rng.nextDouble() * 0.5) * s.strength
            s.targets[name] = minOf(Int.MAX_VALUE.toLong(), maxOf(SkillPay.PER_POINT.toLong(), Math.round(base * factor / 1e5) * 100_000L)).toInt()
        }
        s.mine = mutableMapOf(); s.beaten = mutableListOf(); s.wonToday = false; s.sweptToday = false
        s.chat = mutableListOf(DuelLine(me = false, text = DuelCatalog.openers[rng.nextInt(DuelCatalog.openers.size)]))
        save()
    }

    /** How much of his final score he has "played" so far: 15 % at 7 am, all of it at 8 pm. */
    fun revealed(): Double {
        val c = Calendar.getInstance()
        val h = c.get(Calendar.HOUR_OF_DAY) + c.get(Calendar.MINUTE) / 60.0
        return minOf(1.0, maxOf(0.15, 0.15 + (h - 7) / 13 * 0.85))
    }
    val isFinal: Boolean get() = revealed() >= 1

    fun target(game: String) = s.targets[game] ?: 0
    fun mine(game: String) = s.mine[game] ?: 0
    fun beaten(game: String) = game in s.beaten
    fun shown(game: String): Int {
        val t = target(game)
        if (beaten(game) || isFinal) return t
        return (Math.round(t * revealed() / 1e5) * 100_000L).toInt()
    }

    val reward: Int get() = 2_000_000 + 300_000 * minOf(s.streak, 10)
    const val SWEEP_BONUS = 1_000_000

    override fun skillCoins(amount: Int, note: String) {
        if (amount <= 0) return
        roll()
        val game = note.substringBefore(" (")
        val now = (mine(game).toLong() + amount).coerceAtMost(Int.MAX_VALUE.toLong()).toInt()
        s.mine[game] = now
        s.best[game] = maxOf(s.best[game] ?: 0, now)
        if (game in s.games && !beaten(game) && now > target(game)) {
            s.beaten.add(game)
            s.chat.add(DuelLine(me = false, text = DuelCatalog.beatenLines.random().format(game)))
            Economy.show("🧄 You beat Kevin in $game!")
            if (s.beaten.size >= 2 && !s.wonToday) win()
            if (s.beaten.size == 3 && !s.sweptToday) {
                s.sweptToday = true
                Economy.earn(SWEEP_BONUS, CoinCategory.BONUS, "Duel sweep vs Kevin")
                s.chat.add(DuelLine(me = false, text = "3–0?? i'm deleting my account."))
            }
        }
        save()
    }

    private fun win() {
        val pay = reward
        s.wonToday = true; s.wins++; s.streak++
        s.bestStreak = maxOf(s.bestStreak, s.streak)
        s.strength = minOf(1.8, s.strength + 0.06)
        save()
        Economy.earn(pay, CoinCategory.BONUS, "Won the duel vs Kevin")
        Economy.addXP(100, "Duel")
        Economy.setMax("duelStreak", s.streak.toDouble())
        Economy.show("🧄 Duel won! +${NumberFormat.getIntegerInstance().format(pay)} ♿")
        s.chat.add(DuelLine(me = false, text = "fine. you win today. tomorrow i come back with MORE garlic."))
        SelfBetStore.check()
    }

    val tauntChoices: List<String> get() = DuelCatalog.taunts.shuffled(SeededRandom("taunt.${s.day}.${s.chat.size}")).take(3)
    val canTalk: Boolean get() = s.chat.count { it.me } < 15
    private val youLead: Boolean
        get() = s.beaten.size >= 2 || (s.beaten.size == 1 && s.games.all { beaten(it) || mine(it).toLong() * 2 > shown(it) })

    fun say(text: String) {
        if (!canTalk) return
        roll()
        s.chat.add(DuelLine(me = true, text = text))
        save()
        val reply = (if (youLead) DuelCatalog.repliesLosing else DuelCatalog.repliesWinning).random()
        main.launch { delay(1200); s.chat.add(DuelLine(me = false, text = reply)); save() }
    }

    val wonToday: Boolean get() { roll(); return s.wonToday }
}

private fun fmt(n: Int) = NumberFormat.getIntegerInstance().format(n)

@Composable
fun DuelScreen(onBack: () -> Unit) {
    var playing by remember { mutableStateOf<String?>(null) }
    val game = playing?.let { name -> GameRegistry.all.firstOrNull { it.title == name } }
    if (game != null) { game.screen { playing = null }; return }
    DuelStore.revision
    LaunchedEffect(Unit) { DuelStore.roll() }
    val s = DuelStore.s
    GameFrame("duel", onBack, hint = "${DuelCatalog.EMOJI} ${DuelCatalog.NAME} posts a score in 3 skill games. beat 2 of them today.") {
        Row(Modifier.weight(1f).fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(24.dp)) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                if (s.lastResult.isNotEmpty()) StatusLine(s.lastResult, Palette.secondary, 16)
                for (name in s.games) {
                    val g = DuelCatalog.game(name)
                    val beat = DuelStore.beaten(name)
                    Row(Modifier.fillMaxWidth().glass(18.dp).padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(g?.emoji ?: "🎮", fontSize = 32.sp)
                        Column(Modifier.weight(1f).padding(horizontal = 12.dp)) {
                            Text(name + if (beat) "  ✅" else "", color = Palette.text, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text("you ", color = Palette.secondary, fontSize = 13.sp); CoinAmount(DuelStore.mine(name), size = 13.dp)
                                Text("   kevin ", color = Palette.secondary, fontSize = 13.sp); CoinAmount(DuelStore.shown(name), size = 13.dp)
                                if (!DuelStore.isFinal && !beat) Text(" …", color = Palette.secondary)
                            }
                        }
                        GameButton("Play") { playing = name }
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(if (s.wonToday) "won today! " else "win pays ", color = Palette.secondary)
                    CoinAmount(DuelStore.reward)
                    Text("  ·  streak ${s.streak} · ${s.wins}–${s.losses}", color = Palette.secondary)
                }
            }
            Column(Modifier.width(400.dp).fillMaxHeight().glass(20.dp).padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                val list = rememberLazyListState()
                LaunchedEffect(s.chat.size) { if (s.chat.isNotEmpty()) list.animateScrollToItem(s.chat.size - 1) }
                LazyColumn(Modifier.weight(1f), state = list, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    items(s.chat.toList(), key = { it.id }) { l ->
                        Row(Modifier.fillMaxWidth(), horizontalArrangement = if (l.me) Arrangement.End else Arrangement.Start) {
                            Text(if (l.me) l.text else "🧄 ${l.text}", color = if (l.me) Color.White else Palette.text, fontSize = 15.sp,
                                modifier = Modifier.glass(14.dp).padding(horizontal = 12.dp, vertical = 8.dp).widthIn(max = 300.dp))
                        }
                    }
                }
                if (DuelStore.canTalk) for (t in DuelStore.tauntChoices) {
                    Text(t, color = Palette.goldLight, fontSize = 14.sp,
                        modifier = Modifier.fillMaxWidth().glass(12.dp).padding(10.dp).plop { DuelStore.say(t) })
                }
            }
        }
    }
}
