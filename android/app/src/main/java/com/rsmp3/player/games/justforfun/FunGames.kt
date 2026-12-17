package com.rsmp3.player.games.justforfun

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.data.Stores
import com.rsmp3.player.economy.secureRandom
import com.rsmp3.player.games.*
import com.rsmp3.player.ui.components.glass
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.games.EmojiIcon
import com.rsmp3.player.ui.games.GameEntry
import com.rsmp3.player.ui.games.Section
import com.rsmp3.player.ui.theme.Palette
import com.rsmp3.player.ui.theme.SerifItalic
import kotlinx.coroutines.delay
import kotlin.math.floor
import kotlin.math.log10
import kotlin.math.min
import kotlin.math.pow

/**
 * Games without coins (123, 8-ball, magic mirror, tic-tac-toe, Döner clicker). Never touch the Economy here.
 */
object FunGames {
    val list: List<GameEntry> = listOf(
        GameEntry("number", "123", Section.FUN, icon = { Text("123", fontSize = 30.sp, fontWeight = FontWeight.Bold, color = Palette.text) }) { RandomNumberGame(it) },
        GameEntry("eightball", "8-ball", Section.FUN, icon = { EmojiIcon("🎱") }) { EightBallGame(it) },
        GameEntry("mirror", "Magic mirror", Section.FUN, icon = { EmojiIcon("🪞") }) { MagicMirrorGame(it) },
        GameEntry("tictactoe", "Tic-tac-toe", Section.FUN, icon = { EmojiIcon("⭕") }) { TicTacToeGame(it) },
        GameEntry("doner", "Döner clicker", Section.FUN, icon = { EmojiIcon("🥙") }) { DonerClickerGame(it) },
    )
}

// MARK: - 123

@Composable
fun RandomNumberGame(onBack: () -> Unit) {
    var max by remember { mutableIntStateOf(100) }
    var n by remember { mutableStateOf<Int?>(null) }
    GameFrame("123", onBack, hint = "a random number from 1 to $max.") {
        Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(24.dp, Alignment.CenterVertically)) {
            Text(n?.toString() ?: "?", fontSize = 120.sp, fontWeight = FontWeight.Black, color = Palette.text)
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                listOf(2, 6, 10, 100, 1000).forEach { m ->
                    GameButton("1–$m", color = if (m == max) Palette.goldLight else Palette.text) { max = m; n = null }
                }
            }
            GameButton("Roll") { n = secureRandom.nextInt(max) + 1 }
        }
    }
}

// MARK: - Magic 8-ball

private val EIGHT_BALL = listOf(
    "It is certain.", "It is decidedly so.", "Without a doubt.", "Yes, definitely.",
    "You may rely on it.", "As I see it, yes.", "Most likely.", "Outlook good.",
    "Yes.", "Signs point to yes.",
    "Reply hazy, try again.", "Ask again later.", "Better not tell you now.",
    "Cannot predict now.", "Concentrate and ask again.",
    "Don't count on it.", "My reply is no.", "My sources say no.",
    "Outlook not so good.", "Very doubtful.",
    "du h*rensohn", "k*hba", "habibi",
)

@Composable
fun EightBallGame(onBack: () -> Unit) {
    var answer by remember { mutableStateOf<String?>(null) }
    var shaking by remember { mutableStateOf(false) }
    val scale by animateFloatAsState(if (shaking) 0.9f else 1f, label = "ball")
    LaunchedEffect(shaking) { if (shaking) { delay(700); answer = EIGHT_BALL[secureRandom.nextInt(EIGHT_BALL.size)]; shaking = false } }
    GameFrame("8-ball", onBack, hint = "ask a question, then click the ball.") {
        Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
            Box(Modifier.size(300.dp).scale(scale).clip(CircleShape)
                .background(Brush.radialGradient(listOf(Color(0xFF555555), Color(0xFF0A0A0A))))
                .plop { if (!shaking) { answer = null; shaking = true } },
                contentAlignment = Alignment.Center) {
                Box(Modifier.size(150.dp).clip(CircleShape).background(Color(0xFF14143C)), contentAlignment = Alignment.Center) {
                    Text(answer ?: "8", color = Color.White, textAlign = TextAlign.Center,
                        fontSize = if (answer == null) 64.sp else 16.sp, fontWeight = FontWeight.Bold, modifier = Modifier.padding(16.dp))
                }
            }
        }
    }
}

// MARK: - Magic mirror

private val MIRROR = listOf(
    "you are.", "you aren't.", "don't say that.", "embrace it.", "you're so beautiful.",
    "forget it.", "leave it.", "you're strong.", "hayat bayat.", "hayaler Paris, hayat Somali.",
)

