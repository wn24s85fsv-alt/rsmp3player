package com.rsmp3.player.games

import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.data.Stores
import com.rsmp3.player.economy.CoinCategory
import com.rsmp3.player.economy.Economy
import com.rsmp3.player.ui.components.BackArrow
import com.rsmp3.player.ui.components.CoinAmount
import com.rsmp3.player.ui.components.glass
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.theme.Palette
import com.rsmp3.player.ui.theme.SerifItalic
import kotlinx.coroutines.isActive

/**
 * Skill games on the Quest pay 1,000,000 ♿ per point (a pipe, a catch, a layer, a line …).
 * Accuracy games turn a good round into 1–10 points first. One payout is capped at
 * [MAX_POINTS] points so it always fits in an Int.
 */
object SkillPay {
    const val PER_POINT = 1_000_000
    const val MAX_POINTS = 2_000

    fun coins(points: Int): Int = points.coerceIn(0, MAX_POINTS) * PER_POINT

    /**
     * Ends a round: pays the points and counts the round. The note is "Game (detail)", which the
     * rival duel reads to know which game the coins came from. Returns the coins paid.
     */
    fun pay(game: String, points: Int, detail: String, wonAt: Int = 1): Int {
        val c = coins(points)
        if (c > 0) Economy.earn(c, CoinCategory.GAMES, "$game ($detail)")
        Economy.played(game, won = points >= wonAt && points > 0)
        return c
    }
}

/** Best scores, kept in the shared preferences ("best.<game>"). */
object Best {
    fun get(key: String): Int = Stores.prefs.getInt("best.$key", 0)
    /** Saves the score when it beats the old best. True when it is a new best. */
    fun submit(key: String, score: Int): Boolean {
        if (score <= get(key)) return false
        Stores.prefs.edit().putInt("best.$key", score).apply()
        return true
    }
}

/** Calls [onFrame] once per display frame (dt in seconds, at most 1/30) while [running]. */
@Composable
fun FrameLoop(running: Boolean, onFrame: (Float) -> Unit) {
    val cb by rememberUpdatedState(onFrame)
    LaunchedEffect(running) {
        if (!running) return@LaunchedEffect
        var last = 0L
        while (isActive) {
            withFrameNanos { t ->
                if (last != 0L) cb(((t - last) / 1e9f).coerceAtMost(1f / 30f))
                last = t
            }
        }
    }
}

enum class Phase { READY, PLAYING, OVER }

/** The square-ish game area: as big as fits under the header, with a glass background. */
@Composable
fun ColumnScope.Playfield(
    aspect: Float = 1f,
    modifier: Modifier = Modifier,
    content: @Composable BoxScope.() -> Unit,
) {
    Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
        Box(modifier.aspectRatio(aspect, matchHeightConstraintsFirst = true).glass(22.dp).clip(RoundedCornerShape(22.dp)),
            content = content)
    }
}

/**
 * Every pointer event on this element, hovering included (the Quest controller ray hovers
 * before it clicks). Positions come as 0…1 of the element's size. Only touch remembered
 * models in [handler]: it is set up once.
 */
fun Modifier.pointerAll(handler: (type: PointerEventType, x: Float, y: Float, pressed: Boolean) -> Unit): Modifier =
    pointerInput(Unit) {
        awaitPointerEventScope {
            while (true) {
                val e = awaitPointerEvent()
                val ch = e.changes.firstOrNull() ?: continue
                val w = size.width.coerceAtLeast(1).toFloat()
                val h = size.height.coerceAtLeast(1).toFloat()
                handler(e.type, ch.position.x / w, ch.position.y / h, ch.pressed)
            }
        }
    }

/** Base for game models: bump [frame] after a step so the Canvas that reads it redraws. */
open class GameModel {
    var frame by mutableIntStateOf(0)
    fun redraw() { frame++ }
}

/** A short buzz (controller rumble or phone haptic, whatever the device has). */
@Composable
fun rememberBuzz(): () -> Unit {
    val h = LocalHapticFeedback.current
    return remember(h) { { h.performHapticFeedback(HapticFeedbackType.LongPress) } }
}

/** Every game screen: back arrow, title in serif italic, an optional line under it, then the game. */
@Composable
fun GameFrame(
    title: String,
    onBack: () -> Unit,
    hint: String? = null,
    trailing: @Composable () -> Unit = {},
    content: @Composable ColumnScope.() -> Unit,
) {
    Column(
        Modifier.fillMaxSize().padding(horizontal = 24.dp, vertical = 14.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            BackArrow(onBack)
            Text(title, style = SerifItalic.copy(fontSize = 30.sp), color = Palette.text,
                modifier = Modifier.weight(1f).padding(start = 16.dp))
            trailing()
        }
        if (hint != null) Text(hint, color = Palette.secondary, fontSize = 14.sp, textAlign = TextAlign.Center,
            modifier = Modifier.padding(top = 4.dp))
        Spacer(Modifier.height(10.dp))
        content()
    }
}

