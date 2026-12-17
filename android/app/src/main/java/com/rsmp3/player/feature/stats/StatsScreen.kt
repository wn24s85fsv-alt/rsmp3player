package com.rsmp3.player.feature.stats

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.data.AppleDate
import com.rsmp3.player.library.Library
import com.rsmp3.player.playback.PlayerController
import com.rsmp3.player.ui.components.BackArrow
import com.rsmp3.player.ui.components.glass
import com.rsmp3.player.ui.home.Artwork
import com.rsmp3.player.ui.theme.Palette
import java.text.DateFormat
import java.util.Date

/** "Your stats" (iOS: StatsView). */
@Composable
fun StatsScreen(onBack: () -> Unit, openPlayer: () -> Unit) {
    Stats.revision.collectAsState().value
    val playlists by Library.playlists.collectAsState()
    val d = Stats.data
    fun cover(playlist: String) = playlists.firstOrNull { it.name == playlist }?.cover

    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
        Column(
            Modifier.widthIn(max = 820.dp).fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                BackArrow(onBack)
                Column {
                    Text("Your stats", fontSize = 24.sp, fontWeight = FontWeight.Bold, color = Palette.text)
                    Text("Since " + DateFormat.getDateInstance(DateFormat.MEDIUM).format(Date(AppleDate.toMillis(d.since))), fontSize = 12.sp, color = Palette.secondary)
                }
            }

            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Tile("🎧", "Listening time", Stats.duration(d.listening), Modifier.weight(1f))
                Tile("▶️", "Plays", "${Stats.totalPlays}", Modifier.weight(1f))
                Tile("🎵", "Songs played", "${Stats.uniqueSongs}", Modifier.weight(1f))
                Tile("🔥", "Day streak", "${Stats.streak}", Modifier.weight(1f))
            }

            Card("⌛ App time") {
                ValueRow("On screen", Stats.duration(Stats.foregroundNow))
                ValueRow("Playing in background", Stats.duration(d.background))
                HorizontalDivider(color = Palette.glassBorder)
                ValueRow("Total", Stats.duration(Stats.foregroundNow + d.background), bold = true)
            }

            Card("📊 Last 7 days") {
                val days = Stats.lastSevenDays
                val max = maxOf(days.maxOf { it.second }, 1.0)
                Row(Modifier.fillMaxWidth().height(150.dp), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    days.forEachIndexed { i, (label, secs) ->
                        Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text(if (secs >= 60) "${(secs / 60).toInt()}m" else "", fontSize = 9.sp, color = Palette.secondary)
                            Box(Modifier.fillMaxWidth().height(maxOf(4.0, 110 * secs / max).dp)
                                .background(Palette.text.copy(alpha = if (i == days.lastIndex) 1f else 0.45f), RoundedCornerShape(5.dp)))
                            Text(label, fontSize = 11.sp, color = Palette.secondary)
                        }
                    }
                }
            }

            Card("🕐 When you listen") {
                Stats.peakHour?.let { Text("Mostly around %02d:00".format(it), fontWeight = FontWeight.SemiBold, color = Palette.text) }
                val maxH = maxOf(d.hourly.maxOrNull() ?: 0.0, 1.0)
                Row(Modifier.fillMaxWidth().height(60.dp), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                    for (h in 0 until 24) {
                        Box(Modifier.weight(1f).height(maxOf(2.0, 60 * d.hourly[h] / maxH).dp)
                            .background(Palette.text.copy(alpha = if (h == Stats.peakHour) 1f else 0.4f), RoundedCornerShape(2.dp)))
                    }
                }
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    listOf("0", "6", "12", "18", "23").forEach { Text(it, fontSize = 11.sp, color = Palette.secondary) }
                }
            }

            Card("⬆️ Most listened") {
                val top = Stats.topSongs.take(10)
                if (top.isEmpty()) Empty()
                top.forEachIndexed { i, s -> SongRow(i + 1, s.title, s.artist ?: s.playlist, cover(s.playlist), "${s.plays}×") }
            }

            Card("⬇️ Least listened") {
                val least = playlists.flatMap { pl ->
                    pl.tracks.map { t ->
                        val s = d.songs[t.key]
                        Triple(t, s, pl.name)
                    }
                }.sortedWith(compareBy({ it.second?.plays ?: 0 }, { it.second?.seconds ?: 0.0 })).take(10)
                if (least.isEmpty()) Empty()
                least.forEachIndexed { i, (t, s, pl) ->
                    val plays = s?.plays ?: 0
                    SongRow(i + 1, s?.title ?: t.title, pl, cover(pl), if (plays == 0) "never" else "$plays×")
                }
            }

            Card("💿 Most listened album") {
                val albums = Stats.topAlbums.take(5)
                if (albums.isEmpty()) Empty()
                albums.firstOrNull()?.let { first ->
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                        Artwork(cover(first.name), Modifier.size(64.dp), corner = 12)
                        Column {
                            Text(first.name, fontWeight = FontWeight.SemiBold, color = Palette.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text("${first.plays} plays · ${Stats.duration(first.seconds)}", fontSize = 12.sp, color = Palette.secondary)
                            first.topSong?.let { Text("Favourite: $it", fontSize = 12.sp, color = Palette.secondary, maxLines = 1) }
                        }
                    }
                }
                albums.drop(1).forEachIndexed { i, a -> ValueRow("${i + 2}. ${a.name}", "${a.plays}×") }
            }

            Card("👥 Top artists") {
                val artists = Stats.topArtists.take(5)
                if (artists.isEmpty()) Empty("Shows up once your songs have artist tags.")
                artists.forEachIndexed { i, a -> ValueRow("${i + 1}. ${a.name}", "${a.plays}× · ${Stats.duration(a.seconds)}") }
            }

            Card("📚 Top playlists") {
                val lists = Stats.topPlaylists.take(5)
                if (lists.isEmpty()) Empty()
                lists.forEachIndexed { i, a -> ValueRow("${i + 1}. ${a.name}", "${a.plays}× · ${Stats.duration(a.seconds)}") }
            }

            Card("⏭️ Most skipped") {
                val skipped = Stats.mostSkipped.take(5)
                if (skipped.isEmpty()) Empty("No skips yet.")
                skipped.forEachIndexed { i, s -> ValueRow("${i + 1}. ${s.title}", "${s.skips} skips") }
            }

            Card("✨ Forgotten favourites") {
                val forgotten = Stats.forgottenFavourites.take(5)
                if (forgotten.isEmpty()) Empty("Songs you played a lot but haven't heard in 2 weeks show up here. Tap one to play it.")
                forgotten.forEach { s ->
                    Row(
                        Modifier.fillMaxWidth().clickable {
                            val pl = playlists.firstOrNull { p -> p.tracks.any { it.key == s.id } } ?: return@clickable
                            PlayerController.play(pl, pl.tracks.indexOfFirst { it.key == s.id })
                            openPlayer()
                        },
                        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        Artwork(cover(s.playlist), Modifier.size(36.dp), corner = 6)
                        Column(Modifier.weight(1f)) {
                            Text(s.title, color = Palette.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            val days = s.lastPlayed?.let { ((AppleDate.now() - it) / 86_400).toInt() }
                            Text(if (days == null) "${s.plays} plays" else "${s.plays} plays · last heard $days days ago", fontSize = 12.sp, color = Palette.secondary)
                        }
                        Text("▶", color = Palette.text)
                    }
                }
            }
            Spacer(Modifier.height(20.dp))
        }
    }
}

