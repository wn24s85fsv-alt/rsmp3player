package com.rsmp3.player.feature.stats

import android.net.Uri
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.library.Library
import com.rsmp3.player.library.Playlist
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.home.Artwork
import kotlinx.coroutines.delay
import java.text.NumberFormat
import java.text.SimpleDateFormat
import java.util.Locale
import kotlin.math.cos
import kotlin.math.sin

// Port of Wrapped.swift: a story of your month in music.

data class WrappedSong(val id: String, val title: String, val artist: String?, val playlist: String, val plays: Int, val seconds: Double, val cover: Uri?)
data class Personality(val title: String, val emoji: String, val line: String)

data class WrappedData(
    val monthKey: String,
    val monthName: String,
    val year: String,
    val minutes: Int,
    val daysListened: Int,
    val busiestDay: java.util.Date?,
    val busiestMinutes: Int,
    val topSongs: List<WrappedSong>,
    val topAlbum: Triple<String, Int, Uri?>?,
    val topArtist: Pair<String, Int>?,
    val hourly: List<Double>,
    val peakHour: Int?,
    val mostSkipped: Pair<String, Int>?,
    val uniqueSongs: Int,
    val personality: Personality,
) {
    val isEmpty get() = minutes < 1 && topSongs.isEmpty()

    companion object {
        fun availableMonths(): List<String> {
            val keys = (Stats.data.monthly?.keys ?: emptySet()).toMutableSet()
            Stats.data.daily.keys.forEach { keys += it.take(7) }
            keys += Stats.monthKey()
            return keys.sortedDescending()
        }

        fun make(month: String, playlists: List<Playlist>): WrappedData {
            val d = Stats.data
            val monthDate = runCatching { SimpleDateFormat("yyyy-MM", Locale.US).parse(month) }.getOrNull() ?: java.util.Date()
            fun cover(pl: String) = playlists.firstOrNull { it.name == pl }?.cover

            val days = d.daily.filter { it.key.startsWith(month) && it.value >= 1 }
            val totalSeconds = days.values.sum()
            val busiest = days.maxByOrNull { it.value }

            val monthSongs = d.monthly?.get(month) ?: emptyMap()
            val songs = monthSongs.filter { it.value.plays > 0 }.map { (key, m) ->
                val info = d.songs[key]
                val pl = info?.playlist ?: key.substringBefore('/')
                WrappedSong(key, info?.title ?: key, info?.artist, pl, m.plays, m.seconds, cover(pl))
            }.sortedWith(compareByDescending<WrappedSong> { it.plays }.thenByDescending { it.seconds })

            val albums = mutableMapOf<String, Int>(); val albumPlaylist = mutableMapOf<String, String>(); val artists = mutableMapOf<String, Int>()
            for (s in songs) {
                val album = d.songs[s.id]?.album ?: s.playlist
                albums[album] = (albums[album] ?: 0) + s.plays
                albumPlaylist[album] = s.playlist
                s.artist?.let { artists[it] = (artists[it] ?: 0) + s.plays }
            }
            val album = albums.maxByOrNull { it.value }
            val artist = artists.maxByOrNull { it.value }

            val hourly = d.monthlyHourly?.get(month)?.takeIf { it.size == 24 } ?: List(24) { 0.0 }
            val peakValue = hourly.max()
            val peak = if (peakValue > 0) hourly.indexOf(peakValue) else null

            val skipped = monthSongs.filter { it.value.skips > 0 }.maxByOrNull { it.value.skips }
                ?.let { (d.songs[it.key]?.title ?: it.key) to it.value.skips }

            val totalPlays = songs.sumOf { it.plays }
            val top = songs.firstOrNull()
            val personality = when {
                top != null && totalPlays >= 10 && top.plays.toDouble() / totalPlays > 0.3 ->
                    Personality("The Loyalist", "🔁", "You found your song and you stayed. ${top.plays} times.")
                songs.size >= 40 -> Personality("The Explorer", "🧭", "${songs.size} different songs. You don't stay in one place.")
                peak != null && (peak < 5 || peak >= 22) -> Personality("The Night Owl", "🦉", "Your music sounds best when everyone else is asleep.")
                peak != null && peak < 10 -> Personality("The Early Riser", "🌅", "You start your days with a soundtrack.")
                peak != null && peak >= 17 -> Personality("Golden Hour", "🌇", "Evenings are when your music comes alive.")
                else -> Personality("The Daydreamer", "☁️", "Your days run on music.")
            }

            return WrappedData(
                monthKey = month,
                monthName = SimpleDateFormat("MMMM", Locale.getDefault()).format(monthDate),
                year = SimpleDateFormat("yyyy", Locale.getDefault()).format(monthDate),
                minutes = (totalSeconds / 60).toInt(),
                daysListened = days.size,
                busiestDay = busiest?.let { runCatching { SimpleDateFormat("yyyy-MM-dd", Locale.US).parse(it.key) }.getOrNull() },
                busiestMinutes = ((busiest?.value ?: 0.0) / 60).toInt(),
                topSongs = songs.take(5),
                topAlbum = album?.let { Triple(it.key, it.value, cover(albumPlaylist[it.key] ?: it.key)) },
                topArtist = artist?.let { it.key to it.value },
                hourly = hourly,
                peakHour = peak,
                mostSkipped = skipped,
                uniqueSongs = songs.size,
                personality = personality,
            )
        }
    }
}

