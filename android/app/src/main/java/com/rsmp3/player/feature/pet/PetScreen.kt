package com.rsmp3.player.feature.pet

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.economy.EquipSlot
import com.rsmp3.player.economy.Shop
import com.rsmp3.player.playback.PlayerController
import com.rsmp3.player.ui.components.BackArrow
import com.rsmp3.player.ui.components.CoinAmount
import com.rsmp3.player.ui.components.glass
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.components.rememberEconomy
import com.rsmp3.player.ui.theme.Palette
import kotlinx.coroutines.delay
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.roundToInt
import kotlin.math.sin

private enum class Room(val title: String, val emoji: String) {
    KITCHEN("Kitchen", "🍳"), BATH("Bath", "🛁"), BEDROOM("Bedroom", "🛏️"), WARDROBE("Wardrobe", "👗")
}

private class Particle(val id: Long, val emoji: String, val at: Offset)

private fun rgb(r: Double, g: Double, b: Double) = Color(r.toFloat(), g.toFloat(), b.toFloat())

/** The pet (iOS: PetView). Food and outfits come from the shop on the games screen. */
@Composable
fun PetScreen(onBack: () -> Unit) {
    val p by PetStore.state.collectAsState()
    val bubble by PetStore.bubble.collectAsState()
    val eating by PetStore.eating.collectAsState()
    val evolved by PetStore.evolved.collectAsState()
    val now by PlayerController.state.collectAsState()
    val music = now.isPlaying
    val eco = rememberEconomy()
    var room by remember { mutableStateOf(Room.KITCHEN) }
    var renaming by remember { mutableStateOf(false) }

    // needs tick every 5 s, an idle thought every 14 s
    LaunchedEffect(Unit) {
        PetStore.update(PlayerController.state.value.isPlaying)
        PetStore.say(PetStore.idleThought(PlayerController.state.value.isPlaying))
        var n = 0
        while (true) {
            delay(5_000); n++
            val playing = PlayerController.state.value.isPlaying
            PetStore.update(playing)
            val st = PetStore.state.value
            if (n % 3 == 0 && PetStore.bubble.value == null && !st.asleep && !st.ranAway) PetStore.say(PetStore.idleThought(playing))
        }
    }

    val colors = when (eco.equipped(EquipSlot.PET_ROOM)) {
        "room.sunset" -> listOf(rgb(1.0, 0.55, 0.35), rgb(0.55, 0.2, 0.45))
        "room.forest" -> listOf(rgb(0.2, 0.45, 0.25), rgb(0.07, 0.2, 0.1))
        "room.night" -> listOf(rgb(0.08, 0.08, 0.3), rgb(0.02, 0.02, 0.08))
        "room.beach" -> listOf(rgb(0.45, 0.8, 0.95), rgb(0.95, 0.85, 0.6))
        "room.imbiss" -> listOf(rgb(0.75, 0.25, 0.15), rgb(0.35, 0.18, 0.08))
        "room.gold" -> listOf(rgb(0.95, 0.8, 0.35), rgb(0.55, 0.38, 0.08))
        "room.void" -> listOf(rgb(0.12, 0.0, 0.2), Color.Black)
        "room.matrix" -> listOf(rgb(0.0, 0.25, 0.05), Color.Black)
        else -> when (room) {
            Room.KITCHEN -> listOf(rgb(0.98, 0.78, 0.55), rgb(0.75, 0.45, 0.3))
            Room.BATH -> listOf(rgb(0.6, 0.85, 0.95), rgb(0.3, 0.55, 0.75))
            Room.BEDROOM -> listOf(rgb(0.45, 0.4, 0.7), rgb(0.2, 0.17, 0.4))
            Room.WARDROBE -> listOf(rgb(0.95, 0.65, 0.75), rgb(0.6, 0.35, 0.55))
        }
    }

    BoxWithConstraints(Modifier.fillMaxSize().background(Brush.verticalGradient(colors))) {
        val w = maxWidth; val h = maxHeight
        // floor
        Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth().height(230.dp).background(Color.Black.copy(alpha = 0.18f)))
        if (p.asleep) Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.55f)))

        Column(
            Modifier.fillMaxSize().padding(horizontal = 20.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Header(p, eco.balance.toLong(), onBack) { renaming = true }
            Needs(p)
            Spacer(Modifier.weight(1f))
            if (p.ranAway) RanAway(p.name) else Stage(p, bubble, eating, music, room, minOf(w, 520.dp).value)
            Spacer(Modifier.weight(1f))
            Box(Modifier.widthIn(max = 760.dp).fillMaxWidth().alpha(if (p.ranAway) 0.4f else 1f)) { RoomControls(room, p, onBack) }
            Row(Modifier.widthIn(max = 760.dp).fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Room.entries.forEach { r ->
                    Column(
                        Modifier.weight(1f).height(60.dp).glass(16.dp)
                            .border(2.dp, Color.White.copy(alpha = if (room == r) 0.8f else 0f), RoundedCornerShape(16.dp))
                            .plop { room = r },
                        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center,
                    ) {
                        Text(r.emoji, fontSize = 22.sp)
                        Text(r.title, fontSize = 11.sp, color = Color.White, fontWeight = if (room == r) FontWeight.Bold else FontWeight.Normal)
                    }
                }
            }
        }

        // poop on the floor
        if (!p.ranAway) p.poops.forEach { poop ->
            val density = LocalDensity.current
            Text(
                "💩", fontSize = 34.sp,
                modifier = Modifier.offset {
                    with(density) { IntOffset((w * poop.x.toFloat()).roundToPx() - 20, (h * poop.y.toFloat()).roundToPx() - 20) }
                }.plop { PetStore.clean(poop) },
            )
        }

        evolved?.let { evo ->
            Box(Modifier.fillMaxSize().background(Color.White.copy(alpha = 0.88f)).clickable(enabled = false) {}, contentAlignment = Alignment.Center) {
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text("✨ EVOLUTION ✨", color = Color.Black, fontWeight = FontWeight.Black, fontSize = 16.sp, letterSpacing = 3.sp)
                    Text("🦊", fontSize = 120.sp)
                    Text("${p.name} became a", color = Color.Black, fontWeight = FontWeight.SemiBold)
                    Text(evo.name, color = Color.Black, fontWeight = FontWeight.Black, fontSize = 32.sp)
                    Text("needs drop slower now", color = Color.Black, fontSize = 12.sp)
                    Text("Amazing", color = Color.White, fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.clip(RoundedCornerShape(50)).background(Color.Black).plop { PetStore.dismissEvolution() }
                            .padding(horizontal = 30.dp, vertical = 13.dp))
                }
            }
        }
    }

    if (renaming) {
        var name by remember { mutableStateOf(p.name) }
        AlertDialog(
            onDismissRequest = { renaming = false },
            title = { Text("Rename your fox") },
            text = { OutlinedTextField(name, { name = it }, singleLine = true, label = { Text("Name") }) },
            confirmButton = { TextButton({ PetStore.rename(name); renaming = false }) { Text("Save") } },
            dismissButton = { TextButton({ renaming = false }) { Text("Cancel") } },
        )
    }
}