@Composable
private fun Tile(icon: String, title: String, value: String, modifier: Modifier) {
    Column(modifier.glass(18.dp).padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(icon, fontSize = 14.sp)
        Text(value, fontSize = 22.sp, fontWeight = FontWeight.Bold, color = Palette.text, maxLines = 1)
        Text(title, fontSize = 12.sp, color = Palette.secondary)
    }
}

@Composable
private fun Card(title: String, content: @Composable () -> Unit) {
    Column(Modifier.fillMaxWidth().glass(20.dp).padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text(title, fontWeight = FontWeight.SemiBold, fontSize = 17.sp, color = Palette.text)
        content()
    }
}

@Composable
private fun ValueRow(label: String, value: String, bold: Boolean = false) {
    Row(Modifier.fillMaxWidth()) {
        Text(label, color = Palette.text, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f),
            fontWeight = if (bold) FontWeight.SemiBold else FontWeight.Normal, fontSize = 15.sp)
        Text(value, color = Palette.secondary, fontSize = 15.sp)
    }
}

@Composable
private fun SongRow(rank: Int, title: String, subtitle: String, cover: Any?, value: String) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Text("$rank", fontSize = 13.sp, color = Palette.secondary, modifier = Modifier.width(22.dp))
        Artwork(cover, Modifier.size(36.dp), corner = 6)
        Column(Modifier.weight(1f)) {
            Text(title, color = Palette.text, maxLines = 1, overflow = TextOverflow.Ellipsis, fontSize = 15.sp)
            Text(subtitle, color = Palette.secondary, maxLines = 1, overflow = TextOverflow.Ellipsis, fontSize = 12.sp)
        }
        Text(value, color = Palette.secondary, fontSize = 15.sp)
    }
}

@Composable
private fun Empty(text: String = "Nothing yet. Keep listening.") {
    Text(text, fontSize = 12.sp, color = Palette.secondary)
}
