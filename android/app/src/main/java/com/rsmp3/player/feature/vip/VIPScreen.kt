package com.rsmp3.player.feature.vip

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.feature.quests.Quests
import com.rsmp3.player.ui.components.BackArrow
import com.rsmp3.player.ui.components.CoinAmount
import com.rsmp3.player.ui.components.glass
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.components.rememberEconomy
import com.rsmp3.player.ui.theme.Palette
import com.rsmp3.player.ui.theme.SerifItalic
import java.text.NumberFormat

private fun fmt(n: Long) = NumberFormat.getIntegerInstance().format(n)

/** Casino VIP card (Quests.swift `VIPView`). The data lives in [Quests]. */
@Composable
fun VIPScreen(onBack: () -> Unit) {
    val eco = rememberEconomy()
    Quests.revision.collectAsState().value
    Row(Modifier.fillMaxSize().padding(24.dp)) {
        Column(Modifier.width(420.dp).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                BackArrow(onBack)
                Spacer(Modifier.weight(1f))
                CoinAmount(eco.balance, Modifier.glass(20.dp).padding(horizontal = 14.dp, vertical = 10.dp))
            }
            Text("casino vip", style = SerifItalic.copy(fontSize = 34.sp), color = Palette.text)
            Card()
            Perks()
            Text("every coin you bet counts toward your tier. tiers never go down.",
                style = SerifItalic.copy(fontSize = 14.sp), color = Palette.secondary)
        }
        Spacer(Modifier.width(24.dp))
        Tiers(Modifier.weight(1f))
    }
}

@Composable
private fun Card() {
    val t = Quests.tier
    val next = Quests.nextTier
    Column(
        Modifier.fillMaxWidth().heightIn(min = 200.dp).clip(RoundedCornerShape(24.dp))
            .background(Brush.linearGradient(t.colors))
            .border(1.dp, Color.White.copy(alpha = 0.35f), RoundedCornerShape(24.dp))
            .padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("♿ CASINO", color = Color.White, fontWeight = FontWeight.Black, fontSize = 15.sp, letterSpacing = 3.sp, modifier = Modifier.weight(1f))
            Text(t.emoji, fontSize = 30.sp)
        }
        Spacer(Modifier.height(20.dp))
        Text(t.name.uppercase(), color = Color.White, fontFamily = FontFamily.Serif, fontWeight = FontWeight.Black, fontSize = 30.sp, letterSpacing = 4.sp)
        if (next != null) {
            val have = (Quests.wagered - t.wagered).toFloat()
            val need = (next.wagered - t.wagered).toFloat()
            LinearProgressIndicator(
                progress = { (have / need).coerceIn(0f, 1f) },
                modifier = Modifier.fillMaxWidth().height(6.dp).clip(RoundedCornerShape(3.dp)),
                color = Color.White, trackColor = Color.White.copy(alpha = 0.3f),
            )
            Text("${fmt(next.wagered - Quests.wagered)} more to bet for ${next.name}", color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
        } else {
            Text("top tier. habibi, you own this casino.", color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
        }
    }
}

@Composable
private fun Perks() {
    val t = Quests.tier
    Column(Modifier.fillMaxWidth().glass(22.dp).padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text("Cashback · ${(t.cashback * 100).toInt()} %", color = Palette.text, fontWeight = FontWeight.SemiBold)
                Text("back on your net gambling losses", color = Palette.secondary, fontSize = 12.sp)
            }
            ClaimButton(Quests.cashbackReady.toLong(), Quests.cashbackReady > 0) { Quests.claimCashback() }
        }
        HorizontalDivider(color = Palette.glassBorder)
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text("Daily gift", color = Palette.text, fontWeight = FontWeight.SemiBold)
                Text(if (t.dailyGift > 0) "once a day" else "unlocks at Silver", color = Palette.secondary, fontSize = 12.sp)
            }
            ClaimButton(t.dailyGift, Quests.giftReady) { Quests.claimGift() }
        }
    }
}

@Composable
private fun ClaimButton(amount: Long, enabled: Boolean, onClick: () -> Unit) {
    Row(
        Modifier.height(38.dp).clip(RoundedCornerShape(19.dp))
            .background(if (enabled) Color(0x99FFCC00) else Color(0x22FFFFFF))
            .then(if (enabled) Modifier.plop(onClick) else Modifier)
            .alpha(if (enabled) 1f else 0.5f)
            .padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        CoinAmount(amount, size = 14.dp)
        if (enabled) Text("Claim", color = Palette.text, fontWeight = FontWeight.Black)
    }
}

@Composable
private fun Tiers(modifier: Modifier) {
    val current = Quests.tierIndex
    Column(modifier.verticalScroll(rememberScrollState()).glass(22.dp).padding(horizontal = 16.dp, vertical = 6.dp)) {
        Quests.tiers.forEachIndexed { i, t ->
            Row(Modifier.fillMaxWidth().alpha(if (i <= current) 1f else 0.55f).padding(vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically) {
                Text(t.emoji, fontSize = 22.sp, modifier = Modifier.width(36.dp))
                Column(Modifier.weight(1f)) {
                    Text(t.name, color = Palette.text, fontWeight = FontWeight.Bold, fontSize = 14.sp)
                    Text(if (t.wagered == 0L) "start" else "bet ${fmt(t.wagered)}", color = Palette.secondary, fontSize = 12.sp)
                }
                Column(horizontalAlignment = Alignment.End) {
                    Text("${(t.cashback * 100).toInt()} % cashback", color = Palette.text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                    Text(if (t.dailyGift > 0) "gift ${fmt(t.dailyGift)}/day" else "no gift", color = Palette.secondary, fontSize = 12.sp)
                }
                if (i == current) Text("✅", fontSize = 18.sp, modifier = Modifier.padding(start = 8.dp))
            }
            if (i < Quests.tiers.lastIndex) HorizontalDivider(color = Palette.glassBorder)
        }
    }
}
