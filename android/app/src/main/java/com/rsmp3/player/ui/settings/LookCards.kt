package com.rsmp3.player.ui.settings

import android.app.Activity
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Block
import androidx.compose.material.icons.filled.Check
import androidx.compose.material3.Icon
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rsmp3.player.mr.MixedRealityActivity
import com.rsmp3.player.ui.components.plop
import com.rsmp3.player.ui.components.rememberEconomy
import com.rsmp3.player.ui.theme.AppTheme
import com.rsmp3.player.ui.theme.Palette
import com.rsmp3.player.ui.theme.SerifItalic
import com.rsmp3.player.ui.theme.ThemeStore

// The "look" cards of Settings: Themes, Vinyl mode, Games titles (iOS: ThemeDropdown,
// GlassColorPicker, BackgroundImagePicker, VinylSection, GamesTitleSection in SettingsView.swift).

@Composable
fun ThemesCard() {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        for (theme in AppTheme.entries) {
            val selected = ThemeStore.theme == theme
            Row(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                    .background(if (selected) Color(0x1AFFFFFF) else Color.Transparent)
                    .plop { ThemeStore.chooseTheme(theme) }.padding(horizontal = 12.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(theme.title, color = Palette.text, fontSize = 17.sp, modifier = Modifier.weight(1f))
                if (selected) Icon(Icons.Filled.Check, contentDescription = "selected", tint = Palette.text, modifier = Modifier.size(20.dp))
            }
        }
    }
    when (ThemeStore.theme) {
        AppTheme.OLED -> Text("Pure black, made for dark rooms.", color = Palette.secondary, fontSize = 14.sp)
        AppTheme.LIQUID_GLASS -> GlassColorPicker()
        AppTheme.IMAGE -> BackgroundImagePicker()
        AppTheme.SEE_THROUGH -> Text(
            "No background: only covers, text and buttons show, and you see your room around them. " +
                "Turn on passthrough in the Quest home for it.",
            color = Palette.secondary, fontSize = 14.sp,
        )
    }
    MixedRealityRow()
}

/** Opens the player floating in your room (mr/MixedRealityActivity.kt). */
@Composable
private fun MixedRealityRow() {
    val activity = LocalContext.current as? Activity ?: return
    SectionLabel("Mixed reality")
    Text(
        "The player floats in your room with nothing around it. Other Quest windows hide while it's on; " +
            "the back arrow brings the normal window back.",
        color = Palette.secondary, fontSize = 14.sp,
    )
    SettingsButton("Open in my room") { MixedRealityActivity.open(activity) }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun GlassColorPicker() {
    val eco = rememberEconomy()
    val current = ThemeStore.glassTintHex

    SectionLabel("Glass color")
    ToggleRow("Color from cover", "The glass takes the color of the song that's playing.", ThemeStore.autoGlass) {
        ThemeStore.useCoverColor(it)
    }

    FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Swatch(selected = current == null, onClick = { ThemeStore.pickGlassTint(null) }) {
            Box(Modifier.size(32.dp).border(1.5.dp, Palette.secondary, CircleShape), contentAlignment = Alignment.Center) {
                Icon(Icons.Filled.Block, contentDescription = "no color", tint = Palette.secondary, modifier = Modifier.size(20.dp))
            }
        }
        for ((name, hex) in ThemeStore.glassPresets) {
            Swatch(selected = current == hex, onClick = { ThemeStore.pickGlassTint(hex) }) { Dot(hex, name) }
        }
    }

    // exclusive colours bought in the shop (games screen › Shop › Themes)
    val exclusive = eco.ownedTints
    if (exclusive.isNotEmpty()) {
        SectionLabel("Exclusive")
        FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            for (item in exclusive) {
                val hex = item.hex ?: continue
                Swatch(selected = current == hex, onClick = { ThemeStore.pickGlassTint(hex) }) {
                    Box(contentAlignment = Alignment.Center) {
                        Dot(hex, item.name)
                        Text(item.emoji, fontSize = 12.sp)
                    }
                }
            }
        }
    }

    SectionLabel("Custom color")
    HueSlider(ThemeStore.glassTint) { ThemeStore.pickGlassTint(it) }
    HexField(current) { ThemeStore.setGlassTint(it) }
}

@Composable
private fun BackgroundImagePicker() {
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri: Uri? ->
        if (uri != null) ThemeStore.setBackground(uri)
    }
    SettingsButton(if (ThemeStore.backgroundImage == null) "Choose picture" else "Change picture") { picker.launch(arrayOf("image/*")) }
    val image = ThemeStore.backgroundImage
    if (image != null) {
        Image(image, contentDescription = "background", contentScale = ContentScale.Crop,
            modifier = Modifier.fillMaxWidth().height(160.dp).clip(RoundedCornerShape(12.dp)))
    } else {
        Text("Pick a picture from the headset. It is shown behind everything, a bit darkened.", color = Palette.secondary, fontSize = 14.sp)
    }
}

