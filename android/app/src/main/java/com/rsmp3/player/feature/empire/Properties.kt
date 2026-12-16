package com.rsmp3.player.feature.empire

import com.rsmp3.player.data.AppleDate
import com.rsmp3.player.data.JsonFile
import com.rsmp3.player.data.dayKey
import com.rsmp3.player.economy.CoinCategory
import com.rsmp3.player.economy.Economy
import com.rsmp3.player.economy.Prices
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import java.text.NumberFormat
import java.util.UUID
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/** One property you can buy (Empire.swift `PropertyType`). Values match iOS v8.1. */
class PropertyType(
    val id: String, val name: String, val emoji: String,
    /** Price before the v7.7 price rise. */
    val basePrice: Long,
    /** Rent per hour at level 1. */
    val rent: Double,
    val minLevel: Int, val blurb: String,
) {
    /** What it costs now (+15 %). */
    val price: Long get() = Prices.up(basePrice)

    companion object {
        val all: List<PropertyType> = listOf(
            PropertyType("stand", "Döner stand", "🛖", 2_000, 700.0, 1, "A tiny stand on the corner. Everyone starts somewhere."),
            PropertyType("truck", "Kebab truck", "🚚", 5_000, 1_800.0, 3, "Parks outside clubs at 3 am. Prints money."),
            PropertyType("imbiss", "Imbiss", "🏪", 12_000, 4_500.0, 5, "A real shop with a real neon sign."),
            PropertyType("flats", "Apartment block", "🏢", 35_000, 13_500.0, 8, "40 tenants. 40 complaints about the smell."),
            PropertyType("hotel", "Hotel Habibi Inn", "🏨", 90_000, 36_000.0, 12, "Free döner for breakfast."),
            PropertyType("villa", "Villa", "🏰", 250_000, 100_000.0, 16, "Rented out for music videos."),
            PropertyType("factory", "Döner factory", "🏭", 600_000, 250_000.0, 22, "Feeds the whole country."),
            PropertyType("island", "Private island", "🏝️", 2_000_000, 850_000.0, 30, "Shaped like a döner. Obviously."),
            PropertyType("arena", "Döner Arena", "🏟️", 6_000_000, 2_400_000.0, 30, "60,000 seats. Halftime show is a man carving meat."),
            PropertyType("tower", "Kebab Tower", "🏙️", 18_000_000, 7_000_000.0, 32, "The tallest skewer in the world. Rotates once a day."),
            PropertyType("airline", "Döner Air", "🛫", 50_000_000, 19_000_000.0, 34, "Every seat is priority. Every meal is döner."),
            PropertyType("cruise", "Cruise ship", "🛳️", 150_000_000, 55_000_000.0, 36, "All you can eat. The buffet is one giant spit."),
            PropertyType("moon", "Moon base", "🌕", 500_000_000, 175_000_000.0, 38, "Low gravity. The onions float."),
            PropertyType("planet", "Planet Döner", "🪐", 2_000_000_000, 650_000_000.0, 40, "A whole planet. The rings are made of onion."),
            PropertyType("sun", "Döner Sun", "☀️", 8_000_000_000, 2_600_000_000.0, 40, "The hottest grill in the solar system. Never goes cold."),
            PropertyType("galaxy", "Döner Galaxy", "🌌", 30_000_000_000, 9_500_000_000.0, 42, "Billions of stars, every one of them a spit."),
            PropertyType("blackhole", "Black hole", "🕳️", 120_000_000_000, 37_000_000_000.0, 44, "Swallows döner forever. Still hungry."),
            PropertyType("timemachine", "Döner time machine", "⏳", 500_000_000_000, 150_000_000_000.0, 46, "Sells tomorrow's döner today."),
            PropertyType("multiverse", "Döner multiverse", "♾️", 2_000_000_000_000, 600_000_000_000.0, 48, "In every universe, you own the stand on the corner."),
            PropertyType("spit", "The first spit", "🔥", 10_000_000_000_000, 3_000_000_000_000.0, 50, "Where every döner ever began. Now it's yours."),
        )

        fun find(id: String): PropertyType? = all.firstOrNull { it.id == id }
    }
}

