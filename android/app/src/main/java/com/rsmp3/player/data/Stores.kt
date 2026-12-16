package com.rsmp3.player.data

import android.content.Context
import android.content.SharedPreferences
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.KSerializer
import kotlinx.serialization.json.Json
import java.io.File
import java.util.Calendar

/**
 * Shared place for save data. Every feature keeps its own JSON file (like the iOS app's
 * economy.json, quests.json, finance.json …) so a broken file never wipes another feature.
 *
 * Rule carried over from iOS: never add a field without a default value to a saved class
 * that already exists, or old saves stop loading.
 */
object Stores {
    lateinit var dir: File
        private set
    lateinit var prefs: SharedPreferences
        private set

    /** Background scope for writing files. */
    val io = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    val json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
        coerceInputValues = true
        explicitNulls = false
    }

    fun init(context: Context) {
        dir = File(context.filesDir, "saves").apply { mkdirs() }
        prefs = context.getSharedPreferences("rsmp3", Context.MODE_PRIVATE)
    }
}

/**
 * One JSON file in [Stores.dir]. `load()` falls back to `fresh()` when the file is missing
 * or can't be read; `save()` writes in the background a moment later (several quick changes
 * become one write), always atomically.
 */
class JsonFile<T>(name: String, private val serializer: KSerializer<T>) {
    private val file = File(Stores.dir, name)
    private var pending: Job? = null

    fun exists() = file.exists()

    fun load(fresh: () -> T): T = try {
        if (file.exists()) Stores.json.decodeFromString(serializer, file.readText()) else fresh()
    } catch (e: Exception) {
        // keep the unreadable file for rescue, start fresh
        runCatching { file.copyTo(File(file.path + ".broken"), overwrite = true) }
        fresh()
    }

    fun save(value: T) {
        pending?.cancel()
        pending = Stores.io.launch {
            delay(400)
            writeNow(value)
        }
    }

    fun writeNow(value: T) {
        val tmp = File(file.path + ".tmp")
        tmp.writeText(Stores.json.encodeToString(serializer, value))
        tmp.renameTo(file)
    }
}

/**
 * Dates are stored like Swift's JSONEncoder does by default: seconds since 1 Jan 2001.
 * That keeps the JSON files in the same shape as on the iPhone.
 */
object AppleDate {
    private const val OFFSET = 978_307_200.0 // seconds between 1970 and 2001

    fun now(): Double = fromMillis(System.currentTimeMillis())
    fun fromMillis(ms: Long): Double = ms / 1000.0 - OFFSET
    fun toMillis(d: Double): Long = ((d + OFFSET) * 1000).toLong()
    const val DISTANT_PAST = -63_114_076_800.0
}

/** "2026-12-16" for a day (local time), the same keys as `StatsStore.dayKey` on iOS. */
fun dayKey(millis: Long = System.currentTimeMillis()): String {
    val c = Calendar.getInstance().apply { timeInMillis = millis }
    return "%04d-%02d-%02d".format(c.get(Calendar.YEAR), c.get(Calendar.MONTH) + 1, c.get(Calendar.DAY_OF_MONTH))
}
