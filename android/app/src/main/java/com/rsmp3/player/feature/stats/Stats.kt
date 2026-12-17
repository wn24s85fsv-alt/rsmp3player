package com.rsmp3.player.feature.stats

import com.rsmp3.player.data.AppleDate
import com.rsmp3.player.data.JsonFile
import com.rsmp3.player.data.dayKey
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.Serializable
import java.util.Calendar

// Port of StatsStore (Stats.swift). Saved in stats.json with the iOS field names.
// The playback service reports songs and listening time; MainActivity reports on-screen time.

@Serializable
data class SongStat(
    var id: String,                 // "Playlist/Song.mp3"
    var title: String,
    var artist: String? = null,
    var album: String? = null,
    var playlist: String,
    var plays: Int = 0,
    var skips: Int = 0,
    var seconds: Double = 0.0,
    var lastPlayed: Double? = null,
)

@Serializable
data class MonthSong(var plays: Int = 0, var seconds: Double = 0.0, var skips: Int = 0)

@Serializable
data class StatsData(
    /** Month ("2026-12") to song key to numbers. */
    var monthly: MutableMap<String, MutableMap<String, MonthSong>>? = null,
    var monthlyHourly: MutableMap<String, MutableList<Double>>? = null,
    var songs: MutableMap<String, SongStat> = mutableMapOf(),
    /** Seconds of music played. */
    var listening: Double = 0.0,
    /** Seconds the app was open on screen. */
    var foreground: Double = 0.0,
    /** Seconds of music played with the app in the background. */
    var background: Double = 0.0,
    var daily: MutableMap<String, Double> = mutableMapOf(),
    var hourly: MutableList<Double> = MutableList(24) { 0.0 },
    var since: Double = AppleDate.now(),
)

data class StatGroup(val name: String, val plays: Int, val seconds: Double, val topSong: String?)

object Stats {
    private lateinit var file: JsonFile<StatsData>
    var data = StatsData()
        private set

    private val _revision = MutableStateFlow(0L)
    val revision: StateFlow<Long> = _revision.asStateFlow()

    private var sessionKey: String? = null
    private var sessionListened = 0.0
    private var sessionCounted = false
    private var sessionThreshold = 30.0
    private var foregroundSince: Long? = null
    private var lastSave = 0L

    fun init() {
        file = JsonFile("stats.json", StatsData.serializer())
        data = file.load { StatsData() }
        if (data.hourly.size != 24) data.hourly = MutableList(24) { 0.0 }
    }

    fun monthKey(millis: Long = System.currentTimeMillis()): String = dayKey(millis).take(7)
    private fun hour(millis: Long) = Calendar.getInstance().apply { timeInMillis = millis }.get(Calendar.HOUR_OF_DAY)

    // MARK: Reporting

    /** The app came to the screen (true) or left it (false). */
    @Synchronized
    fun setForeground(value: Boolean) {
        val now = System.currentTimeMillis()
        if (value) {
            if (foregroundSince == null) foregroundSince = now
        } else {
            foregroundSince?.let { data.foreground += (now - it) / 1000.0 }
            foregroundSince = null
            save(force = true)
        }
    }

    private val isForeground get() = foregroundSince != null

    /** On-screen seconds including the current visit. */
    val foregroundNow: Double get() = data.foreground + (foregroundSince?.let { (System.currentTimeMillis() - it) / 1000.0 } ?: 0.0)

    private fun bumpMonth(key: String, plays: Int = 0, seconds: Double = 0.0, skips: Int = 0, now: Long = System.currentTimeMillis()) {
        val month = monthKey(now)
        val months = data.monthly ?: mutableMapOf<String, MutableMap<String, MonthSong>>().also { data.monthly = it }
        val songs = months.getOrPut(month) { mutableMapOf() }
        val song = songs.getOrPut(key) { MonthSong() }
        song.plays += plays; song.seconds += seconds; song.skips += skips
        if (seconds > 0) {
            val hourly = data.monthlyHourly ?: mutableMapOf<String, MutableList<Double>>().also { data.monthlyHourly = it }
            val hours = hourly.getOrPut(month) { MutableList(24) { 0.0 } }
            hours[hour(now)] += seconds
        }
    }

    /** A new song started (tap, next or auto-advance). */
    @Synchronized
    fun begin(key: String, title: String, playlist: String, durationSec: Double) {
        val song = data.songs.getOrPut(key) { SongStat(id = key, title = title, playlist = playlist) }
        song.playlist = playlist
        sessionKey = key
        sessionListened = 0.0
        sessionCounted = false
        sessionThreshold = if (durationSec > 0) minOf(30.0, maxOf(durationSec / 2, 1.0)) else 30.0
        changed()
    }

    @Synchronized
    fun updateInfo(key: String, title: String?, artist: String?, album: String?) {
        val song = data.songs[key] ?: return
        if (!title.isNullOrEmpty()) song.title = title
        if (!artist.isNullOrEmpty()) song.artist = artist
        if (!album.isNullOrEmpty()) song.album = album
    }

