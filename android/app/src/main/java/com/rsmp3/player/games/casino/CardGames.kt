package com.rsmp3.player.games.casino

import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.economy.Luck
import com.rsmp3.player.games.GameButton
import com.rsmp3.player.games.StatusLine
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.theme.Palette
import kotlinx.coroutines.delay

// MARK: - Blackjack

private fun bjTotal(hand: List<Pair<Int, Int>>): Pair<Int, Boolean> {
    var total = hand.sumOf { minOf(10, it.first) }
    val ace = hand.any { it.first == 1 }
    val soft = ace && total + 10 <= 21
    if (soft) total += 10
    return total to soft
}

@Composable
fun BlackjackGame(onBack: () -> Unit) {
    var bet by remember { mutableIntStateOf(100) }
    var stake by remember { mutableIntStateOf(0) }
    var deck by remember { mutableStateOf(newDeck()) }
    val player = remember { mutableStateListOf<Pair<Int, Int>>() }
    val dealer = remember { mutableStateListOf<Pair<Int, Int>>() }
    var playing by remember { mutableStateOf(false) }
    var status by remember { mutableStateOf<Status?>(null) }

    fun draw(): Pair<Int, Int> { if (deck.size < 10) deck = newDeck(); return deck.removeAt(deck.lastIndex) }

    fun finish() {
        playing = false
        val p = bjTotal(player).first
        // dealer plays: hits to 17
        while (bjTotal(dealer).first < 17) {
            var c = draw()
            val after = bjTotal(dealer + c).first
            // house luck: a dealer card that would beat you is sometimes put back
            if (after in 17..21 && after > p && p <= 21 && Luck.retry(0.43)) { deck.add(0, c); c = draw() }
            dealer.add(c)
        }
        val d = bjTotal(dealer).first
        val natural = player.size == 2 && p == 21
        when {
            p > 21 -> { status = lostLine("bust. you lost."); Casino.lose(stake) }
            natural && !(dealer.size == 2 && d == 21) -> status = won(Casino.win(stake, 2.5, "Blackjack"))
            d > 21 || p > d -> status = won(Casino.win(stake, 2.0, "Blackjack"))
            p == d -> { Casino.win(stake, 1.0, "Blackjack"); status = Status("push. stake back.") }
            else -> { status = lostLine("dealer wins."); Casino.lose(stake) }
        }
    }

    fun deal() {
        if (!Casino.take(bet, "Blackjack")) { status = lostLine("not enough coins."); return }
        stake = bet
        player.clear(); dealer.clear()
        player.add(draw()); dealer.add(draw()); player.add(draw()); dealer.add(draw())
        playing = true
        status = null
        if (bjTotal(player).first == 21) finish()
    }

    fun hit() {
        var c = draw()
        // house luck: a card that would bust you is sometimes put back
        if (bjTotal(player + c).first > 21 && Luck.retry(0.43)) { deck.add(0, c); c = draw() }
        player.add(c)
        if (bjTotal(player).first >= 21) finish()
    }

    fun double() {
        if (!Casino.take(stake, "Blackjack")) { status = lostLine("not enough coins to double."); return }
        stake *= 2
        player.add(draw())
        finish()
    }

    CasinoFrame("blackjack", onBack, "get closer to 21 than the dealer. blackjack pays 3:2.", status, bet, { bet = it }, playing, controls = {
        if (playing) Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            GameButton("Hit") { hit() }
            GameButton("Stand") { finish() }
            if (player.size == 2) GameButton("Double") { double() }
        } else GameButton("Deal") { deal() }
    }) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(16.dp)) {
            Text("dealer ${if (playing) "" else if (dealer.isEmpty()) "" else bjTotal(dealer).first}", color = Palette.secondary)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                dealer.forEachIndexed { i, c -> Card(c.first, c.second, faceUp = !playing || i == 0) }
            }
            Spacer(Modifier.height(20.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { player.forEach { Card(it.first, it.second) } }
            if (player.isNotEmpty()) Text("you ${bjTotal(player).first}", color = Palette.text, fontSize = 20.sp, fontWeight = FontWeight.Bold)
        }
    }
}

// MARK: - Hi-Lo

