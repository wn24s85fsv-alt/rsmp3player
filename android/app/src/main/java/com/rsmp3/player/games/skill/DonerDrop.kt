package com.rsmp3.player.games.skill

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
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.economy.Economy
import com.rsmp3.player.economy.secureRandom
import com.rsmp3.player.games.*
import com.rsmp3.player.ui.theme.Palette
import kotlin.math.max
import kotlin.math.min

// Döner drop: falling blocks with handheld rules (7-bag, hold, ghost, next pieces, SRS kicks,
// T-spins, back-to-back). Pays 1 point per line, +1 per line for T-spins and +1 for a back-to-back.

private val SHAPES: List<Pair<Int, List<Pair<Int, Int>>>> = listOf(
    4 to listOf(0 to 1, 1 to 1, 2 to 1, 3 to 1),   // I
    4 to listOf(1 to 0, 2 to 0, 1 to 1, 2 to 1),   // O
    3 to listOf(1 to 0, 0 to 1, 1 to 1, 2 to 1),   // T
    3 to listOf(1 to 0, 2 to 0, 0 to 1, 1 to 1),   // S
    3 to listOf(0 to 0, 1 to 0, 1 to 1, 2 to 1),   // Z
    3 to listOf(0 to 0, 0 to 1, 1 to 1, 2 to 1),   // J
    3 to listOf(2 to 0, 0 to 1, 1 to 1, 2 to 1),   // L
)
private val COLORS = listOf(
    Color(0xFF5AC8FA), Color(0xFFFFCC00), Color(0xFFAF52DE), Color(0xFF34C759),
    Color(0xFFFF3B30), Color(0xFF0A84FF), Color(0xFFFF9500),
)

// SRS kick tables in SRS coordinates (y up); index = from*2 + (cw ? 0 : 1)
private val KICKS_JLSTZ = arrayOf(
    listOf(0 to 0, -1 to 0, -1 to 1, 0 to -2, -1 to -2),   // 0→1
    listOf(0 to 0, 1 to 0, 1 to 1, 0 to -2, 1 to -2),      // 0→3
    listOf(0 to 0, 1 to 0, 1 to -1, 0 to 2, 1 to 2),       // 1→2
    listOf(0 to 0, 1 to 0, 1 to -1, 0 to 2, 1 to 2),       // 1→0
    listOf(0 to 0, 1 to 0, 1 to 1, 0 to -2, 1 to -2),      // 2→3
    listOf(0 to 0, -1 to 0, -1 to 1, 0 to -2, -1 to -2),   // 2→1
    listOf(0 to 0, -1 to 0, -1 to -1, 0 to 2, -1 to 2),    // 3→0
    listOf(0 to 0, -1 to 0, -1 to -1, 0 to 2, -1 to 2),    // 3→2
)
private val KICKS_I = arrayOf(
    listOf(0 to 0, -2 to 0, 1 to 0, -2 to -1, 1 to 2),     // 0→1
    listOf(0 to 0, -1 to 0, 2 to 0, -1 to 2, 2 to -1),     // 0→3
    listOf(0 to 0, -1 to 0, 2 to 0, -1 to 2, 2 to -1),     // 1→2
    listOf(0 to 0, 2 to 0, -1 to 0, 2 to 1, -1 to -2),     // 1→0
    listOf(0 to 0, 2 to 0, -1 to 0, 2 to 1, -1 to -2),     // 2→3
    listOf(0 to 0, 1 to 0, -2 to 0, 1 to -2, -2 to 1),     // 2→1
    listOf(0 to 0, 1 to 0, -2 to 0, 1 to -2, -2 to 1),     // 3→0
    listOf(0 to 0, -2 to 0, 1 to 0, -2 to -1, 1 to 2),     // 3→2
)

private fun cells(kind: Int, rot: Int): List<Pair<Int, Int>> {
    val (n, base) = SHAPES[kind]
    if (kind == 1) return base
    var c = base
    repeat(rot) { c = c.map { (x, y) -> (n - 1 - y) to x } }
    return c
}

private class DropModel : GameModel() {
    var phase by mutableStateOf(Phase.READY)
    var lines by mutableIntStateOf(0)
    var points by mutableIntStateOf(0)
    var message by mutableStateOf<String?>(null)
    val board = Array(H) { IntArray(W) { -1 } }
    var kind = 0
    var rot = 0
    var px = 3
    var py = 0
    var hold: Int? = null
    var held = false
    val next = ArrayDeque<Int>()
    private var bag = mutableListOf<Int>()
    private var fall = 0f
    private var lockTimer = 0f
    private var lastRotate = false
    private var b2b = false
    private var combo = -1
    var left = false
    var right = false
    var soft = false
    private var das = 0f

