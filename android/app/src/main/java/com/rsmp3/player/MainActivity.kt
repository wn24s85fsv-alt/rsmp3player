package com.rsmp3.player

import android.graphics.Color
import android.graphics.drawable.ColorDrawable
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.runtime.LaunchedEffect
import com.rsmp3.player.feature.stats.Stats
import com.rsmp3.player.data.CloudSync
import com.rsmp3.player.library.Library
import com.rsmp3.player.playback.PlayerController
import com.rsmp3.player.ui.AppRoot
import com.rsmp3.player.ui.theme.AppTheme
import com.rsmp3.player.ui.theme.ThemeStore
import com.rsmp3.player.update.Updater

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        PlayerController.connect(applicationContext)
        setContent {
            val seeThrough = ThemeStore.theme == AppTheme.SEE_THROUGH
            LaunchedEffect(seeThrough) { useSeeThroughWindow(seeThrough) }
            AppRoot()
        }
        // looks for a new build on GitHub; with auto update on it downloads and installs it
        Updater.checkAtLaunch(applicationContext)
    }

    /**
     * The See-through theme: the window itself gets a clear background, so the Quest can show
     * whatever is behind the panel (the room in passthrough). The other themes paint their own
     * background in Compose, so for them the window goes back to black.
     */
    private fun useSeeThroughWindow(on: Boolean) {
        window.setBackgroundDrawable(ColorDrawable(if (on) Color.TRANSPARENT else Color.BLACK))
        window.decorView.setBackgroundColor(if (on) Color.TRANSPARENT else Color.BLACK)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) runCatching { setTranslucent(on) }
    }

    override fun onStart() {
        super.onStart()
        Stats.setForeground(true)
    }

    override fun onStop() {
        Stats.setForeground(false)
        super.onStop()
    }

    override fun onResume() {
        super.onResume()
        // songs may have been copied onto the headset while the app was in the background
        Library.reload()
        // back from the "install unknown apps" switch: carry on with a waiting update
        Updater.onResume(applicationContext)
        CloudSync.wake()
    }

    override fun onDestroy() {
        if (isFinishing) PlayerController.release()
        super.onDestroy()
    }
}
