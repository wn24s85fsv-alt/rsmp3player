package com.rsmp3.player.games.casino

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.economy.Luck
import com.rsmp3.player.games.FrameLoop
import com.rsmp3.player.games.GameButton
import com.rsmp3.player.games.StatusLine
import com.rsmp3.player.ui.components.glass
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.theme.Palette
import kotlinx.coroutines.delay
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.pow

@Composable
private fun Big(text: String, size: Int = 120) { Text(text, fontSize = size.sp) }

/** A crash-style multiplier: 3–4 % edge, with house luck (iOS formula). */
private fun crashPoint(edge: Double) = maxOf(1.0, floor(edge * Luck.WIN_BOOST / (1 - Casino.chance()) * 100) / 100)

// MARK: - Coin flip

@Composable
fun CoinFlipGame(onBack: () -> Unit) {
    var bet by remember { mutableIntStateOf(100) }
    var status by remember { mutableStateOf<Status?>(null) }
    var face by remember { mutableStateOf("♿") }
    var call by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(call) {
        val c = call ?: return@LaunchedEffect
        repeat(10) { face = if (it % 2 == 0) "🥙" else "♿"; delay(60) }
        val win = Luck.win(0.5)
        face = if (win) c else if (c == "♿") "🥙" else "♿"
        status = if (win) won(Casino.win(bet, 1.95, "Coin flip")) else { Casino.lose(bet); lostLine() }
        call = null
    }
    fun flip(c: String) {
        if (call != null) return
        if (!Casino.take(bet, "Coin flip")) { status = lostLine("not enough coins."); return }
        status = null; call = c
    }
    CasinoFrame("coin flip", onBack, "call it: ♿ or 🥙. pays ×1.95.", status, bet, { bet = it }, call != null, controls = {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            GameButton("♿ heads") { flip("♿") }
            GameButton("🥙 tails") { flip("🥙") }
        }
    }) { Big(face, 160) }
}

// MARK: - Russian roulette

@Composable
fun RussianRouletteGame(onBack: () -> Unit) {
    var bet by remember { mutableIntStateOf(100) }
    var status by remember { mutableStateOf<Status?>(null) }
    var face by remember { mutableStateOf("🔫") }
    var busy by remember { mutableStateOf(false) }
    LaunchedEffect(busy) {
        if (!busy) return@LaunchedEffect
        face = "😬"; delay(900)
        val dead = !Luck.win(5.0 / 6)
        if (dead) { face = "💥"; Casino.lose(bet); status = lostLine("bang. you lost.") }
        else { face = "😮‍💨"; status = won(Casino.win(bet, 1.18, "Russian roulette")) }
        busy = false
    }
    CasinoFrame("russian roulette", onBack, "one bullet, six chambers. survive and get ×1.18.", status, bet, { bet = it }, busy, controls = {
        GameButton("Pull the trigger") { if (!busy) { if (Casino.take(bet, "Russian roulette")) { status = null; busy = true } else status = lostLine("not enough coins.") } }
    }) { Big(face, 160) }
}

// MARK: - Mines

