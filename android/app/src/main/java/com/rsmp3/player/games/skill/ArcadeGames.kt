package com.rsmp3.player.games.skill

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.economy.secureRandom
import com.rsmp3.player.games.*
import com.rsmp3.player.ui.theme.Palette
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

private fun rnd() = secureRandom.nextFloat()

@Composable
private fun Score(text: String) {
    Text(text, color = Palette.text, fontSize = 20.sp, fontWeight = FontWeight.Bold)
}

/** Pays once when a round ends; returns the coins of the last round. */
@Composable
private fun payOnOver(phase: Phase, pay: () -> Int): Int {
    var paid by remember { mutableIntStateOf(0) }
    LaunchedEffect(phase) { if (phase == Phase.OVER) paid = pay() }
    return paid
}

// MARK: - Flappy ♿

private class FlappyModel : GameModel() {
    var phase by mutableStateOf(Phase.READY)
    var score by mutableIntStateOf(0)
    var y = 0.5f
    var vy = 0f
    val pipes = mutableListOf<FloatArray>()      // x, gap centre, passed

    fun reset() { phase = Phase.READY; score = 0; y = 0.5f; vy = 0f; pipes.clear(); redraw() }

    fun flap() {
        if (phase == Phase.OVER) return
        phase = Phase.PLAYING
        vy = -0.72f
    }

    fun step(dt: Float) {
        vy += 2.1f * dt
        y += vy * dt
        val speed = 0.3f + min(score, 40) * 0.004f
        pipes.forEach { it[0] -= speed * dt }
        pipes.removeAll { it[0] < -0.2f }
        if (pipes.isEmpty() || pipes.last()[0] < 0.55f) pipes.add(floatArrayOf(1.1f, 0.25f + rnd() * 0.5f, 0f))
        for (p in pipes) {
            if (p[2] == 0f && p[0] + W / 2 < X - R) { p[2] = 1f; score++ }
            if (abs(p[0] - X) < W / 2 + R * 0.8f && abs(y - p[1]) > GAP / 2 - R * 0.8f) phase = Phase.OVER
        }
        if (y < R) { y = R; vy = 0f }
        if (y > 1f - R) phase = Phase.OVER
        redraw()
    }

    companion object { const val X = 0.25f; const val R = 0.04f; const val W = 0.13f; const val GAP = 0.3f }
}

@Composable
fun FlappyGame(onBack: () -> Unit) {
    val m = remember { FlappyModel() }
    val tm = rememberTextMeasurer()
    val buzz = rememberBuzz()
    FrameLoop(m.phase == Phase.PLAYING) { m.step(it) }
    val paid = payOnOver(m.phase) { buzz(); Best.submit("flappy", m.score); SkillPay.pay("Flappy", m.score, "${m.score} pipes", wonAt = 10) }
    GameFrame("flappy", onBack, hint = "click or pinch to flap. don't touch the döner spits.", trailing = { Score("${m.score}") }) {
        Playfield {
            Canvas(Modifier.fillMaxSize().pointerInput(Unit) { detectTapGestures(onPress = { m.flap() }) }) {
                m.frame
                val w = size.width; val h = size.height
                for (p in m.pipes) {
                    val left = (p[0] - FlappyModel.W / 2) * w
                    val top = (p[1] - FlappyModel.GAP / 2) * h
                    val bottom = (p[1] + FlappyModel.GAP / 2) * h
                    drawRoundRect(Color(0xFF8B5A2B), Offset(left, -20f), Size(FlappyModel.W * w, top + 20f), CornerRadius(12f))
                    drawRoundRect(Color(0xFF8B5A2B), Offset(left, bottom), Size(FlappyModel.W * w, h - bottom + 20f), CornerRadius(12f))
                    var sy = 8f
                    while (sy < h) {
                        if (sy < top || sy > bottom) drawLine(Color(0xFFC08040), Offset(left + 6, sy), Offset(left + FlappyModel.W * w - 6, sy + 10), 4f)
                        sy += 24f
                    }
                }
                emoji(tm, "♿", Offset(FlappyModel.X * w, m.y * h), FlappyModel.R * 2.6f * h)
                if (m.phase == Phase.READY) label(tm, "click to start", Offset(w / 2, h * 0.75f), h * 0.05f)
            }
            if (m.phase == Phase.OVER) Box(Modifier.align(Alignment.Center)) {
                RoundOver("${m.score} pipes.", paid, "best: ${Best.get("flappy")}") { m.reset() }
            }
        }
    }
}

