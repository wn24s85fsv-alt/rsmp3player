package com.rsmp3.player.ui.theme

import android.content.Context
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import kotlin.math.max
import kotlin.math.min

/** iOS: `AppTheme`. */
enum class AppTheme(val title: String) {
    OLED("OLED"), LIQUID_GLASS("Liquid Glass"), IMAGE("Image"),
    /** Quest only: no background at all, so the room (passthrough) shows around the buttons and covers. */
    SEE_THROUGH("See-through"),
}

/**
 * The look of the app (iOS: `ThemeStore` in Theme.swift plus the "Games titles" and "Vinyl mode"
 * settings). Everything is Compose state, so screens redraw as soon as a setting changes.
 * Saved in SharedPreferences "look"; the background picture is `files/background.jpg`.
 */
object ThemeStore {
    private lateinit var app: Context
    private lateinit var prefs: SharedPreferences
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var tintJob: Job? = null
    private var lastCover: Any? = null

    var theme by mutableStateOf(AppTheme.OLED); private set
    /** Liquid Glass tint as hex ("CF6B55"), null = untinted glass. */
    var glassTintHex by mutableStateOf<String?>(null); private set
    /** Glass takes its colour from the playing song's cover. */
    var autoGlass by mutableStateOf(false); private set
    var coverTint by mutableStateOf<Color?>(null); private set
    var backgroundImage by mutableStateOf<ImageBitmap?>(null); private set
    /** Colour of the small titles under each game tile (iOS: `games.titleColor`). */
    var gamesTitleHex by mutableStateOf("FFFFFF"); private set
    /** In the player, the cover becomes a spinning record. */
    var vinyl by mutableStateOf(false); private set

    val glassPresets = listOf(
        "Coral" to "CF6B55", "Rose" to "E84393", "Crimson" to "C0392B", "Peach" to "FAB1A0",
        "Gold" to "F1C40F", "Lime" to "A3CB38", "Forest" to "27AE60", "Mint" to "1ABC9C",
        "Ice" to "74B9FF", "Ocean" to "2E86DE", "Violet" to "8E44AD", "Lavender" to "A29BFE",
        "Midnight" to "2C3E50", "Silver" to "B2BEC3",
    )

    val titlePresets = listOf(
        "White" to "FFFFFF", "Pink" to "FF8FC8", "Gold" to "FFD166",
        "Mint" to "7BE0B5", "Sky" to "7CC8FF", "Lilac" to "C3A6FF",
    )

    private val backgroundFile get() = File(app.filesDir, "background.jpg")

    fun init(context: Context) {
        app = context.applicationContext
        prefs = app.getSharedPreferences("look", Context.MODE_PRIVATE)
        theme = runCatching { AppTheme.valueOf(prefs.getString("theme", null) ?: "") }.getOrDefault(AppTheme.OLED)
        glassTintHex = prefs.getString("glassTint", null)
        autoGlass = prefs.getBoolean("glassAuto", false)
        gamesTitleHex = prefs.getString("gamesTitle", null) ?: "FFFFFF"
        vinyl = prefs.getBoolean("vinyl", false)
        scope.launch {
            backgroundImage = withContext(Dispatchers.IO) { decode(backgroundFile) }
        }
    }

    /** The glass tint right now: the cover's colour with "Color from cover" on, else the picked one. */
    val glassTint: Color?
        get() = (if (autoGlass) coverTint else null) ?: glassTintHex?.let(::colorFromHex)

    /** Tint used for cards and buttons in the current theme. */
    val surfaceTint: Color? get() = if (theme == AppTheme.LIQUID_GLASS) glassTint else null

    val gamesTitleColor: Color get() = colorFromHex(gamesTitleHex) ?: Color.White

    fun chooseTheme(value: AppTheme) {
        theme = value
        prefs.edit().putString("theme", value.name).apply()
    }

    /** Picking a colour by hand switches "Color from cover" off (like on iOS). */
    fun pickGlassTint(hex: String?) {
        glassTintHex = hex
        prefs.edit().putString("glassTint", hex).apply()
        if (autoGlass) useCoverColor(false)
    }

    /** Accepts "CF6B55", "#cf6b55" or "F65". Returns false if it isn't a hex colour. */
    fun setGlassTint(input: String): Boolean {
        val hex = normalizedHex(input) ?: return false
        pickGlassTint(hex)
        return true
    }

    fun useCoverColor(on: Boolean) {
        autoGlass = on
        prefs.edit().putBoolean("glassAuto", on).apply()
        if (on) updateCoverTint(lastCover, force = true)
    }

    fun setGamesTitle(input: String): Boolean {
        val hex = normalizedHex(input) ?: return false
        gamesTitleHex = hex
        prefs.edit().putString("gamesTitle", hex).apply()
        return true
    }

