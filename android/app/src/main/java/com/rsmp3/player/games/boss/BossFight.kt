package com.rsmp3.player.games.boss

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.*
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.economy.Economy
import com.rsmp3.player.economy.EquipSlot
import com.rsmp3.player.games.*
import com.rsmp3.player.ui.components.CoinAmount
import com.rsmp3.player.ui.components.glass
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.theme.Palette
import kotlin.math.*

// Boss fight (iOS BossFight.swift): three onion bosses, bullet-hell. Gear from the shop:
// the weapon sets fire rate, damage and spread, the armor adds hearts.
// On the Quest you steer by pointing; the ♿ fires by itself.

private class BossInfo(val tier: Int, val name: String, val emoji: String, val hp: Float, val speed: Float, val coins: Int, val xp: Int, val taunt: String)

private val BOSSES = listOf(
    BossInfo(1, "The Giant Onion", "🧅", 900f, 1.0f, 600, 300, "I will make you cry."),
    BossInfo(2, "Garlic King", "🧄", 2200f, 1.2f, 1800, 800, "Your breath will never recover."),
    BossInfo(3, "Zwiebel Supreme", "🧅", 5000f, 1.4f, 6000, 2000, "I am the final layer."),
)

private class Weapon(val emoji: String, val interval: Float, val damage: Float, val spread: Int, val laser: Boolean)

private fun weapon(): Weapon = when (Economy.equipped(EquipSlot.WEAPON)) {
    "weapon.sauce" -> Weapon("🧴", 0.22f, 16f, 1, false)
    "weapon.chili" -> Weapon("🌶️", 0.26f, 11f, 3, false)
    "weapon.ayran" -> Weapon("🥛", 0.07f, 7f, 1, true)
    "weapon.knife" -> Weapon("🔪", 0.25f, 14f, 5, false)
    "weapon.thunder" -> Weapon("⚡", 0.2f, 15f, 7, false)
    else -> Weapon("🥙", 0.22f, 10f, 1, false)
}

private fun armor(): Int = when (Economy.equipped(EquipSlot.ARMOR)) {
    "armor.shield" -> 1; "armor.helmet" -> 2; "armor.vest" -> 3; "armor.angel" -> 4; else -> 0
}

private class BossModel(val boss: BossInfo) : GameModel() {
    var phase by mutableStateOf(Phase.READY)
    var won = false
    val weapon = weapon()
    val maxHearts = 3 + armor()
    var hearts by mutableIntStateOf(maxHearts)
    var hp by mutableFloatStateOf(boss.hp)
    var x = 0.5f; var y = 0.85f
    var tx = 0.5f; var ty = 0.85f
    var bx = 0.5f
    val by = 0.15f
    val shots = mutableListOf<FloatArray>()     // x, y, vx, vy
    val bullets = mutableListOf<FloatArray>()   // x, y, vx, vy
    private var fire = 0f
    private var attack = 1f
    private var clock = 0f
    private var invuln = 0f
    val stage: Int get() = if (hp > boss.hp * 0.66f) 1 else if (hp > boss.hp * 0.33f) 2 else 3
    val blinking: Boolean get() = invuln > 0 && (invuln * 10).toInt() % 2 == 0

    fun point(px: Float, py: Float) {
        tx = px.coerceIn(0.04f, 0.96f); ty = py.coerceIn(0.4f, 0.96f)
        if (phase == Phase.READY) phase = Phase.PLAYING
    }

    fun step(dt: Float) {
        clock += dt
        x += (tx - x) * min(1f, dt * 10f); y += (ty - y) * min(1f, dt * 10f)
        bx = 0.5f + 0.35f * sin(clock * 0.7f * boss.speed)
        // your fire
        fire -= dt
        if (fire <= 0) {
            fire = weapon.interval
            val n = weapon.spread
            for (i in 0 until n) {
                val a = (i - (n - 1) / 2f) * 0.12f
                shots.add(floatArrayOf(x, y - 0.03f, sin(a) * 1.4f, -cos(a) * (if (weapon.laser) 2.2f else 1.4f)))
            }
        }
        // boss attacks
        attack -= dt
        if (attack <= 0) {
            val sp = 0.35f * boss.speed
            when (stage) {
                1 -> { val a = atan2(y - by, x - bx); for (k in -1..1) bullets.add(floatArrayOf(bx, by, cos(a + k * 0.2f) * sp, sin(a + k * 0.2f) * sp)) }
                2 -> { val n = 12 + boss.tier * 2; val off = clock; for (k in 0 until n) { val a = off + k * 2 * PI.toFloat() / n; bullets.add(floatArrayOf(bx, by, cos(a) * sp, sin(a) * sp)) } }
                else -> {
                    for (k in 0 until 4) { val a = clock * 2.3f + k * PI.toFloat() / 2; bullets.add(floatArrayOf(bx, by, cos(a) * sp * 1.1f, sin(a) * sp * 1.1f)) }
                    val a = atan2(y - by, x - bx); bullets.add(floatArrayOf(bx, by, cos(a) * sp * 1.4f, sin(a) * sp * 1.4f))
                }
            }
            attack = when (stage) { 1 -> 0.9f; 2 -> 1.3f; else -> 0.18f } / boss.speed
        }
        for (s in shots) { s[0] += s[2] * dt; s[1] += s[3] * dt }
        for (b in bullets) { b[0] += b[2] * dt; b[1] += b[3] * dt }
        val si = shots.iterator()
        while (si.hasNext()) {
            val s = si.next()
            if (abs(s[0] - bx) < 0.09f && abs(s[1] - by) < 0.08f) { hp -= weapon.damage; si.remove() }
            else if (s[1] < -0.05f) si.remove()
        }
        bullets.removeAll { it[0] < -0.1f || it[0] > 1.1f || it[1] < -0.1f || it[1] > 1.1f }
        invuln = max(0f, invuln - dt)
        if (invuln == 0f && bullets.any { hypot(it[0] - x, it[1] - y) < 0.025f }) {
            hearts--; invuln = 1.2f
            bullets.removeAll { hypot(it[0] - x, it[1] - y) < 0.1f }
        }
        if (hp <= 0) { hp = 0f; won = true; phase = Phase.OVER }
        if (hearts <= 0) phase = Phase.OVER
        redraw()
    }
}