@Composable
fun MagicMirrorGame(onBack: () -> Unit) {
    var answer by remember { mutableStateOf<String?>(null) }
    var smoke by remember { mutableStateOf(false) }
    LaunchedEffect(smoke) { if (smoke) { delay(1200); answer = MIRROR[secureRandom.nextInt(MIRROR.size)]; smoke = false } }
    GameFrame("magic mirror", onBack, hint = "mirror, mirror on the wall … ask, then click the mirror.") {
        Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
            Box(Modifier.width(260.dp).fillMaxHeight(0.9f)
                .clip(RoundedCornerShape(topStart = 130.dp, topEnd = 130.dp, bottomStart = 16.dp, bottomEnd = 16.dp))
                .background(Brush.verticalGradient(listOf(Color(0xFFFFE080), Color(0xFF9E6B1A))))
                .padding(10.dp)
                .clip(RoundedCornerShape(topStart = 120.dp, topEnd = 120.dp, bottomStart = 10.dp, bottomEnd = 10.dp))
                .background(Brush.verticalGradient(listOf(Color(0xFF334055), Color(0xFF0F121F))))
                .plop { if (!smoke) { answer = null; smoke = true } },
                contentAlignment = Alignment.Center) {
                Text(if (smoke) "☁️" else answer ?: "", style = SerifItalic.copy(fontSize = if (smoke) 60.sp else 28.sp),
                    color = Color.White, textAlign = TextAlign.Center, modifier = Modifier.padding(18.dp))
            }
        }
    }
}

// MARK: - Tic-tac-toe (2 players)

@Composable
fun TicTacToeGame(onBack: () -> Unit) {
    val cells = remember { mutableStateListOf(*Array(9) { "" }) }
    var turn by remember { mutableStateOf("♿") }
    val lines = remember { listOf(listOf(0, 1, 2), listOf(3, 4, 5), listOf(6, 7, 8), listOf(0, 3, 6), listOf(1, 4, 7), listOf(2, 5, 8), listOf(0, 4, 8), listOf(2, 4, 6)) }
    val winner = lines.firstOrNull { l -> cells[l[0]].isNotEmpty() && l.all { cells[it] == cells[l[0]] } }?.let { cells[it[0]] }
    val draw = winner == null && cells.all { it.isNotEmpty() }
    GameFrame("tic-tac-toe", onBack, hint = "two players: ♿ against 🥙.") {
        Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(18.dp, Alignment.CenterVertically)) {
            StatusLine(when { winner != null -> "$winner wins!!!"; draw -> "draw."; else -> "$turn's turn" }, size = 26)
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                for (r in 0 until 3) Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (c in 0 until 3) {
                        val i = r * 3 + c
                        Box(Modifier.size(110.dp).glass(16.dp).plop {
                            if (cells[i].isEmpty() && winner == null) { cells[i] = turn; turn = if (turn == "♿") "🥙" else "♿" }
                        }, contentAlignment = Alignment.Center) { Text(cells[i], fontSize = 60.sp) }
                    }
                }
            }
            if (winner != null || draw) GameButton("Again") { for (i in 0 until 9) cells[i] = ""; turn = "♿" }
        }
    }
}

// MARK: - Döner clicker (outside the economy: no coins, no XP, no shop items)

private class Building(val id: String, val name: String, val emoji: String, val baseCost: Double, val baseDps: Double)

private val BUILDINGS = listOf(
    Building("sauce", "Sauce bottle", "🧴", 15.0, 0.1),
    Building("courier", "Wheelchair courier", "♿", 100.0, 1.0),
    Building("stand", "Imbiss stand", "🏪", 1_100.0, 8.0),
    Building("spit", "Döner spit", "🍖", 12_000.0, 47.0),
    Building("truck", "Kebab truck", "🚚", 130_000.0, 260.0),
    Building("factory", "Döner factory", "🏭", 1.4e6, 1_400.0),
    Building("bank", "Döner bank", "🏦", 2e7, 7_800.0),
    Building("tower", "Döner tower", "🗼", 3.3e8, 44_000.0),
    Building("lab", "Sauce lab", "🧪", 5.1e9, 260_000.0),
    Building("rocket", "Döner rocket", "🚀", 7.5e10, 1.6e6),
    Building("portal", "Döner portal", "🌀", 1e12, 1e7),
    Building("time", "Time machine", "⏳", 1.4e13, 6.5e7),
)
private val TIER_OWNED = listOf(1, 5, 25, 50, 100)
private val TIER_COST = listOf(10.0, 50.0, 500.0, 50_000.0, 5_000_000.0)
private val TIER_EMOJI = listOf("🌿", "🌶️", "✨", "👑", "🌌")
private val BIG = listOf("million", "billion", "trillion", "quadrillion", "quintillion", "sextillion", "septillion", "octillion")

private fun fmt(v: Double): String {
    if (v < 1_000_000) return String.format("%,d", floor(v).toLong())
    val e = (floor(log10(v)).toInt() / 3) * 3
    val name = BIG.getOrNull(e / 3 - 2) ?: "×10^$e"
    return String.format("%.2f %s", v / 10.0.pow(e), name)
}

