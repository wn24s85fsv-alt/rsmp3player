package com.rsmp3.player.economy

import androidx.compose.ui.graphics.Color
import com.rsmp3.player.data.AppleDate
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.util.UUID

/** Where coins came from or went to. Names match the iOS raw values. */
@Serializable
enum class CoinCategory(val label: String, val emoji: String, val color: Color) {
    @SerialName("gambling") GAMBLING("Gambling", "🎰", Color(0xFFAF52DE)),
    @SerialName("games") GAMES("Games", "🎮", Color(0xFF0A84FF)),
    @SerialName("listening") LISTENING("Listening", "🎧", Color(0xFFFF2D55)),
    @SerialName("shop") SHOP("Shop", "🛍️", Color(0xFFFF9500)),
    @SerialName("pet") PET("Pet", "🦊", Color(0xFFF28026)),
    @SerialName("bonus") BONUS("Bonuses", "🎁", Color(0xFF34C759)),
    @SerialName("boss") BOSS("Boss fights", "🧅", Color(0xFFFF3B30)),
    @SerialName("levels") LEVELS("Level ups", "⭐", Color(0xFFFFCC00)),
    @SerialName("exchange") EXCHANGE("Döner exchange (old)", "🥙", Color(0xFFA2845E)),
    @SerialName("achievements") ACHIEVEMENTS("Achievements", "🏆", Color(0xFF00C7BE)),
    @SerialName("stocks") STOCKS("Stocks", "📈", Color(0xFF30B0C7)),
    @SerialName("bank") BANK("Bank", "🏦", Color(0xFF5856D6)),
    @SerialName("lottery") LOTTERY("Lottery", "🎟️", Color(0xFF32ADE6)),
    @SerialName("realEstate") REAL_ESTATE("Real estate", "🏘️", Color(0xFF99734D)),
    @SerialName("crypto") CRYPTO("Crypto", "💹", Color(0xFFF2991A)),
    @SerialName("heist") HEIST("Heists", "🦹", Color(0xFF8E8E93));
}

@Serializable
data class CoinTransaction(
    val id: String = UUID.randomUUID().toString().uppercase(),
    var date: Double = AppleDate.now(),   // seconds since 2001, like iOS
    var amount: Int,                      // + income, − spending
    val category: CoinCategory,
    val note: String,
)
