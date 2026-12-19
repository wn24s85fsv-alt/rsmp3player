package com.rsmp3.player.games.casino

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.economy.Economy
import com.rsmp3.player.economy.secureRandom
import com.rsmp3.player.games.GameFrame
import com.rsmp3.player.games.StatusLine
import com.rsmp3.player.ui.components.glass
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.theme.Palette

/**
 * Shared bits for the casino games. Every round: [Casino.take] (Economy.bet), then [Casino.win]
 * (Economy.payout) or [Casino.lose] (Economy.lost). Win chances go through Luck.
 */
object Casino {
    fun take(stake: Int, game: String): Boolean = Economy.bet(stake, game)

    /** Pays stake × mult (whole coins, capped so it fits in an Int). Returns the total. */
    fun win(stake: Int, mult: Double, game: String): Int {
        val total = minOf(Int.MAX_VALUE.toDouble(), Math.floor(stake * mult)).toInt()
        Economy.payout(total, stake, game)
        return total
    }

    fun lose(stake: Int) = Economy.lost(stake)

    fun roll(n: Int) = secureRandom.nextInt(n)
    fun chance() = secureRandom.nextDouble()
}

val WinGreen = Color(0xFF34C759)
val LoseRed = Color(0xFFFF453A)

/** A round's result line: (text, colour). */
data class Status(val text: String, val color: Color = Palette.text)

fun won(total: Int) = Status("you won ${String.format("%,d", total)}!!!", WinGreen)
fun lostLine(text: String = "you lost.") = Status(text, LoseRed)

/**
 * Casino layout: the game on the left, a side column with the result line, the bet chips and the
 * game's own buttons on the right.
 */
@Composable
fun CasinoFrame(
    title: String,
    onBack: () -> Unit,
    hint: String,
    status: Status?,
    bet: Int,
    onBet: (Int) -> Unit,
    betLocked: Boolean = false,
    controls: @Composable ColumnScope.() -> Unit,
    content: @Composable BoxScope.() -> Unit,
) {
    GameFrame(title, onBack, hint = hint) {
        Row(Modifier.weight(1f).fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(24.dp)) {
            Box(Modifier.weight(1f).fillMaxHeight(), contentAlignment = Alignment.Center, content = content)
            Column(Modifier.width(430.dp).fillMaxHeight(), verticalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterVertically),
                horizontalAlignment = Alignment.CenterHorizontally) {
                StatusLine(status?.text ?: " ", status?.color ?: Palette.text, 24)
                BetChips(bet, betLocked, onBet)
                controls()
            }
        }
    }
}

/** A small selectable pill (risk, side, number of mines …). */
@Composable
fun Pill(text: String, selected: Boolean, enabled: Boolean = true, onClick: () -> Unit) {
    Box(Modifier.height(40.dp).glass(20.dp).background(if (selected) Color(0x33FFD060) else Color.Transparent)
        .plop { if (enabled) onClick() }.padding(horizontal = 14.dp), contentAlignment = Alignment.Center) {
        Text(text, color = if (selected) Palette.goldLight else if (enabled) Palette.text else Palette.secondary, fontWeight = FontWeight.SemiBold)
    }
}

/** A row of pills. */
@Composable
fun <T> PillRow(label: String, options: List<T>, selected: T, enabled: Boolean = true, name: (T) -> String = { it.toString() }, onPick: (T) -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        if (label.isNotEmpty()) Text(label, color = Palette.secondary, fontSize = 13.sp)
        options.forEach { o -> Pill(name(o), o == selected, enabled) { onPick(o) } }
    }
}

/** A playing card face (rank 1–13, suit 0–3) or its back. */
@Composable
fun Card(rank: Int, suit: Int, faceUp: Boolean = true, width: Dp = 90.dp, highlight: Boolean = false) {
    val red = suit == 1 || suit == 2
    Box(Modifier.size(width, width * 1.4f).clip(RoundedCornerShape(10.dp))
        .background(if (faceUp) Color.White else Color(0xFFB0203A))
        .then(if (highlight) Modifier.glass(10.dp) else Modifier),
        contentAlignment = Alignment.Center) {
        if (faceUp) Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Text(rankName(rank), fontSize = (width.value * 0.36f).sp, fontWeight = FontWeight.Bold, color = if (red) Color(0xFFD01030) else Color.Black)
            Text(listOf("♠", "♥", "♦", "♣")[suit], fontSize = (width.value * 0.34f).sp, color = if (red) Color(0xFFD01030) else Color.Black)
        } else Text("♿", fontSize = (width.value * 0.4f).sp, color = Color.White)
    }
}

fun rankName(r: Int) = when (r) { 1 -> "A"; 11 -> "J"; 12 -> "Q"; 13 -> "K"; else -> r.toString() }

/** A shuffled 52-card deck as (rank, suit). */
fun newDeck(): MutableList<Pair<Int, Int>> =
    (1..13).flatMap { r -> (0..3).map { s -> r to s } }.shuffled(java.util.Random(secureRandom.nextLong())).toMutableList()

fun fmtCoins(n: Int) = String.format("%,d", n)
fun fmtX(m: Double) = String.format("×%.2f", m)
