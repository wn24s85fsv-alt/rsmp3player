package com.rsmp3.player.games.casino

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.data.Stores
import com.rsmp3.player.economy.Luck
import com.rsmp3.player.games.FrameLoop
import com.rsmp3.player.games.GameButton
import com.rsmp3.player.games.StatusLine
import com.rsmp3.player.games.emoji
import com.rsmp3.player.games.label
import com.rsmp3.player.ui.components.CoinAmount
import com.rsmp3.player.ui.theme.Palette
import kotlinx.coroutines.delay
import kotlin.math.cos
import kotlin.math.sin

// MARK: - Slot math (shared by Slots, Giant slots and Multi slots)

val SLOT_SYMBOLS = listOf("🍒", "🍋", "🍊", "🍇", "🍉", "🔔", "⭐", "💎")
const val JACKPOT = "♿"
val SLOT_REEL = SLOT_SYMBOLS + JACKPOT

object SlotMath {
    /** Return as a multiple of the bet (0 = lost). */
    fun payout(reels: List<String>): Double {
        if (reels.all { it == reels[0] }) return when (reels[0]) { JACKPOT -> 100.0; "💎" -> 50.0; "⭐" -> 25.0; "🔔" -> 15.0; else -> 10.0 }
        if (reels.toSet().size == 2) return 1.2
        return 0.0
    }

    /** Three symbols. ♿♿♿ comes up 1 in 220 (a bit more with house luck); a losing spin is sometimes spun again. */
    fun spin(): Pair<List<String>, Boolean> {
        if (Luck.win(1.0 / 220)) return listOf(JACKPOT, JACKPOT, JACKPOT) to true
        var out = plain()
        if (payout(out) == 0.0 && Luck.retry(0.4)) out = plain()
        return out to false
    }

    private fun plain(): List<String> {
        var out: List<String>
        do { out = List(3) { SLOT_REEL[Casino.roll(SLOT_REEL.size)] } } while (out.all { it == JACKPOT })
        return out
    }
}

/** Three reels in a golden frame. While spinning they flicker through random symbols. */
@Composable
fun SlotMachine(reels: List<String>, spinning: Boolean, cell: Dp = 110.dp) {
    var flicker by remember { mutableStateOf(reels) }
    LaunchedEffect(spinning) { while (spinning) { flicker = List(3) { SLOT_REEL[Casino.roll(SLOT_REEL.size)] }; delay(70) } }
    Row(Modifier.clip(RoundedCornerShape(18.dp))
        .background(Brush.linearGradient(listOf(Palette.goldLight, Palette.goldDark))).padding(cell * 0.08f),
        horizontalArrangement = Arrangement.spacedBy(cell * 0.06f)) {
        (if (spinning) flicker else reels).forEach { s ->
            Box(Modifier.size(cell * 0.9f, cell).clip(RoundedCornerShape(10.dp))
                .background(Brush.verticalGradient(listOf(Color(0xFFD0D0D0), Color.White, Color(0xFFD0D0D0)))),
                contentAlignment = Alignment.Center) { Text(s, fontSize = (cell.value * 0.5f).sp) }
        }
    }
}

