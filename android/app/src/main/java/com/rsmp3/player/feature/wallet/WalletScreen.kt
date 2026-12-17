package com.rsmp3.player.feature.wallet

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.data.AppleDate
import com.rsmp3.player.ui.components.BackArrow
import com.rsmp3.player.ui.components.CoinAmount
import com.rsmp3.player.ui.components.glass
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.components.rememberEconomy
import com.rsmp3.player.ui.theme.Palette
import com.rsmp3.player.ui.theme.SerifItalic
import java.text.DateFormat
import java.util.Date

/** Basic wallet: balance, level, daily bonus and the history. The full wallet comes later. */
@Composable
fun WalletScreen(onBack: () -> Unit) {
    val eco = rememberEconomy()
    Row(Modifier.fillMaxSize().padding(24.dp)) {
        Column(Modifier.width(340.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            BackArrow(onBack)
            Column(Modifier.fillMaxWidth().glass(24.dp).padding(22.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("wallet", style = SerifItalic, color = Palette.secondary)
                CoinAmount(eco.balance, size = 34.dp)
                Spacer(Modifier.height(6.dp))
                val (have, need) = eco.levelProgress
                Text("level ${eco.level} · ${eco.rank.second} ${eco.rank.first}", color = Palette.text, fontWeight = FontWeight.SemiBold)
                LinearProgressIndicator(
                    progress = { have.toFloat() / need },
                    modifier = Modifier.fillMaxWidth().height(8.dp).clip(RoundedCornerShape(4.dp)),
                    color = Palette.gold, trackColor = Color(0x33FFFFFF),
                )
                Text("$have / $need XP" + (eco.nextRank?.let { "  ·  next: ${it.second} at level ${it.first}" } ?: ""),
                    color = Palette.secondary, fontSize = 13.sp)
            }
            ActionButton(
                if (eco.canClaimDaily) "Claim daily bonus (+${eco.nextDailyAmount})" else "Daily bonus claimed · streak ${eco.dailyStreak}",
                enabled = eco.canClaimDaily,
            ) { eco.claimDaily() }
            if (eco.canClaimWelfare) ActionButton("Emergency döner fund (+150)", enabled = true) { eco.claimWelfare() }
        }
        Spacer(Modifier.width(28.dp))
        Column(Modifier.weight(1f)) {
            Text("history", style = SerifItalic.copy(fontSize = 24.sp), color = Palette.text, modifier = Modifier.padding(bottom = 8.dp))
            val fmt = DateFormat.getDateTimeInstance(DateFormat.SHORT, DateFormat.SHORT)
            LazyColumn(contentPadding = PaddingValues(bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                items(eco.history.take(200), key = { it.id }) { tx ->
                    Row(Modifier.fillMaxWidth().glass(14.dp).padding(horizontal = 16.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(tx.category.emoji, fontSize = 22.sp, modifier = Modifier.width(40.dp))
                        Column(Modifier.weight(1f)) {
                            Text(tx.note, color = Palette.text, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text(fmt.format(Date(AppleDate.toMillis(tx.date))), color = Palette.secondary, fontSize = 12.sp)
                        }
                        Text((if (tx.amount > 0) "+" else "") + tx.amount, fontWeight = FontWeight.SemiBold,
                            color = if (tx.amount >= 0) Color(0xFF34C759) else Color(0xFFFF453A))
                    }
                }
            }
        }
    }
}

@Composable
private fun ActionButton(label: String, enabled: Boolean, onClick: () -> Unit) {
    Box(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp))
            .background(if (enabled) Palette.gold else Color(0x22FFFFFF))
            .then(if (enabled) Modifier.plop(onClick) else Modifier)
            .padding(vertical = 14.dp, horizontal = 18.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(label, color = if (enabled) Color.Black else Palette.secondary, fontWeight = FontWeight.SemiBold)
    }
}
