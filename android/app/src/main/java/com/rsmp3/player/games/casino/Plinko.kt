package com.rsmp3.player.games.casino

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.economy.Economy
import com.rsmp3.player.economy.Luck
import com.rsmp3.player.economy.secureRandom
import com.rsmp3.player.games.*
import com.rsmp3.player.ui.components.CoinAmount
import com.rsmp3.player.ui.components.glass
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.components.rememberEconomy
import com.rsmp3.player.ui.theme.Palette
import kotlinx.coroutines.delay
import kotlin.math.pow

private const val ROWS = 10
private const val DROP_TIME = 2.2f

private enum class Risk(val label: String, val table: List<Double>) {
    LOW("low", listOf(8.9, 3.0, 1.4, 1.1, 1.0, 0.5, 1.0, 1.1, 1.4, 3.0, 8.9)),
    MEDIUM("medium", listOf(22.0, 5.0, 2.0, 1.4, 0.6, 0.4, 0.6, 1.4, 2.0, 5.0, 22.0)),
    HIGH("high", listOf(76.0, 10.0, 3.0, 0.9, 0.3, 0.2, 0.3, 0.9, 3.0, 10.0, 76.0)),
}

private class Ball(val path: List<Boolean>, val stake: Int, val table: List<Double>) { var t = 0f }

private class PlinkoModel : GameModel() {
    val balls = mutableListOf<Ball>()
    val hits = mutableStateListOf<Double>()
    var graffiti by mutableStateOf<String?>(null)
    var flash = -1

    /** Takes the bet and drops a ball. False when you can't afford it. */
    fun drop(bet: Int, risk: Risk): Boolean {
        if (balls.size >= 10) return true
        if (!Economy.bet(bet, "Plinko")) return false
        val table = risk.table
        fun roll() = List(ROWS) { secureRandom.nextBoolean() }
        var path = roll()
        // house luck: a ball heading for a losing slot sometimes gets dropped again
        if (table[path.count { it }] <= 1) {
            var pWin = 0.0
            var c = 1.0
            for (k in 0..ROWS) {
                if (table[k] > 1) pWin += c / 2.0.pow(ROWS)
                c = c * (ROWS - k) / (k + 1)
            }
            if (Luck.retry(pWin)) path = roll()
        }
        balls.add(Ball(path, bet, table))
        redraw()
        return true
    }

    fun step(dt: Float) {
        val done = mutableListOf<Ball>()
        for (b in balls) { b.t += dt; if (b.t >= DROP_TIME) done.add(b) }
        for (b in done) {
            balls.remove(b)
            val k = b.path.count { it }
            val m = b.table[k]
            val total = Math.round(b.stake * m).toInt()
            Economy.payout(total, b.stake, "Plinko")
            hits.add(0, m)
            while (hits.size > 12) hits.removeAt(hits.lastIndex)
            flash = k
            if (k == 0 || k == ROWS) graffiti = listOf("SHEESH", "HABIBI!!!", "DÖNER TIME", "JACKPOT")[secureRandom.nextInt(4)] + "  ×${fmtMult(m)}"
        }
        redraw()
    }
}

private fun fmtMult(m: Double) = if (m == Math.floor(m)) m.toInt().toString() else m.toString()

private fun multColor(m: Double) = when {
    m >= 10 -> Color(0xFFFF3B30)
    m >= 2 -> Color(0xFFFF9500)
    m > 1 -> Color(0xFFFFCC00)
    else -> Color(0xFF8E8E93)
}

/** Chips for the stake (a small local version of iOS `BetBar`). */
@Composable
fun BetChips(bet: Int, disabled: Boolean = false, onBet: (Int) -> Unit) {
    val eco = rememberEconomy()
    val balance = eco.balance.toLong()
    val cap = maxOf(10L, minOf(balance, Int.MAX_VALUE.toLong())).toInt()
    Column(Modifier.glass(18.dp).padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            CoinAmount(eco.balance)
            Spacer(Modifier.weight(1f))
            Text("bet  ", color = Palette.secondary, fontSize = 13.sp)
            CoinAmount(bet, size = 15.dp)
        }
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            val chips = listOf(10, 100, 1_000, 10_000, 100_000, 1_000_000).filter { it <= cap }
            for (c in chips) Chip(if (c >= 1_000_000) "${c / 1_000_000}M" else if (c >= 1000) "${c / 1000}k" else "$c", bet == c, disabled) { onBet(c) }
            Chip("½", false, disabled) { onBet(maxOf(10, bet / 2)) }
            Chip("×2", false, disabled) { onBet(minOf(cap.toLong(), bet * 2L).toInt()) }
            Chip("All in", bet == cap && balance > 0, disabled) { onBet(cap) }
        }
    }
}

