package com.rsmp3.player.feature.quests

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.ui.components.BackArrow
import com.rsmp3.player.ui.components.CoinAmount
import com.rsmp3.player.ui.components.glass
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.components.rememberEconomy
import com.rsmp3.player.ui.theme.Palette
import com.rsmp3.player.ui.theme.SerifItalic
import kotlinx.coroutines.delay
import java.text.NumberFormat
import java.time.Duration
import java.time.LocalDateTime

/** Reads the quests inside a composable and recomposes when they change. */
@Composable
fun rememberQuests(): Quests {
    Quests.revision.collectAsState().value
    return Quests
}

/** Missions & challenges (iOS: QuestsView). */
@Composable
fun QuestsScreen(onBack: () -> Unit) {
    val quests = rememberQuests()
    val eco = rememberEconomy()
    // ticks once a minute for the "new in …" timers
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(Unit) { while (true) { delay(60_000); now = System.currentTimeMillis() } }

    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
        Column(
            Modifier.widthIn(max = 760.dp).fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp, vertical = 16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                BackArrow(onBack)
                Spacer(Modifier.weight(1f))
                Box(Modifier.glass(20.dp).padding(horizontal = 12.dp, vertical = 10.dp)) { CoinAmount(eco.balance) }
            }
            Text("missions", style = SerifItalic.copy(fontSize = 34.sp), color = Palette.text)

            QuestSection(QuestPeriod.MISSIONS, now) {
                quests.missions.forEach { (q, coins) -> QuestRow(q, QuestPeriod.MISSIONS, coins) }
            }
            QuestSection(QuestPeriod.DAILY, now) { QuestRow(quests.daily, QuestPeriod.DAILY, QuestPeriod.DAILY.reward, big = true) }
            QuestSection(QuestPeriod.WEEKLY, now) { QuestRow(quests.weekly, QuestPeriod.WEEKLY, QuestPeriod.WEEKLY.reward, big = true) }
            QuestSection(QuestPeriod.MONTHLY, now) { QuestRow(quests.monthly, QuestPeriod.MONTHLY, QuestPeriod.MONTHLY.reward, big = true) }

            Text(
                "missions and challenges change by themselves. finish one, then tap claim.",
                style = SerifItalic.copy(fontSize = 14.sp), color = Palette.secondary,
                modifier = Modifier.padding(bottom = 30.dp),
            )
        }
    }
}

@Composable
private fun QuestSection(p: QuestPeriod, @Suppress("UNUSED_PARAMETER") now: Long, content: @Composable () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(p.title.lowercase(), style = SerifItalic.copy(fontSize = 17.sp), color = Palette.text, modifier = Modifier.weight(1f))
            Text("new in " + timeLeft(Quests.ends(p)), fontSize = 12.sp, color = Palette.secondary)
        }
        content()
    }
}

fun timeLeft(end: LocalDateTime): String {
    val secs = Duration.between(LocalDateTime.now(), end).seconds.coerceAtLeast(0)
    val d = secs / 86_400; val h = secs % 86_400 / 3600; val m = secs % 3600 / 60
    return when {
        d > 0 -> "${d}d ${h}h"
        h > 0 -> "${h}h ${m}m"
        else -> "${m}m"
    }
}

private fun short(v: Double): String {
    val n = v.toLong()
    return if (n >= 10_000) "${n / 1000}k" else NumberFormat.getIntegerInstance().format(n)
}

@Composable
private fun QuestRow(quest: QuestDef, period: QuestPeriod, coins: Int, big: Boolean = false) {
    val quests = rememberQuests()
    val have = quests.progress(quest, period)
    val done = have >= quest.goal
    val claimed = quests.claimed(quest, period)
    Row(
        Modifier.fillMaxWidth().glass(if (big) 22.dp else 18.dp).alpha(if (claimed) 0.6f else 1f).padding(if (big) 16.dp else 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(quest.emoji, fontSize = if (big) 34.sp else 26.sp)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(quest.text, color = Palette.text, fontWeight = FontWeight.SemiBold, fontSize = if (big) 17.sp else 15.sp)
            LinearProgressIndicator(
                progress = { (have / quest.goal).toFloat().coerceIn(0f, 1f) },
                color = if (done) Color(0xFF34C759) else Color(0xFFFFCC00),
                trackColor = Color.White.copy(alpha = 0.15f),
                modifier = Modifier.fillMaxWidth().height(5.dp).clip(RoundedCornerShape(3.dp)),
            )
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text("${short(minOf(have, quest.goal))} / ${short(quest.goal)}", fontSize = 12.sp, color = Palette.secondary, modifier = Modifier.weight(1f))
                CoinAmount(coins, size = 12.dp)
                Text("· ${period.xp} XP", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Palette.secondary)
            }
        }
        when {
            claimed -> Icon(Icons.Filled.CheckCircle, contentDescription = "claimed", tint = Color(0xFF34C759), modifier = Modifier.size(28.dp))
            done -> Text(
                "Claim", color = Color.Black, fontWeight = FontWeight.Black,
                modifier = Modifier.clip(RoundedCornerShape(18.dp)).background(Color(0xFFFFCC00))
                    .plop { quests.claim(quest, period, coins) }.padding(horizontal = 16.dp, vertical = 9.dp),
            )
        }
    }
}
