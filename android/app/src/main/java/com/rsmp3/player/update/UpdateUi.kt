package com.rsmp3.player.update

import android.content.Intent
import android.net.Uri
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.BuildConfig
import com.rsmp3.player.ui.components.glass
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.theme.Palette
import com.rsmp3.player.ui.theme.SerifItalic

/**
 * Small pill at the top while an update downloads or waits for a tap.
 * The home screen has no buttons; this only shows while an update is on its way.
 */
@Composable
fun UpdateBanner() {
    val state by Updater.state.collectAsState()
    val context = LocalContext.current
    val line: String? = when (val s = state) {
        is Updater.State.Available -> if (Updater.autoUpdate) null else "new update (build ${s.remote.build}) · tap to install"
        is Updater.State.Downloading -> "downloading update… ${(s.progress * 100).toInt()} %"
        is Updater.State.NeedsPermission -> "tap to allow updates, then come back"
        is Updater.State.Installing -> "installing build ${s.remote.build}…"
        else -> null
    }
    Box(Modifier.fillMaxSize().padding(top = 12.dp), contentAlignment = Alignment.TopCenter) {
        AnimatedVisibility(
            visible = line != null,
            enter = slideInVertically { -it } + fadeIn(),
            exit = slideOutVertically { -it } + fadeOut(),
        ) {
            Text(
                line ?: "",
                style = SerifItalic.copy(fontSize = 16.sp),
                color = Palette.text,
                modifier = Modifier
                    .glass(50.dp)
                    .plop {
                        when (state) {
                            is Updater.State.NeedsPermission -> Updater.openPermissionSettings(context)
                            is Updater.State.Available -> Updater.install(context)
                            else -> {}
                        }
                    }
                    .padding(horizontal = 20.dp, vertical = 10.dp),
            )
        }
    }
}

/** Settings › Updates. */
@Composable
fun UpdatesCardContent() {
    val state by Updater.state.collectAsState()
    val context = LocalContext.current
    var auto by remember { mutableStateOf(Updater.autoUpdate) }

    Text("Version ${BuildConfig.VERSION_NAME} (Build ${BuildConfig.VERSION_CODE})", color = Palette.text)

    val status: String = when (val s = state) {
        Updater.State.Idle -> "Not checked yet."
        Updater.State.Checking -> "checking…"
        Updater.State.UpToDate -> "you're up to date."
        is Updater.State.Available -> "Build ${s.remote.build} is out."
        is Updater.State.Downloading -> "downloading build ${s.remote.build}… ${(s.progress * 100).toInt()} %"
        is Updater.State.NeedsPermission -> "Allow \"install unknown apps\" for RSMP3 once, then come back."
        is Updater.State.Installing -> "installing… tap Update in the box that pops up."
        is Updater.State.Failed -> s.message
    }
    Text(status, style = SerifItalic.copy(fontSize = 17.sp), color = Palette.text)

    val s = state
    if (s is Updater.State.Available && s.remote.notes.isNotBlank()) {
        Text(s.remote.notes, color = Palette.secondary, fontSize = 14.sp)
    }
    if (s is Updater.State.Downloading) {
        LinearProgressIndicator(
            progress = { s.progress },
            modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(50)),
            color = Palette.accent,
            trackColor = Palette.glass,
        )
    }

    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        when (s) {
            is Updater.State.Available, is Updater.State.Failed ->
                UpdateButton("Install update") { Updater.install(context) }
            is Updater.State.NeedsPermission ->
                UpdateButton("Allow updates") { Updater.openPermissionSettings(context) }
            else -> {}
        }
        if (s !is Updater.State.Checking && s !is Updater.State.Downloading && s !is Updater.State.Installing) {
            UpdateButton("Check for updates") { Updater.checkNow(context) }
        }
    }

    Row(verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text("Auto update", color = Palette.text, fontWeight = FontWeight.SemiBold)
            Text("Looks for a new build every time the app opens and installs it (one tap on Update).",
                color = Palette.secondary, fontSize = 13.sp)
        }
        Switch(
            checked = auto,
            onCheckedChange = { auto = it; Updater.autoUpdate = it },
            colors = SwitchDefaults.colors(checkedTrackColor = Palette.accent),
        )
    }

    Text(
        "Updates come from GitHub › Releases › android-latest and install over this app, so coins and settings stay.",
        color = Palette.secondary, fontSize = 13.sp,
        modifier = Modifier.plop {
            runCatching {
                context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(Updater.RELEASE_PAGE)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            }
        },
    )
}

@Composable
private fun UpdateButton(label: String, onClick: () -> Unit) {
    Text(label, color = Color.White, fontWeight = FontWeight.SemiBold,
        modifier = Modifier.clip(RoundedCornerShape(50)).background(Palette.accent).plop(onClick).padding(horizontal = 18.dp, vertical = 10.dp))
}