// MARK: - Snake: ♿ eats 🥙 (wraps through walls)

private class SnakeModel : GameModel() {
    var phase by mutableStateOf(Phase.READY)
    var score by mutableIntStateOf(0)
    val body = ArrayDeque<Pair<Int, Int>>()
    var dir = 1 to 0
    var next = 1 to 0
    var food = 5 to 5
    private var acc = 0f

    init { reset() }

    fun reset() {
        body.clear(); body.addAll(listOf(6 to 9, 5 to 9, 4 to 9))
        dir = 1 to 0; next = dir; score = 0; acc = 0f; placeFood(); phase = Phase.READY; redraw()
    }

    private fun placeFood() {
        do { food = secureRandom.nextInt(N) to secureRandom.nextInt(N) } while (food in body)
    }

    fun turn(dx: Int, dy: Int) {
        if (phase == Phase.OVER) return
        if (dx == -dir.first && dy == -dir.second) return
        next = dx to dy
        if (phase == Phase.READY) phase = Phase.PLAYING
    }

    fun step(dt: Float) {
        acc += dt
        val every = max(0.07f, 0.15f - score * 0.002f)
        while (acc >= every) {
            acc -= every
            dir = next
            val h = body.first()
            val n = Math.floorMod(h.first + dir.first, N) to Math.floorMod(h.second + dir.second, N)
            if (n in body.toList().dropLast(1)) { phase = Phase.OVER; break }
            body.addFirst(n)
            if (n == food) { score++; placeFood() } else body.removeLast()
        }
        redraw()
    }

    companion object { const val N = 18 }
}

@Composable
fun SnakeGame(onBack: () -> Unit) {
    val m = remember { SnakeModel() }
    val tm = rememberTextMeasurer()
    FrameLoop(m.phase == Phase.PLAYING) { m.step(it) }
    val paid = payOnOver(m.phase) { Best.submit("snake", m.score); SkillPay.pay("Snake", m.score, "${m.score} eaten", wonAt = 15) }
    GameFrame("snake", onBack, hint = "swipe or use the arrows. you go through walls.", trailing = { Score("🥙 ${m.score}") }) {
        Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(24.dp)) {
            Column(Modifier.weight(1f).fillMaxHeight()) {
                Playfield {
                    var drag by remember { mutableStateOf(Offset.Zero) }
                    Canvas(Modifier.fillMaxSize().pointerInput(Unit) {
                        detectDragGestures(onDragStart = { drag = Offset.Zero }) { ch, d ->
                            ch.consume()
                            drag += d
                            if (drag.getDistance() > 40f) {
                                if (abs(drag.x) > abs(drag.y)) m.turn(if (drag.x > 0) 1 else -1, 0)
                                else m.turn(0, if (drag.y > 0) 1 else -1)
                                drag = Offset.Zero
                            }
                        }
                    }) {
                        m.frame
                        val c = size.width / SnakeModel.N
                        m.body.forEachIndexed { i, (x, y) ->
                            if (i == 0) emoji(tm, "♿", Offset((x + 0.5f) * c, (y + 0.5f) * c), c * 1.1f)
                            else drawRoundRect(Color(0xFF2A6BDB), Offset(x * c + 1, y * c + 1), Size(c - 2, c - 2), CornerRadius(c / 4))
                        }
                        emoji(tm, "🥙", Offset((m.food.first + 0.5f) * c, (m.food.second + 0.5f) * c), c)
                    }
                    if (m.phase == Phase.OVER) Box(Modifier.align(Alignment.Center)) {
                        RoundOver("${m.score} eaten.", paid, "best: ${Best.get("snake")}") { m.reset() }
                    }
                }
            }
            DPad { dx, dy -> m.turn(dx, dy) }
        }
    }
}