private enum class Slide { INTRO, MINUTES, TOP_SONG, TOP_FIVE, ALBUM, ARTIST, BUSIEST_DAY, CLOCK, PERSONALITY, SKIPPED, SUMMARY, EMPTY }

private fun c(r: Double, g: Double, b: Double) = Color(r.toFloat(), g.toFloat(), b.toFloat())

private fun palette(s: Slide): List<Color> = when (s) {
    Slide.INTRO -> listOf(c(0.95, 0.2, 0.45), c(1.0, 0.55, 0.1), c(0.5, 0.1, 0.9))
    Slide.MINUTES -> listOf(c(0.12, 0.85, 0.4), c(0.75, 1.0, 0.2), c(0.0, 0.45, 0.35))
    Slide.TOP_SONG -> listOf(c(0.98, 0.3, 0.2), c(1.0, 0.75, 0.3), c(0.7, 0.05, 0.3))
    Slide.TOP_FIVE -> listOf(c(0.3, 0.3, 1.0), c(0.9, 0.3, 0.9), c(0.1, 0.1, 0.4))
    Slide.ALBUM -> listOf(c(1.0, 0.85, 0.1), c(1.0, 0.45, 0.0), c(0.6, 0.3, 0.0))
    Slide.ARTIST -> listOf(c(0.0, 0.7, 0.9), c(0.4, 0.2, 1.0), c(0.0, 0.3, 0.5))
    Slide.BUSIEST_DAY -> listOf(c(1.0, 0.4, 0.6), c(1.0, 0.75, 0.8), c(0.6, 0.1, 0.4))
    Slide.CLOCK -> listOf(c(0.1, 0.1, 0.35), c(0.4, 0.2, 0.8), c(0.95, 0.6, 0.2))
    Slide.PERSONALITY -> listOf(c(0.7, 1.0, 0.3), c(0.1, 0.8, 0.6), c(0.1, 0.3, 0.2))
    Slide.SKIPPED -> listOf(c(0.9, 0.1, 0.1), c(0.3, 0.0, 0.0), c(1.0, 0.4, 0.2))
    Slide.SUMMARY, Slide.EMPTY -> listOf(c(0.95, 0.25, 0.5), c(0.45, 0.2, 0.95), c(1.0, 0.6, 0.2))
}

private const val SLIDE_MS = 6_500L