@Composable
fun MinesGame(onBack: () -> Unit) {
    val size = 25
    var bet by remember { mutableIntStateOf(100) }
    var stake by remember { mutableIntStateOf(0) }
    var mineCount by remember { mutableIntStateOf(3) }
    var mines by remember { mutableStateOf(setOf<Int>()) }
    val revealed = remember { mutableStateListOf<Int>() }
    var playing by remember { mutableStateOf(false) }
    var boom by remember { mutableStateOf<Int?>(null) }
    var status by remember { mutableStateOf<Status?>(null) }
    fun mult(picks: Int): Double { var m = 1.0; for (i in 0 until picks) m *= (size - i).toDouble() / (size - mineCount - i); return m * 0.97 }
    fun start() {
        if (!Casino.take(bet, "Mines")) { status = lostLine("not enough coins."); return }
        stake = bet; revealed.clear(); boom = null; status = null; playing = true
        mines = (0 until size).shuffled(java.util.Random(Casino.chance().toBits())).take(mineCount).toSet()
    }
    fun pick(i: Int) {
        if (!playing || i in revealed) return
        if (i in mines) {
            val left = size - revealed.size
            val pSafe = (left - mineCount).toDouble() / left
            val hidden = (0 until size).filter { it !in revealed && it !in mines && it != i }
            // house luck: sometimes the mine was somewhere else
            if (hidden.isNotEmpty() && Luck.rescue(pSafe)) mines = mines - i + hidden[Casino.roll(hidden.size)]
        }
        if (i in mines) { boom = i; playing = false; Casino.lose(stake); status = lostLine("💥 boom. you lost.") }
        else {
            revealed.add(i)
            if (revealed.size == size - mineCount) { playing = false; status = won(Casino.win(stake, mult(revealed.size), "Mines")) }
        }
    }
    CasinoFrame("mines", onBack, "find döner, avoid the onions. cash out any time.", status, bet, { bet = it }, playing, controls = {
        PillRow("mines", listOf(1, 3, 5, 10, 24), mineCount, !playing) { mineCount = it }
        if (playing) {
            Text("next tile: ${fmtX(mult(revealed.size + 1))}", color = Palette.secondary)
            if (revealed.isNotEmpty()) GameButton("Cash out ${fmtCoins((stake * mult(revealed.size)).toInt())}", color = WinGreen) {
                playing = false; status = won(Casino.win(stake, mult(revealed.size), "Mines"))
            }
        } else GameButton("Start") { start() }
    }) {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            for (r in 0 until 5) Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                for (c in 0 until 5) {
                    val i = r * 5 + c
                    val show = i in revealed || (!playing && boom != null && i in mines)
                    Box(Modifier.size(78.dp).glass(14.dp).background(if (i == boom) LoseRed.copy(alpha = 0.4f) else Color.Transparent).plop { pick(i) },
                        contentAlignment = Alignment.Center) {
                        Text(if (!show) "" else if (i in mines) "🧅" else "🥙", fontSize = 34.sp)
                    }
                }
            }
        }
    }
}

// MARK: - Crash and Hot potato (the multiplier climbs until it blows up)

@Composable
private fun ClimbGame(onBack: () -> Unit, title: String, game: String, hint: String, edge: Double, icon: String, boomIcon: String, action: String) {
    var bet by remember { mutableIntStateOf(100) }
    var stake by remember { mutableIntStateOf(0) }
    var t by remember { mutableFloatStateOf(0f) }
    var crashAt by remember { mutableDoubleStateOf(1.0) }
    var playing by remember { mutableStateOf(false) }
    var busted by remember { mutableStateOf(false) }
    var status by remember { mutableStateOf<Status?>(null) }
    val m = floor(exp(0.12 * t) * 100) / 100
    FrameLoop(playing) {
        t += it
        if (exp(0.12 * t) >= crashAt) { playing = false; busted = true; Casino.lose(stake); status = lostLine("$boomIcon at ${fmtX(crashAt)}. you lost.") }
    }
    CasinoFrame(title, onBack, hint, status, bet, { bet = it }, playing, controls = {
        if (playing) GameButton("$action ${fmtCoins((stake * m).toInt())}", color = WinGreen) {
            playing = false; status = won(Casino.win(stake, m, game))
        } else GameButton("Start") {
            if (Casino.take(bet, game)) { stake = bet; t = 0f; crashAt = crashPoint(edge); busted = false; status = null; playing = true }
            else status = lostLine("not enough coins.")
        }
    }) {
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Big(if (busted) boomIcon else icon, 130)
            Text(fmtX(if (busted) crashAt else m), fontSize = 56.sp, fontWeight = FontWeight.Black,
                color = if (busted) LoseRed else if (playing) WinGreen else Palette.text)
        }
    }
}

@Composable
fun CrashGame(onBack: () -> Unit) =
    ClimbGame(onBack, "crash", "Crash", "the ♿ rocket climbs. cash out before it crashes.", 0.97, "🚀", "💥", "Cash out")

@Composable
fun HotPotatoGame(onBack: () -> Unit) =
    ClimbGame(onBack, "hot potato", "Hot potato", "hold the hot potato as long as you dare. pass it before it blows.", 0.96, "🥔", "🔥", "Pass it")