@Composable
private fun Header(p: PetState, balance: Long, onBack: () -> Unit, onRename: () -> Unit) {
    Row(Modifier.widthIn(max = 760.dp).fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        BackArrow(onBack)
        Column(Modifier.weight(1f).clickable(onClick = onRename)) {
            Text("${p.name} ${PetStore.moodEmoji}", color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 17.sp)
            Text("${PetStore.stage.name} · level ${PetStore.level} · ${PetStore.ageDays} days old", color = Color.White.copy(alpha = 0.75f), fontSize = 12.sp)
            PetStore.nextStage?.let { Text("evolves at level ${it.level}", color = Color.White.copy(alpha = 0.55f), fontSize = 11.sp) }
        }
        Box(Modifier.glass(20.dp).padding(horizontal = 12.dp, vertical = 10.dp)) {
            if (balance <= Int.MAX_VALUE) CoinAmount(balance.toInt(), size = 14.dp) else Text(">2B", color = Color.White)
        }
    }
}

@Composable
private fun Needs(p: PetState) {
    Row(Modifier.widthIn(max = 760.dp).fillMaxWidth().glass(18.dp).padding(10.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        listOf("🍗" to p.hunger, "🎉" to p.fun_, "⚡" to p.energy, "🧼" to p.hygiene, "❤️" to p.health).forEach { (emoji, value) ->
            val v by animateFloatAsState((value / 100).toFloat(), tween(400), label = "need")
            Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(emoji, fontSize = 18.sp)
                Box(Modifier.fillMaxWidth().height(6.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.15f))) {
                    Box(Modifier.fillMaxWidth(v).height(6.dp).clip(CircleShape)
                        .background(if (value > 60) Color(0xFF34C759) else if (value > 30) Color(0xFFFFCC00) else Color(0xFFFF3B30)))
                }
            }
        }
    }
}