@Composable
private fun SlotsScreen(onBack: () -> Unit, title: String, game: String, machines: Int, cell: Dp) {
    var bet by remember { mutableIntStateOf(100) }
    var results by remember { mutableStateOf(List(machines) { listOf("🍒", "🔔", "💎") }) }
    var spinning by remember { mutableStateOf(false) }
    var status by remember { mutableStateOf<Status?>(null) }
    var pending by remember { mutableStateOf<List<Pair<List<String>, Boolean>>?>(null) }
    var stake by remember { mutableIntStateOf(0) }
    LaunchedEffect(pending) {
        val p = pending ?: return@LaunchedEffect
        delay(1100)
        results = p.map { it.first }
        spinning = false
        val jackpot = p.any { it.second }
        val total = p.sumOf { Math.floor(bet * SlotMath.payout(it.first)) }.coerceAtMost(Int.MAX_VALUE.toDouble()).toInt()
        val name = if (jackpot) "$game JACKPOT" else game
        status = when {
            total > 0 -> { Casino.win(stake, total.toDouble() / stake, name); if (jackpot) Status("♿♿♿ JACKPOT!!! +${fmtCoins(total)}", Palette.goldLight) else won(total) }
            else -> { Casino.lose(stake); lostLine() }
        }
        pending = null
    }
    val hint = if (machines > 1) "$machines machines at once: the bet is per machine." else "three of a kind ×10 – ×100 (♿♿♿), two of a kind ×1.2."
    CasinoFrame(title, onBack, hint, status, bet, { bet = it }, spinning, controls = {
        if (machines > 1) Text("total stake: ${fmtCoins((bet.toLong() * machines).coerceAtMost(Int.MAX_VALUE.toLong()).toInt())}", color = Palette.secondary)
        GameButton("Spin") {
            if (spinning) return@GameButton
            val s = (bet.toLong() * machines).coerceAtMost(Int.MAX_VALUE.toLong()).toInt()
            if (!Casino.take(s, game)) { status = lostLine("not enough coins."); return@GameButton }
            stake = s; status = null; spinning = true
            pending = List(machines) { SlotMath.spin() }
        }
    }) {
        Column(verticalArrangement = Arrangement.spacedBy(14.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            results.chunked(2).forEach { row ->
                Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) { row.forEach { SlotMachine(it, spinning, cell) } }
            }
        }
    }
}

@Composable fun SlotsGame(onBack: () -> Unit) = SlotsScreen(onBack, "slots", "Slots", 1, 120.dp)
@Composable fun GiantSlotsGame(onBack: () -> Unit) = SlotsScreen(onBack, "giant slots", "Giant slots", 1, 190.dp)
@Composable fun MultiSlotsGame(onBack: () -> Unit) = SlotsScreen(onBack, "multi slots", "Multi slots", 4, 80.dp)

// MARK: - Roulette (European, single zero)

private val REDS = setOf(1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36)

private enum class RBet(val label: String, val pays: Double, val wins: (Int) -> Boolean, val count: Int) {
    RED("🔴 red", 2.0, { it in REDS }, 18),
    BLACK("⚫ black", 2.0, { it != 0 && it !in REDS }, 18),
    EVEN("even", 2.0, { it != 0 && it % 2 == 0 }, 18),
    ODD("odd", 2.0, { it % 2 == 1 }, 18),
    LOW("1–18", 2.0, { it in 1..18 }, 18),
    HIGH("19–36", 2.0, { it in 19..36 }, 18),
    D1("1st 12", 3.0, { it in 1..12 }, 12),
    D2("2nd 12", 3.0, { it in 13..24 }, 12),
    D3("3rd 12", 3.0, { it in 25..36 }, 12),
    ZERO("0", 36.0, { it == 0 }, 1),
}

