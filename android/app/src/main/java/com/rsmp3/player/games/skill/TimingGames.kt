package com.rsmp3.player.games.skill

import androidx.compose.foundation.Canvas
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
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.economy.secureRandom
import com.rsmp3.player.games.*
import com.rsmp3.player.ui.components.CoinAmount
import com.rsmp3.player.ui.theme.Palette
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

// MARK: - Döner stack

private class StackModel : GameModel() {
    var phase by mutableStateOf(Phase.READY)
    var score by mutableIntStateOf(0)
    val layers = mutableListOf<FloatArray>()     // left, width
    var left = 0f
    var width = 0.5f
    var dir = 1f
    var perfect by mutableStateOf(false)

    init { reset() }

    fun reset() { phase = Phase.READY; score = 0; layers.clear(); layers.add(floatArrayOf(0.25f, 0.5f)); width = 0.5f; left = 0f; dir = 1f; redraw() }

    fun drop() {
        when (phase) {
            Phase.OVER -> return
            Phase.READY -> { phase = Phase.PLAYING; return }
            Phase.PLAYING -> {}
        }
        val below = layers.last()
        if (abs(left - below[0]) < 0.012f) { left = below[0]; perfect = true } else perfect = false
        val l = max(left, below[0])
        val r = min(left + width, below[0] + below[1])
        if (r - l <= 0.005f) { phase = Phase.OVER; return }
        layers.add(floatArrayOf(l, r - l))
        width = r - l
        score++
        left = if (dir > 0) 0f else 1f - width
        redraw()
    }

    fun step(dt: Float) {
        val speed = 0.45f + min(score, 40) * 0.02f
        left += dir * speed * dt
        if (left + width > 1f) { left = 1f - width; dir = -1f }
        if (left < 0f) { left = 0f; dir = 1f }
        redraw()
    }

    companion object {
        val COLORS = listOf(Color(0xFFEEC880), Color(0xFF8C5226), Color(0xFF59BF4D), Color(0xFFE6402F), Color(0xFFF5F0E6), Color(0xFF8C5226))
    }
}

@Composable
fun DonerStackGame(onBack: () -> Unit) {
    val m = remember { StackModel() }
    val tm = rememberTextMeasurer()
    FrameLoop(m.phase == Phase.PLAYING) { m.step(it) }
    val paid = payOnOver(m.phase) { Best.submit("stack", m.score); SkillPay.pay("Döner stack", m.score, "${m.score} layers", wonAt = 15) }
    GameFrame("döner stack", onBack, hint = "click to drop the layer. whatever hangs over falls off.", trailing = { Score("${m.score}") }) {
        Playfield(aspect = 0.8f) {
            Canvas(Modifier.fillMaxSize().pointerInput(Unit) { detectTapGestures(onPress = { m.drop() }) }) {
                m.frame
                val w = size.width; val h = size.height
                val lh = h * 0.05f
                val shown = m.layers.takeLast(14)
                val base = h * 0.92f
                shown.forEachIndexed { i, l ->
                    val c = StackModel.COLORS[(m.layers.size - shown.size + i) % StackModel.COLORS.size]
                    drawRoundRect(c, Offset(l[0] * w, base - (i + 1) * lh), Size(l[1] * w, lh - 3), CornerRadius(8f))
                }
                if (m.phase != Phase.OVER) {
                    val c = StackModel.COLORS[m.layers.size % StackModel.COLORS.size]
                    drawRoundRect(c, Offset(m.left * w, base - (shown.size + 1) * lh - lh * 0.6f), Size(m.width * w, lh - 3), CornerRadius(8f))
                }
                if (m.phase == Phase.READY) label(tm, "click to start", Offset(w / 2, h * 0.3f), h * 0.05f)
                else if (m.perfect && m.phase == Phase.PLAYING) label(tm, "perfect!", Offset(w / 2, h * 0.15f), h * 0.05f, Palette.goldLight)
            }
            if (m.phase == Phase.OVER) Box(Modifier.align(Alignment.Center)) {
                RoundOver("${m.score} layers.", paid, "best: ${Best.get("stack")}") { m.reset() }
            }
        }
    }
}

// MARK: - Meat slicer

