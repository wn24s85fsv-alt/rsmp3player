package com.rsmp3.player.ui.home

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.SportsEsports
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.ui.input.pointer.pointerInput
import com.rsmp3.player.feature.stats.WrappedHeart
import com.rsmp3.player.library.Library
import com.rsmp3.player.library.Playlist
import com.rsmp3.player.ui.components.CoinAmount
import com.rsmp3.player.ui.components.glass
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.components.rememberEconomy
import com.rsmp3.player.ui.theme.Palette
import com.rsmp3.player.ui.theme.SerifItalic

/**
 * The home screen: your playlists as covers. On iOS the extras hide behind gestures; on the
 * Quest they are three small buttons at the top right (games, wallet, settings).
 */
@Composable
fun HomeScreen(
    openPlaylist: (String) -> Unit,
    openGames: () -> Unit,
    openSettings: () -> Unit,
    openWallet: () -> Unit,
    openStats: () -> Unit = {},
    openWrapped: () -> Unit = {},
) {
    val playlists by Library.playlists.collectAsState()
    val root by Library.root.collectAsState()
    val scanning by Library.scanning.collectAsState()
    val eco = rememberEconomy()

    Column(Modifier.fillMaxSize()) {
        Row(Modifier.fillMaxWidth().padding(start = 28.dp, end = 20.dp, top = 18.dp, bottom = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            // hold "welcome back." for your stats (iOS: hold 3 s on the home screen)
            Text("welcome back.", style = SerifItalic.copy(fontSize = 30.sp), color = Palette.text,
                modifier = Modifier.weight(1f).pointerInput(Unit) { detectTapGestures(onLongPress = { openStats() }) })
            WrappedHeart(openWrapped)
            Spacer(Modifier.size(6.dp))
            Box(Modifier.glass(22.dp).plop(openWallet).padding(horizontal = 14.dp, vertical = 10.dp)) {
                CoinAmount(eco.balance)
            }
            Spacer(Modifier.size(10.dp))
            RoundIcon(Icons.Filled.SportsEsports, "Games", openGames)
            Spacer(Modifier.size(10.dp))
            RoundIcon(Icons.Filled.Settings, "Settings", openSettings)
        }

        when {
            root == null -> PickFolderCard()
            playlists.isEmpty() -> EmptyLibrary(scanning)
            else -> LazyVerticalGrid(
                columns = GridCells.Adaptive(170.dp),
                contentPadding = PaddingValues(24.dp),
                horizontalArrangement = Arrangement.spacedBy(20.dp),
                verticalArrangement = Arrangement.spacedBy(22.dp),
                modifier = Modifier.fillMaxSize(),
            ) {
                items(playlists, key = { it.name }) { pl -> CoverTile(pl) { openPlaylist(pl.name) } }
            }
        }
    }
}

@Composable
private fun RoundIcon(icon: ImageVector, label: String, onClick: () -> Unit) {
    Box(Modifier.size(48.dp).glass(24.dp).plop(onClick), contentAlignment = Alignment.Center) {
        Icon(icon, contentDescription = label, tint = Palette.text)
    }
}

/** A playlist cover with its name under it. */
@Composable
fun CoverTile(playlist: Playlist, onClick: () -> Unit) {
    Column(Modifier.plop(onClick)) {
        Artwork(playlist.cover, Modifier.fillMaxWidth().aspectRatio(1f), corner = 18)
        Text(playlist.name, color = Palette.text, fontWeight = FontWeight.SemiBold, maxLines = 1,
            overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(top = 8.dp, start = 2.dp))
        Text("${playlist.tracks.size} songs", color = Palette.secondary, fontSize = 13.sp, modifier = Modifier.padding(start = 2.dp))
    }
}

/** Cover art, or a dark gradient with a note when there is none. */
@Composable
fun Artwork(image: Any?, modifier: Modifier, corner: Int = 14) {
    val shape = RoundedCornerShape(corner.dp)
    Box(
        modifier.clip(shape).background(Brush.linearGradient(listOf(Palette.surface, androidx.compose.ui.graphics.Color(0xFF2A2A33)))),
        contentAlignment = Alignment.Center,
    ) {
        Icon(Icons.Filled.MusicNote, contentDescription = null, tint = Palette.secondary, modifier = Modifier.fillMaxSize(0.35f))
        if (image != null && !(image is ByteArray && image.isEmpty())) {
            AsyncImage(model = image, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
        }
    }
}

@Composable
fun PickFolderCard() {
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocumentTree()) { uri: Uri? ->
        if (uri != null) Library.setRoot(uri)
    }
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        Column(
            Modifier.widthIn(max = 520.dp).glass(26.dp).padding(30.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Text("pick your music folder.", style = SerifItalic.copy(fontSize = 28.sp), color = Palette.text)
            Text(
                "Every folder inside it is a playlist. Put one image in a folder to use it as the cover.\n" +
                    "Tip: copy your music to Music/RSMP3 on the headset, then pick that folder.",
                color = Palette.secondary, textAlign = TextAlign.Center,
            )
            Text(
                "Choose folder",
                color = androidx.compose.ui.graphics.Color.White, fontWeight = FontWeight.SemiBold,
                modifier = Modifier.clip(RoundedCornerShape(50)).background(Palette.accent).plop { picker.launch(null) }
                    .padding(horizontal = 26.dp, vertical = 14.dp),
            )
        }
    }
}

@Composable
private fun EmptyLibrary(scanning: Boolean) {
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        Text(
            if (scanning) "looking for music…" else "no playlists yet.\nmake a folder inside your music folder and put songs in it.",
            style = SerifItalic, color = Palette.secondary, textAlign = TextAlign.Center,
        )
    }
}