@Composable
fun RouletteGame(onBack: () -> Unit) {
    var bet by remember { mutableIntStateOf(100) }
    var choice by remember { mutableStateOf(RBet.RED) }
    var number by remember { mutableStateOf<Int?>(null) }
    var spinning by remember { mutableStateOf(false) }
    var angle by remember { mutableFloatStateOf(0f) }
    var status by remember { mutableStateOf<Status?>(null) }
    LaunchedEffect(spinning) {
        if (!spinning) return@LaunchedEffect
        val c = choice
        var n = Casino.roll(37)
        if (!c.wins(n) && Luck.retry(c.count / 37.0)) n = Casino.roll(37)
        repeat(30) { angle += 24f - it * 0.7f; delay(30) }
        number = n
        spinning = false
        status = if (c.wins(n)) won(Casino.win(bet, c.pays, "Roulette")) else { Casino.lose(bet); lostLine("$n. you lost.") }
    }
    CasinoFrame("roulette", onBack, "european wheel. colours and halves pay ×2, dozens ×3, zero ×36.", status, bet, { bet = it }, spinning, controls = {
        RBet.entries.chunked(4).forEach { row ->
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) { row.forEach { b -> Pill(b.label, choice == b, !spinning) { choice = b } } }
        }
        GameButton("Spin") {
            if (spinning) return@GameButton
            if (Casino.take(bet, "Roulette")) { status = null; spinning = true } else status = lostLine("not enough coins.")
        }
    }) {
        val tm = rememberTextMeasurer()
        Box(contentAlignment = Alignment.Center) {
            Canvas(Modifier.size(360.dp).rotate(angle)) {
                val r = size.minDimension / 2
                for (i in 0 until 37) {
                    val col = if (i == 0) Color(0xFF1E8E3E) else if (i in REDS) Color(0xFFC62828) else Color(0xFF111111)
                    drawArc(col, i * 360f / 37 - 90f, 360f / 37 + 0.5f, true, Offset.Zero, Size(size.width, size.height))
                    val a = Math.toRadians((i + 0.5) * 360.0 / 37 - 90)
                    label(tm, "$i", Offset(center.x + (r * 0.85f * cos(a)).toFloat(), center.y + (r * 0.85f * sin(a)).toFloat()), r * 0.07f)
                }
                drawCircle(Color(0xFF5D3A1A), r * 0.55f)
            }
            Text(number?.toString() ?: "", fontSize = 64.sp, fontWeight = FontWeight.Black,
                color = number?.let { if (it == 0) Color(0xFF34C759) else if (it in REDS) Color(0xFFFF5252) else Color.White } ?: Color.White)
        }
    }
}

// MARK: - Wheel

private val WHEEL = listOf(0.0, 1.5, 0.0, 0.4, 0.0, 2.0, 0.0, 1.5, 0.0, 0.4, 0.0, 3.0, 0.0, 1.5, 0.0, 0.4, 0.0, -1.0, 0.0, 1.5, 0.0, 0.4, 0.0, 0.0)
private const val STAR_PAYS = 10.0

private fun wheelColor(v: Double) = when {
    v < 0 -> Color(0xFFFFC733)
    v == 0.0 -> Color(0xFF333333)
    v < 1 -> Color(0xFF3373D9)
    v < 2 -> Color(0xFF33A659)
    v < 3 -> Color(0xFF8C4DD9)
    else -> Color(0xFFFF6B3D)
}

@Composable
fun WheelGame(onBack: () -> Unit) {
    var bet by remember { mutableIntStateOf(100) }
    var spinning by remember { mutableStateOf(false) }
    var angle by remember { mutableFloatStateOf(0f) }
    var status by remember { mutableStateOf<Status?>(null) }
    LaunchedEffect(spinning) {
        if (!spinning) return@LaunchedEffect
        var i = Casino.roll(WHEEL.size)
        val pWin = WHEEL.count { it > 1 || it < 0 }.toDouble() / WHEEL.size
        if (WHEEL[i] in 0.0..1.0 && Luck.retry(pWin)) i = Casino.roll(WHEEL.size)
        val seg = 360f / WHEEL.size
        val target = 360f * 4 + (360f - (i + 0.5f) * seg)
        val start = angle % 360f
        val steps = 60
        for (k in 1..steps) { val f = k / steps.toFloat(); angle = start + (target - start) * (1 - (1 - f) * (1 - f)); delay(25) }
        val v = WHEEL[i]
        val m = if (v < 0) STAR_PAYS else v
        status = when {
            v < 0 -> Status("⭐ BONUS ×10!!! +${fmtCoins(Casino.win(bet, m, "Wheel"))}", Palette.goldLight)
            m > 0 -> { val t = Casino.win(bet, m, "Wheel"); if (m > 1) won(t) else Status("×$m. ${fmtCoins(t)} back.") }
            else -> { Casino.lose(bet); lostLine("×0. you lost.") }
        }
        spinning = false
    }
    CasinoFrame("wheel", onBack, "spin for a multiplier. the ⭐ pays ×10.", status, bet, { bet = it }, spinning, controls = {
        GameButton("Spin") { if (!spinning) { if (Casino.take(bet, "Wheel")) { status = null; spinning = true } else status = lostLine("not enough coins.") } }
    }) {
        val tm = rememberTextMeasurer()
        Box(contentAlignment = Alignment.TopCenter) {
            Canvas(Modifier.size(380.dp).rotate(angle)) {
                val seg = 360f / WHEEL.size
                val r = size.minDimension / 2
                WHEEL.forEachIndexed { i, v ->
                    drawArc(wheelColor(v), i * seg - 90f, seg + 0.5f, true, Offset.Zero, size)
                    val a = Math.toRadians((i + 0.5) * seg - 90.0)
                    label(tm, if (v < 0) "⭐" else if (v == 0.0) "0" else "×${if (v == Math.floor(v)) v.toInt().toString() else v.toString()}",
                        Offset(center.x + (r * 0.78f * cos(a)).toFloat(), center.y + (r * 0.78f * sin(a)).toFloat()), r * 0.07f)
                }
                drawCircle(Color(0xFF1C1C1E), r * 0.2f)
            }
            Text("▼", fontSize = 36.sp, color = Color.White)
        }
    }
}