@Composable
fun MeatSlicerGame(onBack: () -> Unit) {
    val total = 10
    val tm = rememberTextMeasurer()
    val buzz = rememberBuzz()
    var phase by remember { mutableStateOf(Phase.READY) }
    var clock by remember { mutableFloatStateOf(0f) }
    val slices = remember { mutableStateListOf<Int>() }
    var last by remember { mutableStateOf<String?>(null) }
    var paid by remember { mutableIntStateOf(0) }
    val speed = 2.2f + 0.35f * slices.size
    val pos = sin(clock * speed - PI.toFloat() / 2)
    FrameLoop(phase == Phase.PLAYING) { clock += it }
    fun cut() {
        when (phase) {
            Phase.READY -> { phase = Phase.PLAYING; clock = 0f; return }
            Phase.OVER -> return
            Phase.PLAYING -> {}
        }
        val d = abs(pos)
        val p = when { d < 0.06f -> 3; d < 0.2f -> 2; d < 0.45f -> 1; else -> 0 }
        last = when (p) { 3 -> "PERFECT!!!"; 2 -> "nice."; 1 -> "meh."; else -> "that's a crumb." }
        slices.add(p)
        buzz()
        if (slices.size >= total) {
            phase = Phase.OVER
            val pts = slices.sum()
            Best.submit("slicer", pts)
            paid = SkillPay.pay("Meat slicer", pts, "$pts points", wonAt = 20)
        }
    }
    val onCut by rememberUpdatedState { cut() }
    GameFrame("meat slicer", onBack, hint = "click when the knife is right in the middle. 10 slices.",
        trailing = { Score("${slices.size} / $total") }) {
        Playfield(aspect = 1.4f) {
            Canvas(Modifier.fillMaxSize().pointerInput(Unit) { detectTapGestures(onPress = { onCut() }) }) {
                val w = size.width; val h = size.height
                drawRoundRect(Color(0xFF9C5B2E), Offset(w * 0.38f, h * 0.2f), Size(w * 0.24f, h * 0.62f), CornerRadius(w * 0.1f))
                drawLine(Color(0x55FFFFFF), Offset(w / 2, h * 0.12f), Offset(w / 2, h * 0.9f), 3f)
                val kx = w / 2 + pos * w * 0.4f
                drawLine(Color(0xFFDDDDDD), Offset(kx, h * 0.15f), Offset(kx, h * 0.85f), 8f)
                emoji(tm, "🔪", Offset(kx, h * 0.1f), h * 0.12f)
                if (phase == Phase.READY) label(tm, "click to start", Offset(w / 2, h * 0.92f), h * 0.05f)
            }
            if (phase == Phase.OVER) Box(Modifier.align(Alignment.Center)) {
                RoundOver("${slices.sum()} points.", paid, "best: ${Best.get("slicer")}") {
                    slices.clear(); last = null; phase = Phase.READY
                }
            }
        }
        StatusLine(last ?: " ")
    }
}

// MARK: - Perfect pour

@Composable
fun PerfectPourGame(onBack: () -> Unit) {
    val rounds = 5
    var level by remember { mutableFloatStateOf(0f) }
    var target by remember { mutableFloatStateOf(0.6f) }
    var flow by remember { mutableFloatStateOf(0.35f) }
    var pouring by remember { mutableStateOf(false) }
    var round by remember { mutableIntStateOf(1) }
    var points by remember { mutableIntStateOf(0) }
    var last by remember { mutableStateOf<String?>(null) }
    var waiting by remember { mutableStateOf(false) }
    var paid by remember { mutableIntStateOf(0) }
    val buzz = rememberBuzz()
    FrameLoop(pouring) {
        level += flow * it
        if (level > 1.12f) { level = 1.12f }
    }
    fun next() {
        level = 0f; target = 0.4f + rnd() * 0.45f; flow = 0.25f + rnd() * 0.25f; last = null; waiting = false
    }
    fun release() {
        pouring = false
        if (level == 0f || waiting) return
        val miss = abs(level - target)
        val p = when { level > 1f -> 0; miss < 0.01f -> 5; miss < 0.03f -> 3; miss < 0.06f -> 2; miss < 0.1f -> 1; else -> 0 }
        last = when { level > 1f -> "spilled. 🫠"; p == 5 -> "PERFECT!!!"; p == 3 -> "so close!"; p == 2 -> "not bad."; p == 1 -> "meh."; else -> "way off." }
        if (p == 5) Stores_perfects++
        points += p
        buzz()
        waiting = true
        if (round >= rounds) {
            Best.submit("pour", points)
            paid = SkillPay.pay("Perfect pour", points, "$points points", wonAt = 12)
        }
        round++
    }
    GameFrame("perfect pour", onBack, hint = "hold to pour the ayran. let go right at the red line.",
        trailing = { Score("pour ${min(round, rounds)} / $rounds") }) {
        Row(Modifier.weight(1f).fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceEvenly) {
            Canvas(Modifier.width(180.dp).fillMaxHeight(0.85f)) {
                val w = size.width; val h = size.height
                drawRoundRect(Color(0x33FFFFFF), Offset.Zero, size, CornerRadius(20f), style = Stroke(6f))
                val fill = min(level, 1f)
                drawRoundRect(Color(0xFFF4F4F4), Offset(6f, h - fill * h), Size(w - 12f, fill * h - 6f), CornerRadius(14f))
                if (level > 1f) drawRect(Color(0xFFF4F4F4), Offset(-20f, h - 10f), Size(w + 40f, 10f))
                drawLine(Color.Red, Offset(-12f, h - target * h), Offset(w + 12f, h - target * h), 4f)
            }
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
                StatusLine(last ?: " ", size = 26)
                if (round > rounds) {
                    StatusLine("all poured. $points points.")
                    CoinAmount(paid, size = 22.dp, color = Palette.goldLight)
                    GameButton("Again") { round = 1; points = 0; paid = 0; next() }
                } else if (waiting) {
                    GameButton("Next cup") { next() }
                } else {
                    HoldPad("pour", size = 120.dp) { down -> if (down) pouring = true else release() }
                }
            }
        }
    }
}