// MARK: - Onion tower

private enum class TowerMode(val label: String, val tiles: Int, val bad: Int) {
    EASY("easy", 3, 1), MEDIUM("medium", 2, 1), HARD("hard", 3, 2);
    val pSafe: Double get() = (tiles - bad).toDouble() / tiles
}

@Composable
fun OnionTowerGame(onBack: () -> Unit) {
    val floors = 8
    var bet by remember { mutableIntStateOf(100) }
    var stake by remember { mutableIntStateOf(0) }
    var mode by remember { mutableStateOf(TowerMode.EASY) }
    val picks = remember { mutableStateListOf<Int>() }
    var playing by remember { mutableStateOf(false) }
    var lostAt by remember { mutableStateOf<Pair<Int, Int>?>(null) }
    var status by remember { mutableStateOf<Status?>(null) }
    fun mult(n: Int) = 0.97 / mode.pSafe.pow(n)
    fun pick(tile: Int) {
        if (!playing) return
        var safe = Casino.chance() < mode.pSafe
        if (!safe && Luck.rescue(mode.pSafe)) safe = true
        if (safe) {
            picks.add(tile)
            if (picks.size == floors) { playing = false; status = won(Casino.win(stake, mult(floors), "Onion tower")) }
        } else { lostAt = picks.size to tile; playing = false; Casino.lose(stake); status = lostLine("🧅 an onion. you lost.") }
    }
    CasinoFrame("onion tower", onBack, "climb: pick a safe tile on each floor. onions end it.", status, bet, { bet = it }, playing, controls = {
        PillRow("mode", TowerMode.entries.toList(), mode, !playing, { it.label }) { mode = it }
        if (playing) {
            if (picks.isNotEmpty()) GameButton("Cash out ${fmtCoins((stake * mult(picks.size)).toInt())}", color = WinGreen) {
                playing = false; status = won(Casino.win(stake, mult(picks.size), "Onion tower"))
            }
        } else GameButton("Start") {
            if (Casino.take(bet, "Onion tower")) { stake = bet; picks.clear(); lostAt = null; status = null; playing = true } else status = lostLine("not enough coins.")
        }
    }) {
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            for (f in floors - 1 downTo 0) Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(fmtX(mult(f + 1)), color = Palette.secondary, fontSize = 13.sp, modifier = Modifier.width(70.dp))
                for (t in 0 until mode.tiles) {
                    val e = when {
                        picks.getOrNull(f) == t -> "🥙"
                        lostAt == (f to t) -> "🧅"
                        else -> ""
                    }
                    val active = playing && f == picks.size
                    Box(Modifier.size(width = 110.dp, height = 52.dp).glass(12.dp)
                        .background(if (active) Color(0x22FFD060) else Color.Transparent).plop { if (active) pick(t) },
                        contentAlignment = Alignment.Center) { Text(e, fontSize = 26.sp) }
                }
            }
        }
    }
}

// MARK: - Limbo

@Composable
fun LimboGame(onBack: () -> Unit) {
    var bet by remember { mutableIntStateOf(100) }
    var target by remember { mutableDoubleStateOf(2.0) }
    var result by remember { mutableStateOf<Double?>(null) }
    var status by remember { mutableStateOf<Status?>(null) }
    CasinoFrame("limbo", onBack, "pick a target. if the roll lands on it or higher, you win ×target.", status, bet, { bet = it }, controls = {
        PillRow("target", listOf(1.5, 2.0, 3.0, 5.0, 10.0, 100.0), target, name = { fmtX(it) }) { target = it }
        GameButton("Roll") {
            if (!Casino.take(bet, "Limbo")) { status = lostLine("not enough coins."); return@GameButton }
            val r = minOf(1_000_000.0, crashPoint(0.97))
            result = r
            status = if (r >= target) won(Casino.win(bet, target, "Limbo")) else { Casino.lose(bet); lostLine() }
        }
    }) {
        Text(result?.let { fmtX(it) } ?: "×?", fontSize = 80.sp, fontWeight = FontWeight.Black,
            color = result?.let { if (it >= target) WinGreen else LoseRed } ?: Palette.text)
    }
}

