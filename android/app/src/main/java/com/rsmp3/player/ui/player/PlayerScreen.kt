package com.rsmp3.player.ui.player

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Repeat
import androidx.compose.material.icons.filled.RepeatOne
import androidx.compose.material.icons.filled.Shuffle
import androidx.compose.material.icons.filled.SkipNext
import androidx.compose.material.icons.filled.SkipPrevious
import androidx.compose.material3.Icon
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.media3.common.Player
import com.rsmp3.player.library.Library
import com.rsmp3.player.playback.NowPlaying
import com.rsmp3.player.playback.PlayerController
import com.rsmp3.player.ui.components.BackArrow
import com.rsmp3.player.ui.components.glass
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.home.Artwork
import com.rsmp3.player.ui.theme.Palette
import com.rsmp3.player.ui.theme.ThemeStore
import kotlinx.coroutines.delay

/** The cover to show: the picture inside the song, else the playlist cover. */
fun NowPlaying.cover(): Any? = artworkData ?: artworkUri

/** Current position, updated twice a second while this is on screen. */
@Composable
fun rememberPosition(): Long {
    var pos by remember { mutableLongStateOf(PlayerController.positionMs()) }
    LaunchedEffect(Unit) {
        while (true) { pos = PlayerController.positionMs(); delay(500) }
    }
    return pos
}

fun formatTime(ms: Long): String {
    val s = (ms / 1000).coerceAtLeast(0)
    return "%d:%02d".format(s / 60, s % 60)
}

@Composable
fun PlayerScreen(onBack: () -> Unit) {
    val now by PlayerController.state.collectAsState()
    val favourites by Library.favourites.collectAsState()
    val position = rememberPosition()
    var dragging by remember { mutableStateOf<Float?>(null) }

    Row(Modifier.fillMaxSize().padding(28.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.fillMaxSize().weight(1f)) {
            BackArrow(onBack)
            Spacer(Modifier.height(12.dp))
            Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                if (ThemeStore.vinyl) VinylRecord(now.cover(), now.isPlaying, Modifier.fillMaxSize(0.92f))
                else Artwork(now.cover(), Modifier.fillMaxSize(0.92f).clip(androidx.compose.foundation.shape.RoundedCornerShape(24.dp)), corner = 24)
            }
        }
        Spacer(Modifier.width(36.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(18.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(now.title.ifEmpty { "nothing playing" }, fontSize = 30.sp, fontWeight = FontWeight.Bold, color = Palette.text,
                        maxLines = 2, overflow = TextOverflow.Ellipsis)
                    Text(now.artist ?: now.playlist ?: "", fontSize = 18.sp, color = Palette.secondary, maxLines = 1)
                }
                val key = now.key
                if (key != null) {
                    val fav = key in favourites
                    Control(if (fav) Icons.Filled.Favorite else Icons.Filled.FavoriteBorder, "Favourite", 52.dp,
                        tint = if (fav) Palette.accent else Palette.secondary) {
                        Library.playlist(now.playlist ?: "")?.tracks?.firstOrNull { it.key == key }?.let(Library::toggleFavourite)
                    }
                }
            }

            val duration = now.durationMs.coerceAtLeast(1)
            Column {
                Slider(
                    value = dragging ?: (position.toFloat() / duration).coerceIn(0f, 1f),
                    onValueChange = { dragging = it },
                    onValueChangeFinished = { dragging?.let { PlayerController.seekTo((it * duration).toLong()) }; dragging = null },
                    colors = SliderDefaults.colors(thumbColor = Color.White, activeTrackColor = Color.White, inactiveTrackColor = Color(0x40FFFFFF)),
                )
                Row {
                    Text(formatTime(dragging?.let { (it * duration).toLong() } ?: position), color = Palette.secondary, fontSize = 13.sp, modifier = Modifier.weight(1f))
                    Text("-" + formatTime(now.durationMs - position), color = Palette.secondary, fontSize = 13.sp)
                }
            }

            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceEvenly, verticalAlignment = Alignment.CenterVertically) {
                Control(Icons.Filled.Shuffle, "Shuffle", 52.dp, tint = if (now.shuffle) Palette.accent else Palette.secondary) { PlayerController.toggleShuffle() }
                Control(Icons.Filled.SkipPrevious, "Previous", 64.dp) { PlayerController.previous() }
                Box(
                    Modifier.size(86.dp).clip(CircleShape).background(Color.White).plop { PlayerController.togglePlayPause() },
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(if (now.isPlaying) Icons.Filled.Pause else Icons.Filled.PlayArrow, contentDescription = "Play or pause",
                        tint = Color.Black, modifier = Modifier.size(48.dp))
                }
                Control(Icons.Filled.SkipNext, "Next", 64.dp) { PlayerController.next() }
                Control(
                    if (now.repeat == Player.REPEAT_MODE_ONE) Icons.Filled.RepeatOne else Icons.Filled.Repeat, "Repeat", 52.dp,
                    tint = if (now.repeat == Player.REPEAT_MODE_OFF) Palette.secondary else Palette.accent,
                ) { PlayerController.cycleRepeat() }
            }
        }
    }
}

@Composable
fun Control(icon: ImageVector, label: String, size: Dp, tint: Color = Palette.text, onClick: () -> Unit) {
    Box(Modifier.size(size).clip(CircleShape).plop(onClick), contentAlignment = Alignment.Center) {
        Icon(icon, contentDescription = label, tint = tint, modifier = Modifier.size(size * 0.6f))
    }
}

/** The bar at the bottom of the music screens. Tap it to open the full player. */
@Composable
fun MiniPlayer(onOpen: () -> Unit) {
    val now by PlayerController.state.collectAsState()
    Row(
        Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 12.dp).glass(22.dp).plop(onOpen).padding(10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Artwork(now.cover(), Modifier.size(54.dp), corner = 12)
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Text(now.title, color = Palette.text, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(now.artist ?: now.playlist ?: "", color = Palette.secondary, fontSize = 13.sp, maxLines = 1)
        }
        Control(Icons.Filled.SkipPrevious, "Previous", 48.dp) { PlayerController.previous() }
        Control(if (now.isPlaying) Icons.Filled.Pause else Icons.Filled.PlayArrow, "Play or pause", 54.dp) { PlayerController.togglePlayPause() }
        Control(Icons.Filled.SkipNext, "Next", 48.dp) { PlayerController.next() }
    }
}