/** Counter for perfect pours ever (a little stat, like iOS "pour.perfects"). */
private var Stores_perfects: Int
    get() = com.rsmp3.player.data.Stores.prefs.getInt("pour.perfects", 0)
    set(v) { com.rsmp3.player.data.Stores.prefs.edit().putInt("pour.perfects", v).apply() }

// MARK: - Sauce aim

private class SauceModel : GameModel() {
    var phase by mutableStateOf(Phase.READY)
    var t = 0f
    var nozzle = 0.5f
    var touching = false
    var hits = 0
    var samples = 0
    val trail = mutableListOf<FloatArray>()     // time, y
    private var seed = rnd() * 10

    val accuracy: Float get() = if (samples == 0) 0f else hits.toFloat() / samples
    val points: Int get() = (accuracy * 10).roundToInt() + if (accuracy >= 0.9f) 2 else 0

    fun target(time: Float): Float {
        val wobble = 0.12f * sin(time * 4.3f + seed * 2) * min(1f, max(0f, time) / 4)
        return 0.5f + 0.26f * sin(time * 1.7f + seed) + wobble
    }

    fun reset() { phase = Phase.READY; t = 0f; hits = 0; samples = 0; trail.clear(); seed = rnd() * 10; redraw() }

    fun pointer(y: Float, pressed: Boolean) {
        nozzle = y.coerceIn(0f, 1f)
        touching = pressed
        if (pressed && phase == Phase.READY) phase = Phase.PLAYING
    }

    fun step(dt: Float) {
        t += dt
        samples++
        if (touching) {
            trail.add(floatArrayOf(t, nozzle))
            if (abs(nozzle - target(t)) < 0.06f) hits++
        }
        if (t >= DURATION) phase = Phase.OVER
        redraw()
    }

    companion object { const val DURATION = 12f; const val NOZZLE_X = 0.3f; const val SPEED = 0.25f }
}

