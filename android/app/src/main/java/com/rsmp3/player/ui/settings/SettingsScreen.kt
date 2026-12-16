package com.rsmp3.player.ui.settings

import android.net.Uri
import android.provider.DocumentsContract
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ExpandLess
import androidx.compose.material.icons.filled.ExpandMore
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.BuildConfig
import com.rsmp3.player.data.CloudSync
import com.rsmp3.player.library.Library
import com.rsmp3.player.ui.theme.SerifItalic
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.runtime.remember
import java.text.DateFormat
import java.util.Date
import com.rsmp3.player.ui.components.ScreenHeader
import com.rsmp3.player.ui.components.glass
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.theme.Palette

/** One dropdown card in Settings. */
class SettingsCard(val id: String, val emoji: String, val title: String, val content: @Composable () -> Unit)

/**
 * The cards, in order. On iOS: Updates, Themes, EQ, Crossfade, Slowed+reverb, Nightcore,
 * Leveling, Sleep timer, Resume, Playback, 8D, Boost, Width, Vinyl, Vocals, Games titles …
 * Later stages add their cards to this list (audio effects go after "Music folder").
 */
object SettingsCards {
    val list: List<SettingsCard> = listOf(
        SettingsCard("updates", "⬇️", "Updates") { UpdatesCard() },
        SettingsCard("sync", "🔄", "Sync") { SyncCard() },
        SettingsCard("library", "📁", "Music folder") { LibraryCard() },
    )
}