// MARK: - Dice

@Composable
fun DiceGame(onBack: () -> Unit) {
    var bet by remember { mutableIntStateOf(100) }
    var goal by remember { mutableFloatStateOf(50f) }
    var over by remember { mutableStateOf(true) }
    var result by remember { mutableStateOf<Double?>(null) }
    var status by remember { mutableStateOf<Status?>(null) }
    val pWin = (if (over) 100 - goal else goal) / 100.0
    val mult = 0.97 / pWin
    CasinoFrame("dice", onBack, "roll 0–100. win if it's over (or under) your number.", status, bet, { bet = it }, controls = {
        PillRow("", listOf(true, false), over, name = { if (it) "roll over" else "roll under" }) { over = it }
        Text("${goal.toInt()} · win ${(pWin * 100).toInt()} % · ${fmtX(mult)}", color = Palette.text)
        Slider(goal, { goal = it.coerceIn(5f, 95f) }, valueRange = 5f..95f, modifier = Modifier.width(380.dp),
            colors = SliderDefaults.colors(thumbColor = Palette.goldLight, activeTrackColor = Palette.gold))
        GameButton("Roll") {
            if (!Casino.take(bet, "Dice")) { status = lostLine("not enough coins."); return@GameButton }
            fun roll() = Math.round(Casino.chance() * 10000) / 100.0
            fun wins(r: Double) = if (over) r > goal else r < goal
            var r = roll()
            if (!wins(r) && Luck.retry(pWin)) r = roll()
            result = r
            status = if (wins(r)) won(Casino.win(bet, mult, "Dice")) else { Casino.lose(bet); lostLine() }
        }
    }) {
        Text(result?.let { String.format("%.2f", it) } ?: "🎲", fontSize = 90.sp, fontWeight = FontWeight.Black,
            color = result?.let { if ((over && it > goal) || (!over && it < goal)) WinGreen else LoseRed } ?: Palette.text)
    }
}

// MARK: - Shell game

@Composable
fun ShellGame(onBack: () -> Unit) {
    var bet by remember { mutableIntStateOf(100) }
    var stake by remember { mutableIntStateOf(0) }
    var phase by remember { mutableIntStateOf(0) }       // 0 idle, 1 shuffling, 2 pick, 3 shown
    var doner by remember { mutableIntStateOf(1) }
    var chosen by remember { mutableStateOf<Int?>(null) }
    var order by remember { mutableStateOf(listOf(0, 1, 2)) }
    var status by remember { mutableStateOf<Status?>(null) }
    LaunchedEffect(phase) {
        if (phase != 1) return@LaunchedEffect
        repeat(12) { order = order.shuffled(java.util.Random(Casino.chance().toBits())); delay(140) }
        phase = 2
    }
    fun pick(cup: Int) {
        if (phase != 2) return
        var d = Casino.roll(3)
        if (cup != d && Luck.rescue(1.0 / 3)) d = cup
        doner = d; chosen = cup; phase = 3
        status = if (cup == d) won(Casino.win(stake, 2.9, "Shell game")) else { Casino.lose(stake); lostLine("empty. you lost.") }
    }
    CasinoFrame("shell game", onBack, "follow the döner. pick the right cup for ×2.9.", status, bet, { bet = it }, phase == 1 || phase == 2, controls = {
        if (phase == 0 || phase == 3) GameButton("Play") {
            if (Casino.take(bet, "Shell game")) { stake = bet; chosen = null; status = null; phase = 1 } else status = lostLine("not enough coins.")
        } else StatusLine(if (phase == 1) "shuffling…" else "which cup?", Palette.secondary, 18)
    }) {
        Row(horizontalArrangement = Arrangement.spacedBy(30.dp)) {
            for (slot in 0 until 3) {
                val cup = order[slot]
                Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.plop { pick(cup) }) {
                    Text("🥤", fontSize = 90.sp)
                    Text(if (phase == 3 && cup == doner) "🥙" else if (phase == 3 && cup == chosen) "💨" else " ", fontSize = 40.sp)
                }
            }
        }
    }
}

