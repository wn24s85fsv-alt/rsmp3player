package com.rsmp3.player.feature

import com.rsmp3.player.feature.empire.PropertiesScreen
import com.rsmp3.player.feature.pet.PetScreen
import com.rsmp3.player.feature.profile.ProfileScreen
import com.rsmp3.player.feature.quests.QuestsScreen
import com.rsmp3.player.feature.quests.Quests
import com.rsmp3.player.feature.shop.ShopScreen
import com.rsmp3.player.feature.vip.VIPScreen
import com.rsmp3.player.feature.wallet.WalletScreen
import com.rsmp3.player.ui.games.EmojiIcon
import com.rsmp3.player.ui.games.GameEntry
import com.rsmp3.player.ui.games.Section
import com.rsmp3.player.ui.components.CoinIcon
import androidx.compose.ui.unit.dp

/** The "apps" row at the top of the games screen. */
object AppTiles {
    val list: List<GameEntry> = listOf(
        GameEntry("wallet", "Wallet", Section.APPS, icon = { CoinIcon(56.dp) }) { WalletScreen(it) },
        GameEntry("shop", "Shop", Section.APPS, icon = { EmojiIcon("🛍️") }) { ShopScreen(it) },
        GameEntry("profile", "Profile", Section.APPS, icon = { EmojiIcon("🪪") }) { ProfileScreen(it) },
        GameEntry("pet", "Pet", Section.APPS, icon = { EmojiIcon("🦊") }) { PetScreen(it) },
        GameEntry("quests", "Missions", Section.APPS, icon = { EmojiIcon("🎯") }) { QuestsScreen(it) },
        GameEntry("vip", "VIP", Section.APPS, icon = { EmojiIcon(Quests.tier.emoji) }) { VIPScreen(it) },
        GameEntry("estate", "Estate", Section.APPS, icon = { EmojiIcon("🏘️") }) { PropertiesScreen(it) },
    )
}