@Composable
fun HiLoGame(onBack: () -> Unit) {
    var bet by remember { mutableIntStateOf(100) }
    var stake by remember { mutableIntStateOf(0) }
    var card by remember { mutableStateOf(7 to 0) }
    var mult by remember { mutableDoubleStateOf(1.0) }
    var playing by remember { mutableStateOf(false) }
    var status by remember { mutableStateOf<Status?>(null) }
    fun rnd() = (Casino.roll(13) + 1) to Casino.roll(4)
    fun p(higher: Boolean) = (if (higher) 13 - card.first else card.first - 1) / 13.0

    fun guess(higher: Boolean) {
        val chance = p(higher)
        if (chance <= 0) return
        var next = rnd()
        fun wins(n: Pair<Int, Int>) = if (higher) n.first > card.first else n.first < card.first
        if (!wins(next) && Luck.retry(chance)) next = rnd()
        val ok = wins(next)
        card = next
        if (ok) { mult *= 0.97 / chance; status = Status("right! ${fmtX(mult)}", WinGreen) }
        else { playing = false; Casino.lose(stake); status = lostLine("wrong. you lost.") }
    }

    CasinoFrame("hi-lo", onBack, "higher or lower? cash out whenever you like.", status, bet, { bet = it }, playing, controls = {
        if (playing) {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                GameButton("Higher ${(p(true) * 100).toInt()} %") { guess(true) }
                GameButton("Lower ${(p(false) * 100).toInt()} %") { guess(false) }
            }
            if (mult > 1) GameButton("Cash out ${fmtCoins((stake * mult).toInt())}", color = WinGreen) {
                playing = false; status = won(Casino.win(stake, mult, "Hi-Lo"))
            }
        } else GameButton("Start") {
            if (Casino.take(bet, "Hi-Lo")) { stake = bet; mult = 1.0; card = rnd(); playing = true; status = null } else status = lostLine("not enough coins.")
        }
    }) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(16.dp)) {
            Card(card.first, card.second, width = 150.dp)
            Text(fmtX(mult), color = Palette.goldLight, fontSize = 28.sp, fontWeight = FontWeight.Bold)
        }
    }
}

// MARK: - Video poker (jacks or better)

private val POKER_NAMES = listOf("Jacks or better", "Two pair", "Three of a kind", "Straight", "Flush", "Full house", "Four of a kind", "Straight flush", "Royal flush")
private val POKER_PAYS = listOf(1, 2, 3, 4, 6, 9, 25, 50, 250)

/** Index into POKER_NAMES, or -1 for nothing. */
private fun pokerHand(h: List<Pair<Int, Int>>): Int {
    val ranks = h.map { it.first }.sorted()
    val counts = ranks.groupingBy { it }.eachCount().values.sortedDescending()
    val flush = h.map { it.second }.toSet().size == 1
    val distinct = ranks.toSet().size == 5
    val straight = distinct && (ranks.last() - ranks.first() == 4 || ranks == listOf(1, 10, 11, 12, 13))
    val royal = ranks == listOf(1, 10, 11, 12, 13)
    return when {
        straight && flush && royal -> 8
        straight && flush -> 7
        counts[0] == 4 -> 6
        counts[0] == 3 && counts[1] == 2 -> 5
        flush -> 4
        straight -> 3
        counts[0] == 3 -> 2
        counts[0] == 2 && counts[1] == 2 -> 1
        counts[0] == 2 && ranks.groupingBy { it }.eachCount().any { (r, c) -> c == 2 && (r >= 11 || r == 1) } -> 0
        else -> -1
    }
}