// MARK: - Craps (pass line)

@Composable
fun CrapsGame(onBack: () -> Unit) {
    var bet by remember { mutableIntStateOf(100) }
    var stake by remember { mutableIntStateOf(0) }
    var point by remember { mutableStateOf<Int?>(null) }
    var dice by remember { mutableStateOf(3 to 4) }
    var playing by remember { mutableStateOf(false) }
    var status by remember { mutableStateOf<Status?>(null) }
    fun roll() = (Casino.roll(6) + 1) to (Casino.roll(6) + 1)
    fun losing(sum: Int) = if (point == null) sum in listOf(2, 3, 12) else sum == 7
    fun throwDice() {
        if (!playing) {
            if (!Casino.take(bet, "Craps")) { status = lostLine("not enough coins."); return }
            stake = bet; point = null; playing = true
        }
        var d = roll()
        if (losing(d.first + d.second) && Luck.retry(0.47)) d = roll()
        dice = d
        val s = d.first + d.second
        val p = point
        if (p == null) {
            when (s) {
                7, 11 -> { playing = false; status = won(Casino.win(stake, 2.0, "Craps")) }
                2, 3, 12 -> { playing = false; Casino.lose(stake); status = lostLine("craps! you lost.") }
                else -> { point = s; status = Status("point is $s. roll it again before a 7.") }
            }
        } else when (s) {
            p -> { playing = false; status = won(Casino.win(stake, 2.0, "Craps")) }
            7 -> { playing = false; Casino.lose(stake); status = lostLine("seven out. you lost.") }
            else -> status = Status("$s. point is still $p.")
        }
    }
    CasinoFrame("craps", onBack, "7 or 11 wins, 2, 3 or 12 loses. otherwise hit your point before a 7. pays ×2.", status, bet, { bet = it }, playing, controls = {
        GameButton(if (playing) "Roll again" else "Roll") { throwDice() }
    }) {
        val faces = listOf("⚀", "⚁", "⚂", "⚃", "⚄", "⚅")
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Text("${faces[dice.first - 1]} ${faces[dice.second - 1]}", fontSize = 130.sp, color = Color.White)
            point?.let { Text("point: $it", color = Palette.goldLight, fontSize = 22.sp) }
        }
    }
}

// MARK: - Döner derby

private val HORSES = listOf("Sauce Bolt", "Onion Express", "Spicy Lightning", "Garlic Gallop", "Ayran Dream", "Zoran's Pick")
private val HORSE_COLORS = listOf(Color.Red, Color(0xFFFF9500), Color.Yellow, Color.Green, Color.Cyan, Color(0xFFAF52DE))
private val HORSE_CHANCES = listOf(0.30, 0.22, 0.17, 0.13, 0.10, 0.08)