@Composable
fun VinylCard() {
    ToggleRow("On", null, ThemeStore.vinyl) { ThemeStore.useVinyl(it) }
    Text("In the player, the cover becomes a record that spins while the music plays and stops when you pause.",
        color = Palette.secondary, fontSize = 14.sp)
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun GamesTitlesCard() {
    val hex = ThemeStore.gamesTitleHex
    Text("have fun!!!", style = SerifItalic.copy(fontSize = 28.sp), color = ThemeStore.gamesTitleColor,
        modifier = Modifier.fillMaxWidth(), textAlign = androidx.compose.ui.text.style.TextAlign.Center)
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        for ((name, value) in ThemeStore.titlePresets) {
            Chip(name, selected = hex == value) { ThemeStore.setGamesTitle(value) }
        }
    }
    SectionLabel("Custom color")
    HueSlider(ThemeStore.gamesTitleColor) { ThemeStore.setGamesTitle(it) }
    HexField(hex) { ThemeStore.setGamesTitle(it) }
    Text("The colour of the small titles under each game on the games screen.", color = Palette.secondary, fontSize = 14.sp)
}

// MARK: - small pieces

@Composable
private fun SectionLabel(text: String) {
    Text(text, color = Palette.text, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(top = 6.dp))
}

@Composable
fun ToggleRow(title: String, detail: String?, on: Boolean, onChange: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth().plop { onChange(!on) }, verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(title, color = Palette.text, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
            if (detail != null) Text(detail, color = Palette.secondary, fontSize = 13.sp)
        }
        Switch(checked = on, onCheckedChange = onChange,
            colors = SwitchDefaults.colors(checkedTrackColor = Color(0xFF34C759), checkedThumbColor = Color.White))
    }
}

@Composable
private fun Swatch(selected: Boolean, onClick: () -> Unit, content: @Composable () -> Unit) {
    Box(
        Modifier.scale(if (selected) 1.08f else 1f)
            .border(2.dp, if (selected) Palette.text else Color.Transparent, CircleShape)
            .padding(4.dp).plop(onClick),
        contentAlignment = Alignment.Center,
    ) { content() }
}

@Composable
private fun Dot(hex: String, name: String) {
    Box(Modifier.size(32.dp).clip(CircleShape).background(ThemeStore.colorFromHex(hex) ?: Color.White))
}

@Composable
private fun Chip(title: String, selected: Boolean, onClick: () -> Unit) {
    Text(title, color = if (selected) Color.Black else Palette.text, fontWeight = FontWeight.SemiBold, fontSize = 15.sp,
        modifier = Modifier.clip(RoundedCornerShape(50)).background(if (selected) Color.White else Color(0x1FFFFFFF))
            .plop(onClick).padding(horizontal = 16.dp, vertical = 9.dp))
}

/** Rainbow slider: drag to any bright colour (stands in for the iOS colour picker; no keyboard needed). */
@Composable
private fun HueSlider(color: Color?, onPick: (String) -> Unit) {
    val start = color?.let {
        val hsv = FloatArray(3)
        android.graphics.Color.colorToHSV(android.graphics.Color.rgb((it.red * 255).toInt(), (it.green * 255).toInt(), (it.blue * 255).toInt()), hsv)
        hsv[0] / 360f
    } ?: 0f
    var hue by remember { mutableStateOf(start) }
    val rainbow = remember { Brush.horizontalGradient((0..6).map { Color.hsv(it * 60f % 360f, 0.75f, 0.95f) }) }
    Box(contentAlignment = Alignment.Center) {
        Box(Modifier.fillMaxWidth().padding(horizontal = 10.dp).height(10.dp).clip(RoundedCornerShape(50)).background(rainbow))
        Slider(
            value = hue,
            onValueChange = { hue = it },
            onValueChangeFinished = { onPick(ThemeStore.hexOf(Color.hsv(hue * 360f % 360f, 0.75f, 0.95f))) },
            colors = SliderDefaults.colors(thumbColor = Color.White, activeTrackColor = Color.Transparent, inactiveTrackColor = Color.Transparent),
        )
    }
}

/** "# CF6B55 [Apply]" */
@Composable
private fun HexField(current: String?, apply: (String) -> Boolean) {
    var text by remember { mutableStateOf(current ?: "") }
    var error by remember { mutableStateOf(false) }
    LaunchedEffect(current) { text = current ?: ""; error = false }
    val submit = { error = !apply(text) }
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(Color(0x14FFFFFF)).padding(horizontal = 12.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text("#", color = Palette.secondary, fontSize = 17.sp)
        BasicTextField(
            value = text,
            onValueChange = { text = it.take(7); error = false },
            singleLine = true,
            textStyle = TextStyle(color = Palette.text, fontSize = 17.sp, fontFamily = FontFamily.Monospace),
            cursorBrush = SolidColor(Palette.accent),
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Ascii, capitalization = KeyboardCapitalization.Characters,
                autoCorrectEnabled = false, imeAction = ImeAction.Done),
            keyboardActions = KeyboardActions(onDone = { submit() }),
            modifier = Modifier.weight(1f),
            decorationBox = { inner ->
                Box {
                    if (text.isEmpty()) Text("CF6B55", color = Palette.secondary, fontSize = 17.sp, fontFamily = FontFamily.Monospace)
                    inner()
                }
            },
        )
        SettingsButton("Apply") { submit() }
    }
    if (error) Text("Enter a 6-digit hex code like CF6B55.", color = Color(0xFFFF453A), fontSize = 13.sp)
}