@Composable
fun SauceAimGame(onBack: () -> Unit) {
    val m = remember { SauceModel() }
    val tm = rememberTextMeasurer()
    FrameLoop(m.phase == Phase.PLAYING) { m.step(it) }
    val paid = payOnOver(m.phase) { Best.submit("sauce", (m.accuracy * 100).toInt()); SkillPay.pay("Sauce aim", m.points, "${(m.accuracy * 100).toInt()} %", wonAt = 7) }
    GameFrame("sauce aim", onBack, hint = "hold the trigger and move up and down to follow the dotted line on the wrap.",
        trailing = { Score("${(m.accuracy * 100).toInt()} %") }) {
        Playfield(aspect = 1.6f) {
            Canvas(Modifier.fillMaxSize().pointerAll { type, _, y, pressed -> m.pointer(y, pressed && type != PointerEventType.Release) }) {
                m.frame
                val w = size.width; val h = size.height
                drawRoundRect(Color(0xFFEEC880), Offset(0f, h * 0.08f), Size(w, h * 0.84f), CornerRadius(40f))
                // the line to follow, scrolling left
                var x = 0f
                while (x < w) {
                    val time = m.t + (x / w - SauceModel.NOZZLE_X) / SauceModel.SPEED
                    if (time >= 0) drawCircle(Color(0x99B03A2E), 4f, Offset(x, m.target(time) * h))
                    x += 14f
                }
                for (d in m.trail) {
                    val px = (SauceModel.NOZZLE_X - (m.t - d[0]) * SauceModel.SPEED) * w
                    if (px > -10) drawCircle(Color.White, 7f, Offset(px, d[1] * h))
                }
                emoji(tm, "🧴", Offset(SauceModel.NOZZLE_X * w, m.nozzle * h - h * 0.07f), h * 0.1f)
                drawRect(Color(0x55000000), Offset(0f, h - 10f), Size(w * (m.t / SauceModel.DURATION), 10f))
                if (m.phase == Phase.READY) label(tm, "hold to start", Offset(w / 2, h * 0.9f), h * 0.05f, Color.Black)
            }
            if (m.phase == Phase.OVER) Box(Modifier.align(Alignment.Center)) {
                RoundOver("${(m.accuracy * 100).toInt()} % on target.", paid, "best: ${Best.get("sauce")} %") { m.reset() }
            }
        }
    }
}

// MARK: - Spit spinner

private class SpinnerModel : GameModel() {
    var phase by mutableStateOf(Phase.READY)
    var speed = 0f
    var angle = 0f
    var zone = 0.5f
    var inZone by mutableFloatStateOf(0f)
    var timeLeft by mutableFloatStateOf(30f)
    var holding = false
    private var clock = 0f
    private var seed = rnd() * 10

    val inside: Boolean get() = abs(speed - zone) < ZONE / 2
    val points: Int get() = (inZone / 2).toInt()

    fun reset() { phase = Phase.READY; speed = 0f; angle = 0f; inZone = 0f; timeLeft = 30f; clock = 0f; seed = rnd() * 10; zone = 0.5f; redraw() }

    fun press(down: Boolean) {
        holding = down
        if (down && phase == Phase.READY) phase = Phase.PLAYING
    }

    fun step(dt: Float) {
        clock += dt
        timeLeft = max(0f, timeLeft - dt)
        speed = (speed + (if (holding) 0.55f else -0.4f) * dt).coerceIn(0f, 1f)
        angle += speed * 14 * dt
        zone = 0.5f + 0.28f * sin(clock * 0.6f + seed) + 0.1f * sin(clock * 1.7f + seed * 3)
        if (inside) inZone += dt
        if (timeLeft <= 0) phase = Phase.OVER
        redraw()
    }

    companion object { const val ZONE = 0.16f }
}

@Composable
fun SpitSpinnerGame(onBack: () -> Unit) {
    val m = remember { SpinnerModel() }
    val tm = rememberTextMeasurer()
    FrameLoop(m.phase == Phase.PLAYING) { m.step(it) }
    val paid = payOnOver(m.phase) { Best.submit("spinner", m.inZone.toInt()); SkillPay.pay("Spit spinner", m.points, "${m.inZone.toInt()} s in the zone", wonAt = 8) }
    GameFrame("spit spinner", onBack, hint = "hold to spin faster, let go to slow down. keep the speed in the green zone.",
        trailing = { Score("⏱ ${m.timeLeft.toInt()} · ${m.inZone.toInt()} s") }) {
        Row(Modifier.weight(1f).fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceEvenly) {
            Canvas(Modifier.fillMaxHeight(0.9f).aspectRatio(0.7f)) {
                m.frame
                val w = size.width; val h = size.height
                // speed meter
                drawRoundRect(Color(0x22FFFFFF), Offset(w * 0.82f, 0f), Size(w * 0.12f, h), CornerRadius(12f))
                drawRect(Color(0xAA34C759), Offset(w * 0.82f, h * (1 - m.zone - SpinnerModel.ZONE / 2)), Size(w * 0.12f, h * SpinnerModel.ZONE))
                drawLine(if (m.inside) Color(0xFF34C759) else Color.White, Offset(w * 0.78f, h * (1 - m.speed)), Offset(w * 0.98f, h * (1 - m.speed)), 6f)
                // the spit
                rotate(m.angle * 57.3f, Offset(w * 0.4f, h / 2)) {
                    drawRoundRect(Color(0xFF9C5B2E), Offset(w * 0.25f, h * 0.15f), Size(w * 0.3f, h * 0.7f), CornerRadius(w * 0.12f))
                    for (i in 0 until 6) drawLine(Color(0xFFC08040), Offset(w * 0.27f, h * (0.2f + i * 0.11f)), Offset(w * 0.53f, h * (0.24f + i * 0.11f)), 5f)
                }
                drawLine(Color(0xFF999999), Offset(w * 0.4f, 0f), Offset(w * 0.4f, h), 5f)
                if (m.phase == Phase.READY) label(tm, "hold spin to start", Offset(w * 0.4f, h * 0.95f), h * 0.04f)
            }
            if (m.phase == Phase.OVER) RoundOver("${m.inZone.toInt()} s in the zone.", paid, "best: ${Best.get("spinner")} s") { m.reset() }
            else HoldPad("spin", size = 120.dp) { m.press(it) }
        }
    }
}