// MARK: - Pachinko

private class Pocket(val label: String, val mult: Double, val chance: Double)
private val POCKETS = listOf(
    Pocket("out", 0.0, 0.45), Pocket("½", 0.5, 0.25), Pocket("×2", 2.0, 0.15), Pocket("×2.5", 2.5, 0.10), Pocket("🎯", -1.0, 0.05),
)
private val POCKET_ORDER = listOf(0, 1, 2, 3, 4, 3, 2, 1, 0)   // where each pocket sits, left to right

@Composable
fun PachinkoGame(onBack: () -> Unit) {
    var bet by remember { mutableIntStateOf(100) }
    var status by remember { mutableStateOf<Status?>(null) }
    var dropping by remember { mutableStateOf(false) }
    var ball by remember { mutableStateOf(Offset(0.5f, 0f)) }
    var landed by remember { mutableIntStateOf(-1) }
    LaunchedEffect(dropping) {
        if (!dropping) return@LaunchedEffect
        fun draw(): Int { var u = Casino.chance(); POCKETS.forEachIndexed { i, p -> u -= p.chance; if (u < 0) return i }; return 0 }
        var k = draw()
        if (POCKETS[k].mult in 0.0..1.0 && Luck.retry(0.33)) k = draw()
        val slots = POCKET_ORDER.indices.filter { POCKET_ORDER[it] == k }
        val slot = slots[Casino.roll(slots.size)]
        val endX = (slot + 0.5f) / POCKET_ORDER.size
        var x = 0.5f
        for (step in 1..40) {
            val f = step / 40f
            x += ((endX - x) * 0.12f) + (Casino.chance().toFloat() - 0.5f) * 0.05f
            ball = Offset(x.coerceIn(0.03f, 0.97f), f * 0.9f)
            delay(35)
        }
        ball = Offset(endX, 0.93f)
        landed = slot
        val p = POCKETS[k]
        status = if (p.mult < 0) {
            val jackpot = Luck.win(1.0 / 6)
            if (jackpot) Status("🎯 JACKPOT ×15!!! +${fmtCoins(Casino.win(bet, 15.0, "Pachinko"))}", Palette.goldLight)
            else won(Casino.win(bet, 2.0, "Pachinko"))
        } else if (p.mult > 0) { val t = Casino.win(bet, p.mult, "Pachinko"); if (p.mult > 1) won(t) else Status("half back: ${fmtCoins(t)}") }
        else { Casino.lose(bet); lostLine("out. you lost.") }
        dropping = false
    }
    CasinoFrame("pachinko", onBack, "drop the ball. the middle 🎯 can hit the ×15 jackpot.", status, bet, { bet = it }, dropping, controls = {
        GameButton("Drop") { if (!dropping) { if (Casino.take(bet, "Pachinko")) { status = null; landed = -1; ball = Offset(0.5f, 0f); dropping = true } else status = lostLine("not enough coins.") } }
    }) {
        val tm = rememberTextMeasurer()
        Canvas(Modifier.fillMaxHeight(0.95f).aspectRatio(0.8f)) {
            val w = size.width; val h = size.height
            for (r in 0 until 9) for (c in 0..9) {
                val x = (c + if (r % 2 == 0) 0.25f else 0.75f) / 10f * w
                drawCircle(Color(0xFFBBBBBB), 4f, Offset(x, (0.08f + r * 0.09f) * h))
            }
            val sw = w / POCKET_ORDER.size
            POCKET_ORDER.forEachIndexed { i, k ->
                val p = POCKETS[k]
                val col = if (i == landed) Color.White else when (k) { 0 -> Color(0xFF3A3A3C); 1 -> Color(0xFF3373D9); 4 -> Palette.gold; else -> Color(0xFF33A659) }
                drawRect(col, Offset(i * sw + 2, h * 0.9f), Size(sw - 4, h * 0.1f))
                label(tm, p.label, Offset((i + 0.5f) * sw, h * 0.95f), sw * 0.28f, if (i == landed) Color.Black else Color.White)
            }
            drawCircle(Color(0xFFE0E0E0), w * 0.02f, Offset(ball.x * w, ball.y * h))
        }
    }
}