    fun useVinyl(on: Boolean) {
        vinyl = on
        prefs.edit().putBoolean("vinyl", on).apply()
    }

    /** A picture from the photo picker becomes the background and switches to the Image theme. */
    fun setBackground(uri: Uri) {
        scope.launch {
            val image = withContext(Dispatchers.IO) {
                runCatching {
                    val bytes = app.contentResolver.openInputStream(uri)?.use { it.readBytes() } ?: return@runCatching null
                    val bitmap = decode(bytes, 2400) ?: return@runCatching null
                    backgroundFile.outputStream().use { bitmap.compress(Bitmap.CompressFormat.JPEG, 90, it) }
                    bitmap.asImageBitmap()
                }.getOrNull()
            }
            if (image != null) {
                backgroundImage = image
                chooseTheme(AppTheme.IMAGE)
            }
        }
    }

    /** Called when the song changes. [cover] is the song's picture (bytes) or the playlist cover (uri). */
    fun updateCoverTint(cover: Any?, force: Boolean = false) {
        if (!force && cover == lastCover) return
        lastCover = cover
        tintJob?.cancel()
        if (!autoGlass || cover == null) { coverTint = null; return }
        tintJob = scope.launch {
            val color = withContext(Dispatchers.Default) {
                runCatching {
                    val bytes = when (cover) {
                        is ByteArray -> cover
                        is Uri -> app.contentResolver.openInputStream(cover)?.use { it.readBytes() }
                        else -> null
                    } ?: return@runCatching null
                    decode(bytes, 64)?.let(::dominantColor)
                }.getOrNull()
            }
            coverTint = color
        }
    }

    // MARK: - helpers

    fun normalizedHex(input: String): String? {
        var hex = input.trim().uppercase().removePrefix("#")
        if (hex.length == 3) hex = hex.map { "$it$it" }.joinToString("")
        return hex.takeIf { it.length == 6 && it.all { c -> c in '0'..'9' || c in 'A'..'F' } }
    }

    fun colorFromHex(input: String): Color? =
        normalizedHex(input)?.let { Color(0xFF000000 or it.toLong(16)) }

    fun hexOf(color: Color): String {
        fun c(x: Float) = (x.coerceIn(0f, 1f) * 255).toInt()
        return "%02X%02X%02X".format(c(color.red), c(color.green), c(color.blue))
    }

    private fun decode(file: File): ImageBitmap? =
        if (file.exists()) runCatching { decode(file.readBytes(), 2400)?.asImageBitmap() }.getOrNull() else null

    private fun decode(bytes: ByteArray, maxPixel: Int): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        var sample = 1
        while (max(bounds.outWidth, bounds.outHeight) / (sample * 2) >= maxPixel) sample *= 2
        return BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample })
    }

    /** The cover's main colour, bright and saturated enough to show as a glass tint (same as iOS). */
    private fun dominantColor(source: Bitmap): Color {
        val side = 32
        val small = Bitmap.createScaledBitmap(source, side, side, true)
        val px = IntArray(side * side)
        small.getPixels(px, 0, side, 0, 0, side, side)
        val weight = DoubleArray(12)
        val sums = Array(12) { DoubleArray(3) }
        val all = DoubleArray(3)
        for (p in px) {
            val r = ((p shr 16) and 0xFF) / 255.0
            val g = ((p shr 8) and 0xFF) / 255.0
            val b = (p and 0xFF) / 255.0
            all[0] += r; all[1] += g; all[2] += b
            val mx = max(r, max(g, b)); val mn = min(r, min(g, b)); val d = mx - mn
            if (mx <= 0.15 || d <= 0.08) continue
            val s = d / mx
            var h = when (mx) { r -> (g - b) / d; g -> (b - r) / d + 2; else -> (r - g) / d + 4 }
            h = (h / 6) % 1.0; if (h < 0) h += 1
            val k = min(11, (h * 12).toInt())
            val w = s * mx
            weight[k] += w
            sums[k][0] += r * w; sums[k][1] += g * w; sums[k][2] += b * w
        }
        val best = weight.indices.maxBy { weight[it] }
        val rgb = if (weight[best] > 4) sums[best].map { it / weight[best] } else all.map { it / (side * side) }
        val hsv = FloatArray(3)
        android.graphics.Color.RGBToHSV((rgb[0] * 255).toInt(), (rgb[1] * 255).toInt(), (rgb[2] * 255).toInt(), hsv)
        if (hsv[1] > 0.12f) hsv[1] = hsv[1].coerceIn(0.45f, 0.9f)
        hsv[2] = hsv[2].coerceIn(0.55f, 0.9f)
        return Color(android.graphics.Color.HSVToColor(hsv))
    }
}