    val level: Int get() = 1 + lines / 10

    fun reset() {
        board.forEach { it.fill(-1) }
        lines = 0; points = 0; hold = null; held = false; next.clear(); bag.clear(); b2b = false; combo = -1; message = null
        repeat(5) { next.addLast(fromBag()) }
        spawn()
        phase = Phase.READY
        redraw()
    }

    private fun fromBag(): Int {
        if (bag.isEmpty()) bag = (0 until 7).shuffled(secureRandom).toMutableList()
        return bag.removeAt(0)
    }

    private fun spawn(k: Int? = null) {
        kind = k ?: next.removeFirst().also { next.addLast(fromBag()) }
        rot = 0; px = 3; py = 0; fall = 0f; lockTimer = 0f; lastRotate = false
        if (!fits(px, py, rot)) phase = Phase.OVER
    }

    fun fits(x: Int, y: Int, r: Int): Boolean = cells(kind, r).all { (cx, cy) ->
        val bx = x + cx; val by = y + cy
        bx in 0 until W && by < H && (by < 0 || board[by][bx] < 0)
    }

    private fun grounded() = !fits(px, py + 1, rot)

    fun start() { if (phase == Phase.READY) phase = Phase.PLAYING }

    fun shift(dx: Int): Boolean {
        if (phase != Phase.PLAYING) return false
        if (fits(px + dx, py, rot)) { px += dx; lastRotate = false; if (grounded()) lockTimer = 0f; redraw(); return true }
        return false
    }

    fun rotate(cw: Boolean) {
        if (phase != Phase.PLAYING || kind == 1) return
        val to = (rot + if (cw) 1 else 3) % 4
        val table = if (kind == 0) KICKS_I else KICKS_JLSTZ
        for ((dx, dy) in table[rot * 2 + if (cw) 0 else 1]) {
            if (fits(px + dx, py - dy, to)) {
                px += dx; py -= dy; rot = to; lastRotate = true
                if (grounded()) lockTimer = 0f
                redraw(); return
            }
        }
    }

    fun ghostY(): Int { var y = py; while (fits(px, y + 1, rot)) y++; return y }

    fun hardDrop() {
        if (phase != Phase.PLAYING) return
        val y = ghostY()
        if (y != py) lastRotate = false
        py = y
        lock()
    }

    fun swapHold() {
        if (phase != Phase.PLAYING || held) return
        val h = hold
        hold = kind
        held = true
        spawn(h)
        redraw()
    }

    private fun isTSpin(): Boolean {
        if (kind != 2 || !lastRotate) return false
        var filled = 0
        for ((cx, cy) in listOf(0 to 0, 2 to 0, 0 to 2, 2 to 2)) {
            val bx = px + cx; val by = py + cy
            if (bx !in 0 until W || by >= H || (by >= 0 && board[by][bx] >= 0)) filled++
        }
        return filled >= 3
    }

    private fun lock() {
        val tspin = isTSpin()
        for ((cx, cy) in cells(kind, rot)) {
            val by = py + cy
            if (by < 0) { phase = Phase.OVER; return }
            board[by][px + cx] = kind
        }
        val full = (0 until H).filter { r -> board[r].all { it >= 0 } }
        for (r in full) {
            for (y in r downTo 1) board[y] = board[y - 1].copyOf()
            board[0] = IntArray(W) { -1 }
        }
        val n = full.size
        if (n > 0) {
            combo++
            val difficult = n == 4 || tspin
            var p = n + (if (tspin) n else 0) + (if (difficult && b2b) 1 else 0) + max(0, combo) / 3
            if (n == 4) p += 1
            b2b = difficult
            lines += n
            points += p
            Economy.count("dropLines", n.toDouble())
            message = when {
                tspin -> "T-spin ${listOf("", "single", "double", "triple")[min(n, 3)]}!"
                n == 4 -> "DÖNER!!! (4 lines)"
                combo >= 2 -> "combo ×$combo"
                else -> null
            }
        } else {
            combo = -1
            if (tspin) message = "T-spin!"
        }
        held = false
        spawn()
        redraw()
    }

    fun step(dt: Float) {
        // held left/right with auto-repeat
        if (left xor right) {
            das -= dt
            if (das <= 0) { shift(if (left) -1 else 1); das = 0.07f }
        } else das = 0f
        val gravity = max(0.05f, 0.8f - (level - 1) * 0.07f)
        fall += dt
        val every = if (soft) min(0.04f, gravity) else gravity
        while (fall >= every) {
            fall -= every
            if (!grounded()) { py++; lastRotate = false; if (soft) points += 0 } else break
        }
        if (grounded()) {
            lockTimer += dt
            if (lockTimer >= 0.5f) lock()
        } else lockTimer = 0f
        redraw()
    }