// MARK: - Basketball (pull back and let go, like a slingshot)

private class HoopsModel : GameModel() {
    var phase by mutableStateOf(Phase.READY)
    var balls by mutableIntStateOf(10)
    var points by mutableIntStateOf(0)
    var streak by mutableIntStateOf(0)
    var bx = START_X
    var by = START_Y
    var vx = 0f
    var vy = 0f
    var flying = false
    var hoopX = 0.5f
    private var hoopDir = 1f
    var drag: Offset? = null
    var dragNow: Offset? = null
    private var scored = false
    var message by mutableStateOf<String?>(null)

    fun reset() { phase = Phase.READY; balls = 10; points = 0; streak = 0; resetBall(); message = null; redraw() }

    private fun resetBall() { bx = START_X; by = START_Y; vx = 0f; vy = 0f; flying = false; scored = false }

    fun pointer(type: PointerEventType, x: Float, y: Float) {
        if (phase == Phase.OVER || flying) return
        when (type) {
            PointerEventType.Press -> { drag = Offset(x, y); dragNow = drag; if (phase == Phase.READY) phase = Phase.PLAYING }
            PointerEventType.Move -> if (drag != null) dragNow = Offset(x, y)
            PointerEventType.Release -> {
                val s = drag ?: return
                val d = s - Offset(x, y)
                drag = null; dragNow = null
                if (d.getDistance() < 0.03f) return
                vx = d.x * 3.2f; vy = d.y * 3.2f
                flying = true
                balls--
            }
            else -> {}
        }
        redraw()
    }

    fun step(dt: Float) {
        hoopX += hoopDir * (0.12f + points * 0.01f) * dt
        if (hoopX > 0.8f || hoopX < 0.2f) hoopDir = -hoopDir
        if (flying) {
            vy += 1.6f * dt
            val oldY = by
            bx += vx * dt; by += vy * dt
            if (bx < 0.04f || bx > 0.96f) vx = -vx
            if (!scored && vy > 0 && oldY < HOOP_Y && by >= HOOP_Y && abs(bx - hoopX) < 0.07f) {
                scored = true
                streak++
                val p = 1 + if (streak >= 3) 1 else 0
                points += p
                message = if (streak >= 3) "on fire! 🔥" else "swish."
            }
            if (by > 1.1f) {
                if (!scored) { streak = 0; message = "brick." }
                resetBall()
                if (balls <= 0) phase = Phase.OVER
            }
        }
        redraw()
    }

    companion object { const val START_X = 0.5f; const val START_Y = 0.85f; const val HOOP_Y = 0.25f }
}