/** RSMP3 Wrapped (opened from the glowing ❤️ on the home screen). Tap right = next, left = back. */
@Composable
fun WrappedScreen(onClose: () -> Unit) {
    val playlists by Library.playlists.collectAsState()
    var month by remember { mutableStateOf(Stats.monthKey()) }
    val data = remember(month, playlists) { WrappedData.make(month, playlists) }
    val slides = remember(data) {
        if (data.isEmpty) listOf(Slide.INTRO, Slide.EMPTY) else buildList {
            add(Slide.INTRO); add(Slide.MINUTES)
            if (data.topSongs.isNotEmpty()) add(Slide.TOP_SONG)
            if (data.topSongs.size >= 3) add(Slide.TOP_FIVE)
            if (data.topAlbum != null) add(Slide.ALBUM)
            if (data.topArtist != null) add(Slide.ARTIST)
            if (data.busiestDay != null) add(Slide.BUSIEST_DAY)
            if (data.peakHour != null) add(Slide.CLOCK)
            add(Slide.PERSONALITY)
            if (data.mostSkipped != null) add(Slide.SKIPPED)
            add(Slide.SUMMARY)
        }
    }
    var index by remember { mutableIntStateOf(0) }
    var progress by remember { mutableFloatStateOf(0f) }
    val current = slides[index.coerceAtMost(slides.lastIndex)]

    LaunchedEffect(index, month) {
        progress = 0f
        if (current == Slide.SUMMARY) { progress = 1f; return@LaunchedEffect }
        val steps = (SLIDE_MS / 50).toInt()
        repeat(steps) { delay(50); progress = (it + 1f) / steps }
        if (index < slides.lastIndex) index++
    }

    BoxWithConstraints(Modifier.fillMaxSize().background(Color.Black)) {
        val width = constraints.maxWidth
        AnimatedContent(targetState = index to month, transitionSpec = { fadeIn(tween(450)) togetherWith fadeOut(tween(450)) }, label = "slide") { (i, _) ->
            val slide = slides[i.coerceAtMost(slides.lastIndex)]
            Box(
                Modifier.fillMaxSize().pointerInput(slides) {
                    detectTapGestures { pos ->
                        if (pos.x < width * 0.3f) { if (index > 0) index-- else progress = 0f }
                        else if (index < slides.lastIndex) index++
                    }
                },
            ) {
                SlideBackground(palette(slide))
                Box(Modifier.fillMaxSize().padding(top = 70.dp), contentAlignment = Alignment.Center) {
                    Box(Modifier.widthIn(max = 640.dp).fillMaxHeight()) {
                        SlideContent(slide, data) { month = it; index = 0 }
                    }
                }
            }
        }
        // progress bars + back arrow
        Column(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                slides.indices.forEach { i ->
                    val fill = when { i < index -> 1f; i == index -> progress; else -> 0f }
                    Box(Modifier.weight(1f).height(3.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.3f))) {
                        Box(Modifier.fillMaxWidth(fill).height(3.dp).background(Color.White))
                    }
                }
            }
            Box(Modifier.size(48.dp).clip(CircleShape).background(Color.Black.copy(alpha = 0.25f)).plop(onClose), contentAlignment = Alignment.Center) {
                Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back", tint = Color.White)
            }
        }
    }
}

@Composable
private fun SlideBackground(p: List<Color>) {
    val t by rememberInfiniteTransition(label = "bg").animateFloat(0f, 1000f, infiniteRepeatable(tween(1_000_000)), label = "t")
    BoxWithConstraints(Modifier.fillMaxSize().background(p[2])) {
        val w = maxWidth; val h = maxHeight
        Box(Modifier.fillMaxSize().blur(60.dp)) {
            Box(Modifier.align(Alignment.Center).offset(w * (cos(t * 0.35f) * 0.3f - 0.2f), h * (sin(t * 0.3f) * 0.15f - 0.25f))
                .size(w * 1.1f).background(p[0], CircleShape))
            Box(Modifier.align(Alignment.Center).offset(w * (sin(t * 0.4f + 1) * 0.3f + 0.25f), h * (cos(t * 0.33f + 2) * 0.15f + 0.25f))
                .size(w * 0.9f).background(p[1], CircleShape))
        }
    }
}

/** Fades and slides content in after [delayMs], so slides build up step by step. */
@Composable
private fun Reveal(delayMs: Int, content: @Composable () -> Unit) {
    val a = remember { Animatable(0f) }
    LaunchedEffect(Unit) { delay(delayMs.toLong()); a.animateTo(1f, spring(dampingRatio = 0.75f, stiffness = 120f)) }
    Box(Modifier.graphicsLayer { alpha = a.value.coerceIn(0f, 1f); translationY = (1 - a.value) * 24 * density }) { content() }
}