@Composable
private fun RanAway(name: String) {
    Column(Modifier.widthIn(max = 560.dp).padding(24.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Text("📝", fontSize = 80.sp)
        Text("$name ran away.", fontFamily = FontFamily.Serif, fontWeight = FontWeight.Bold, fontSize = 26.sp, color = Color.White)
        Text("You didn't take care of them. The note says: \"I'll come back if you really want me.\"",
            textAlign = TextAlign.Center, color = Color.White.copy(alpha = 0.8f))
        Row(
            Modifier.clip(RoundedCornerShape(25.dp)).background(Color(0xFFFF9500)).plop { PetStore.callBack() }.padding(horizontal = 20.dp, vertical = 14.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Text("Bring $name home", color = Color.White, fontWeight = FontWeight.SemiBold)
            CoinAmount(345, size = 14.dp, color = Color.White)
        }
    }
}

@Composable
private fun Stage(p: PetState, bubble: String?, eating: String?, music: Boolean, room: Room, widthDp: Float) {
    val fox = minOf(190f, widthDp * 0.48f)
    val eco = rememberEconomy()
    val st = PetStore.stage
    val sad = PetStore.mood < 30 && !p.asleep
    val dancing = music && !p.asleep && !PetStore.sick
    val anim = rememberInfiniteTransition(label = "pet")
    val breathe by anim.animateFloat(0f, 1f, infiniteRepeatable(tween(1600), RepeatMode.Reverse), label = "breathe")
    val dance by anim.animateFloat(-1f, 1f, infiniteRepeatable(tween(450), RepeatMode.Reverse), label = "dance")
    val orbitT by anim.animateFloat(0f, (2 * Math.PI).toFloat(), infiniteRepeatable(tween(7000)), label = "orbit")
    val particles = remember { mutableStateListOf<Particle>() }
    var travelled by remember { mutableStateOf(0f) }
    var nextId by remember { mutableStateOf(0L) }

    Box(
        Modifier.width(widthDp.dp).height((fox * 1.6f).dp)
            .pointerInput(room) {
                detectDragGestures(onDragEnd = { travelled = 0f }) { change, drag ->
                    travelled += hypot(drag.x, drag.y)
                    val step = (if (room == Room.BATH) 22f else 55f) * density
                    if (travelled > step) {
                        travelled = 0f
                        val emoji = if (room == Room.BATH) { PetStore.scrub(); "🫧" } else { PetStore.stroke(); "❤️" }
                        particles += Particle(nextId++, emoji, change.position)
                        if (particles.size > 20) particles.removeAt(0)
                    }
                }
            },
        contentAlignment = Alignment.Center,
    ) {
        val d = LocalDensity.current
        if (st.aura.isNotEmpty()) {
            Box(Modifier.size((fox * 1.6f).dp).scale(0.92f + 0.16f * breathe).blur(6.dp)
                .background(Brush.radialGradient(st.aura + Color.Transparent), CircleShape))
        }
        st.orbit?.let { orbit ->
            val n = if (st.level >= 35) 9 else 4
            for (i in 0 until n) {
                val a = orbitT + i.toFloat() / n * 2 * Math.PI.toFloat()
                Text(orbit, fontSize = (fox * 0.13f).sp, modifier = Modifier.offset((cos(a) * fox * 0.72f).dp, (sin(a) * fox * 0.32f - fox * 0.05f).dp))
            }
        }
        // shadow
        Box(Modifier.offset(y = (fox * 0.55f).dp).size((fox * 0.8f).dp, (fox * 0.14f).dp).blur(4.dp).background(Color.Black.copy(alpha = 0.25f), CircleShape))
        Box(
            Modifier
                .scale(st.scale * (if (eating != null) 1.08f else 1f) * (if (p.asleep) 0.95f else 0.98f + 0.05f * breathe))
                .rotate(if (dancing) 9f * dance else if (p.asleep) 12f else 0f)
                .offset(y = if (dancing) (-5f - 5f * dance).dp else 0.dp),
            contentAlignment = Alignment.Center,
        ) {
            Text("🦊", fontSize = with(d) { fox.dp.toSp() }, modifier = Modifier.alpha(if (sad) 0.75f else 1f))
            if (PetStore.sick) Box(Modifier.size((fox * 0.9f).dp).background(Color(0x5534C759), CircleShape))
            eco.equippedItem(EquipSlot.PET_HEAD)?.let { Text(it.emoji, fontSize = with(d) { (fox * 0.42f).dp.toSp() }, modifier = Modifier.offset(y = (-fox * 0.5f).dp)) }
            eco.equippedItem(EquipSlot.PET_FACE)?.let { Text(it.emoji, fontSize = with(d) { (fox * 0.36f).dp.toSp() }, modifier = Modifier.offset(y = (-fox * 0.04f).dp)) }
            if (sad) Text("💧", fontSize = with(d) { (fox * 0.14f).dp.toSp() },
                modifier = Modifier.offset((-fox * 0.16f).dp, (fox * (0.02f + 0.1f * breathe)).dp).alpha(1f - breathe))
        }
        if (p.asleep) Text("💤", fontSize = 44.sp, modifier = Modifier.offset((fox * 0.45f).dp, (-fox * 0.55f).dp).alpha(0.4f + 0.6f * breathe))
        AnimatedVisibility(eating != null, enter = scaleIn() + fadeIn(), exit = scaleOut() + fadeOut(),
            modifier = Modifier.offset((fox * 0.42f).dp, (fox * 0.1f).dp)) {
            Text(eating ?: "", fontSize = 60.sp)
        }
        AnimatedVisibility(bubble != null, enter = scaleIn(initialScale = 0.6f) + fadeIn(), exit = fadeOut(),
            modifier = Modifier.offset(y = (-fox * 0.95f).dp)) {
            Text(bubble ?: "", color = Color.Black, fontWeight = FontWeight.SemiBold,
                modifier = Modifier.background(Color.White, RoundedCornerShape(16.dp)).padding(horizontal = 14.dp, vertical = 9.dp))
        }
        particles.forEach { part ->
            key(part.id) { FloatingParticle(part) { particles.remove(part) } }
        }
    }
}

@Composable
private fun FloatingParticle(part: Particle, done: () -> Unit) {
    var started by remember { mutableStateOf(false) }
    val t by animateFloatAsState(if (started) 1f else 0f, tween(1000), label = "particle", finishedListener = { done() })
    LaunchedEffect(Unit) { started = true }
    Box(Modifier.fillMaxSize()) {
        Text(part.emoji, fontSize = 22.sp, modifier = Modifier
            .offset { IntOffset(part.at.x.roundToInt() - 30, (part.at.y - 80 * t * density).roundToInt() - 30) }
            .alpha(1f - t).scale(1f + 0.4f * t))
    }
}

@Composable
private fun RoomControls(room: Room, p: PetState, toShop: () -> Unit) {
    val eco = rememberEconomy()
    when (room) {
        Room.KITCHEN -> {
            val foods = Shop.everything.filter { Shop.foodEffects[it.id] != null && eco.quantity(it.id) > 0 }
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                if (foods.isEmpty()) Hint("No food left · get some in the shop 🛒", toShop)
                foods.forEach { food ->
                    Column(Modifier.size(64.dp, 72.dp).glass(18.dp).plop { PetStore.feed(food.id) },
                        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
                        Text(food.emoji, fontSize = 32.sp)
                        Text("×${eco.quantity(food.id)}", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Color.White)
                    }
                }
            }
        }
        Room.BATH -> Hint("Rub ${p.name} to wash them 🫧" + if (eco.owns("toy.bath")) " (bubble bath: 2× faster)" else "")
        Room.BEDROOM -> Hint(if (p.asleep) "☀️ Wake up" else "🌙 Lights out") { PetStore.toggleSleep() }
        Room.WARDROBE -> {
            val wearables = Shop.everything.filter { (it.slot == EquipSlot.PET_HEAD || it.slot == EquipSlot.PET_FACE || it.slot == EquipSlot.PET_ROOM) && eco.owns(it.id) }
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                if (wearables.isEmpty()) Hint("No outfits yet · visit the shop 🎩", toShop)
                wearables.forEach { item ->
                    val slot = item.slot ?: EquipSlot.PET_HEAD
                    val on = eco.equipped(slot) == item.id
                    Box(
                        Modifier.size(64.dp).glass(18.dp).border(2.dp, Color.White.copy(alpha = if (on) 0.9f else 0f), RoundedCornerShape(18.dp))
                            .plop { eco.equip(if (on) null else item, slot) },
                        contentAlignment = Alignment.Center,
                    ) { Text(item.emoji, fontSize = 30.sp) }
                }
            }
        }
    }
}

@Composable
private fun Hint(text: String, onClick: (() -> Unit)? = null) {
    Box(
        Modifier.fillMaxWidth().height(56.dp).glass(18.dp).then(if (onClick != null) Modifier.plop(onClick) else Modifier).padding(horizontal = 16.dp),
        contentAlignment = Alignment.Center,
    ) { Text(text, color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 15.sp) }
}
