package com.rsmp3.player.ui.games

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.ui.components.BackArrow
import com.rsmp3.player.ui.components.CoinAmount
import com.rsmp3.player.ui.components.CoinIcon
import com.rsmp3.player.ui.components.glass
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.components.rememberEconomy
import com.rsmp3.player.ui.theme.Palette
import com.rsmp3.player.ui.theme.SerifItalic
import com.rsmp3.player.ui.theme.ThemeStore

/** The hidden fun side (iOS: triple-tap on the home screen). */
@Composable
fun GamesHub(onBack: () -> Unit, open: (String) -> Unit) {
    val eco = rememberEconomy()
    val games = GameRegistry.all
    LazyVerticalGrid(
        columns = GridCells.Adaptive(130.dp),
        contentPadding = PaddingValues(24.dp),
        horizontalArrangement = Arrangement.spacedBy(18.dp),
        verticalArrangement = Arrangement.spacedBy(18.dp),
        modifier = Modifier.fillMaxSize(),
    ) {
        item(span = { GridItemSpan(maxLineSpan) }) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                BackArrow(onBack)
                Text("have fun!!!", style = SerifItalic.copy(fontSize = 34.sp), color = Palette.text,
                    modifier = Modifier.weight(1f).padding(start = 18.dp))
                Column(horizontalAlignment = Alignment.End) {
                    CoinAmount(eco.balance, size = 20.dp)
                    Text("level ${eco.level} · ${eco.rank.second} ${eco.rank.first}", color = Palette.secondary, fontSize = 13.sp)
                }
            }
        }
        for (section in Section.entries) {
            val list = games.filter { it.section == section }
            if (section.title.isNotEmpty()) {
                item(span = { GridItemSpan(maxLineSpan) }) {
                    Row(Modifier.padding(top = 14.dp), verticalAlignment = Alignment.Bottom) {
                        Text(section.title, fontSize = 24.sp, fontWeight = FontWeight.Bold, color = Palette.text)
                        Text("  ${section.subtitle}", style = SerifItalic.copy(fontSize = 16.sp), color = Palette.secondary)
                    }
                }
            }
            if (list.isEmpty() && section != Section.APPS) {
                item(span = { GridItemSpan(maxLineSpan) }) {
                    Text("coming soon.", style = SerifItalic.copy(fontSize = 16.sp), color = Palette.secondary)
                }
            }
            items(list, key = { it.id }) { game -> GameTile(game) { open(game.id) } }
        }
    }
}

/** Tile: a glass square with the game's picture, and its title in light serif italic under it. */
@Composable
fun GameTile(game: GameEntry, onClick: () -> Unit) {
    Column(Modifier.plop(onClick), horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.fillMaxWidth().aspectRatio(1f).glass(26.dp), contentAlignment = Alignment.Center) { game.icon() }
        Row(Modifier.padding(top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(game.title, style = SerifItalic.copy(fontSize = 17.sp), color = ThemeStore.gamesTitleColor, textAlign = TextAlign.Center)
            if (game.coins) CoinIcon(13.dp, Modifier.padding(start = 4.dp))
        }
    }
}

/** An emoji as a tile picture. */
@Composable
fun EmojiIcon(emoji: String) { Text(emoji, fontSize = 44.sp) }

/** Placeholder for a screen that a later stage builds. */
@Composable
fun ComingSoon(title: String, onBack: () -> Unit) {
    Column(Modifier.fillMaxSize().padding(24.dp)) {
        BackArrow(onBack)
        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            Text("$title\ncoming soon.", style = SerifItalic.copy(fontSize = 28.sp), color = Palette.secondary, textAlign = TextAlign.Center)
        }
    }
}