/** Little lowercase status line ("you won!!!", "you lost."). */
@Composable
fun StatusLine(text: String, color: Color = Palette.text, size: Int = 22) {
    Text(text, style = SerifItalic.copy(fontSize = size.sp), color = color, textAlign = TextAlign.Center)
}

/** A glass pill button. */
@Composable
fun GameButton(text: String, modifier: Modifier = Modifier, color: Color = Palette.text, onClick: () -> Unit) {
    Box(
        modifier.height(52.dp).glass(26.dp).plop(onClick).padding(horizontal = 26.dp),
        contentAlignment = Alignment.Center,
    ) { Text(text, color = color, fontSize = 18.sp, fontWeight = FontWeight.SemiBold) }
}

/** A pad that reports press and release (for held buttons: pour, spin, thrust …). */
@Composable
fun HoldPad(label: String, modifier: Modifier = Modifier, size: Dp = 76.dp, onHold: (Boolean) -> Unit) {
    val cb by rememberUpdatedState(onHold)
    var down by remember { mutableStateOf(false) }
    Box(
        modifier.size(size).clip(RoundedCornerShape(size / 2))
            .background(if (down) Palette.glassBorder else Palette.glass)
            .pointerInput(Unit) {
                awaitEachGesture {
                    awaitFirstDown(requireUnconsumed = false)
                    down = true; cb(true)
                    do {
                        val ev = awaitPointerEvent()
                    } while (ev.changes.any { it.pressed })
                    down = false; cb(false)
                }
            },
        contentAlignment = Alignment.Center,
    ) { Text(label, fontSize = (size.value * 0.36f).sp, color = Palette.text, fontWeight = FontWeight.Bold) }
}

/** A pad that fires once per tap. */
@Composable
fun TapPad(label: String, modifier: Modifier = Modifier, size: Dp = 64.dp, onTap: () -> Unit) {
    val cb by rememberUpdatedState(onTap)
    Box(
        modifier.size(size).clip(RoundedCornerShape(size / 2)).background(Palette.glass)
            .pointerInput(Unit) { detectTapGestures(onPress = { cb() }) },
        contentAlignment = Alignment.Center,
    ) { Text(label, fontSize = (size.value * 0.36f).sp, color = Palette.text, fontWeight = FontWeight.Bold) }
}

/** End-of-round card: a line, the coins won and an "again" button. */
@Composable
fun RoundOver(title: String, coins: Int, detail: String? = null, again: () -> Unit) {
    Column(
        Modifier.glass(26.dp).padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        StatusLine(title, size = 28)
        if (coins > 0) CoinAmount(coins, size = 22.dp, color = Palette.goldLight)
        else StatusLine("no coins this time.", Palette.secondary, 16)
        if (detail != null) Text(detail, color = Palette.secondary, fontSize = 14.sp)
        GameButton("Again", onClick = again)
    }
}

/** Draws an emoji centred on [c], about [size] px tall. */
fun DrawScope.emoji(tm: TextMeasurer, e: String, c: Offset, size: Float) {
    val layout = tm.measure(e, TextStyle(fontSize = (size * 0.8f).toSp()))
    drawText(layout, topLeft = Offset(c.x - layout.size.width / 2f, c.y - layout.size.height / 2f))
}

/** Draws plain text centred on [c]. */
fun DrawScope.label(tm: TextMeasurer, s: String, c: Offset, size: Float, color: Color = Color.White, bold: Boolean = true) {
    val layout = tm.measure(s, TextStyle(fontSize = size.toSp(), color = color,
        fontWeight = if (bold) FontWeight.Bold else FontWeight.Normal))
    drawText(layout, topLeft = Offset(c.x - layout.size.width / 2f, c.y - layout.size.height / 2f))
}

/** Repeatable random numbers from a text seed (SplitMix64, like iOS `SeededRandom`). */
class SeededRandom(seed: String) : kotlin.random.Random() {
    private var state: Long = seed.fold(1469598103934665603L) { h, ch -> (h xor ch.code.toLong()) * 1099511628211L }
    override fun nextBits(bitCount: Int): Int = (nextLong() ushr (64 - bitCount)).toInt()
    override fun nextLong(): Long {
        state += -7046029254386353131L
        var z = state
        z = (z xor (z ushr 30)) * -4658895280553007687L
        z = (z xor (z ushr 27)) * -7723592293110705685L
        return z xor (z ushr 31)
    }
}