@Composable
fun BossFightScreen(onBack: () -> Unit) {
    var picked by remember { mutableStateOf<BossInfo?>(null) }
    val b = picked
    if (b == null) {
        val eco = com.rsmp3.player.ui.components.rememberEconomy()
        val w = weapon()
        GameFrame("boss fight", onBack, hint = "weapon ${w.emoji} · ${3 + armor()} hearts. buy better gear in the shop.") {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(14.dp, Alignment.CenterVertically)) {
                BOSSES.forEach { boss ->
                    val unlocked = boss.tier <= eco.bossBeaten + 1
                    Row(Modifier.width(620.dp).glass(20.dp).plop { if (unlocked) picked = boss }.padding(18.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(if (unlocked) boss.emoji else "🔒", fontSize = 48.sp)
                        Column(Modifier.weight(1f).padding(horizontal = 16.dp)) {
                            Text("tier ${boss.tier}: ${boss.name}" + if (boss.tier <= eco.bossBeaten) "  ✅" else "", color = Palette.text, fontWeight = FontWeight.Bold, fontSize = 20.sp)
                            Text("\"${boss.taunt}\"", color = Palette.secondary, fontSize = 14.sp)
                        }
                        CoinAmount(if (boss.tier > eco.bossBeaten) boss.coins else boss.coins / 3)
                    }
                }
            }
        }
        return
    }
    val m = remember(b) { BossModel(b) }
    val tm = rememberTextMeasurer()
    FrameLoop(m.phase == Phase.PLAYING) { m.step(it) }
    var paid by remember(b) { mutableIntStateOf(0) }
    LaunchedEffect(m.phase) {
        if (m.phase == Phase.OVER && m.won) {
            paid = if (b.tier > Economy.bossBeaten) b.coins else b.coins / 3
            Economy.bossWon(b.tier, b.coins, b.xp)
        }
    }
    GameFrame(b.name.lowercase(), { picked = null }, hint = "point to fly. you shoot by yourself. dodge the onion rain.",
        trailing = { Text("❤️".repeat(max(0, m.hearts)) + "🤍".repeat(max(0, m.maxHearts - m.hearts)), fontSize = 18.sp) }) {
        Playfield(aspect = 0.85f) {
            Canvas(Modifier.fillMaxSize().pointerAll { _, x, y, _ -> m.point(x, y) }) {
                m.frame
                val w = size.width; val h = size.height
                drawRoundRect(Color(0x33FFFFFF), Offset(w * 0.1f, h * 0.02f), Size(w * 0.8f, h * 0.02f), CornerRadius(8f))
                drawRoundRect(Color(0xFFFF453A), Offset(w * 0.1f, h * 0.02f), Size(w * 0.8f * (m.hp / b.hp), h * 0.02f), CornerRadius(8f))
                emoji(tm, b.emoji, Offset(m.bx * w, m.by * h), h * 0.16f)
                for (s in m.shots) {
                    if (m.weapon.laser) drawLine(Color(0xFFF5F5F5), Offset(s[0] * w, s[1] * h), Offset(s[0] * w, s[1] * h + 18), 5f)
                    else drawCircle(Palette.goldLight, 5f, Offset(s[0] * w, s[1] * h))
                }
                for (bl in m.bullets) drawCircle(Color(0xFFB388FF), h * 0.011f, Offset(bl[0] * w, bl[1] * h))
                if (!m.blinking) emoji(tm, "♿", Offset(m.x * w, m.y * h), h * 0.06f)
                if (m.phase == Phase.READY) label(tm, "\"${b.taunt}\"  point here to start", Offset(w / 2, h * 0.6f), h * 0.03f)
            }
            if (m.phase == Phase.OVER) Box(Modifier.align(Alignment.Center)) {
                RoundOver(if (m.won) "${b.name} is peeled!!!" else "you got onioned.", paid, null) { picked = null }
            }
        }
    }
}