// MARK: - Coin pusher (the pile stays between visits: "pusher.pile")

@Composable
fun CoinPusherGame(onBack: () -> Unit) {
    var bet by remember { mutableIntStateOf(100) }
    var pile by remember { mutableLongStateOf(Stores.prefs.getLong("pusher.pile", 0L)) }
    var status by remember { mutableStateOf<Status?>(null) }
    var pushes by remember { mutableIntStateOf(0) }
    fun drop() {
        if (!Casino.take(bet, "Coin pusher")) { status = lostLine("not enough coins."); return }
        pile += bet
        pushes++
        var win = 0L
        if (Luck.win(1.0 / 40)) {
            win = bet * 10L
            status = Status("🎁 prize drop! ×10", Palette.goldLight)
        }
        // the shelf pushes a part of the pile over the edge; some of it falls into the gutter
        val fallen = (pile * Casino.chance() * 0.18).toLong()
        pile -= fallen
        if (Luck.win(0.8)) win += fallen
        Stores.prefs.edit().putLong("pusher.pile", pile).apply()
        val total = win.coerceAtMost(Int.MAX_VALUE.toLong()).toInt()
        if (total > 0) { Casino.win(bet, total.toDouble() / bet, "Coin pusher"); if (status?.color != Palette.goldLight) status = Status("+${fmtCoins(total)} fell off the edge", WinGreen) }
        else { Casino.lose(bet); status = lostLine("nothing fell. the pile grows…") }
    }
    CasinoFrame("coin pusher", onBack, "drop coins on the shelf. push the pile over the edge.", status, bet, { bet = it }, controls = {
        GameButton("Drop a coin") { status = null; drop() }
    }) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(16.dp)) {
            val stacks = minOf(40, (pile / maxOf(1, bet)).toInt())
            Box(Modifier.size(420.dp, 260.dp).clip(RoundedCornerShape(20.dp)).background(Color(0xFF2B1D10)), contentAlignment = Alignment.BottomCenter) {
                FlowRowCoins(stacks)
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("on the shelf: ", color = Palette.secondary)
                CoinAmount(pile)
            }
        }
    }
}

@Composable
private fun FlowRowCoins(n: Int) {
    Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        (0 until n).chunked(10).reversed().forEach { row ->
            Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                row.forEach { com.rsmp3.player.ui.components.CoinIcon(34.dp) }
            }
        }
    }
}