@Composable
private fun Chip(text: String, selected: Boolean, disabled: Boolean, onClick: () -> Unit) {
    Box(Modifier.height(38.dp).glass(19.dp).plop { if (!disabled) onClick() }.padding(horizontal = 14.dp), contentAlignment = Alignment.Center) {
        Text(text, color = if (selected) Palette.goldLight else if (disabled) Palette.secondary else Palette.text, fontWeight = FontWeight.SemiBold)
    }
}

@Composable
fun PlinkoGame(onBack: () -> Unit) {
    val m = remember { PlinkoModel() }
    val tm = rememberTextMeasurer()
    var bet by remember { mutableIntStateOf(100) }
    var risk by remember { mutableStateOf(Risk.MEDIUM) }
    var auto by remember { mutableStateOf(false) }
    var note by remember { mutableStateOf<String?>(null) }
    FrameLoop(true) { m.step(it) }
    LaunchedEffect(auto) {
        while (auto) {
            if (!m.drop(bet, risk)) { auto = false; note = "out of coins. auto drop stopped." }
            delay(400)
        }
    }
    LaunchedEffect(m.graffiti) { if (m.graffiti != null) { delay(1800); m.graffiti = null } }
    GameFrame("plinko", onBack, hint = note ?: "drop balls down the pins. the edges pay the most.") {
        Row(Modifier.weight(1f).fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(24.dp)) {
            Box(Modifier.weight(1f).fillMaxHeight(), contentAlignment = Alignment.Center) {
                Canvas(Modifier.fillMaxHeight().aspectRatio(1.1f)) {
                    m.frame
                    val w = size.width; val h = size.height
                    val spacing = (w - 20) / (ROWS + 1)
                    val top = h * 0.06f
                    val rowH = (h - top - 60) / ROWS
                    val cx = w / 2
                    for (r in 0 until ROWS) for (i in 0..r + 1) {
                        val x = cx + (i - (r + 1) / 2f) * spacing
                        drawCircle(Color.hsv(360f * r / ROWS, 0.5f, 1f), 5f, Offset(x, top + r * rowH + rowH))
                    }
                    val slotY = top + ROWS * rowH + 14
                    val table = risk.table
                    for (k in 0..ROWS) {
                        val x = cx + (k - ROWS / 2f) * spacing
                        val c = multColor(table[k])
                        drawRoundRect(if (m.flash == k) Color.White else c, Offset(x - spacing / 2 + 2, slotY), Size(spacing - 4, 34f), CornerRadius(8f))
                        label(tm, fmtMult(table[k]), Offset(x, slotY + 17), spacing * 0.3f, Color.Black)
                    }
                    for (b in m.balls) {
                        val p = (b.t / DROP_TIME * ROWS).coerceAtMost(ROWS.toFloat())
                        val s = p.toInt().coerceAtMost(ROWS)
                        fun offset(step: Int): Float = (b.path.take(step).count { it } - step / 2f) * spacing
                        val x0 = offset(s); val x1 = offset(minOf(ROWS, s + 1))
                        val f = p - s
                        val bounce = -kotlin.math.sin(f * Math.PI.toFloat()) * rowH * 0.35f
                        drawCircle(Palette.goldLight, 9f, Offset(cx + x0 + (x1 - x0) * f, top + p * rowH + bounce))
                    }
                    m.graffiti?.let { g -> rotate(-8f, Offset(w / 2, h / 2)) { label(tm, g, Offset(w / 2, h * 0.45f), h * 0.08f, Color(0xFFFF2D55)) } }
                }
            }
            Column(Modifier.width(420.dp).fillMaxHeight(), verticalArrangement = Arrangement.spacedBy(14.dp, Alignment.CenterVertically)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("risk", color = Palette.secondary)
                    for (r in Risk.entries) Chip(r.label, risk == r, auto) { risk = r }
                }
                BetChips(bet, auto) { bet = it }
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    GameButton("Drop") { note = null; if (!m.drop(bet, risk)) note = "not enough coins." }
                    GameButton(if (auto) "Stop auto" else "Auto drop", color = if (auto) Color(0xFF34C759) else Palette.text) { note = null; auto = !auto }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    for (h in m.hits) Text("×${fmtMult(h)}", color = multColor(h), fontSize = 13.sp, fontWeight = FontWeight.Bold)
                }
            }
        }
    }
}