private class ClickerState {
    var doner by mutableDoubleStateOf(Stores.prefs.getString("doner.count", "0")!!.toDoubleOrNull() ?: 0.0)
    var total by mutableDoubleStateOf(Stores.prefs.getString("doner.total", "0")!!.toDoubleOrNull() ?: 0.0)
    val owned = mutableStateMapOf<String, Int>().apply { BUILDINGS.forEach { put(it.id, Stores.prefs.getInt("doner.b.${it.id}", 0)) } }
    val tiers = mutableStateMapOf<String, Int>().apply { BUILDINGS.forEach { put(it.id, Stores.prefs.getInt("doner.t.${it.id}", 0)) } }

    fun dps(b: Building) = b.baseDps * (owned[b.id] ?: 0) * 2.0.pow(tiers[b.id] ?: 0)
    val dps: Double get() = BUILDINGS.sumOf { dps(it) }
    val perClick: Double get() = 1 + dps * 0.01
    fun cost(b: Building) = b.baseCost * 1.15.pow(owned[b.id] ?: 0)
    fun tierCost(b: Building): Double? {
        val t = tiers[b.id] ?: 0
        if (t >= TIER_OWNED.size || (owned[b.id] ?: 0) < TIER_OWNED[t]) return null
        return b.baseCost * TIER_COST[t]
    }

    fun add(v: Double) { doner += v; total += v }
    fun buy(b: Building) { val c = cost(b); if (doner >= c) { doner -= c; owned[b.id] = (owned[b.id] ?: 0) + 1; save() } }
    fun upgrade(b: Building) { val c = tierCost(b) ?: return; if (doner >= c) { doner -= c; tiers[b.id] = (tiers[b.id] ?: 0) + 1; save() } }

    fun save() {
        val e = Stores.prefs.edit()
        e.putString("doner.count", doner.toString()).putString("doner.total", total.toString())
        e.putLong("doner.saved", System.currentTimeMillis())
        BUILDINGS.forEach { e.putInt("doner.b.${it.id}", owned[it.id] ?: 0).putInt("doner.t.${it.id}", tiers[it.id] ?: 0) }
        e.apply()
    }

    /** While you were away the shop kept going (up to 2 hours, at half speed). */
    fun offline(): Double {
        val last = Stores.prefs.getLong("doner.saved", 0L)
        if (last == 0L) return 0.0
        val secs = min(7200.0, (System.currentTimeMillis() - last) / 1000.0)
        return if (secs > 10) dps * secs * 0.5 else 0.0
    }
}

@Composable
fun DonerClickerGame(onBack: () -> Unit) {
    val s = remember { ClickerState() }
    var away by remember { mutableStateOf<String?>(null) }
    var pressed by remember { mutableStateOf(false) }
    val scale by animateFloatAsState(if (pressed) 0.9f else 1f, label = "doner")
    LaunchedEffect(Unit) {
        val o = s.offline()
        if (o > 0) { s.add(o); away = "while you were away: +${fmt(o)} döner" }
        var tick = 0
        while (true) {
            delay(100)
            s.add(s.dps / 10)
            if (++tick % 50 == 0) s.save()
        }
    }
    DisposableEffect(Unit) { onDispose { s.save() } }
    LaunchedEffect(pressed) { if (pressed) { delay(90); pressed = false } }
    GameFrame("döner clicker", onBack, hint = "just for fun. these döner can't buy anything outside this screen.") {
        Row(Modifier.weight(1f).fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(24.dp)) {
            Column(Modifier.weight(1f).fillMaxHeight(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp, Alignment.CenterVertically)) {
                Text("${fmt(s.doner)} döner", fontSize = 32.sp, fontWeight = FontWeight.Black, color = Palette.text)
                Text("${fmt(s.dps)} per second", color = Palette.secondary)
                Text("🥙", fontSize = 160.sp, modifier = Modifier.scale(scale).plop { s.add(s.perClick); pressed = true })
                Text("+${fmt(s.perClick)} per click", color = Palette.secondary)
                away?.let { StatusLine(it, Palette.goldLight, 16) }
            }
            LazyColumn(Modifier.weight(1f).fillMaxHeight(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                items(BUILDINGS, key = { it.id }) { b ->
                    val cost = s.cost(b)
                    val tc = s.tierCost(b)
                    Row(Modifier.fillMaxWidth().glass(16.dp).plop { s.buy(b) }.padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(b.emoji, fontSize = 30.sp)
                        Column(Modifier.weight(1f).padding(start = 12.dp)) {
                            Text("${b.name} ${TIER_EMOJI.take(s.tiers[b.id] ?: 0).joinToString("")}", color = Palette.text, fontWeight = FontWeight.SemiBold)
                            Text("${fmt(cost)} döner · owned ${s.owned[b.id] ?: 0}", color = if (s.doner >= cost) Palette.text else Palette.secondary, fontSize = 13.sp)
                        }
                        if (tc != null) GameButton("${TIER_EMOJI[s.tiers[b.id] ?: 0]} ${fmt(tc)}", color = if (s.doner >= tc) Palette.goldLight else Palette.secondary) { s.upgrade(b) }
                    }
                }
            }
        }
    }
}