@Serializable
data class OwnedProperty(var level: Int = 1, var invested: Long = 0, var lastCollect: Double = AppleDate.now())

@Serializable
data class NewsItem(
    val id: String = UUID.randomUUID().toString().uppercase(),
    val date: Double = AppleDate.now(), val emoji: String = "", val text: String = "",
)

/**
 * The saved empire (iOS `EmpireState`, file `empire.json`). This port only has real estate;
 * crypto, rivals and heists can add their fields here later (always with defaults).
 */
@Serializable
data class EmpireState(
    var properties: MutableMap<String, OwnedProperty> = mutableMapOf(),
    var news: MutableList<NewsItem> = mutableListOf(),
    var boomDay: String? = null,
)

/** Real estate from Empire.swift: buy, upgrade (5 levels), sell, rent every full hour. */
object PropertyStore {
    /** Rent piles up for at most 72 hours. */
    const val MAX_RENT_HOURS = 72.0

    private lateinit var file: JsonFile<EmpireState>
    private var e = EmpireState()
    private val main = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val eco get() = Economy

    private val _revision = MutableStateFlow(0L)
    val revision: StateFlow<Long> = _revision.asStateFlow()

    /** Call once from App. Pays rent now and then every minute while the app is alive. */
    fun init() {
        file = JsonFile("empire.json", EmpireState.serializer())
        e = file.load { EmpireState() }
        main.launch {
            while (isActive) {
                payHourlyRent()
                delay(60_000)
            }
        }
    }

    val owned: Map<String, OwnedProperty> get() = e.properties
    val news: List<NewsItem> get() = e.news

    private fun nowSec() = AppleDate.now()

    fun news(emoji: String, text: String) {
        e.news.add(0, NewsItem(emoji = emoji, text = text))
        while (e.news.size > 80) e.news.removeAt(e.news.lastIndex)
    }

    fun setBoomToday() { e.boomDay = dayKey(); save() }

    // MARK: Rent

    fun rentPerHour(id: String): Double {
        val t = PropertyType.find(id) ?: return 0.0
        val p = e.properties[id] ?: return 0.0
        return t.rent * (1 + 0.6 * (p.level - 1))
    }

    val totalRentPerHour: Double get() = e.properties.keys.sumOf { rentPerHour(it) }

    fun pendingRent(id: String, now: Double = nowSec()): Double {
        val p = e.properties[id] ?: return 0.0
        val hours = min(MAX_RENT_HOURS, max(0.0, (now - p.lastCollect) / 3600))
        return rentPerHour(id) * hours
    }

    val totalPendingRent: Double get() = e.properties.keys.sumOf { pendingRent(it) }

    /** Pays every full hour of rent straight into the wallet; the unfinished hour keeps waiting. */
    fun payHourlyRent() {
        if (!::file.isInitialized) return
        val now = nowSec()
        var total = 0L
        for (id in e.properties.keys.toList()) {
            val p = e.properties[id] ?: continue
            val t = PropertyType.find(id) ?: continue
            val elapsed = (now - p.lastCollect) / 3600
            if (elapsed < 1) continue
            val hours = min(MAX_RENT_HOURS, elapsed).toInt().toDouble()
            val amount = (rentPerHour(id) * hours).toLong()
            p.lastCollect = if (elapsed > MAX_RENT_HOURS) now else p.lastCollect + hours * 3600
            if (amount > 0) {
                eco.earn(amount, CoinCategory.REAL_ESTATE, "Rent: ${t.name} (${hours.toInt()} h)")
                total += amount
            }
        }
        if (total > 0) {
            eco.addXP(xp(max(2L, total / 3000)), "Empire")
            eco.show("🏠 Rent paid: +${fmt(total)} ♿")
            save()
        }
    }

