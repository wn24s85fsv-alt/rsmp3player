package com.rsmp3.player.ui

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.economy.Economy
import com.rsmp3.player.ui.components.CoinAmount
import com.rsmp3.player.ui.components.glass
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.theme.Palette
import com.rsmp3.player.ui.theme.SerifItalic

/** Toasts ("Not enough ♿ coins", achievements) and the level-up card, on top of every screen. */
@Composable
fun EconomyOverlay() {
    val toast by Economy.toast.collectAsState()
    val levelUp by Economy.levelUp.collectAsState()
    Box(Modifier.fillMaxSize()) {
        AnimatedVisibility(
            visible = toast != null,
            enter = slideInVertically { -it } + fadeIn(),
            exit = slideOutVertically { -it } + fadeOut(),
            modifier = Modifier.align(Alignment.TopCenter).padding(top = 16.dp),
        ) {
            Text(
                toast ?: "",
                color = Palette.text, fontWeight = FontWeight.SemiBold,
                modifier = Modifier.background(Color(0xE6202026), RoundedCornerShape(50)).padding(horizontal = 22.dp, vertical = 12.dp),
            )
        }
        val lv = levelUp
        if (lv != null) {
            Box(
                Modifier.fillMaxSize().background(Color(0xAA000000)).plop { Economy.dismissLevelUp() },
                contentAlignment = Alignment.Center,
            ) {
                AnimatedVisibility(visible = true, enter = scaleIn() + fadeIn()) {
                    Column(
                        Modifier.width(320.dp).glass(28.dp).background(Color(0xFF16161C)).padding(28.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        Text("⭐", fontSize = 54.sp)
                        Text("level $lv!!!", style = SerifItalic.copy(fontSize = 34.sp), color = Palette.gold)
                        val rank = Economy.ranks.lastOrNull { lv >= it.first }
                        if (rank != null) Text("${rank.third} ${rank.second}", color = Palette.text, fontSize = 18.sp)
                        CoinAmount(lv * 50, size = 20.dp, color = Palette.gold)
                        Text("tap to continue", color = Palette.secondary, fontSize = 13.sp, textAlign = TextAlign.Center)
                    }
                }
            }
        }
    }
}