/** Four arrow pads in a cross. */
@Composable
fun DPad(size: androidx.compose.ui.unit.Dp = 64.dp, onDir: (Int, Int) -> Unit) {
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        TapPad("▲", size = size) { onDir(0, -1) }
        Row(horizontalArrangement = Arrangement.spacedBy(size * 0.6f)) {
            TapPad("◀", size = size) { onDir(-1, 0) }
            TapPad("▶", size = size) { onDir(1, 0) }
        }
        TapPad("▼", size = size) { onDir(0, 1) }
    }
}

// MARK: - Endless roller

private class RollerModel : GameModel() {
    var phase by mutableStateOf(Phase.READY)
    var collected by mutableIntStateOf(0)
    var distance by mutableFloatStateOf(0f)
    var y = GROUND
    var vy = 0f
    var jumps = 0
    val things = mutableListOf<FloatArray>()     // x, y, kind (0 onion, 1 döner)
    private var spawn = 1f

    val points: Int get() = collected + (distance / 50).toInt()

    fun reset() { phase = Phase.READY; collected = 0; distance = 0f; y = GROUND; vy = 0f; jumps = 0; things.clear(); spawn = 1f; redraw() }

    fun jump() {
        if (phase == Phase.OVER) return
        phase = Phase.PLAYING
        if (jumps < 2) { vy = -1.25f; jumps++ }
    }

    fun step(dt: Float) {
        val speed = 0.45f + distance / 2500f
        distance += speed * dt * 20
        vy += 3.6f * dt
        y += vy * dt
        if (y >= GROUND) { y = GROUND; vy = 0f; jumps = 0 }
        things.forEach { it[0] -= speed * dt }
        things.removeAll { it[0] < -0.1f || it[2] < 0 }
        spawn -= dt
        if (spawn <= 0) {
            if (rnd() < 0.65f) things.add(floatArrayOf(1.1f, GROUND, 0f))
            else things.add(floatArrayOf(1.1f, GROUND - 0.15f - rnd() * 0.25f, 1f))
            spawn = 0.6f + rnd() * 0.9f - min(0.3f, distance / 5000f)
        }
        for (t in things) {
            if (abs(t[0] - X) < 0.06f && abs(t[1] - y) < 0.07f) {
                if (t[2] == 1f) { collected++; t[2] = -1f } else if (t[2] == 0f) phase = Phase.OVER
            }
        }
        redraw()
    }

    companion object { const val GROUND = 0.8f; const val X = 0.2f }
}

@Composable
fun EndlessRollerGame(onBack: () -> Unit) {
    val m = remember { RollerModel() }
    val tm = rememberTextMeasurer()
    FrameLoop(m.phase == Phase.PLAYING) { m.step(it) }
    val paid = payOnOver(m.phase) { Best.submit("roller", m.distance.toInt()); SkillPay.pay("Endless roller", m.points, "${m.distance.toInt()} m", wonAt = 5) }
    GameFrame("endless roller", onBack, hint = "click to jump (twice for a double jump). jump the onions, grab the döner.",
        trailing = { Score("${m.distance.toInt()} m · 🥙 ${m.collected}") }) {
        Playfield(aspect = 1.6f) {
            Canvas(Modifier.fillMaxSize().pointerInput(Unit) { detectTapGestures(onPress = { m.jump() }) }) {
                m.frame
                val w = size.width; val h = size.height
                drawLine(Palette.glassBorder, Offset(0f, (RollerModel.GROUND + 0.05f) * h), Offset(w, (RollerModel.GROUND + 0.05f) * h), 4f)
                for (t in m.things) if (t[2] >= 0) emoji(tm, if (t[2] == 0f) "🧅" else "🥙", Offset(t[0] * w, t[1] * h), h * 0.09f)
                emoji(tm, "♿", Offset(RollerModel.X * w, m.y * h - h * 0.02f), h * 0.13f)
                if (m.phase == Phase.READY) label(tm, "click to roll", Offset(w / 2, h * 0.4f), h * 0.06f)
            }
            if (m.phase == Phase.OVER) Box(Modifier.align(Alignment.Center)) {
                RoundOver("${m.distance.toInt()} m rolled.", paid, "🥙 ${m.collected} · best ${Best.get("roller")} m") { m.reset() }
            }
        }
    }
}

