package com.rsmp3.player.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp

object Palette {
    val background = Color(0xFF000000)
    val surface = Color(0xFF141418)
    /** Card and button surface. Follows Settings › Themes (tinted glass in Liquid Glass). */
    val glass: Color
        get() = when (ThemeStore.theme) {
            AppTheme.OLED -> Color(0x1FFFFFFF)
            // a light smoky glass, so text stays readable in front of a bright room
            AppTheme.SEE_THROUGH -> Color(0x4D000000)
            else -> ThemeStore.surfaceTint?.copy(alpha = 0.32f) ?: Color(0x29FFFFFF)
        }
    val glassBorder: Color
        get() = if (ThemeStore.theme == AppTheme.OLED) Color(0x26FFFFFF) else Color(0x40FFFFFF)
    val text = Color(0xFFF2F2F7)
    val secondary = Color(0x99EBEBF5)
    val accent = Color(0xFFFF375F)
    val gold = Color(0xFFE0A833)
    val goldLight = Color(0xFFFFE073)
    val goldDark = Color(0xFF8C5C14)
}

/** Light serif italic for little status lines ("you won!!!", "welcome back.") and game titles. */
val SerifItalic = TextStyle(fontFamily = FontFamily.Serif, fontStyle = FontStyle.Italic, fontWeight = FontWeight.Light, fontSize = 20.sp)

@Composable
fun RSTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = darkColorScheme(
            primary = Palette.accent,
            onPrimary = Color.White,
            background = Palette.background,
            onBackground = Palette.text,
            surface = Palette.surface,
            onSurface = Palette.text,
            surfaceVariant = Palette.glass,
            onSurfaceVariant = Palette.secondary,
        ),
        content = content,
    )
}
