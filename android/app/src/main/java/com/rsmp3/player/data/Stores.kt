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
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.descriptors.StructureKind
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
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
        applyInbox()
    }

    /** Every save file that was opened, by file name. Used by the cloud sync. */
    val files = java.util.concurrent.ConcurrentHashMap<String, JsonFile<*>>()

    /** Told (on a background thread) whenever a save file was written. */
    @Volatile var onWrite: ((String) -> Unit)? = null

    /** Saves from another device that arrived while their store couldn't take them live. */
    val inbox: File get() = File(dir, "sync-inbox")

    /** Moves those saves into place before any store loads (on app start). */
    private fun applyInbox() {
        inbox.listFiles()?.forEach { f ->
            runCatching { f.copyTo(File(dir, f.name), overwrite = true); f.delete() }
        }
    }
}

/**
 * Keeps fields this app doesn't know (written by a newer app or the iPhone) when it saves,
 * so the Quest never deletes iPhone-only progress from a synced save.
 */
internal object KeepUnknown {
    fun merge(new: JsonElement, old: JsonElement, d: SerialDescriptor): JsonElement {
        if (new !is JsonObject || old !is JsonObject) return new
        if (d.kind != StructureKind.CLASS && d.kind != StructureKind.OBJECT) return new
        val known = (0 until d.elementsCount).map { d.getElementName(it) }.toSet()
        val out = LinkedHashMap<String, JsonElement>()
        for ((k, v) in old) if (k !in known) out[k] = v
        for ((k, v) in new) {
            val i = d.getElementIndex(k)
            val before = old[k]
            out[k] = if (i >= 0 && before != null) merge(v, before, d.getElementDescriptor(i)) else v
        }
        return JsonObject(out)
    }
}

/**
 * One JSON file in [Stores.dir]. `load()` falls back to `fresh()` when the file is missing
 * or can't be read; `save()` writes in the background a moment later (several quick changes
 * become one write), always atomically.
 */
class JsonFile<T>(val name: String, private val serializer: KSerializer<T>) {
    private val file = File(Stores.dir, name)
    private var pending: Job? = null

    /**
     * Set by the store so a save from another device (cloud sync) shows up live: put the value
     * into the store and refresh the UI, but don't call save(). Called on the main thread.
     * Stores without it get the other device's save on the next app start instead.
     */
    var onRemote: ((T) -> Unit)? = null

    init { Stores.files[name] = this }

    fun readText(): String? = runCatching { if (file.exists()) file.readText() else null }.getOrNull()

    /**
     * Takes over a save from another device: checks that it decodes, writes it as it came
     * (keeping every field) and hands it to [onRemote]. Main thread. Returns false if it
     * doesn't decode; null if the store has no [onRemote] (then it waits for the next start).
     */
    fun applyRemote(text: String): Boolean? {
        val value = try { Stores.json.decodeFromString(serializer, text) } catch (e: Exception) { return false }
        val hook = onRemote
        if (hook == null) {
            Stores.inbox.mkdirs()
            File(Stores.inbox, name).writeText(text)
            return null
        }
        pending?.cancel()
        writeRaw(text)
        hook(value)
        return true
    }

    private fun writeRaw(text: String) {
        synchronized(this) {
            val tmp = File(file.path + ".tmp")
            tmp.writeText(text)
            tmp.renameTo(file)
        }
    }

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
        var element = Stores.json.encodeToJsonElement(serializer, value)
        readText()?.let { old ->
            runCatching { element = KeepUnknown.merge(element, Stores.json.parseToJsonElement(old), serializer.descriptor) }
        }
        writeRaw(element.toString())
        Stores.onWrite?.invoke(name)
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