// MARK: - Döner catch

private class CatchModel : GameModel() {
    var phase by mutableStateOf(Phase.READY)
    var caught by mutableIntStateOf(0)
    var misses by mutableIntStateOf(0)
    var x = 0.5f
    val drops = mutableListOf<Pair<FloatArray, String>>()   // x, y, speed
    private var spawn = 0f

    fun reset() { phase = Phase.READY; caught = 0; misses = 0; drops.clear(); spawn = 0f; redraw() }

    fun move(nx: Float) {
        x = nx.coerceIn(0.08f, 0.92f)
        if (phase == Phase.READY) phase = Phase.PLAYING
    }

    fun step(dt: Float) {
        spawn -= dt
        if (spawn <= 0) {
            drops.add(floatArrayOf(0.08f + rnd() * 0.84f, -0.05f, 0.25f + rnd() * 0.15f + caught * 0.006f) to FOODS[secureRandom.nextInt(FOODS.size)])
            spawn = max(0.35f, 1.0f - caught * 0.015f)
        }
        val it = drops.iterator()
        while (it.hasNext()) {
            val (d, _) = it.next()
            d[1] += d[2] * dt
            if (d[1] > 0.86f && d[1] < 0.95f && abs(d[0] - x) < 0.11f) { caught++; it.remove() }
            else if (d[1] > 1.05f) { misses++; it.remove() }
        }
        if (misses >= 3) phase = Phase.OVER
        redraw()
    }

    companion object { val FOODS = listOf("🍅", "🥩", "🥬", "🧅", "🌶️", "🧀") }
}

@Composable
fun DonerCatchGame(onBack: () -> Unit) {
    val m = remember { CatchModel() }
    val tm = rememberTextMeasurer()
    FrameLoop(m.phase == Phase.PLAYING) { m.step(it) }
    val paid = payOnOver(m.phase) { Best.submit("catch", m.caught); SkillPay.pay("Döner catch", m.caught, "${m.caught} caught", wonAt = 20) }
    GameFrame("döner catch", onBack, hint = "point at the screen to move the pita. 3 misses and it's over.",
        trailing = { Score("${m.caught} · ${"❌".repeat(m.misses)}") }) {
        Playfield {
            Canvas(Modifier.fillMaxSize().pointerAll { _, x, _, _ -> m.move(x) }) {
                m.frame
                val w = size.width; val h = size.height
                for ((d, e) in m.drops) emoji(tm, e, Offset(d[0] * w, d[1] * h), h * 0.08f)
                emoji(tm, "🫓", Offset(m.x * w, 0.92f * h), h * 0.13f)
                if (m.phase == Phase.READY) label(tm, "point here to start", Offset(w / 2, h / 2), h * 0.05f)
            }
            if (m.phase == Phase.OVER) Box(Modifier.align(Alignment.Center)) {
                RoundOver("${m.caught} caught.", paid, "best: ${Best.get("catch")}") { m.reset() }
            }
        }
    }
}

// MARK: - Onion invaders

private class InvadersModel : GameModel() {
    var phase by mutableStateOf(Phase.READY)
    var killed by mutableIntStateOf(0)
    var lives by mutableIntStateOf(3)
    var wave = 1
    var x = 0.5f
    val onions = mutableListOf<FloatArray>()     // x, y
    val shots = mutableListOf<FloatArray>()
    val tears = mutableListOf<FloatArray>()
    private var dirX = 1f
    private var fire = 0f

    init { reset() }

    fun reset() { phase = Phase.READY; killed = 0; lives = 3; wave = 1; shots.clear(); tears.clear(); spawnWave(); redraw() }

    private fun spawnWave() {
        onions.clear()
        for (r in 0 until 4) for (c in 0 until 7) onions.add(floatArrayOf(0.15f + c * 0.11f, 0.1f + r * 0.08f))
        dirX = 1f
    }

