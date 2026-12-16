package com.rsmp3.player.feature.pet

import androidx.compose.ui.graphics.Color
import com.rsmp3.player.data.AppleDate
import com.rsmp3.player.data.JsonFile
import com.rsmp3.player.economy.CoinCategory
import com.rsmp3.player.economy.Economy
import com.rsmp3.player.economy.Shop
import kotlinx.coroutines.Job
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.util.UUID
import kotlin.random.Random

// Port of Pet.swift: the 🦊 pet with needs, rooms, poop and 5 evolution stages.
// Saved in pet.json (dates as seconds since 2001, like iOS).

@Serializable
data class Poop(val id: String = UUID.randomUUID().toString(), val x: Double, val y: Double)

@Serializable
data class PetState(
    val name: String = "Foxy",
    val hunger: Double = 80.0,
    @SerialName("fun") val fun_: Double = 80.0,
    val energy: Double = 85.0,
    val hygiene: Double = 90.0,
    val health: Double = 100.0,
    val born: Double = AppleDate.now(),
    val lastUpdate: Double = AppleDate.now(),
    val asleep: Boolean = false,
    val poops: List<Poop> = emptyList(),
    val lastPoop: Double = AppleDate.now(),
    val careXP: Int = 0,
    val ranAway: Boolean = false,
)

data class PetStage(val level: Int, val name: String, val scale: Float, val decay: Double, val aura: List<Color>, val orbit: String?)

object PetStore {
    val stages = listOf(
        PetStage(1, "Kit", 0.72f, 1.0, emptyList(), null),
        PetStage(5, "Fox", 1.0f, 0.95, emptyList(), null),
        PetStage(10, "Royal fox", 1.05f, 0.9, listOf(Color.Yellow.copy(alpha = 0.5f)), "✨"),
        PetStage(20, "Mystic fox", 1.1f, 0.85, listOf(Color(0xFFAF52DE).copy(alpha = 0.6f), Color(0xFF007AFF).copy(alpha = 0.4f)), "🌟"),
        PetStage(35, "Nine-tailed kitsune", 1.15f, 0.75,
            listOf(Color(0xFFFF9500).copy(alpha = 0.7f), Color(0xFFFF3B30).copy(alpha = 0.5f), Color.Yellow.copy(alpha = 0.4f)), "🔥"),
    )

    private lateinit var file: JsonFile<PetState>
    private val _state = MutableStateFlow(PetState())
    val state: StateFlow<PetState> = _state.asStateFlow()
    private val p get() = _state.value

    private val _bubble = MutableStateFlow<String?>(null)
    val bubble: StateFlow<String?> = _bubble.asStateFlow()
    private val _eating = MutableStateFlow<String?>(null)
    val eating: StateFlow<String?> = _eating.asStateFlow()
    private val _evolved = MutableStateFlow<PetStage?>(null)
    val evolved: StateFlow<PetStage?> = _evolved.asStateFlow()

    private val scope = MainScope()
    private var bubbleJob: Job? = null

    fun init() {
        file = JsonFile("pet.json", PetState.serializer())
        _state.value = file.load { PetState() }
        update()
    }

    private fun set(new: PetState) {
        _state.value = clamp(new)
        file.save(_state.value)
    }

    val level: Int get() = 1 + p.careXP / 120
    private fun stageOf(lv: Int) = stages.last { lv >= it.level }
    val stage: PetStage get() = stageOf(level)
    val nextStage: PetStage? get() = stages.firstOrNull { it.level > level }
    val ageDays: Int get() = ((AppleDate.now() - p.born) / 86_400).toInt().coerceAtLeast(0)
    val sick: Boolean get() = p.health < 35
    val mood: Double get() = (p.hunger + p.fun_ + p.energy + p.hygiene) / 4

    val moodEmoji: String get() = when {
        p.ranAway -> "💨"
        p.asleep -> "😴"
        sick -> "🤒"
        mood >= 75 -> "😄"
        mood >= 50 -> "🙂"
        mood >= 25 -> "😕"
        else -> "😢"
    }

    fun dismissEvolution() { _evolved.value = null }

    // MARK: Time passing

    fun update(musicPlaying: Boolean = false) {
        var s = p
        if (s.ranAway) return
        val now = AppleDate.now()
        val dt = ((now - s.lastUpdate) / 3600).coerceIn(0.0, 72.0) * stage.decay
        s = s.copy(lastUpdate = now)
        if (dt <= 0) { _state.value = s; return }
        val bed = if (Economy.owns("toy.bed")) 2.0 else 1.0
        if (s.asleep) {
            s = s.copy(
                hunger = s.hunger - 2.5 * dt, fun_ = s.fun_ - 1 * dt,
                energy = s.energy + 18 * bed * dt, hygiene = s.hygiene - 1.5 * dt,
            )
            if (s.energy >= 100) { s = s.copy(asleep = false); say("Good morning! ☀️") }
        } else {
            s = s.copy(
                hunger = s.hunger - 5 * dt,
                fun_ = s.fun_ - (if (musicPlaying) -12.0 else 4.0) * dt,
                energy = s.energy - 3.5 * dt,
                hygiene = s.hygiene - (2.5 + s.poops.size * 1.5) * dt,
            )
            if (now - s.lastPoop > 3 * 3600 && s.poops.size < 4) {
                s = s.copy(lastPoop = now, poops = s.poops + Poop(x = Random.nextDouble(0.12, 0.88), y = Random.nextDouble(0.62, 0.82)))
            }
        }
        if (s.hunger < 15 || s.hygiene < 15 || s.energy < 5) s = s.copy(health = s.health - 4 * dt)
        else if (s.hunger > 50 && s.hygiene > 50) s = s.copy(health = s.health + 2 * dt)
        s = clamp(s)
        if (s.health <= 0) s = s.copy(ranAway = true, asleep = false)
        set(s)
    }

