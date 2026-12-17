package com.rsmp3.player

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import com.rsmp3.player.feature.stats.Stats
import com.rsmp3.player.data.CloudSync
import com.rsmp3.player.library.Library
import com.rsmp3.player.playback.PlayerController
import com.rsmp3.player.ui.AppRoot
import com.rsmp3.player.update.Updater

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        PlayerController.connect(applicationContext)
        setContent { AppRoot() }
        // looks for a new build on GitHub; with auto update on it downloads and installs it
        Updater.checkAtLaunch(applicationContext)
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