    fun move(nx: Float) {
        x = nx.coerceIn(0.05f, 0.95f)
        if (phase == Phase.READY) phase = Phase.PLAYING
    }

    fun step(dt: Float) {
        val speed = 0.06f + wave * 0.025f + (28 - onions.size) * 0.004f
        onions.forEach { it[0] += dirX * speed * dt }
        if (onions.any { it[0] > 0.95f || it[0] < 0.05f }) { dirX = -dirX; onions.forEach { it[1] += 0.04f } }
        fire -= dt
        if (fire <= 0) { shots.add(floatArrayOf(x, 0.86f)); fire = 0.32f }
        shots.forEach { it[1] -= 1.1f * dt }
        tears.forEach { it[1] += 0.45f * dt }
        if (onions.isNotEmpty() && rnd() < dt * (0.6f + wave * 0.3f)) {
            val o = onions[secureRandom.nextInt(onions.size)]; tears.add(floatArrayOf(o[0], o[1]))
        }
        val si = shots.iterator()
        while (si.hasNext()) {
            val s = si.next()
            val hit = onions.firstOrNull { abs(it[0] - s[0]) < 0.045f && abs(it[1] - s[1]) < 0.04f }
            if (hit != null) { onions.remove(hit); killed++; si.remove() } else if (s[1] < 0) si.remove()
        }
        val ti = tears.iterator()
        while (ti.hasNext()) {
            val t = ti.next()
            if (t[1] > 0.88f && t[1] < 0.96f && abs(t[0] - x) < 0.05f) { lives--; ti.remove() } else if (t[1] > 1) ti.remove()
        }
        if (onions.isEmpty()) { wave++; spawnWave() }
        if (lives <= 0 || onions.any { it[1] > 0.84f }) phase = Phase.OVER
        redraw()
    }
}

@Composable
fun OnionInvadersGame(onBack: () -> Unit) {
    val m = remember { InvadersModel() }
    val tm = rememberTextMeasurer()
    FrameLoop(m.phase == Phase.PLAYING) { m.step(it) }
    val paid = payOnOver(m.phase) { Best.submit("invaders", m.killed); SkillPay.pay("Onion invaders", m.killed, "${m.killed} onions", wonAt = 28) }
    GameFrame("onion invaders", onBack, hint = "point to move the sauce bottle. it shoots by itself. dodge the onion tears.",
        trailing = { Score("🧅 ${m.killed} · ${"❤️".repeat(max(0, m.lives))}") }) {
        Playfield {
            Canvas(Modifier.fillMaxSize().pointerAll { _, x, _, _ -> m.move(x) }) {
                m.frame
                val w = size.width; val h = size.height
                for (o in m.onions) emoji(tm, "🧅", Offset(o[0] * w, o[1] * h), h * 0.065f)
                for (s in m.shots) drawCircle(Color.White, h * 0.008f, Offset(s[0] * w, s[1] * h))
                for (t in m.tears) drawCircle(Color(0xFF64B5F6), h * 0.01f, Offset(t[0] * w, t[1] * h))
                emoji(tm, "🧴", Offset(m.x * w, 0.92f * h), h * 0.08f)
                if (m.phase == Phase.READY) label(tm, "point here to start", Offset(w / 2, h * 0.6f), h * 0.05f)
            }
            if (m.phase == Phase.OVER) Box(Modifier.align(Alignment.Center)) {
                RoundOver("${m.killed} onions peeled.", paid, "wave ${m.wave} · best ${Best.get("invaders")}") { m.reset() }
            }
        }
    }
}

// MARK: - Döner jumper (was tilt on iOS; on the Quest the döner follows where you point)

private class JumperModel : GameModel() {
    var phase by mutableStateOf(Phase.READY)
    var height by mutableFloatStateOf(0f)
    var coinsGot by mutableIntStateOf(0)
    var x = 0.5f
    var y = 0.7f              // world y, up is smaller
    var vy = 0f
    var camera = 0f            // world y at the top of the screen
    var target = 0.5f
    val plats = mutableListOf<FloatArray>()     // x, y, has döner (1/0), moving speed
    private var startY = 0.7f

