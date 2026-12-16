package com.rsmp3.player.feature.empire

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.economy.Economy
import com.rsmp3.player.ui.components.BackArrow
import com.rsmp3.player.ui.components.CoinAmount
import com.rsmp3.player.ui.components.glass
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.components.rememberEconomy
import com.rsmp3.player.ui.theme.Palette
import com.rsmp3.player.ui.theme.SerifItalic
import kotlinx.coroutines.delay

private val Green = Color(0xFF34C759)
private val Blue = Color(0xFF0A84FF)
private val Red = Color(0xFFFF453A)

/** Real estate (EmpireViews.swift `RealEstateView`): skyline + rent on the left, properties on the right. */
@Composable
fun PropertiesScreen(onBack: () -> Unit) {
    val eco = rememberEconomy()
    PropertyStore.revision.collectAsState().value
    var tick by remember { mutableLongStateOf(0L) }
    var confirmSell by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(Unit) {
        while (true) { PropertyStore.payHourlyRent(); delay(1000); tick++ }
    }
    if (tick < 0) return // reading tick re-draws the pending rent every second

    val owned = PropertyType.all.filter { PropertyStore.owned.containsKey(it.id) }
    val forSale = PropertyType.all.filter { !PropertyStore.owned.containsKey(it.id) }

    Row(Modifier.fillMaxSize().padding(24.dp)) {
        Column(Modifier.width(360.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                BackArrow(onBack)
                Text("🏘️ Real estate", color = Palette.text, fontSize = 22.sp, fontWeight = FontWeight.Bold,
                    modifier = Modifier.padding(start = 14.dp).weight(1f))
            }
            CoinAmount(eco.balance, Modifier.glass(20.dp).padding(horizontal = 14.dp, vertical = 10.dp))
            Skyline(owned)
            RentCard()
        }
        LazyColumn(Modifier.weight(1f).padding(start = 24.dp), verticalArrangement = Arrangement.spacedBy(12.dp),
            contentPadding = PaddingValues(bottom = 32.dp)) {
            items(owned, key = { "own." + it.id }) { OwnedCard(it, eco) { confirmSell = it.id } }
            if (forSale.isNotEmpty()) item {
                Text("For sale", color = Palette.text, fontWeight = FontWeight.SemiBold, fontSize = 17.sp, modifier = Modifier.padding(top = 6.dp))
            }
            items(forSale, key = { "sale." + it.id }) { ForSaleRow(it, eco) }
        }
    }

    confirmSell?.let { id ->
        AlertDialog(
            onDismissRequest = { confirmSell = null },
            title = { Text("Sell this property?") },
            confirmButton = {
                TextButton({ PropertyStore.sell(id); confirmSell = null }) {
                    Text("Sell for ${PropertyStore.fmt(PropertyStore.sellValue(id).toLong())}", color = Red)
                }
            },
            dismissButton = { TextButton({ confirmSell = null }) { Text("Cancel") } },
        )
    }
}

@Composable
private fun Skyline(owned: List<PropertyType>) {
    Box(
        Modifier.fillMaxWidth().height(150.dp).clip(RoundedCornerShape(24.dp))
            .background(Brush.verticalGradient(listOf(Color(0.25f, 0.3f, 0.6f), Color(0.9f, 0.55f, 0.4f)))),
        contentAlignment = Alignment.BottomCenter,
    ) {
        Box(Modifier.fillMaxWidth().height(18.dp).background(Color.Black.copy(alpha = 0.35f)))
        if (owned.isEmpty()) {
            Text("your empire starts here", style = SerifItalic.copy(fontSize = 16.sp), color = Color.White,
                modifier = Modifier.padding(bottom = 44.dp))
        }
        // show the newest ones if there are too many to fit
        Row(Modifier.padding(bottom = 10.dp), horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.Bottom) {
            owned.takeLast(7).forEach { t ->
                val lv = PropertyStore.owned[t.id]?.level ?: 1
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text("⭐".repeat(lv), fontSize = 6.sp)
                    Text(t.emoji, fontSize = (24 + lv * 3).sp)
                }
            }
        }
    }
}

