package com.rsmp3.player.games.skill

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.data.Stores
import com.rsmp3.player.data.dayKey
import com.rsmp3.player.economy.CoinCategory
import com.rsmp3.player.economy.Economy
import com.rsmp3.player.economy.secureRandom
import com.rsmp3.player.games.*
import com.rsmp3.player.library.Library
import com.rsmp3.player.library.Track
import com.rsmp3.player.playback.PlayerController
import com.rsmp3.player.ui.components.CoinAmount
import com.rsmp3.player.ui.components.glass
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.theme.Palette
import com.rsmp3.player.ui.theme.SerifItalic
import kotlinx.coroutines.delay
import kotlin.math.*

private fun rnd() = secureRandom.nextFloat()

@Composable
private fun Score(text: String) {
    Text(text, color = Palette.text, fontSize = 20.sp, fontWeight = FontWeight.Bold)
}

@Composable
private fun payOnOver(phase: Phase, pay: () -> Int): Int {
    var paid by remember { mutableIntStateOf(0) }
    LaunchedEffect(phase) { if (phase == Phase.OVER) paid = pay() }
    return paid
}

/** A square glass button with an emoji (ingredients, memory cards …). */
@Composable
private fun EmojiKey(e: String, size: androidx.compose.ui.unit.Dp = 72.dp, bg: Color = Palette.glass, onClick: () -> Unit) {
    Box(Modifier.size(size).clip(RoundedCornerShape(16.dp)).background(bg).plop(onClick), contentAlignment = Alignment.Center) {
        Text(e, fontSize = (size.value * 0.5f).sp)
    }
}

// MARK: - Döner rush

@Composable
fun DonerRushGame(onBack: () -> Unit) {
    val pantry = remember { listOf("🥩", "🥗", "🍅", "🧅", "🧀", "🌶️", "🥛") }
    val faces = remember { listOf("🧑", "👩", "👴", "👵", "🧔", "👮", "👷", "🧕", "👨‍🎤", "🧑‍🚀") }
    var phase by remember { mutableStateOf(Phase.READY) }
    var timeLeft by remember { mutableFloatStateOf(60f) }
    var order by remember { mutableStateOf(listOf<String>()) }
    var built by remember { mutableIntStateOf(0) }
    var customer by remember { mutableStateOf("🧑") }
    var zoran by remember { mutableStateOf(false) }
    var served by remember { mutableIntStateOf(0) }
    var points by remember { mutableIntStateOf(0) }
    var popup by remember { mutableStateOf<String?>(null) }
    val buzz = rememberBuzz()
    fun newOrder() {
        val n = 2 + min(served / 3, 3) + secureRandom.nextInt(2)
        order = listOf("🫓") + List(n) { pantry[secureRandom.nextInt(pantry.size)] }
        built = 0
        zoran = secureRandom.nextInt(10) == 0
        customer = if (zoran) "🧅" else faces[secureRandom.nextInt(faces.size)]
    }
    FrameLoop(phase == Phase.PLAYING) {
        timeLeft -= it
        if (timeLeft <= 0) { timeLeft = 0f; phase = Phase.OVER }
    }
    val paid = payOnOver(phase) { Best.submit("rush", served); SkillPay.pay("Döner rush", points, "$served served", wonAt = 10) }
    fun add(e: String) {
        if (phase != Phase.PLAYING) return
        if (order.getOrNull(built) == e) {
            built++
            if (built == order.size) {
                served++
                val p = (1 + order.size / 3) * if (zoran) 2 else 1
                points += p
                popup = if (zoran) "zoran paid double. suspicious." else "served! +$p"
                buzz()
                newOrder()
            }
        } else { popup = "wrong! start again."; built = 0; buzz() }
    }
    GameFrame("döner rush", onBack, hint = "build each order in the right order, from the pita up. 60 seconds.",
        trailing = { Score("⏱ ${timeLeft.toInt()} · $served served") }) {
        Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterVertically)) {
            when (phase) {
                Phase.READY -> GameButton("Open the shop") { phase = Phase.PLAYING; timeLeft = 60f; served = 0; points = 0; newOrder() }
                Phase.OVER -> RoundOver("$served döner served.", paid, "best: ${Best.get("rush")}") { phase = Phase.READY; popup = null }
                Phase.PLAYING -> {
                    Text(customer, fontSize = 64.sp)
                    Row(Modifier.glass(20.dp).padding(14.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        order.forEachIndexed { i, e -> Text(e, fontSize = 34.sp, modifier = Modifier.background(if (i < built) Color(0x5534C759) else Color.Transparent, RoundedCornerShape(8.dp)).padding(4.dp)) }
                    }
                    StatusLine(popup ?: " ")
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        (listOf("🫓") + pantry).forEach { e -> EmojiKey(e) { add(e) } }
                    }
                }
            }
        }
    }
}

