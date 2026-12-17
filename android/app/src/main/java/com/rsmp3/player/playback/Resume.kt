package com.rsmp3.player.playback

import androidx.media3.common.Player
import com.rsmp3.player.data.Stores

/** Where you stopped listening, so the app opens with the same song at the same spot. */
object Resume {
    data class State(val playlist: String, val track: String, val positionMs: Long, val shuffle: Boolean, val repeat: Int)

    fun save(player: Player) {
        val item = player.currentMediaItem ?: return
        val playlist = item.mediaMetadata.extras?.getString(PlayerController.EXTRA_PLAYLIST) ?: return
        Stores.prefs.edit()
            .putString("resume.playlist", playlist)
            .putString("resume.track", item.mediaId)
            .putLong("resume.position", player.currentPosition)
            .putBoolean("resume.shuffle", player.shuffleModeEnabled)
            .putInt("resume.repeat", player.repeatMode)
            .apply()
    }

    fun load(): State? {
        val p = Stores.prefs
        val playlist = p.getString("resume.playlist", null) ?: return null
        val track = p.getString("resume.track", null) ?: return null
        return State(playlist, track, p.getLong("resume.position", 0), p.getBoolean("resume.shuffle", false),
            p.getInt("resume.repeat", Player.REPEAT_MODE_ALL))
    }
}
