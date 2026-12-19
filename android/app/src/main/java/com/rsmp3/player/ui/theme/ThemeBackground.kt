package com.rsmp3.player.ui.theme

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import coil.compose.AsyncImage

/** Full-screen background for the current theme (iOS: `ThemeBackground`). [artwork] = playing song's cover. */
@Composable
fun ThemeBackground(artwork: Any?) {
    // See-through draws nothing, so the window stays empty and the room shows through it
    if (ThemeStore.theme == AppTheme.SEE_THROUGH) return
    Box(Modifier.fillMaxSize().background(Color.Black).clipToBounds()) {
        when (ThemeStore.theme) {
            AppTheme.OLED, AppTheme.SEE_THROUGH -> Unit
            AppTheme.LIQUID_GLASS -> {
                val tint = ThemeStore.glassTint
                val hasArt = artwork != null && !(artwork is ByteArray && artwork.isEmpty())
                if (hasArt) {
                    AsyncImage(model = artwork, contentDescription = null, contentScale = ContentScale.Crop,
                        modifier = Modifier.fillMaxSize().blur(70.dp).alpha(0.85f))
                    if (tint != null) Box(Modifier.fillMaxSize().background(tint.copy(alpha = 0.3f)))
                    Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.2f)))
                } else if (tint != null) {
                    Blobs(tint, tint.copy(alpha = 0.55f), tint.copy(alpha = 0.8f), 0.8f)
                } else {
                    Blobs(Color(0xFF5856D6), Color(0xFF30B0C7), Color(0xFFAF52DE), 0.75f)
                }
            }
            AppTheme.IMAGE -> {
                ThemeStore.backgroundImage?.let {
                    Image(it, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
                    Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.35f)))
                }
            }
        }
    }
}

/** Three big blurred circles, like the iOS Liquid Glass background without a song. */
@Composable
private fun Blobs(a: Color, b: Color, c: Color, opacity: Float) {
    BoxWithConstraints(Modifier.fillMaxSize().blur(90.dp).alpha(opacity), contentAlignment = Alignment.Center) {
        // iOS places them for a tall phone; the Quest window is wide, so turn the layout sideways
        val wide = maxWidth > maxHeight
        val k = (minOf(maxWidth, maxHeight).value / 420f).coerceIn(0.8f, 2f)
        fun at(x: Int, y: Int) = if (wide) Pair(y.dp * k, x.dp * k) else Pair(x.dp * k, y.dp * k)
        at(-140, -260).let { Blob(a, 440.dp * k, it.first, it.second) }
        at(170, 40).let { Blob(b, 380.dp * k, it.first, it.second) }
        at(-100, 330).let { Blob(c, 360.dp * k, it.first, it.second) }
    }
}

@Composable
private fun Blob(color: Color, size: Dp, x: Dp, y: Dp) {
    Box(Modifier.offset(x, y).size(size).background(color, CircleShape))
}