@Composable
fun DonerDerbyGame(onBack: () -> Unit) {
    var bet by remember { mutableIntStateOf(100) }
    var stake by remember { mutableIntStateOf(0) }
    var chosen by remember { mutableIntStateOf(0) }
    var winner by remember { mutableIntStateOf(-1) }
    var racing by remember { mutableStateOf(false) }
    val pos = remember { mutableStateListOf(0f, 0f, 0f, 0f, 0f, 0f) }
    var speeds by remember { mutableStateOf(List(6) { 0f }) }
    var status by remember { mutableStateOf<Status?>(null) }
    fun race(): Int { var u = Casino.chance(); for (i in 0 until 6) { u -= HORSE_CHANCES[i]; if (u < 0) return i }; return 5 }
    FrameLoop(racing) { dt ->
        for (i in 0 until 6) pos[i] = minOf(1f, pos[i] + dt * speeds[i] * (0.85f + Casino.chance().toFloat() * 0.3f))
        if (pos[winner] >= 1f) {
            racing = false
            status = if (winner == chosen) won(Casino.win(stake, 0.95 / HORSE_CHANCES[chosen], "Döner derby"))
            else { Casino.lose(stake); lostLine("${HORSES[winner]} won. you lost.") }
        }
    }
    CasinoFrame("döner derby", onBack, "bet on a wheelchair racer. long shots pay more.", status, bet, { bet = it }, racing, controls = {
        HORSES.forEachIndexed { i, name ->
            Pill("$name  ${fmtX(0.95 / HORSE_CHANCES[i])}", chosen == i, !racing) { chosen = i }
        }
        GameButton("Race!") {
            if (racing) return@GameButton
            if (!Casino.take(bet, "Döner derby")) { status = lostLine("not enough coins."); return@GameButton }
            stake = bet
            var w = race()
            if (w != chosen && Luck.retry(HORSE_CHANCES[chosen])) w = race()
            winner = w
            speeds = List(6) { if (it == w) 0.2f else 0.13f + Casino.chance().toFloat() * 0.05f }
            for (i in 0 until 6) pos[i] = 0f
            status = null; racing = true
        }
    }) {
        Canvas(Modifier.fillMaxWidth().fillMaxHeight(0.8f)) {
            val lane = size.height / 6
            drawLine(Color.White, Offset(size.width - 40, 0f), Offset(size.width - 40, size.height), 4f)
            for (i in 0 until 6) {
                drawLine(HORSE_COLORS[i].copy(alpha = 0.3f), Offset(0f, (i + 1) * lane), Offset(size.width, (i + 1) * lane), 2f)
                drawCircle(HORSE_COLORS[i], lane * 0.3f, Offset(30 + pos[i] * (size.width - 80), (i + 0.5f) * lane))
            }
        }
    }
}

// MARK: - Street crossing

private val STREET_LEVELS = listOf("easy" to 0.04, "medium" to 0.10, "hard" to 0.18, "insane" to 0.30)

@Composable
fun StreetCrossingGame(onBack: () -> Unit) {
    val lanes = 10
    var bet by remember { mutableIntStateOf(100) }
    var stake by remember { mutableIntStateOf(0) }
    var level by remember { mutableStateOf(STREET_LEVELS[1]) }
    var crossed by remember { mutableIntStateOf(0) }
    var playing by remember { mutableStateOf(false) }
    var hit by remember { mutableStateOf(false) }
    var status by remember { mutableStateOf<Status?>(null) }
    fun mult(n: Int) = 0.97 / (1 - level.second).pow(n)
    fun step() {
        if (!Luck.win(1 - level.second)) { hit = true; playing = false; Casino.lose(stake); status = lostLine("🚗 hit. you lost.") }
        else {
            crossed++
            if (crossed == lanes) { playing = false; status = won(Casino.win(stake, mult(lanes), "Street crossing")) }
        }
    }
    CasinoFrame("street crossing", onBack, "♿ crosses lane by lane. every lane pays more. cash out before a car gets you.", status, bet, { bet = it }, playing, controls = {
        PillRow("risk", STREET_LEVELS, level, !playing, { it.first }) { level = it }
        if (playing) {
            GameButton("Next lane → ${fmtX(mult(crossed + 1))}") { step() }
            if (crossed > 0) GameButton("Cash out ${fmtCoins((stake * mult(crossed)).toInt())}", color = WinGreen) {
                playing = false; status = won(Casino.win(stake, mult(crossed), "Street crossing"))
            }
        } else GameButton("Start") {
            if (Casino.take(bet, "Street crossing")) { stake = bet; crossed = 0; hit = false; status = null; playing = true } else status = lostLine("not enough coins.")
        }
    }) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(56.dp), contentAlignment = Alignment.Center) { if (crossed == 0 && !hit) Text("♿", fontSize = 34.sp) }
            for (l in 1..lanes) {
                Box(Modifier.weight(1f).height(320.dp).clip(RoundedCornerShape(6.dp)).background(Color(0xFF2C2C2E)), contentAlignment = Alignment.Center) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        Text(if (l == crossed && !hit) "♿" else if (l == crossed + 1 && hit) "💥" else "", fontSize = 30.sp)
                        Text(fmtX(mult(l)), color = Palette.secondary, fontSize = 11.sp)
                    }
                }
            }
        }
    }
}