    private fun clamp(s: PetState) = s.copy(
        hunger = s.hunger.coerceIn(0.0, 100.0), fun_ = s.fun_.coerceIn(0.0, 100.0),
        energy = s.energy.coerceIn(0.0, 100.0), hygiene = s.hygiene.coerceIn(0.0, 100.0),
        health = s.health.coerceIn(0.0, 100.0),
    )

    // MARK: Care

    private fun care(xp: Int) {
        val before = level
        val stageBefore = stage.name
        set(p.copy(careXP = p.careXP + xp))
        if (level > before) {
            say("I'm level $level now! 🎉")
            Economy.earn(level * 30, CoinCategory.PET, "${p.name} reached level $level")
            Economy.addXP(40, "Pet")
        }
        if (stage.name != stageBefore) {
            Economy.earn(stage.level * 100, CoinCategory.PET, "${p.name} evolved into a ${stage.name}")
            Economy.addXP(stage.level * 10, "Pet")
            _evolved.value = stage
        }
    }

    fun feed(id: String) {
        if (p.ranAway) return
        if (p.asleep) { say("zzz… (I'm sleeping)"); return }
        val effect = Shop.foodEffects[id] ?: return
        val item = Shop.item(id) ?: return
        val medicine = id == "food.medicine" || id == "food.vitamins"
        if (!medicine && effect.hunger > 0 && p.hunger >= 97) { say("I'm full! 🫃"); return }
        if (!Economy.consume(id)) return
        set(p.copy(
            hunger = p.hunger + effect.hunger, fun_ = p.fun_ + effect.fun_, energy = p.energy + effect.energy,
            hygiene = p.hygiene + effect.hygiene, health = p.health + effect.health,
        ))
        care(6)
        Economy.addXP(3, "Pet")
        Economy.count("petFeeds")
        _eating.value = item.emoji
        scope.launch { delay(900); _eating.value = null }
        say(listOf("Yummy! 😋", "Mmm ${item.name.lowercase()}!", "More please!", "Best owner ever ❤️").random())
    }

    fun stroke() {
        if (p.ranAway || p.asleep) return
        val ball = if (Economy.owns("toy.ball")) 2.0 else 1.0
        set(p.copy(fun_ = p.fun_ + 2.5 * ball))
        Economy.count("petPets")
        if ((Economy.counters["petPets"] ?: 0.0).toInt() % 10 == 0) {
            care(3)
            Economy.addXP(2, "Pet")
            say(listOf("hehe ❤️", "that tickles!", "again again!", "I love you habibi").random())
        }
    }

    /** Scrubbing in the bath. True when it just became fully clean. */
    fun scrub(): Boolean {
        if (p.ranAway || p.asleep) return false
        val bath = if (Economy.owns("toy.bath")) 2.0 else 1.0
        val wasDirty = p.hygiene < 99
        set(p.copy(hygiene = p.hygiene + 1.6 * bath))
        if (wasDirty && p.hygiene >= 99.5) {
            care(5)
            Economy.addXP(3, "Pet")
            Economy.count("petWashes")
            say("Squeaky clean! ✨")
            return true
        }
        return false
    }

    fun clean(poop: Poop) {
        set(p.copy(poops = p.poops.filter { it.id != poop.id }, hygiene = p.hygiene + 5))
        care(2)
        Economy.addXP(1, "Pet")
    }

    fun toggleSleep() {
        if (p.ranAway) return
        if (!p.asleep && p.energy > 90) { say("I'm not tired!"); return }
        set(p.copy(asleep = !p.asleep))
        if (p.asleep) {
            care(4)
            Economy.addXP(3, "Pet")
            say("Good night… 🌙")
        } else say("I'm up!")
    }

    /** For games/events that make the pet ill. */
    fun sicken(amount: Double) {
        if (p.ranAway) return
        set(p.copy(health = p.health - amount, hygiene = p.hygiene - amount / 2))
    }

    fun rename(name: String) {
        val clean = name.trim()
        if (clean.isEmpty()) return
        set(p.copy(name = clean.take(20)))
    }

    fun callBack(): Boolean {
        if (!p.ranAway || !Economy.spend(345, CoinCategory.PET, "Bring ${p.name} home")) return false
        set(p.copy(ranAway = false, hunger = 60.0, fun_ = 60.0, energy = 60.0, hygiene = 60.0, health = 60.0,
            poops = emptyList(), lastUpdate = AppleDate.now()))
        say("I missed you… 🥺")
        return true
    }

    // MARK: Talking

    fun say(text: String) {
        bubbleJob?.cancel()
        _bubble.value = text
        bubbleJob = scope.launch { delay(2_800); _bubble.value = null }
    }

    fun idleThought(musicPlaying: Boolean): String = when {
        sick -> "I feel sick… 💊"
        p.hunger < 25 -> "I'm sooo hungry habibi 🥙"
        p.hygiene < 25 -> "I smell like onions 🧅"
        p.energy < 20 -> "so sleepy… 😪"
        p.poops.isNotEmpty() -> "uh… can you clean that? 💩"
        p.fun_ < 25 -> "play some music for me? 🎶"
        musicPlaying -> listOf("this song slaps 🎶", "*dances*", "turn it up!", "who sings this??").random()
        else -> listOf("I love you ❤️", "what are we listening to today?", "döner later?", "you're my favourite human",
            "*wags tail*", "habibi 🦊").random()
    }
}
