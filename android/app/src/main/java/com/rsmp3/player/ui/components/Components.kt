package com.rsmp3.player.ui.components

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Accessible
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.economy.Economy
import com.rsmp3.player.ui.theme.Palette
import java.text.NumberFormat
import kotlin.math.cos
import kotlin.math.sin

/**
 * Reads the economy inside a composable and recomposes when it changes:
 * `val eco = rememberEconomy(); Text("${eco.balance}")`.
 */
@Composable
fun rememberEconomy(): Economy {
    Economy.revision.collectAsState().value
    return Economy
}

/** Dark glass card (iOS: `.themedSurface(cornerRadius:)`). */
fun Modifier.glass(corner: Dp = 20.dp): Modifier = this
    .clip(RoundedCornerShape(corner))
    .background(Palette.glass)
    .border(BorderStroke(1.dp, Palette.glassBorder), RoundedCornerShape(corner))

/**
 * A press that "plops" (iOS: `PlopButtonStyle`). It also lights up a bit when the Quest
 * controller ray or a hand points at it, so you can see what you are about to press.
 */
fun Modifier.plop(onClick: () -> Unit): Modifier = this.then(PlopModifier(onClick))

@Composable
private fun PlopModifierImpl(onClick: () -> Unit): Modifier {
    val source = remember { MutableInteractionSource() }
    val pressed by source.collectIsPressedAsState()
    val hovered by source.collectIsHoveredAsState()
    val scale by animateFloatAsState(if (pressed) 0.92f else if (hovered) 1.03f else 1f, label = "plop")
    return Modifier
        .scale(scale)
        .clickable(interactionSource = source, indication = null, onClick = onClick)
}

private fun PlopModifier(onClick: () -> Unit): Modifier = Modifier.composed { PlopModifierImpl(onClick) }

/** The back arrow at the top left of every screen. */
@Composable
fun BackArrow(onBack: () -> Unit, modifier: Modifier = Modifier) {
    Box(
        modifier.size(48.dp).glass(24.dp).plop(onBack),
        contentAlignment = Alignment.Center,
    ) {
        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back", tint = Palette.text)
    }
}

/** The golden ♿ coin. Every coin in the app is this one, never a 🪙 emoji. */
@Composable
fun CoinIcon(size: Dp = 18.dp, modifier: Modifier = Modifier) {
    Box(modifier.size(size), contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            val r = this.size.minDimension / 2
            drawCircle(Brush.sweepGradient(listOf(Palette.goldLight, Palette.gold, Palette.goldDark, Palette.gold, Palette.goldLight, Palette.gold, Palette.goldDark, Palette.gold, Palette.goldLight)))
            drawCircle(Brush.radialGradient(listOf(Color.White.copy(alpha = 0.45f), Color.Transparent), center = Offset(r * 0.6f, r * 0.5f), radius = r * 1.2f))
            drawCircle(Brush.linearGradient(listOf(Palette.goldLight, Palette.goldDark)), radius = r - r * 0.035f, style = Stroke(r * 0.14f))
            for (i in 0 until 44) {
                val a = i / 44.0 * 2 * Math.PI
                drawCircle(Palette.goldDark.copy(alpha = 0.45f), radius = r * 0.022f,
                    center = Offset(center.x + (r * 0.77f * sin(a)).toFloat(), center.y - (r * 0.77f * cos(a)).toFloat()))
            }
        }
        Icon(Icons.Filled.Accessible, contentDescription = "♿ coin", tint = Palette.goldDark, modifier = Modifier.size(size * 0.55f))
    }
}

/** "1,234 (coin)" */
@Composable
fun CoinAmount(amount: Int, modifier: Modifier = Modifier, size: Dp = 16.dp, color: Color = Palette.text) =
    CoinAmount(amount.toLong(), modifier, size, color)

@Composable
fun CoinAmount(amount: Long, modifier: Modifier = Modifier, size: Dp = 16.dp, color: Color = Palette.text) {
    Row(modifier, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(NumberFormat.getIntegerInstance().format(amount), color = color, fontWeight = FontWeight.SemiBold, fontSize = (size.value * 1.05f).sp)
        CoinIcon(size)
    }
}

/** A row with a back arrow and a title, used at the top of screens. */
@Composable
fun ScreenHeader(title: String, onBack: () -> Unit, trailing: @Composable () -> Unit = {}) {
    Row(Modifier.padding(horizontal = 20.dp, vertical = 16.dp), verticalAlignment = Alignment.CenterVertically) {
        BackArrow(onBack)
        Spacer(Modifier.width(16.dp))
        Text(title, fontSize = 26.sp, fontWeight = FontWeight.Bold, color = Palette.text, modifier = Modifier.weight(1f))
        trailing()
    }
}