@Composable
fun VideoPokerGame(onBack: () -> Unit) {
    var bet by remember { mutableIntStateOf(100) }
    var stake by remember { mutableIntStateOf(0) }
    var deck by remember { mutableStateOf(newDeck()) }
    val hand = remember { mutableStateListOf<Pair<Int, Int>>() }
    val held = remember { mutableStateListOf(false, false, false, false, false) }
    var drawing by remember { mutableStateOf(false) }
    var status by remember { mutableStateOf<Status?>(null) }

    fun deal() {
        if (!Casino.take(bet, "Video poker")) { status = lostLine("not enough coins."); return }
        stake = bet
        deck = newDeck()
        hand.clear(); repeat(5) { hand.add(deck.removeAt(deck.lastIndex)) }
        for (i in 0 until 5) held[i] = false
        drawing = true
        status = Status(POKER_NAMES.getOrNull(pokerHand(hand))?.let { "you have: $it" } ?: "click cards to hold them")
    }

    fun draw() {
        val before = hand.toList()
        fun redraw(d: MutableList<Pair<Int, Int>>) = before.mapIndexed { i, c -> if (held[i]) c else d.removeAt(d.lastIndex) }
        var result = redraw(deck)
        // house luck: a losing draw is sometimes drawn once more
        if (pokerHand(result) < 0 && Luck.retry(0.45)) result = redraw(newDeck().apply { removeAll(before) })
        hand.clear(); hand.addAll(result)
        drawing = false
        val k = pokerHand(result)
        if (k >= 0) status = Status("${POKER_NAMES[k]}! +${fmtCoins(Casino.win(stake, POKER_PAYS[k].toDouble(), "Video poker"))}", WinGreen)
        else { Casino.lose(stake); status = lostLine("nothing. you lost.") }
    }

    CasinoFrame("video poker", onBack, "jacks or better. deal, hold what you like, draw once.", status, bet, { bet = it }, drawing, controls = {
        if (drawing) GameButton("Draw") { draw() } else GameButton("Deal") { deal() }
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            POKER_NAMES.indices.reversed().forEach { i ->
                Row(Modifier.width(300.dp)) {
                    Text(POKER_NAMES[i], color = Palette.secondary, fontSize = 13.sp, modifier = Modifier.weight(1f))
                    Text("×${POKER_PAYS[i]}", color = Palette.goldLight, fontSize = 13.sp)
                }
            }
        }
    }) {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            hand.forEachIndexed { i, c ->
                Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.plop { if (drawing) held[i] = !held[i] }) {
                    Card(c.first, c.second, width = 100.dp, highlight = held[i])
                    Text(if (held[i]) "HELD" else " ", color = Palette.goldLight, fontWeight = FontWeight.Bold)
                }
            }
        }
    }
}

// MARK: - Double or nothing

@Composable
fun DoubleOrNothingGame(onBack: () -> Unit) {
    var bet by remember { mutableIntStateOf(100) }
    var stake by remember { mutableIntStateOf(0) }
    var level by remember { mutableIntStateOf(0) }
    var playing by remember { mutableStateOf(false) }
    var flipping by remember { mutableStateOf(false) }
    var status by remember { mutableStateOf<Status?>(null) }
    var face by remember { mutableStateOf("♿") }
    val mult = Math.pow(2.0, level.toDouble()) * 0.97
    LaunchedEffect(flipping) {
        if (!flipping) return@LaunchedEffect
        repeat(8) { face = if (it % 2 == 0) "🥙" else "♿"; delay(70) }
        if (Luck.win(0.5)) { level++; face = "♿"; status = Status("doubled! ${fmtX(Math.pow(2.0, level.toDouble()) * 0.97)}", WinGreen) }
        else { face = "🧅"; playing = false; Casino.lose(stake); status = lostLine("nothing. you lost it all.") }
        flipping = false
    }
    CasinoFrame("double or nothing", onBack, "every press doubles it… or it's gone. cash out in time.", status, bet, { bet = it }, playing, controls = {
        if (playing) {
            GameButton("Double!") { if (!flipping) flipping = true }
            if (level > 0) GameButton("Cash out ${fmtCoins((stake * mult).toInt())}", color = WinGreen) {
                if (!flipping) { playing = false; status = won(Casino.win(stake, mult, "Double or nothing")) }
            }
        } else GameButton("Start") {
            if (Casino.take(bet, "Double or nothing")) { stake = bet; level = 0; playing = true; status = null; face = "♿" } else status = lostLine("not enough coins.")
        }
    }) {
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Text(face, fontSize = 140.sp)
            StatusLine(if (playing) "pot: ${fmtCoins((stake * (if (level == 0) 1.0 else mult)).toInt())}" else " ", Palette.goldLight)
        }
    }
}
