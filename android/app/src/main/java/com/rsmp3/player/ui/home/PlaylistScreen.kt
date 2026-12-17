package com.rsmp3.player.ui.home

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Shuffle
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.library.Library
import com.rsmp3.player.playback.PlayerController
import com.rsmp3.player.ui.components.BackArrow
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.theme.Palette

@Composable
fun PlaylistScreen(name: String, onBack: () -> Unit, openPlayer: () -> Unit) {
    val playlists by Library.playlists.collectAsState()
    val favourites by Library.favourites.collectAsState()
    val now by PlayerController.state.collectAsState()
    val playlist = playlists.firstOrNull { it.name == name }

    Row(Modifier.fillMaxSize().padding(24.dp)) {
        // left: cover and buttons (the Quest window is wide, so side by side reads best)
        Column(Modifier.width(280.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            BackArrow(onBack)
            Artwork(playlist?.cover, Modifier.size(280.dp), corner = 22)
            Text(name, fontSize = 28.sp, fontWeight = FontWeight.Bold, color = Palette.text, maxLines = 2, overflow = TextOverflow.Ellipsis)
            Text("${playlist?.tracks?.size ?: 0} songs", color = Palette.secondary)
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                PillButton(Icons.Filled.PlayArrow, "Play", Palette.accent) {
                    playlist?.let { PlayerController.play(it, 0); openPlayer() }
                }
                PillButton(Icons.Filled.Shuffle, "Shuffle", Color(0x33FFFFFF)) {
                    playlist?.let { PlayerController.play(it, shuffled = true); openPlayer() }
                }
            }
        }
        Spacer(Modifier.width(28.dp))
        LazyColumn(Modifier.weight(1f), contentPadding = PaddingValues(vertical = 8.dp)) {
            val tracks = playlist?.tracks ?: emptyList()
            itemsIndexed(tracks, key = { _, t -> t.key }) { i, track ->
                val playing = now.key == track.key
                Row(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                        .background(if (playing) Color(0x1AFFFFFF) else Color.Transparent)
                        .plop { playlist?.let { PlayerController.play(it, i) } }
                        .padding(horizontal = 14.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text("${i + 1}", color = Palette.secondary, fontSize = 14.sp, modifier = Modifier.width(34.dp))
                    Text(track.title, color = if (playing) Palette.accent else Palette.text, fontSize = 17.sp,
                        maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                    val fav = track.key in favourites
                    Box(Modifier.size(40.dp).plop { Library.toggleFavourite(track) }, contentAlignment = Alignment.Center) {
                        Icon(if (fav) Icons.Filled.Favorite else Icons.Filled.FavoriteBorder, contentDescription = "Favourite",
                            tint = if (fav) Palette.accent else Palette.secondary)
                    }
                }
            }
        }
    }
}

@Composable
fun PillButton(icon: ImageVector, label: String, color: Color, onClick: () -> Unit) {
    Row(
        Modifier.clip(RoundedCornerShape(50)).background(color).plop(onClick).padding(horizontal = 20.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Icon(icon, contentDescription = null, tint = Color.White)
        Text(label, color = Color.White, fontWeight = FontWeight.SemiBold)
    }
}
