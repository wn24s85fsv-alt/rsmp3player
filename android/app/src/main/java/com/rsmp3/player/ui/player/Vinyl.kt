package com.rsmp3.player.ui.player

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.dp
import com.rsmp3.player.ui.home.Artwork

/** Vinyl mode (iOS: `VinylView`): the cover is the label of a record that spins at 33⅓ rpm while playing. */
@Composable
fun VinylRecord(cover: Any?, playing: Boolean, modifier: Modifier = Modifier) {
    var angle by remember { mutableFloatStateOf(0f) }
    LaunchedEffect(playing) {
        if (!playing) return@LaunchedEffect
        var last = withFrameNanos { it }
        while (true) {
            withFrameNanos { now ->
                angle = (angle + (now - last) / 1e9f * 200f) % 360f
                last = now
            }
        }
    }
    BoxWithConstraints(modifier.aspectRatio(1f), contentAlignment = Alignment.Center) {
        val size = minOf(maxWidth, maxHeight)
        Box(Modifier.size(size).rotate(angle), contentAlignment = Alignment.Center) {
            Canvas(Modifier.fillMaxSize()) {
                val r = this.size.minDimension / 2
                drawCircle(Color(0xFF0F0F0F))
                for (i in 0 until 22) {
                    drawCircle(Color.White.copy(alpha = if (i % 3 == 0) 0.07f else 0.035f),
                        radius = r * (1f - 2f * (0.04f + i * 0.0135f)), style = Stroke(0.8.dp.toPx()))
                }
                drawCircle(Brush.sweepGradient(listOf(
                    Color.Transparent, Color.White.copy(alpha = 0.10f), Color.Transparent,
                    Color.Transparent, Color.White.copy(alpha = 0.07f), Color.Transparent, Color.Transparent,
                )))
            }
            Artwork(cover, Modifier.size(size * 0.42f).clip(CircleShape).border(2.dp, Color.Black.copy(alpha = 0.5f), CircleShape), corner = 1000)
            Box(Modifier.size(size * 0.03f).clip(CircleShape).border(size * 0.015f, Color(0xFFD9D9D9), CircleShape))
        }
    }
}