@Composable
private fun RentCard() {
    val pending = PropertyStore.totalPendingRent
    Column(Modifier.fillMaxWidth().glass(22.dp).padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row {
            Column(Modifier.weight(1f)) {
                Text("Rent waiting", color = Palette.secondary, fontSize = 12.sp)
                CoinAmount(pending.toLong(), size = 22.dp)
            }
            Column(horizontalAlignment = Alignment.End) {
                Text("per hour", color = Palette.secondary, fontSize = 12.sp)
                Text(PropertyStore.fmt(PropertyStore.totalRentPerHour.toLong()), color = Palette.text, fontWeight = FontWeight.SemiBold)
            }
        }
        Button("Collect rent", if (pending >= 1) Green else null, Modifier.fillMaxWidth().height(48.dp),
            onClick = if (pending >= 1) ({ PropertyStore.collectAll() }) else null)
        Text("Rent pays into your wallet every full hour. It piles up for at most 3 days.", color = Palette.secondary, fontSize = 11.sp)
    }
}

@Composable
private fun OwnedCard(t: PropertyType, eco: Economy, onSell: () -> Unit) {
    val p = PropertyStore.owned[t.id] ?: return
    val factor = PropertyStore.marketFactor(t.id)
    Column(Modifier.fillMaxWidth().glass(22.dp).padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(t.emoji, fontSize = 38.sp)
            Column(Modifier.padding(start = 12.dp)) {
                Text(t.name, color = Palette.text, fontWeight = FontWeight.SemiBold, fontSize = 17.sp)
                Text("⭐".repeat(p.level) + "☆".repeat(5 - p.level), color = Palette.text, fontSize = 12.sp)
                Text("${PropertyStore.fmt(PropertyStore.rentPerHour(t.id).toLong())} per hour · waiting ${PropertyStore.fmt(PropertyStore.pendingRent(t.id).toLong())}",
                    color = Palette.secondary, fontSize = 12.sp)
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text("Worth ${PropertyStore.fmt(PropertyStore.sellValue(t.id).toLong())}", color = Palette.text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
            Text("market %s%.0f%%".format(if (factor >= 1) "+" else "", (factor - 1) * 100), fontSize = 12.sp,
                fontWeight = FontWeight.Bold, color = if (factor >= 1) Green else Red)
        }
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            val cost = PropertyStore.upgradeCost(t.id)
            if (cost != null) {
                Button(null, if (eco.balance >= cost) Blue else Blue.copy(alpha = 0.35f), Modifier.weight(1f).height(42.dp),
                    onClick = { PropertyStore.upgrade(t.id) }) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text("Upgrade", color = Palette.text, fontWeight = FontWeight.Bold)
                        CoinAmount(cost, size = 13.dp)
                    }
                }
            } else {
                Button("Max level", null, Modifier.weight(1f).height(42.dp))
            }
            Button("Sell", Red.copy(alpha = 0.35f), Modifier.width(80.dp).height(42.dp), onClick = onSell)
        }
    }
}

@Composable
private fun ForSaleRow(t: PropertyType, eco: Economy) {
    val locked = eco.level < t.minLevel
    Row(Modifier.fillMaxWidth().glass(18.dp).padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(t.emoji, fontSize = 32.sp, modifier = Modifier.alpha(if (locked) 0.4f else 1f))
        Column(Modifier.weight(1f).padding(horizontal = 12.dp)) {
            Text(t.name, color = Palette.text, fontWeight = FontWeight.SemiBold)
            Text(t.blurb, color = Palette.secondary, fontSize = 11.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
            Text("${PropertyStore.fmt(t.rent.toLong())} rent per hour", color = Green, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
        }
        Button(null, if (!locked && eco.balance >= t.price) Green else null, Modifier.height(36.dp).padding(horizontal = 0.dp),
            onClick = if (locked) null else ({ PropertyStore.buy(t) })) {
            Box(Modifier.padding(horizontal = 10.dp)) {
                if (locked) Text("🔒 ${t.minLevel}", color = Palette.secondary, fontWeight = FontWeight.Bold, fontSize = 13.sp)
                else CoinAmount(t.price, size = 13.dp)
            }
        }
    }
}

@Composable
private fun Button(
    label: String?, tint: Color?, modifier: Modifier, onClick: (() -> Unit)? = null,
    content: @Composable () -> Unit = { Text(label ?: "", color = Palette.text, fontWeight = FontWeight.Bold) },
) {
    Box(
        modifier.clip(RoundedCornerShape(14.dp))
            .background(tint?.copy(alpha = minOf(tint.alpha, 0.5f)) ?: Color(0x22FFFFFF))
            .then(if (onClick != null) Modifier.plop(onClick) else Modifier),
        contentAlignment = Alignment.Center,
    ) { content() }
}