    /** The user skipped away from a song before it counted as a play. */
    @Synchronized
    fun markSkipIfNeeded() {
        val key = sessionKey ?: return
        if (sessionCounted || sessionListened < 1) return
        data.songs[key]?.let { it.skips += 1 }
        bumpMonth(key, skips = 1)
        sessionCounted = true
    }

    /** Called while music plays, with the seconds since the last call. */
    @Synchronized
    fun listened(dt: Double) {
        val key = sessionKey ?: return
        if (dt <= 0) return
        val now = System.currentTimeMillis()
        sessionListened += dt
        data.listening += dt
        if (!isForeground) data.background += dt
        data.songs[key]?.let { it.seconds += dt }
        val day = dayKey(now)
        data.daily[day] = (data.daily[day] ?: 0.0) + dt
        data.hourly[hour(now)] += dt
        var newPlay = 0
        if (!sessionCounted && sessionListened >= sessionThreshold) {
            data.songs[key]?.let { it.plays += 1; it.lastPlayed = AppleDate.fromMillis(now) }
            sessionCounted = true
            newPlay = 1
        }
        bumpMonth(key, plays = newPlay, seconds = dt, now = now)
        save()
    }

    private fun save(force: Boolean = false) {
        val now = System.currentTimeMillis()
        if (force || now - lastSave > 15_000) {
            lastSave = now
            file.save(snapshot(data))
        }
        changed()
    }

    private fun changed() { _revision.value++ }

    /** A deep copy for the background writer, so it never sees a map change while writing. */
    private fun snapshot(d: StatsData): StatsData = d.copy(
        monthly = d.monthly?.mapValues { (_, m) -> m.mapValues { it.value.copy() }.toMutableMap() }?.toMutableMap(),
        monthlyHourly = d.monthlyHourly?.mapValues { it.value.toMutableList() }?.toMutableMap(),
        songs = d.songs.mapValues { it.value.copy() }.toMutableMap(),
        daily = d.daily.toMutableMap(),
        hourly = d.hourly.toMutableList(),
    )

    // MARK: Derived

    val totalPlays: Int get() = data.songs.values.sumOf { it.plays }
    val uniqueSongs: Int get() = data.songs.values.count { it.plays > 0 }

    val streak: Int get() {
        val c = Calendar.getInstance()
        if ((data.daily[dayKey(c.timeInMillis)] ?: 0.0) < 1) c.add(Calendar.DAY_OF_MONTH, -1)
        var days = 0
        while ((data.daily[dayKey(c.timeInMillis)] ?: 0.0) >= 1) { days++; c.add(Calendar.DAY_OF_MONTH, -1) }
        return days
    }

    /** Oldest first: (one-letter weekday, seconds). */
    val lastSevenDays: List<Pair<String, Double>> get() = (6 downTo 0).map { offset ->
        val c = Calendar.getInstance().apply { add(Calendar.DAY_OF_MONTH, -offset) }
        val label = java.text.SimpleDateFormat("EEEEE", java.util.Locale.getDefault()).format(c.time)
        label to (data.daily[dayKey(c.timeInMillis)] ?: 0.0)
    }

    val peakHour: Int? get() {
        val max = data.hourly.maxOrNull() ?: return null
        return if (max > 0) data.hourly.indexOf(max) else null
    }

    private fun grouped(key: (SongStat) -> String?): List<StatGroup> =
        data.songs.values.filter { it.plays > 0 }
            .groupBy { key(it) }
            .filterKeys { !it.isNullOrEmpty() }
            .map { (name, songs) -> StatGroup(name!!, songs.sumOf { it.plays }, songs.sumOf { it.seconds }, songs.maxByOrNull { it.plays }?.title) }
            .sortedWith(compareByDescending<StatGroup> { it.plays }.thenByDescending { it.seconds })

    /** Album tag; songs without one count toward their playlist. */
    val topAlbums get() = grouped { it.album ?: it.playlist }
    val topArtists get() = grouped { it.artist }
    val topPlaylists get() = grouped { it.playlist }

    val topSongs: List<SongStat> get() = data.songs.values.filter { it.plays > 0 }
        .sortedWith(compareByDescending<SongStat> { it.plays }.thenByDescending { it.seconds })

    /** Played at least 3 times, but not in the last 14 days. */
    val forgottenFavourites: List<SongStat> get() {
        val cutoff = AppleDate.now() - 14 * 86_400
        return data.songs.values.filter { it.plays >= 3 && (it.lastPlayed ?: AppleDate.DISTANT_PAST) < cutoff }.sortedByDescending { it.plays }
    }

    val mostSkipped: List<SongStat> get() = data.songs.values.filter { it.skips > 0 }.sortedByDescending { it.skips }

    fun duration(seconds: Double): String {
        val s = seconds.toInt()
        val h = s / 3600; val m = s % 3600 / 60
        return when { h > 0 -> "${h}h ${m}m"; m > 0 -> "${m}m"; else -> "${s}s" }
    }
}