@Composable
fun BasketballGame(onBack: () -> Unit) {
    val m = remember { HoopsModel() }
    val tm = rememberTextMeasurer()
    FrameLoop(m.phase == Phase.PLAYING) { m.step(it) }
    val paid = payOnOver(m.phase) { Best.submit("hoops", m.points); SkillPay.pay("Basketball", m.points, "${m.points} points", wonAt = 6) }
    GameFrame("basketball", onBack, hint = "press, pull back away from the hoop and let go. 10 balls.",
        trailing = { Score("🏀 ${m.balls} · ${m.points}") }) {
        Playfield(aspect = 0.85f) {
            Canvas(Modifier.fillMaxSize().pointerAll { type, x, y, _ -> m.pointer(type, x, y) }) {
                m.frame
                val w = size.width; val h = size.height
                drawRect(Color.White, Offset((m.hoopX - 0.1f) * w, h * (HoopsModel.HOOP_Y - 0.16f)), Size(0.2f * w, h * 0.13f), style = Stroke(4f))
                drawOval(Color(0xFFFF7319), Offset((m.hoopX - 0.07f) * w, h * HoopsModel.HOOP_Y - 8f), Size(0.14f * w, 16f), style = Stroke(6f))
                val s = m.drag; val n = m.dragNow
                if (s != null && n != null) {
                    val d = s - n
                    drawLine(Color(0x88FFFFFF), Offset(m.bx * w, m.by * h), Offset((m.bx + d.x * 0.6f) * w, (m.by + d.y * 0.6f) * h), 5f)
                }
                emoji(tm, "🏀", Offset(m.bx * w, m.by * h), h * 0.08f)
                m.message?.let { label(tm, it, Offset(w / 2, h * 0.55f), h * 0.05f, Palette.goldLight) }
            }
            if (m.phase == Phase.OVER) Box(Modifier.align(Alignment.Center)) {
                RoundOver("${m.points} points.", paid, "best: ${Best.get("hoops")}") { m.reset() }
            }
        }
    }
}

// MARK: - Onion juggling

private class JuggleModel : GameModel() {
    var phase by mutableStateOf(Phase.READY)
    var juggles by mutableIntStateOf(0)
    val onions = mutableListOf<FloatArray>()     // x, y, vx, vy

    val points: Int get() = juggles / 3

    init { reset() }

    fun reset() { phase = Phase.READY; juggles = 0; onions.clear(); onions.add(floatArrayOf(0.5f, 0.5f, 0f, 0f)); redraw() }

    fun tap(x: Float, y: Float) {
        if (phase == Phase.OVER) return
        val o = onions.minByOrNull { hypot(it[0] - x, it[1] - y) } ?: return
        if (hypot(o[0] - x, o[1] - y) > 0.12f) return
        if (phase == Phase.READY) phase = Phase.PLAYING
        o[3] = -1.25f
        o[2] = ((o[0] - x) * 6f + (rnd() - 0.5f) * 0.2f).coerceIn(-0.5f, 0.5f)
        juggles++
        if (juggles % 12 == 0 && onions.size < 4) onions.add(floatArrayOf(0.15f + rnd() * 0.7f, -0.05f, 0f, 0.1f))
        redraw()
    }

    fun step(dt: Float) {
        val g = 1.5f + min(juggles, 60) * 0.008f
        for (o in onions) {
            o[3] += g * dt
            o[0] += o[2] * dt; o[1] += o[3] * dt
            if (o[0] < 0.05f || o[0] > 0.95f) { o[2] = -o[2]; o[0] = o[0].coerceIn(0.05f, 0.95f) }
            if (o[1] > 1.02f) phase = Phase.OVER
        }
        redraw()
    }
}

@Composable
fun OnionJuggleGame(onBack: () -> Unit) {
    val m = remember { JuggleModel() }
    val tm = rememberTextMeasurer()
    FrameLoop(m.phase == Phase.PLAYING) { m.step(it) }
    val paid = payOnOver(m.phase) { Best.submit("juggle", m.juggles); SkillPay.pay("Onion juggling", m.points, "${m.juggles} juggles", wonAt = 10) }
    GameFrame("onion juggling", onBack, hint = "click the onions to keep them up. more onions join in.",
        trailing = { Score("🧅 ${m.juggles}") }) {
        Playfield(aspect = 0.9f) {
            Canvas(Modifier.fillMaxSize().pointerAll { type, x, y, _ -> if (type == PointerEventType.Press) m.tap(x, y) }) {
                m.frame
                val w = size.width; val h = size.height
                for (o in m.onions) emoji(tm, "🧅", Offset(o[0] * w, o[1] * h), h * 0.11f)
                if (m.phase == Phase.READY) label(tm, "click the onion", Offset(w / 2, h * 0.75f), h * 0.05f)
            }
            if (m.phase == Phase.OVER) Box(Modifier.align(Alignment.Center)) {
                RoundOver("${m.juggles} juggles.", paid, "best: ${Best.get("juggle")}") { m.reset() }
            }
        }
    }
}