@Composable
private fun BigTitle(text: String, size: Int = 44, center: Boolean = false) =
    Text(text, fontSize = size.sp, fontWeight = FontWeight.Black, color = Color.White, letterSpacing = (-1).sp, lineHeight = (size * 1.05).sp,
        textAlign = if (center) TextAlign.Center else TextAlign.Start)

@Composable
private fun Caption(text: String, center: Boolean = false) =
    Text(text, fontSize = 19.sp, fontWeight = FontWeight.SemiBold, color = Color.White.copy(alpha = 0.9f), textAlign = if (center) TextAlign.Center else TextAlign.Start)

@Composable
private fun Cover(uri: Uri?, size: Dp) = Artwork(uri, Modifier.size(size), corner = (size.value * 0.08f).toInt())

private val fmt get() = NumberFormat.getIntegerInstance()

@Composable
private fun LeftColumn(content: @Composable () -> Unit) {
    Column(Modifier.fillMaxSize().padding(28.dp), verticalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterVertically)) { content() }
}

@Composable
private fun CenterColumn(content: @Composable () -> Unit) {
    Column(Modifier.fillMaxSize().padding(28.dp), horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(20.dp, Alignment.CenterVertically)) { content() }
}

@Composable
private fun SlideContent(slide: Slide, d: WrappedData, selectMonth: (String) -> Unit) {
    when (slide) {
        Slide.INTRO -> {
            val pulse by rememberInfiniteTransition(label = "pulse").animateFloat(0.95f, 1.12f, infiniteRepeatable(tween(1100), RepeatMode.Reverse), label = "p")
            val months = remember { WrappedData.availableMonths() }
            LeftColumn {
                Reveal(100) { Text("❤️", fontSize = 64.sp, modifier = Modifier.scale(pulse)) }
                Reveal(250) { BigTitle("RSMP3\nWrapped", 62) }
                Reveal(450) { Caption("${d.monthName} ${d.year}") }
                Reveal(600) { Caption("Your month in music. Tap to continue.") }
                if (months.size > 1) Reveal(800) {
                    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        months.forEach { key ->
                            val sel = key == d.monthKey
                            val label = runCatching {
                                SimpleDateFormat("MMM yyyy", Locale.getDefault()).format(SimpleDateFormat("yyyy-MM", Locale.US).parse(key)!!)
                            }.getOrDefault(key)
                            Text(label, fontWeight = FontWeight.Bold, color = if (sel) Color.Black else Color.White,
                                modifier = Modifier.clip(CircleShape).background(if (sel) Color.White else Color.White.copy(alpha = 0.2f))
                                    .plop { selectMonth(key) }.padding(horizontal = 14.dp, vertical = 8.dp))
                        }
                    }
                }
            }
        }
        Slide.MINUTES -> {
            val v = remember { Animatable(0f) }
            LaunchedEffect(Unit) { delay(300); v.animateTo(d.minutes.toFloat(), tween(1800)) }
            val hours = d.minutes / 60.0
            val songs = maxOf(1, d.minutes / 3)
            LeftColumn {
                Reveal(100) { Caption("This ${d.monthName}, you listened for") }
                Reveal(200) { Text(fmt.format(v.value.toInt()), fontSize = 96.sp, fontWeight = FontWeight.Black, color = Color.White, maxLines = 1) }
                Reveal(350) { BigTitle("minutes.", 40) }
                Spacer(Modifier.height(20.dp))
                Reveal(1900) { Caption(if (hours >= 1) "That's %.1f hours of pure you.".format(hours) else "That's about $songs ${if (songs == 1) "song" else "songs"} back to back.") }
                Reveal(2400) { Caption("You pressed play on ${d.daysListened} ${if (d.daysListened == 1) "day" else "different days"}.") }
            }
        }
        Slide.TOP_SONG -> {
            val song = d.topSongs[0]
            val a = remember { Animatable(0f) }
            LaunchedEffect(Unit) { delay(300); a.animateTo(1f, spring(dampingRatio = 0.6f, stiffness = 60f)) }
            CenterColumn {
                Reveal(100) { Caption("Your #1 song this month") }
                Box(Modifier.graphicsLayer { alpha = a.value.coerceIn(0f, 1f); scaleX = 0.6f + 0.4f * a.value; scaleY = scaleX; rotationZ = -8 * (1 - a.value) }) {
                    Cover(song.cover, 250.dp)
                }
                Reveal(900) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        BigTitle(song.title, 34, center = true)
                        song.artist?.let { Caption(it, center = true) }
                    }
                }
                Reveal(1300) {
                    Text("${song.plays} plays", fontSize = 22.sp, fontWeight = FontWeight.Black, color = Color.Black,
                        modifier = Modifier.background(Color.White, CircleShape).padding(horizontal = 18.dp, vertical = 8.dp))
                }
            }
        }
        Slide.TOP_FIVE -> LeftColumn {
            Reveal(100) { BigTitle("Your top songs", 40) }
            d.topSongs.forEachIndexed { i, song ->
                Reveal(500 + (d.topSongs.size - 1 - i) * 350) {   // counts down from #5 to #1
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                        Text("${i + 1}", fontSize = 34.sp, fontWeight = FontWeight.Black, color = Color.White, modifier = Modifier.width(34.dp))
                        Cover(song.cover, 58.dp)
                        Column {
                            Text(song.title, fontSize = 19.sp, fontWeight = FontWeight.Bold, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text("${song.plays} plays", fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = Color.White.copy(alpha = 0.75f))
                        }
                    }
                }
            }
        }
        Slide.ALBUM -> CenterColumn {
            Reveal(100) { Caption("You couldn't stop playing") }
            Reveal(400) { Cover(d.topAlbum?.third, 230.dp) }
            Reveal(800) { BigTitle(d.topAlbum?.first ?: "", 36, center = true) }
            Reveal(1200) { Caption("${d.topAlbum?.second ?: 0} plays from this one album.", center = true) }
        }
        Slide.ARTIST -> LeftColumn {
            Reveal(100) { Caption("Your top artist") }
            Reveal(400) { BigTitle(d.topArtist?.first ?: "", 58) }
            Reveal(1000) { Caption("${d.topArtist?.second ?: 0} plays. They should know about you.") }
        }
        Slide.BUSIEST_DAY -> LeftColumn {
            Reveal(100) { Caption("Your biggest day") }
            Reveal(400) { BigTitle(d.busiestDay?.let { SimpleDateFormat("EEEE,\nMMMM d", Locale.getDefault()).format(it) } ?: "", 50) }
            Reveal(1000) { Caption("${d.busiestMinutes} minutes of music in one day.") }
            Reveal(1500) { Caption(if (d.busiestMinutes >= 120) "What happened that day?" else "A good day, probably.") }
        }
        Slide.CLOCK -> {
            val grow = remember { Animatable(0f) }
            LaunchedEffect(Unit) { delay(400); grow.animateTo(1f, spring(dampingRatio = 0.7f, stiffness = 40f)) }
            val maxV = maxOf(d.hourly.max(), 1.0)
            CenterColumn {
                Reveal(100) { Caption("When you listen") }
                Box(Modifier.size(300.dp), contentAlignment = Alignment.Center) {
                    Box(Modifier.size(140.dp).border(1.dp, Color.White.copy(alpha = 0.25f), CircleShape))
                    for (h in 0 until 24) {
                        val len = 12f + (d.hourly[h] / maxV).toFloat() * 70f * grow.value
                        Box(Modifier.rotate(h / 24f * 360f).offset(y = (-70f - len / 2).dp).size(8.dp, len.dp)
                            .background(Color.White.copy(alpha = if (h == d.peakHour) 1f else 0.55f), CircleShape))
                    }
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        Text("%02d:00".format(d.peakHour ?: 0), fontSize = 34.sp, fontWeight = FontWeight.Black, color = Color.White)
                        Text("peak", fontSize = 14.sp, fontWeight = FontWeight.Bold, color = Color.White.copy(alpha = 0.8f))
                    }
                }
                Reveal(1400) { Caption("Your music hit hardest around %02d:00.".format(d.peakHour ?: 0), center = true) }
            }
        }
        Slide.PERSONALITY -> {
            val pop = remember { Animatable(0f) }
            LaunchedEffect(Unit) { delay(400); pop.animateTo(1f, spring(dampingRatio = 0.45f, stiffness = 120f)) }
            CenterColumn {
                Reveal(100) { Caption("Your listening personality") }
                Text(d.personality.emoji, fontSize = 110.sp, modifier = Modifier.graphicsLayer {
                    scaleX = 0.1f + 0.9f * pop.value; scaleY = scaleX; rotationZ = -30 * (1 - pop.value)
                })
                Reveal(900) { BigTitle(d.personality.title, 48, center = true) }
                Reveal(1300) { Caption(d.personality.line, center = true) }
            }
        }
        Slide.SKIPPED -> LeftColumn {
            val n = d.mostSkipped?.second ?: 0
            Reveal(100) { Caption("And then there's this one.") }
            Reveal(500) { BigTitle(d.mostSkipped?.first ?: "", 42) }
            Reveal(1000) { Caption("You skipped it $n ${if (n == 1) "time" else "times"}.") }
            Reveal(1600) { Caption("Maybe it's time to let it go.") }
        }
        Slide.EMPTY -> LeftColumn {
            Reveal(100) { BigTitle("Your ${d.monthName} is just getting started.", 40) }
            Reveal(600) { Caption("Keep listening. Your Wrapped fills up as you play.") }
        }
        Slide.SUMMARY -> CenterColumn {
            Reveal(100) { BigTitle("That was your ${d.monthName}.", 34, center = true) }
            Reveal(500) { SummaryCard(d) }
        }
    }
}

