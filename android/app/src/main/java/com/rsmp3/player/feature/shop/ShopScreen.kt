package com.rsmp3.player.feature.shop

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.economy.Economy
import com.rsmp3.player.economy.ShopCategory
import com.rsmp3.player.economy.ShopItem
import com.rsmp3.player.economy.Shop
import com.rsmp3.player.ui.components.BackArrow
import com.rsmp3.player.ui.components.CoinAmount
import com.rsmp3.player.ui.components.CoinIcon
import com.rsmp3.player.ui.components.glass
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.components.rememberEconomy
import com.rsmp3.player.ui.theme.Palette

/** The shop (EconomyViews.swift `ShopView`): category pills, then a grid of item cards. */
@Composable
fun ShopScreen(onBack: () -> Unit) {
    val eco = rememberEconomy()
    var category by rememberSaveable { mutableStateOf(ShopCategory.PET) }
    Column(Modifier.fillMaxSize().padding(horizontal = 24.dp, vertical = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            BackArrow(onBack)
            Text("Shop", color = Palette.text, fontSize = 22.sp, fontWeight = FontWeight.SemiBold,
                textAlign = TextAlign.Center, modifier = Modifier.weight(1f))
            CoinAmount(eco.balance, Modifier.glass(20.dp).padding(horizontal = 14.dp, vertical = 10.dp))
        }
        LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            items(ShopCategory.entries.filter { it != ShopCategory.SECRET }) { c ->
                val on = c == category
                Text("${c.emoji} ${c.label}", color = Palette.text, fontWeight = if (on) FontWeight.Bold else FontWeight.Normal,
                    modifier = Modifier.glass(16.dp)
                        .then(if (on) Modifier.border(1.5.dp, Palette.text.copy(alpha = 0.8f), RoundedCornerShape(16.dp)) else Modifier)
                        .plop { category = c }
                        .padding(horizontal = 14.dp, vertical = 9.dp))
            }
        }
        LazyVerticalGrid(
            columns = GridCells.Adaptive(190.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
            contentPadding = PaddingValues(bottom = 32.dp),
        ) {
            items(Shop.items.filter { it.category == category }, key = { it.id }) { ShopCard(it, eco) }
        }
    }
}

@Composable
private fun ShopCard(item: ShopItem, eco: Economy) {
    val locked = eco.level < item.minLevel
    val owned = eco.owns(item.id)
    val slot = item.slot
    val equipped = slot != null && eco.equipped(slot) == item.id
    Column(Modifier.glass(20.dp).padding(12.dp), horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Box(Modifier.fillMaxWidth().height(70.dp), contentAlignment = Alignment.Center) {
            item.hex?.let { hex ->
                Box(Modifier.size(64.dp).blur(6.dp).alpha(0.8f).clip(CircleShape).background(Color(0xFF000000 or hex.toLong(16))))
            }
            // the ♿ coin item is drawn as the real coin, never as an emoji
            Box(Modifier.alpha(if (locked) 0.4f else 1f)) {
                if (item.id == "snake.food.coin") CoinIcon(46.dp) else Text(item.emoji, fontSize = 42.sp)
            }
            if (item.isConsumable && eco.quantity(item.id) > 0) {
                Text("×${eco.quantity(item.id)}", color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.Black,
                    modifier = Modifier.align(Alignment.TopEnd).clip(RoundedCornerShape(50)).background(Color(0xD934C759))
                        .padding(horizontal = 7.dp, vertical = 3.dp))
            }
        }
        Text(item.name, color = Palette.text, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
        Text(item.desc, color = Palette.secondary, fontSize = 11.sp, textAlign = TextAlign.Center, maxLines = 3,
            modifier = Modifier.height(42.dp))
        when {
            locked -> Pill(null) { Text("🔒 Level ${item.minLevel}", color = Palette.secondary, fontWeight = FontWeight.Bold, fontSize = 13.sp) }
            item.isConsumable -> Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Pill(if (eco.balance >= item.price) Green else null, Modifier.weight(1f), onClick = { eco.buy(item) }) { CoinAmount(item.price, size = 14.dp) }
                if (item.category == ShopCategory.BOOSTS && eco.quantity(item.id) > 0) {
                    Pill(Blue, Modifier.weight(1f), onClick = { eco.useBoost(item.id) }) { Label("Use") }
                }
            }
            !owned -> Pill(if (eco.balance >= item.price) Green else null, onClick = { eco.buy(item) }) { CoinAmount(item.price, size = 14.dp) }
            slot != null -> Pill(if (equipped) Blue else null, onClick = { eco.equip(if (equipped) null else item, slot) }) {
                Label(if (equipped) "✓ Equipped" else "Equip")
            }
            else -> Pill(null) { Label("✓ Owned") }
        }
    }
}

private val Green = Color(0xFF34C759)
private val Blue = Color(0xFF0A84FF)

@Composable
private fun Label(text: String) = Text(text, color = Palette.text, fontWeight = FontWeight.Bold, fontSize = 13.sp)

@Composable
private fun Pill(tint: Color?, modifier: Modifier = Modifier.fillMaxWidth(), onClick: (() -> Unit)? = null, content: @Composable () -> Unit) {
    Box(
        modifier.height(36.dp).clip(RoundedCornerShape(12.dp))
            .background(tint?.copy(alpha = 0.45f) ?: Color(0x22FFFFFF))
            .then(if (onClick != null) Modifier.plop(onClick) else Modifier),
        contentAlignment = Alignment.Center,
    ) { content() }
}