    val points: Int get() = (height * 2).toInt() + coinsGot

    init { reset() }

    fun reset() {
        phase = Phase.READY; height = 0f; coinsGot = 0; x = 0.5f; y = 0.7f; vy = 0f; camera = 0f; startY = y; plats.clear()
        plats.add(floatArrayOf(0.5f, 0.8f, 0f, 0f))
        var py = 0.8f
        while (py > -1f) { py -= 0.13f + rnd() * 0.06f; plats.add(newPlat(py)) }
        redraw()
    }

    private fun newPlat(py: Float) = floatArrayOf(0.1f + rnd() * 0.8f, py, if (rnd() < 0.18f) 1f else 0f,
        if (rnd() < min(0.4f, height / 40f)) (if (rnd() < 0.5f) 0.2f else -0.2f) else 0f)

    fun point(nx: Float) {
        target = nx.coerceIn(0f, 1f)
        if (phase == Phase.READY) { phase = Phase.PLAYING; vy = -1.15f }
    }

    fun step(dt: Float) {
        x += (target - x) * min(1f, dt * 7f)
        vy += 2.2f * dt
        val oldY = y
        y += vy * dt
        if (vy > 0) for (p in plats) {
            if (oldY <= p[1] - 0.02f && y >= p[1] - 0.02f && abs(x - p[0]) < 0.11f) {
                vy = -1.15f; y = p[1] - 0.02f
                if (p[2] == 1f) { coinsGot++; p[2] = 0f }
            }
        }
        for (p in plats) if (p[3] != 0f) { p[0] += p[3] * dt; if (p[0] < 0.1f || p[0] > 0.9f) p[3] = -p[3] }
        if (y - camera < 0.4f) camera = y - 0.4f
        height = max(height, (startY - y) * 10)
        plats.removeAll { it[1] - camera > 1.1f }
        var top = plats.minOf { it[1] }
        while (top > camera - 0.5f) { top -= 0.13f + rnd() * (0.06f + min(0.08f, height / 600f)); plats.add(newPlat(top)) }
        if (y - camera > 1.05f) phase = Phase.OVER
        redraw()
    }
}

@Composable
fun DonerJumperGame(onBack: () -> Unit) {
    val m = remember { JumperModel() }
    val tm = rememberTextMeasurer()
    FrameLoop(m.phase == Phase.PLAYING) { m.step(it) }
    val paid = payOnOver(m.phase) { Best.submit("jumper", m.height.toInt()); SkillPay.pay("Döner jumper", m.points, "${m.height.toInt()} m", wonAt = 20) }
    GameFrame("döner jumper", onBack, hint = "the döner jumps by itself and follows where you point (it was tilt on the phone).",
        trailing = { Score("${m.height.toInt()} m · 🥙 ${m.coinsGot}") }) {
        Playfield(aspect = 0.8f) {
            Canvas(Modifier.fillMaxSize().pointerAll { _, x, _, _ -> m.point(x) }) {
                m.frame
                val w = size.width; val h = size.height
                for (p in m.plats) {
                    val sy = (p[1] - m.camera) * h
                    drawRoundRect(if (p[3] != 0f) Color(0xFF8D5A33) else Color(0xFF5BC752), Offset((p[0] - 0.1f) * w, sy), Size(0.2f * w, h * 0.018f), CornerRadius(8f))
                    if (p[2] == 1f) emoji(tm, "🥙", Offset(p[0] * w, sy - h * 0.035f), h * 0.05f)
                }
                emoji(tm, "♿", Offset(m.x * w, (m.y - m.camera) * h - h * 0.03f), h * 0.07f)
                if (m.phase == Phase.READY) label(tm, "point here to start", Offset(w / 2, h * 0.4f), h * 0.04f)
            }
            if (m.phase == Phase.OVER) Box(Modifier.align(Alignment.Center)) {
                RoundOver("${m.height.toInt()} m high.", paid, "🥙 ${m.coinsGot} · best ${Best.get("jumper")} m") { m.reset() }
            }
        }
    }
}