@Composable
fun SettingsScreen(onBack: () -> Unit) {
    Column(Modifier.fillMaxSize()) {
        ScreenHeader("Settings", onBack)
        LazyColumn(
            Modifier.fillMaxWidth(),
            contentPadding = PaddingValues(horizontal = 24.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            items(SettingsCards.list, key = { it.id }) { card -> Dropdown(card) }
        }
    }
}

@Composable
private fun Dropdown(card: SettingsCard) {
    var open by rememberSaveable(card.id) { mutableStateOf(false) }
    Column(Modifier.widthIn(max = 720.dp).fillMaxWidth().glass(20.dp)) {
        Row(Modifier.fillMaxWidth().plop { open = !open }.padding(18.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(card.emoji, fontSize = 22.sp)
            Text(card.title, color = Palette.text, fontSize = 18.sp, fontWeight = FontWeight.SemiBold,
                modifier = Modifier.weight(1f).padding(start = 12.dp))
            Icon(if (open) Icons.Filled.ExpandLess else Icons.Filled.ExpandMore, contentDescription = null, tint = Palette.secondary)
        }
        AnimatedVisibility(open) {
            Column(Modifier.padding(start = 18.dp, end = 18.dp, bottom = 18.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                card.content()
            }
        }
    }
}

/** A small rounded button for settings cards. */
@Composable
fun SettingsButton(label: String, onClick: () -> Unit) {
    Text(label, color = Color.White, fontWeight = FontWeight.SemiBold,
        modifier = Modifier.clip(RoundedCornerShape(50)).background(Palette.accent).plop(onClick).padding(horizontal = 18.dp, vertical = 10.dp))
}

@Composable
private fun UpdatesCard() {
    Text("Version ${BuildConfig.VERSION_NAME} (Build ${BuildConfig.VERSION_CODE})", color = Palette.text)
    Text("New builds appear on GitHub under Releases › android-latest. Install the new APK with SideQuest or adb; " +
        "it installs over this one and keeps your coins and settings.", color = Palette.secondary, fontSize = 14.sp)
}

@Composable
private fun LibraryCard() {
    val root by Library.root.collectAsState()
    val playlists by Library.playlists.collectAsState()
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocumentTree()) { uri: Uri? ->
        if (uri != null) Library.setRoot(uri)
    }
    val name = root?.let { runCatching { DocumentsContract.getTreeDocumentId(it).substringAfterLast(':') }.getOrNull() }
    Text(if (name != null) "Folder: $name · ${playlists.size} playlists" else "No folder picked yet.", color = Palette.text)
    Text("Every folder inside is a playlist; one image in a folder is its cover. \"Inbox\" and \"RSFormat\" are skipped.",
        color = Palette.secondary, fontSize = 14.sp)
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        SettingsButton(if (root == null) "Choose folder" else "Change folder") { picker.launch(null) }
        if (root != null) SettingsButton("Rescan") { Library.reload() }
    }
}

@Composable
private fun SyncCard() {
    val status by CloudSync.status.collectAsState()
    val code by CloudSync.code.collectAsState()
    val on by CloudSync.isOn.collectAsState()
    val last by CloudSync.lastSync.collectAsState()
    val problem by CloudSync.problem.collectAsState()
    val waiting by CloudSync.waiting.collectAsState()
    var typed by remember { mutableStateOf("") }
    var url by remember { mutableStateOf(CloudSync.typedURL) }
    var wrong by remember { mutableStateOf(false) }

    val (line, color) = when (val st = status) {
        CloudSync.Status.Off -> "sync is off." to Palette.secondary
        CloudSync.Status.NotSetUp -> "waiting for setup." to Palette.secondary
        CloudSync.Status.Connecting -> "connecting…" to Palette.secondary
        CloudSync.Status.Live -> (if (last != null) "live. last sync " + DateFormat.getTimeInstance(DateFormat.SHORT).format(Date(last!!)) else "live.") to Color(0xFF34C759)
        is CloudSync.Status.Offline -> "offline (${st.why}). retrying…" to Color(0xFFFF9F0A)
    }
    Text(line, style = SerifItalic.copy(fontSize = 17.sp), color = color)
    problem?.let { Text(it, color = Color(0xFFFF9F0A), fontSize = 14.sp) }
    if (waiting.isNotEmpty()) {
        Text("Restart the app to finish syncing: ${waiting.joinToString()}.", color = Color(0xFFFF9F0A), fontSize = 14.sp)
    }

    if (CloudSync.builtInURL.isEmpty()) {
        Text("Database URL", color = Palette.secondary, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
        SyncField(url, "https://…firebasedatabase.app", KeyboardType.Uri, KeyboardCapitalization.None) {
            url = it; CloudSync.typedURL = it
        }
    }

    if (code.isEmpty()) {
        Text("Type the code from your iPhone (Settings › Sync):", color = Palette.secondary, fontSize = 14.sp)
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                SyncField(typed, "XXXX-XXXX-XXXX", KeyboardType.Ascii, KeyboardCapitalization.Characters) { typed = it; wrong = false }
            }
            SettingsButton("Join") { wrong = !CloudSync.join(typed); if (!wrong) typed = "" }
        }
        if (wrong) Text("that's not a code.", style = SerifItalic.copy(fontSize = 15.sp), color = Color(0xFFFF9F0A))
        SettingsButton("Or create a new code here") { CloudSync.createCode() }
    } else {
        Text(CloudSync.displayCode, color = Palette.text, fontSize = 22.sp, fontFamily = FontFamily.Monospace, fontWeight = FontWeight.SemiBold)
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            SettingsButton(if (on) "Turn off" else "Turn on") { CloudSync.setOn(!on) }
            SettingsButton("Sync now") { CloudSync.syncNow() }
            SettingsButton("Leave") { CloudSync.leave() }
        }
    }
    Text("Coins, level, items, missions and VIP, real estate, pet, duels and self-bets sync live with the iPhone. " +
        "If both changed something while offline, the one with more XP wins.", color = Palette.secondary, fontSize = 14.sp)
}

@Composable
private fun SyncField(value: String, hint: String, type: KeyboardType, caps: KeyboardCapitalization, onChange: (String) -> Unit) {
    BasicTextField(
        value = value,
        onValueChange = onChange,
        singleLine = true,
        textStyle = TextStyle(color = Palette.text, fontSize = 17.sp, fontFamily = FontFamily.Monospace),
        cursorBrush = SolidColor(Palette.accent),
        keyboardOptions = KeyboardOptions(keyboardType = type, capitalization = caps, autoCorrectEnabled = false),
        modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp)).background(Palette.glass).padding(12.dp),
        decorationBox = { inner ->
            Box {
                if (value.isEmpty()) Text(hint, color = Palette.secondary, fontSize = 17.sp, fontFamily = FontFamily.Monospace)
                inner()
            }
        },
    )
}