    fun press(dir: Int, down: Boolean) {
        start()
        if (dir < 0) left = down else right = down
        if (down) { shift(dir); das = 0.17f }
    }

    companion object { const val W = 10; const val H = 20 }
}

private fun DrawScope.block(x: Float, y: Float, s: Float, c: Color, ghost: Boolean = false) {
    if (ghost) drawRoundRect(c.copy(alpha = 0.5f), Offset(x + 2, y + 2), Size(s - 4, s - 4), CornerRadius(s / 6), style = Stroke(3f))
    else drawRoundRect(c, Offset(x + 1, y + 1), Size(s - 2, s - 2), CornerRadius(s / 6))
}

@Composable
private fun MiniPiece(kind: Int?, size: Float = 16f) {
    Canvas(Modifier.size((size * 4.4f).dp, (size * 2.4f).dp)) {
        if (kind == null) return@Canvas
        val s = this.size.width / 4.4f
        val cs = cells(kind, 0)
        val minY = cs.minOf { it.second }
        for ((x, y) in cs) block(x * s + s * 0.2f, (y - minY) * s + s * 0.2f, s, COLORS[kind])
    }
}

@Composable
fun DonerDropGame(onBack: () -> Unit) {
    val m = remember { DropModel().apply { reset() } }
    m.frame   // hold and next pieces are plain fields: recompose with every step
    FrameLoop(m.phase == Phase.PLAYING) { m.step(it) }
    var paid by remember { mutableIntStateOf(0) }
    LaunchedEffect(m.phase) {
        if (m.phase == Phase.OVER) {
            Best.submit("drop", m.lines)
            paid = SkillPay.pay("Döner drop", m.points, "${m.lines} lines", wonAt = 10)
        }
    }
    GameFrame("döner drop", onBack, hint = "◀ ▶ move · ▼ soft drop · ⤓ hard drop · A / B rotate · H hold",
        trailing = { Text("lines ${m.lines} · lv ${m.level}", color = Palette.text, fontSize = 20.sp, fontWeight = FontWeight.Bold) }) {
        Row(Modifier.weight(1f).fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceEvenly) {
            // left: hold + d-pad
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
                Text("hold", color = Palette.secondary)
                MiniPiece(m.hold)
                Spacer(Modifier.height(20.dp))
                TapPad("⤓", size = 64.dp) { m.start(); m.hardDrop() }
                Row(horizontalArrangement = Arrangement.spacedBy(36.dp)) {
                    HoldPad("◀", size = 72.dp) { m.press(-1, it) }
                    HoldPad("▶", size = 72.dp) { m.press(1, it) }
                }
                HoldPad("▼", size = 64.dp) { m.start(); m.soft = it }
            }
            // board
            Box(Modifier.fillMaxHeight().aspectRatio(0.5f), contentAlignment = Alignment.Center) {
                Canvas(Modifier.fillMaxSize()) {
                    m.frame
                    val s = size.width / DropModel.W
                    drawRect(Color(0x14FFFFFF), Offset.Zero, size)
                    for (y in 0 until DropModel.H) for (x in 0 until DropModel.W) {
                        val k = m.board[y][x]
                        if (k >= 0) block(x * s, y * s, s, COLORS[k])
                    }
                    if (m.phase != Phase.OVER) {
                        val gy = m.ghostY()
                        for ((cx, cy) in cells(m.kind, m.rot)) {
                            if (gy + cy >= 0) block((m.px + cx) * s, (gy + cy) * s, s, COLORS[m.kind], ghost = true)
                            if (m.py + cy >= 0) block((m.px + cx) * s, (m.py + cy) * s, s, COLORS[m.kind])
                        }
                    }
                    drawRect(Color(0x33FFFFFF), Offset.Zero, size, style = Stroke(2f))
                }
                if (m.phase == Phase.READY) GameButton("Start") { m.start() }
                if (m.phase == Phase.OVER) RoundOver("${m.lines} lines.", paid, "best: ${Best.get("drop")} lines") { paid = 0; m.reset() }
            }
            // right: next + A/B + hold
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("next", color = Palette.secondary)
                m.next.take(5).forEach { MiniPiece(it, 12f) }
                StatusLine(m.message ?: " ", Palette.goldLight, 18)
                Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    TapPad("B", size = 68.dp) { m.start(); m.rotate(false) }
                    TapPad("A", size = 68.dp) { m.start(); m.rotate(true) }
                }
                TapPad("H", size = 56.dp) { m.start(); m.swapHold() }
                if (m.phase == Phase.PLAYING) GameButton("Cash out") { m.phase = Phase.OVER }
            }
        }
    }
}