@Composable
private fun SummaryCard(d: WrappedData) {
    Column(
        Modifier.width(330.dp).clip(RoundedCornerShape(28.dp))
            .background(Brush.linearGradient(listOf(c(0.95, 0.25, 0.5), c(0.45, 0.2, 0.95)))).padding(22.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Row {
            Text("RSMP3 Wrapped", fontSize = 22.sp, fontWeight = FontWeight.Black, color = Color.White, modifier = Modifier.weight(1f))
            Text("❤️", fontSize = 22.sp)
        }
        Text("${d.monthName} ${d.year}", fontSize = 15.sp, fontWeight = FontWeight.Bold, color = Color.White.copy(alpha = 0.8f))
        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { Cover(d.topSongs.firstOrNull()?.cover ?: d.topAlbum?.third, 150.dp) }
        Row(horizontalArrangement = Arrangement.spacedBy(18.dp)) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("TOP SONGS", fontSize = 11.sp, fontWeight = FontWeight.Black, color = Color.White.copy(alpha = 0.7f))
                d.topSongs.forEachIndexed { i, s -> Text("${i + 1} ${s.title}", fontSize = 14.sp, fontWeight = FontWeight.Bold, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis) }
            }
            Column(Modifier.width(120.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("MINUTES", fontSize = 11.sp, fontWeight = FontWeight.Black, color = Color.White.copy(alpha = 0.7f))
                Text(fmt.format(d.minutes), fontSize = 28.sp, fontWeight = FontWeight.Black, color = Color.White)
                Text("TYPE", fontSize = 11.sp, fontWeight = FontWeight.Black, color = Color.White.copy(alpha = 0.7f), modifier = Modifier.padding(top = 4.dp))
                Text("${d.personality.emoji} ${d.personality.title}", fontSize = 14.sp, fontWeight = FontWeight.Bold, color = Color.White, maxLines = 2)
            }
        }
    }
}

/** The glowing ❤️ at the top right of the home screen that opens Wrapped. */
@Composable
fun WrappedHeart(onClick: () -> Unit) {
    val glow by rememberInfiniteTransition(label = "heart").animateFloat(0f, 1f, infiniteRepeatable(tween(1400), RepeatMode.Reverse), label = "g")
    Box(Modifier.size(54.dp).plop(onClick), contentAlignment = Alignment.Center) {
        Box(Modifier.size(40.dp).scale(0.9f + 0.5f * glow).blur(14.dp).background(Color.Red.copy(alpha = 0.55f + 0.3f * glow), CircleShape))
        Text("❤️", fontSize = 30.sp, modifier = Modifier.scale(0.96f + 0.12f * glow))
    }
}
