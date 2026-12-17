package com.rsmp3.player.playback

import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.Player
import androidx.annotation.OptIn
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.audio.DefaultAudioSink
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import com.rsmp3.player.economy.Economy
import com.rsmp3.player.feature.stats.Stats

/**
 * Plays music in the background (also when the panel is closed on Quest) and shows the
 * media notification / system controls. The UI talks to it through [PlayerController].
 *
 * While music plays it pays the listening coins (1 ♿ a minute, like on iOS) and saves the
 * resume point.
 */
@OptIn(UnstableApi::class)
class PlaybackService : MediaSessionService() {
    private var session: MediaSession? = null
    private val handler = Handler(Looper.getMainLooper())
    private val tickMs = 5_000L

    private val tick = object : Runnable {
        override fun run() {
            session?.player?.let { p ->
                if (p.isPlaying) {
                    Economy.listened(tickMs / 1000.0 * p.playbackParameters.speed.coerceAtMost(1f))
                    Stats.listened(tickMs / 1000.0)
                    Resume.save(p)
                }
            }
            handler.postDelayed(this, tickMs)
        }
    }

    override fun onCreate() {
        super.onCreate()
        val renderers = object : DefaultRenderersFactory(this) {
            override fun buildAudioSink(context: Context, enableFloatOutput: Boolean, enableAudioTrackPlaybackParams: Boolean): AudioSink =
                DefaultAudioSink.Builder(context)
                    .setAudioProcessors(AudioEffects.processors())
                    .setEnableFloatOutput(enableFloatOutput)
                    .setEnableAudioTrackPlaybackParams(enableAudioTrackPlaybackParams)
                    .build()
        }
        val player = ExoPlayer.Builder(this, renderers)
            .setAudioAttributes(
                AudioAttributes.Builder().setUsage(C.USAGE_MEDIA).setContentType(C.AUDIO_CONTENT_TYPE_MUSIC).build(),
                /* handleAudioFocus = */ true,
            )
            .setHandleAudioBecomingNoisy(true)
            .setWakeMode(C.WAKE_MODE_LOCAL)
            .build()
        player.addListener(object : Player.Listener {
            override fun onMediaItemTransition(mediaItem: androidx.media3.common.MediaItem?, reason: Int) {
                Resume.save(player)
                // stats: a skip is leaving a song by hand before it counted as a play
                if (reason == Player.MEDIA_ITEM_TRANSITION_REASON_SEEK || reason == Player.MEDIA_ITEM_TRANSITION_REASON_PLAYLIST_CHANGED) {
                    Stats.markSkipIfNeeded()
                }
                if (mediaItem != null) {
                    val meta = mediaItem.mediaMetadata
                    Stats.begin(
                        key = mediaItem.mediaId,
                        title = meta.title?.toString() ?: mediaItem.mediaId.substringAfterLast('/').substringBeforeLast('.'),
                        playlist = meta.extras?.getString(PlayerController.EXTRA_PLAYLIST) ?: mediaItem.mediaId.substringBefore('/'),
                        durationSec = 0.0,
                    )
                }
            }
            override fun onMediaMetadataChanged(mediaMetadata: androidx.media3.common.MediaMetadata) {
                val key = player.currentMediaItem?.mediaId ?: return
                Stats.updateInfo(key, null, mediaMetadata.artist?.toString(), mediaMetadata.albumTitle?.toString())
            }
            override fun onIsPlayingChanged(isPlaying: Boolean) = Resume.save(player)
        })
        session = MediaSession.Builder(this, player)
            .setSessionActivity(
                android.app.PendingIntent.getActivity(
                    this, 0,
                    packageManager.getLaunchIntentForPackage(packageName),
                    android.app.PendingIntent.FLAG_IMMUTABLE or android.app.PendingIntent.FLAG_UPDATE_CURRENT,
                )
            )
            .build()
        handler.postDelayed(tick, tickMs)
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession? = session

    override fun onTaskRemoved(rootIntent: Intent?) {
        val player = session?.player
        if (player == null || !player.playWhenReady || player.mediaItemCount == 0) stopSelf()
    }

    override fun onDestroy() {
        handler.removeCallbacks(tick)
        session?.run {
            Resume.save(player)
            player.release()
            release()
        }
        session = null
        super.onDestroy()
    }
}