// MARK: - Cover memory

@Composable
fun CoverMemoryGame(onBack: () -> Unit) {
    val faces = remember { listOf("🥙", "🧅", "🍅", "🥩", "🌶️", "🧀", "🥬", "♿") }
    var cards by remember { mutableStateOf((faces + faces).shuffled(secureRandom)) }
    val open = remember { mutableStateListOf<Int>() }
    val matched = remember { mutableStateListOf<Int>() }
    var moves by remember { mutableIntStateOf(0) }
    var phase by remember { mutableStateOf(Phase.PLAYING) }
    var paid by remember { mutableIntStateOf(0) }
    LaunchedEffect(open.toList()) {
        if (open.size == 2) {
            val (a, b) = open.toList()
            if (cards[a] == cards[b]) { matched.addAll(listOf(a, b)); open.clear() } else { delay(800); open.clear() }
            if (matched.size == cards.size) {
                phase = Phase.OVER
                val pts = max(1, 12 - max(0, moves - 8) / 2)
                Best.submit("memory", 100 - moves)
                paid = SkillPay.pay("Cover memory", pts, "$moves moves", wonAt = 8)
            }
        }
    }
    GameFrame("cover memory", onBack, hint = "find the pairs. fewer moves pay more.", trailing = { Score("$moves moves") }) {
        Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
            if (phase == Phase.OVER) RoundOver("done in $moves moves.", paid) {
                cards = (faces + faces).shuffled(secureRandom); open.clear(); matched.clear(); moves = 0; paid = 0; phase = Phase.PLAYING
            } else Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                for (r in 0 until 4) Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    for (c in 0 until 4) {
                        val i = r * 4 + c
                        val shown = i in open || i in matched
                        EmojiKey(if (shown) cards[i] else "❔", 90.dp, if (i in matched) Color(0x3334C759) else Palette.glass) {
                            if (!shown && open.size < 2) { open.add(i); if (open.size == 2) moves++ }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Döner 2048

private val TILE_EMOJI = listOf("", "🍅", "🥬", "🧅", "🌶️", "🧀", "🥩", "🫓", "🥙", "🌯", "🍱", "👑", "♿")

@Composable
fun Doner2048Game(onBack: () -> Unit) {
    var grid by remember { mutableStateOf(IntArray(16)) }       // level per cell, 0 = empty
    var score by remember { mutableIntStateOf(0) }
    var phase by remember { mutableStateOf(Phase.READY) }
    var paid by remember { mutableIntStateOf(0) }
    fun spawn(g: IntArray) {
        val empty = g.indices.filter { g[it] == 0 }
        if (empty.isNotEmpty()) g[empty[secureRandom.nextInt(empty.size)]] = if (secureRandom.nextInt(10) == 0) 2 else 1
    }
    fun start() { val g = IntArray(16); spawn(g); spawn(g); grid = g; score = 0; paid = 0; phase = Phase.PLAYING }
    fun canMove(g: IntArray): Boolean {
        for (r in 0 until 4) for (c in 0 until 4) {
            val v = g[r * 4 + c]
            if (v == 0) return true
            if (c < 3 && g[r * 4 + c + 1] == v) return true
            if (r < 3 && g[(r + 1) * 4 + c] == v) return true
        }
        return false
    }
    fun end() {
        phase = Phase.OVER
        Best.submit("2048", score)
        paid = SkillPay.pay("Döner 2048", score / 200, "$score points", wonAt = 20)
    }
    fun move(dx: Int, dy: Int) {
        if (phase != Phase.PLAYING) return
        val g = grid.copyOf()
        var gained = 0
        for (line in 0 until 4) {
            val idx = (0 until 4).map { k ->
                val p = if (dx == 1 || dy == 1) 3 - k else k
                if (dx != 0) line * 4 + p else p * 4 + line
            }
            val vals = idx.map { g[it] }.filter { it > 0 }.toMutableList()
            val out = mutableListOf<Int>()
            var i = 0
            while (i < vals.size) {
                if (i + 1 < vals.size && vals[i] == vals[i + 1]) { out.add(vals[i] + 1); gained += 1 shl (vals[i] + 1); i += 2 }
                else { out.add(vals[i]); i++ }
            }
            idx.forEachIndexed { k, cell -> g[cell] = out.getOrElse(k) { 0 } }
        }
        if (!g.contentEquals(grid)) { spawn(g); grid = g; score += gained }
        if (!canMove(g)) end()
    }
    val onMove by rememberUpdatedState { dx: Int, dy: Int -> move(dx, dy) }
    GameFrame("döner 2048", onBack, hint = "swipe or use the arrows. two of the same become the next ingredient.",
        trailing = { Score("$score") }) {
        Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(24.dp)) {
            Box(contentAlignment = Alignment.Center) {
                var drag by remember { mutableStateOf(Offset.Zero) }
                Column(Modifier.glass(20.dp).padding(10.dp).pointerInput(Unit) {
                    detectDragGestures(onDragStart = { drag = Offset.Zero }, onDragEnd = {
                        if (drag.getDistance() > 40f) {
                            if (abs(drag.x) > abs(drag.y)) onMove(if (drag.x > 0) 1 else -1, 0) else onMove(0, if (drag.y > 0) 1 else -1)
                        }
                    }) { ch, d -> ch.consume(); drag += d }
                }, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    for (r in 0 until 4) Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        for (c in 0 until 4) {
                            val v = grid[r * 4 + c]
                            Column(Modifier.size(92.dp).clip(RoundedCornerShape(14.dp)).background(if (v == 0) Color(0x14FFFFFF) else Color(0x33FFFFFF)),
                                horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
                                if (v > 0) {
                                    Text(TILE_EMOJI.getOrElse(v) { "♿" }, fontSize = 36.sp)
                                    Text("${1 shl v}", color = Palette.secondary, fontSize = 12.sp)
                                }
                            }
                        }
                    }
                }
                if (phase == Phase.READY) GameButton("Start") { start() }
                if (phase == Phase.OVER) RoundOver("$score points.", paid, "best: ${Best.get("2048")}") { start() }
            }
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(20.dp)) {
                DPad { dx, dy -> move(dx, dy) }
                if (phase == Phase.PLAYING) GameButton("Cash out") { end() }
            }
        }
    }
}

// MARK: - Lock picker (tilt on iOS; on the Quest you point around the lock)

private class LockModel : GameModel() {
    var phase by mutableStateOf(Phase.READY)
    var pins by mutableIntStateOf(0)
    var timeLeft by mutableFloatStateOf(60f)
    var angle = 0f
    var pressed = false
    var hold = 0f
    var sweet = 0f
    var near by mutableIntStateOf(0)        // 0 cold, 1 warm, 2 hot
    val won: Boolean get() = pins >= PINS
    val points: Int get() = pins * 2 + if (won) (timeLeft / 6).toInt() else 0

    fun reset() { phase = Phase.READY; pins = 0; timeLeft = 60f; hold = 0f; sweet = (rnd() * 2 * PI).toFloat(); redraw() }

    fun pointer(x: Float, y: Float, down: Boolean) {
        angle = atan2(y - 0.5f, x - 0.5f)
        pressed = down
        if (down && phase == Phase.READY) phase = Phase.PLAYING
    }

    private fun diff(): Float {
        var d = abs(angle - sweet) % (2 * PI.toFloat())
        if (d > PI) d = 2 * PI.toFloat() - d
        return d
    }

    fun step(dt: Float) {
        timeLeft -= dt
        val d = diff()
        near = when { d < 0.12f -> 2; d < 0.45f -> 1; else -> 0 }
        if (pressed && near == 2) hold += dt else hold = max(0f, hold - dt * 2)
        if (hold >= 0.7f) {
            pins++; hold = 0f; sweet = (rnd() * 2 * PI).toFloat()
            if (pins >= PINS) phase = Phase.OVER
        }
        if (timeLeft <= 0) { timeLeft = 0f; phase = Phase.OVER }
        redraw()
    }

    companion object { const val PINS = 5 }
}

@Composable
fun LockPickerGame(onBack: () -> Unit) {
    val m = remember { LockModel().apply { reset() } }
    val tm = rememberTextMeasurer()
    val buzz = rememberBuzz()
    FrameLoop(m.phase == Phase.PLAYING) { m.step(it) }
    LaunchedEffect(m.near, m.pins) { if (m.near == 2 && m.phase == Phase.PLAYING) buzz() }
    val paid = payOnOver(m.phase) { Best.submit("lock", m.pins); SkillPay.pay("Lock picker", m.points, "${m.pins} pins", wonAt = 10) }
    GameFrame("lock picker", onBack, hint = "point around the lock to turn the pick. when it glows green and buzzes, hold the trigger.",
        trailing = { Score("⏱ ${m.timeLeft.toInt()} · 📌 ${m.pins}/${LockModel.PINS}") }) {
        Playfield {
            Canvas(Modifier.fillMaxSize().pointerAll { type, x, y, p -> m.pointer(x, y, p && type != PointerEventType.Release) }) {
                m.frame
                val w = size.width; val h = size.height; val c = Offset(w / 2, h / 2)
                val glow = when (m.near) { 2 -> Color(0xFF34C759); 1 -> Color(0xFFFFCC00); else -> Color(0x55FFFFFF) }
                drawCircle(Color(0xFF3A3A3C), w * 0.3f, c)
                drawCircle(glow, w * 0.3f, c, style = Stroke(8f))
                drawCircle(Color(0xFF1C1C1E), w * 0.07f, c)
                drawLine(Color(0xFFD0D0D0), c, c + Offset(cos(m.angle), sin(m.angle)) * (w * 0.38f), 7f)
                drawArc(Color(0xFF34C759), -90f, 360f * (m.hold / 0.7f), false, Offset(w * 0.15f, h * 0.15f), Size(w * 0.7f, h * 0.7f), style = Stroke(6f))
                for (i in 0 until LockModel.PINS) drawCircle(if (i < m.pins) Color(0xFF34C759) else Color(0x44FFFFFF), w * 0.018f, Offset(w * (0.38f + i * 0.06f), h * 0.92f))
                if (m.phase == Phase.READY) label(tm, "hold the trigger to start", Offset(w / 2, h * 0.08f), h * 0.04f)
            }
            if (m.phase == Phase.OVER) Box(Modifier.align(Alignment.Center)) {
                RoundOver(if (m.won) "unlocked!!!" else "time's up.", paid, "${m.pins} pins") { m.reset() }
            }
        }
    }
}

// MARK: - Tilt maze (on the Quest the ball rolls towards where you point)

private class MazeModel : GameModel() {
    var phase by mutableStateOf(Phase.READY)
    var elapsed by mutableFloatStateOf(0f)
    val right = Array(N) { BooleanArray(N) }      // wall on the right of (x, y)
    val down = Array(N) { BooleanArray(N) }       // wall below (x, y)
    var x = 0.5f
    var y = 0.5f
    var vx = 0f
    var vy = 0f
    var tx = 0.5f
    var ty = 0.5f
    var won = false
    val points: Int get() = if (won) max(1, 10 - (elapsed / 10).toInt()) else 0

    fun reset() {
        for (a in right) a.fill(true)
        for (a in down) a.fill(true)
        val seen = Array(N) { BooleanArray(N) }
        val stack = ArrayDeque<Pair<Int, Int>>()
        stack.addLast(0 to 0); seen[0][0] = true
        while (stack.isNotEmpty()) {
            val (cx, cy) = stack.last()
            val opts = listOf(1 to 0, -1 to 0, 0 to 1, 0 to -1).map { (dx, dy) -> cx + dx to cy + dy }
                .filter { (nx, ny) -> nx in 0 until N && ny in 0 until N && !seen[nx][ny] }
            if (opts.isEmpty()) { stack.removeLast(); continue }
            val (nx, ny) = opts[secureRandom.nextInt(opts.size)]
            when {
                nx > cx -> right[cx][cy] = false
                nx < cx -> right[nx][ny] = false
                ny > cy -> down[cx][cy] = false
                else -> down[nx][ny] = false
            }
            seen[nx][ny] = true
            stack.addLast(nx to ny)
        }
        x = 0.5f; y = 0.5f; vx = 0f; vy = 0f; tx = x; ty = y; elapsed = 0f; won = false; phase = Phase.READY; redraw()
    }

    fun point(px: Float, py: Float) {
        tx = px * N; ty = py * N
        if (phase == Phase.READY) phase = Phase.PLAYING
    }

    private fun wallR(cx: Int, cy: Int) = cx < 0 || cx >= N - 1 || cy !in 0 until N || right[cx][cy]
    private fun wallD(cx: Int, cy: Int) = cy < 0 || cy >= N - 1 || cx !in 0 until N || down[cx][cy]

    fun step(dt: Float) {
        elapsed += dt
        val ax = ((tx - x) * 6f).coerceIn(-8f, 8f)
        val ay = ((ty - y) * 6f).coerceIn(-8f, 8f)
        vx = (vx + ax * dt) * 0.97f; vy = (vy + ay * dt) * 0.97f
        x += vx * dt
        var cx = floor(x).toInt(); var cy = floor(y).toInt()
        if (x + R > cx + 1 && wallR(cx, cy)) { x = cx + 1 - R; vx *= -0.3f }
        if (x - R < cx && wallR(cx - 1, cy)) { x = cx + R; vx *= -0.3f }
        y += vy * dt
        cx = floor(x).toInt(); cy = floor(y).toInt()
        if (y + R > cy + 1 && wallD(cx, cy)) { y = cy + 1 - R; vy *= -0.3f }
        if (y - R < cy && wallD(cx, cy - 1)) { y = cy + R; vy *= -0.3f }
        x = x.coerceIn(R, N - R); y = y.coerceIn(R, N - R)
        if (floor(x).toInt() == N - 1 && floor(y).toInt() == N - 1) { won = true; phase = Phase.OVER }
        if (elapsed > 120f) phase = Phase.OVER
        redraw()
    }

    companion object { const val N = 8; const val R = 0.28f }
}

@Composable
fun TiltMazeGame(onBack: () -> Unit) {
    val m = remember { MazeModel().apply { reset() } }
    val tm = rememberTextMeasurer()
    FrameLoop(m.phase == Phase.PLAYING) { m.step(it) }
    val paid = payOnOver(m.phase) { if (m.won) Best.submit("maze", 1000 - m.elapsed.toInt()); SkillPay.pay("Tilt maze", m.points, "${m.elapsed.toInt()} s", wonAt = 5) }
    GameFrame("tilt maze", onBack, hint = "point where the ♿ should roll (it was tilt on the phone). get to the döner.",
        trailing = { Score("⏱ ${m.elapsed.toInt()} s") }) {
        Playfield {
            Canvas(Modifier.fillMaxSize().pointerAll { _, x, y, _ -> m.point(x, y) }) {
                m.frame
                val c = size.width / MazeModel.N
                val col = Color(0xDDFFFFFF)
                drawRect(col, Offset.Zero, size, style = Stroke(6f))
                for (x in 0 until MazeModel.N) for (y in 0 until MazeModel.N) {
                    if (x < MazeModel.N - 1 && m.right[x][y]) drawLine(col, Offset((x + 1) * c, y * c), Offset((x + 1) * c, (y + 1) * c), 5f)
                    if (y < MazeModel.N - 1 && m.down[x][y]) drawLine(col, Offset(x * c, (y + 1) * c), Offset((x + 1) * c, (y + 1) * c), 5f)
                }
                emoji(tm, "🥙", Offset((MazeModel.N - 0.5f) * c, (MazeModel.N - 0.5f) * c), c * 0.7f)
                emoji(tm, "♿", Offset(m.x * c, m.y * c), c * 0.6f)
                if (m.phase == Phase.READY) label(tm, "point here to start", Offset(size.width / 2, size.height / 2), c * 0.4f)
            }
            if (m.phase == Phase.OVER) Box(Modifier.align(Alignment.Center)) {
                RoundOver(if (m.won) "made it in ${m.elapsed.toInt()} s." else "too slow.", paid) { m.reset() }
            }
        }
    }
}

// MARK: - Guess the song

@Composable
fun GuessSongGame(onBack: () -> Unit) {
    val playlists by Library.playlists.collectAsState()
    val all = remember(playlists) { playlists.flatMap { p -> p.tracks.map { p to it } } }
    var streak by remember { mutableIntStateOf(0) }
    var answer by remember { mutableStateOf<Track?>(null) }
    var options by remember { mutableStateOf(listOf<Track>()) }
    var phase by remember { mutableStateOf(Phase.READY) }
    var paid by remember { mutableIntStateOf(0) }
    var last by remember { mutableStateOf<String?>(null) }
    val buzz = rememberBuzz()
    fun round() {
        val (pl, t) = all[secureRandom.nextInt(all.size)]
        val others = all.map { it.second }.filter { it.title != t.title }.distinctBy { it.title }.shuffled(secureRandom).take(3)
        options = (others + t).shuffled(secureRandom)
        answer = t
        PlayerController.play(pl, pl.tracks.indexOf(t))
        PlayerController.seekTo(30_000)
    }
    DisposableEffect(Unit) { onDispose { if (answer != null) PlayerController.player?.pause() } }
    GameFrame("guess the song", onBack, hint = "a song from your library plays. which one is it?", trailing = { Score("🔥 $streak") }) {
        Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp, Alignment.CenterVertically)) {
            if (all.distinctBy { it.second.title }.size < 4) {
                StatusLine("you need at least 4 songs in your library.", Palette.secondary)
            } else when (phase) {
                Phase.READY -> GameButton("Play") { streak = 0; paid = 0; last = null; phase = Phase.PLAYING; round() }
                Phase.OVER -> {
                    StatusLine(last ?: "")
                    RoundOver("streak of $streak.", paid, "best: ${Best.get("guess")}") { phase = Phase.READY }
                }
                Phase.PLAYING -> {
                    Text("🎵", fontSize = 64.sp)
                    StatusLine(last ?: " ")
                    options.forEach { t ->
                        GameButton(t.title, Modifier.widthIn(min = 360.dp)) {
                            if (t.title == answer?.title) { streak++; last = "yes!!!"; buzz(); round() }
                            else {
                                last = "nope. it was ${answer?.title}."
                                phase = Phase.OVER
                                PlayerController.player?.pause()
                                Best.submit("guess", streak)
                                paid = SkillPay.pay("Guess the song", streak, "streak $streak", wonAt = 5)
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Daily fortune cookie 🥠 (a daily bonus, not a skill game)

private val FORTUNES = listOf(
    "Big things are coming your way. Probably a döner.",
    "Trust the shuffle today. It knows.",
    "The next song that plays is a sign. Listen closely.",
    "Someone thinks about you more than you think.",
    "Today you are the main character. Act like it.",
    "Say yes to the extra sauce. Say yes to life.",
    "A small risk today brings a big smile tomorrow.",
    "Don't text them. Put your headphones on instead.",
    "Your vibe attracts your tribe. Turn it up.",
    "Good news travels fast. Wait for it.",
    "Skip less, live more.",
)

@Composable
fun FortuneCookieGame(onBack: () -> Unit) {
    val today = dayKey()
    val rng = remember(today) { SeededRandom("fortune.$today") }
    val text = remember(today) { FORTUNES[rng.nextInt(FORTUNES.size)] }
    val number = remember(today) { rng.nextInt(1, 100) }
    var opened by remember { mutableStateOf(Stores.prefs.getString("fortune.day", null) == today) }
    GameFrame("daily fortune", onBack) {
        Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(18.dp, Alignment.CenterVertically)) {
            if (!opened) {
                Text("🥠", fontSize = 140.sp, modifier = Modifier.plop {
                    opened = true
                    Stores.prefs.edit().putString("fortune.day", today).apply()
                    Economy.earn(25 + number, CoinCategory.BONUS, "Fortune cookie")
                    Economy.addXP(10, "Daily")
                })
                Text("click the cookie", color = Palette.secondary)
            } else {
                Column(Modifier.background(Color(0xFFFAF5E6), RoundedCornerShape(10.dp)).padding(28.dp).widthIn(max = 520.dp),
                    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text(text, style = SerifItalic.copy(fontSize = 24.sp), color = Color.Black, textAlign = TextAlign.Center)
                    Text("lucky number: $number", color = Color.Black.copy(alpha = 0.6f))
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("today's bonus: ", color = Palette.secondary)
                    CoinAmount(25 + number)
                }
                Text("next fortune tomorrow.", color = Palette.secondary)
            }
        }
    }
}
