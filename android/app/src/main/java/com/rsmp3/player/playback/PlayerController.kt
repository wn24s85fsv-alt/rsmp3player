package com.rsmp3.player.playback

import android.content.ComponentName
import android.content.Context
import android.net.Uri
import android.os.Bundle
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.Player
import androidx.media3.session.MediaController
import androidx.media3.session.SessionToken
import com.rsmp3.player.library.Library
import com.rsmp3.player.library.Playlist
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.guava.await
import kotlinx.coroutines.launch

/** What the UI shows about the current song. */
data class NowPlaying(
    val key: String? = null,          // "Playlist/Song.mp3"
    val title: String = "",
    val artist: String? = null,
    val playlist: String? = null,
    val artworkData: ByteArray? = null,
    val artworkUri: Uri? = null,
    val isPlaying: Boolean = false,
    val shuffle: Boolean = false,
    val repeat: Int = Player.REPEAT_MODE_ALL,
    val durationMs: Long = 0,
)

/**
 * The UI side of playback: a MediaController connected to [PlaybackService].
 * Screens read [state] and call the commands; games or effects code can use [player].
 */
object PlayerController {
    const val EXTRA_PLAYLIST = "rsmp3.playlist"

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var controller: MediaController? = null
    private val _state = MutableStateFlow(NowPlaying())
    val state: StateFlow<NowPlaying> = _state.asStateFlow()

    /** The connected player, or null for a moment at start-up. */
    val player: Player? get() = controller

    fun connect(context: Context) {
        if (controller != null) return
        val token = SessionToken(context, ComponentName(context, PlaybackService::class.java))
        scope.launch {
            val c = runCatching { MediaController.Builder(context, token).buildAsync().await() }.getOrNull() ?: return@launch
            controller = c
            c.addListener(object : Player.Listener {
                override fun onEvents(player: Player, events: Player.Events) = refresh()
            })
            refresh()
            restoreResume()
        }
    }

    fun release() {
        controller?.release()
        controller = null
    }

    private fun refresh() {
        val c = controller ?: return
        val item = c.currentMediaItem
        val meta = c.mediaMetadata
        _state.value = NowPlaying(
            key = item?.mediaId,
            title = item?.mediaMetadata?.title?.toString() ?: meta.title?.toString() ?: "",
            artist = meta.artist?.toString(),
            playlist = item?.mediaMetadata?.extras?.getString(EXTRA_PLAYLIST),
            artworkData = meta.artworkData,
            artworkUri = item?.mediaMetadata?.artworkUri,
            isPlaying = c.isPlaying,
            shuffle = c.shuffleModeEnabled,
            repeat = c.repeatMode,
            durationMs = c.duration.coerceAtLeast(0),
        )
    }

    fun positionMs(): Long = controller?.currentPosition ?: 0

    private fun items(playlist: Playlist): List<MediaItem> = playlist.tracks.map { t ->
        MediaItem.Builder()
            .setMediaId(t.key)
            .setUri(t.uri)
            .setMediaMetadata(
                MediaMetadata.Builder()
                    .setTitle(t.title)            // the file name, like on iOS
                    .setAlbumTitle(playlist.name)
                    .setArtworkUri(playlist.cover)
                    .setExtras(Bundle().apply { putString(EXTRA_PLAYLIST, playlist.name) })
                    .build()
            )
            .build()
    }

    /** Plays a playlist from a song (or from a random song when [shuffled]). */
    fun play(playlist: Playlist, index: Int = 0, shuffled: Boolean = false) {
        val c = controller ?: return
        if (playlist.tracks.isEmpty()) return
        if (shuffled) c.shuffleModeEnabled = true
        val start = if (shuffled) playlist.tracks.indices.random() else index
        c.setMediaItems(items(playlist), start, 0)
        c.prepare()
        c.play()
    }

    fun togglePlayPause() {
        val c = controller ?: return
        if (c.isPlaying) c.pause() else {
            if (c.playbackState == Player.STATE_IDLE) c.prepare()
            c.play()
        }
    }

    fun next() { controller?.seekToNext() }
    /** Back to the start if more than 3 s in, else the song before (like iOS). */
    fun previous() { controller?.seekToPrevious() }
    fun seekTo(ms: Long) { controller?.seekTo(ms) }
    fun toggleShuffle() { controller?.let { it.shuffleModeEnabled = !it.shuffleModeEnabled } }

    /** off → all → one → off, like the iOS repeat button. */
    fun cycleRepeat() {
        val c = controller ?: return
        c.repeatMode = when (c.repeatMode) {
            Player.REPEAT_MODE_OFF -> Player.REPEAT_MODE_ALL
            Player.REPEAT_MODE_ALL -> Player.REPEAT_MODE_ONE
            else -> Player.REPEAT_MODE_OFF
        }
    }

    fun stop() {
        controller?.run { pause(); seekTo(0) }
    }

    /** Opens the app with the last song loaded (paused) at the same spot. */
    private suspend fun restoreResume() {
        val c = controller ?: return
        if (c.mediaItemCount > 0) return
        val saved = Resume.load() ?: return
        val lists = Library.playlists.first { it.isNotEmpty() || Library.root.value == null }
        val playlist = lists.firstOrNull { it.name == saved.playlist } ?: return
        val index = playlist.tracks.indexOfFirst { it.key == saved.track }.takeIf { it >= 0 } ?: return
        if (c.mediaItemCount > 0) return
        c.shuffleModeEnabled = saved.shuffle
        c.repeatMode = saved.repeat
        c.setMediaItems(items(playlist), index, saved.positionMs)
        c.prepare()
    }
}
