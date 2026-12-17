package com.rsmp3.player.playback

import androidx.media3.common.audio.AudioProcessor
import androidx.annotation.OptIn
import androidx.media3.common.util.UnstableApi

/**
 * The place for the audio effects (EQ, slowed + reverb, nightcore, 8D, width, boost,
 * leveling …) that the iOS app builds with AVAudioEngine.
 *
 * Every processor listed in [processors] runs on the decoded audio, in order, before it
 * reaches the speakers. A later stage adds processors here (e.g. a 10-band EQ processor,
 * a StereoFX processor) and [PlaybackService] picks them up when it builds the player.
 * Speed / pitch (nightcore, slowed) is simpler: use `player.playbackParameters`.
 */
@OptIn(UnstableApi::class)
object AudioEffects {
    private val chain = mutableListOf<AudioProcessor>()

    fun register(processor: AudioProcessor) { chain += processor }

    fun processors(): Array<AudioProcessor> = chain.toTypedArray()
}