    // MARK: Market

    /** The property market moves every day; booms add 15 %. */
    fun marketFactor(id: String, millis: Long = System.currentTimeMillis()): Double {
        val day = (millis / 1000 / 86400).toDouble()
        val seed = id.codePoints().sum().toDouble()
        var f = 1 + 0.18 * sin(day * 0.9 + seed) + 0.07 * sin(day * 2.3 + seed * 0.5)
        if (e.boomDay == dayKey(millis)) f += 0.15
        return f
    }

    fun sellValue(id: String): Double {
        val p = e.properties[id] ?: return 0.0
        return p.invested * marketFactor(id) * 0.85
    }

    val propertyValue: Double get() = e.properties.keys.sumOf { sellValue(it) }

    fun upgradeCost(id: String): Long? {
        val t = PropertyType.find(id) ?: return null
        val p = e.properties[id] ?: return null
        if (p.level >= 5) return null
        return (t.price * 0.5 * p.level).toLong()
    }

    // MARK: Buy, upgrade, sell, collect

    fun buy(t: PropertyType) {
        if (e.properties.containsKey(t.id)) return
        if (eco.level < t.minLevel) { eco.show("Unlocks at level ${t.minLevel}"); return }
        if (!eco.spend(t.price, CoinCategory.REAL_ESTATE, "Bought ${t.name}")) return
        e.properties[t.id] = OwnedProperty(invested = t.price, lastCollect = nowSec())
        eco.addXP(xp(20 + t.price / 2000), "Empire")
        eco.count("propertiesBought")
        news(t.emoji, "You bought a ${t.name}.")
        save()
    }

    fun upgrade(id: String) {
        val cost = upgradeCost(id) ?: return
        val t = PropertyType.find(id) ?: return
        collect(id)
        if (!eco.spend(cost, CoinCategory.REAL_ESTATE, "Upgraded ${t.name}")) { save(); return }
        val p = e.properties[id] ?: return
        p.level += 1
        p.invested += cost
        eco.addXP(xp(10 + cost / 2000), "Empire")
        save()
    }

    fun sell(id: String) {
        val t = PropertyType.find(id) ?: return
        if (!e.properties.containsKey(id)) return
        collect(id)
        val value = sellValue(id).toLong()
        e.properties.remove(id)
        eco.earn(value, CoinCategory.REAL_ESTATE, "Sold ${t.name}")
        news(t.emoji, "You sold your ${t.name} for ${fmt(value)}.")
        save()
    }

    private fun collect(id: String) {
        val p = e.properties[id] ?: return
        val amount = pendingRent(id).toLong()
        val now = nowSec()
        if (p.lastCollect < now) p.lastCollect = now
        if (amount > 0) eco.earn(amount, CoinCategory.REAL_ESTATE, "Rent: ${PropertyType.find(id)?.name ?: id}")
    }

    fun collectAll() {
        val total = totalPendingRent.toLong()
        for (id in e.properties.keys.toList()) collect(id)
        if (total > 0) eco.addXP(xp(max(2L, total / 300)), "Empire")
        save()
    }

    /** Stops rent for a while (repairs, outages). For random events. */
    fun pauseRent(id: String, hours: Double) {
        collect(id)
        val p = e.properties[id] ?: return
        p.lastCollect = max(p.lastCollect, nowSec()) + hours * 3600
        save()
    }

    fun save() {
        _revision.value += 1
        file.save(e.copy(
            properties = e.properties.mapValues { it.value.copy() }.toMutableMap(),
            news = e.news.toMutableList(),
        ))
    }

    /** XP is an Int; the biggest properties would overflow it. */
    private fun xp(n: Long): Int = n.coerceAtMost(50_000_000).toInt()

    fun fmt(n: Long): String = NumberFormat.getIntegerInstance().format(n)
}
