package com.rsmp3.player.data

import com.rsmp3.player.BuildConfig
import com.rsmp3.player.economy.Economy
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.put
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.UUID

/**
 * Live sync of the game save with the iPhone / iPad (CloudSync.swift does the same there).
 *
 * Backend: Firebase Realtime Database over plain REST + server-sent events, no SDK.
 * Layout: `<db>/sync/<CODE>/<name> = { json: String, at: ms, by: deviceID, xp: Int }`, where
 * `json` is the save file as written (`economy.json` → name "economy").
 *
 * Conflict rule: a change from the other device is taken over, unless this device also changed
 * the same save since the last sync and has more total XP; then this device's save wins.
 */
object CloudSync {
    /** Save files that sync, in order (economy first: its XP decides conflicts). */
    val names = listOf("economy", "quests", "empire", "finance", "pet", "duel", "selfbets")

    sealed class Status {
        data object Off : Status()
        data object NotSetUp : Status()
        data object Connecting : Status()
        data object Live : Status()
        data class Offline(val why: String) : Status()
    }

    private val _status = MutableStateFlow<Status>(Status.Off)
    val status: StateFlow<Status> = _status.asStateFlow()
    private val _lastSync = MutableStateFlow<Long?>(null)
    val lastSync: StateFlow<Long?> = _lastSync.asStateFlow()
    private val _problem = MutableStateFlow<String?>(null)
    val problem: StateFlow<String?> = _problem.asStateFlow()
    private val _code = MutableStateFlow("")
    val code: StateFlow<String> = _code.asStateFlow()
    private val _on = MutableStateFlow(false)
    val isOn: StateFlow<Boolean> = _on.asStateFlow()
    /** Saves that wait for the next app start (their screen can't take them live yet). */
    private val _waiting = MutableStateFlow<Set<String>>(emptySet())
    val waiting: StateFlow<Set<String>> = _waiting.asStateFlow()

    private val main = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var stream: Job? = null
    private var flushJob: Job? = null
    private val pending = mutableSetOf<String>()
    @Volatile private var ready = false
    private var backoff = 2_000L
    private var connection: HttpURLConnection? = null

    private val prefs get() = Stores.prefs
    const val ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"

    val builtInURL: String get() = BuildConfig.SYNC_DB_URL.trim()

    var typedURL: String
        get() = prefs.getString("sync.url", "") ?: ""
        set(v) { prefs.edit().putString("sync.url", v.trim()).apply() }

    val databaseURL: String get() {
        var u = (builtInURL.ifEmpty { typedURL }).trim().trimEnd('/')
        if (u.isNotEmpty() && !u.startsWith("http")) u = "https://$u"
        return u
    }

    private val deviceID: String get() =
        prefs.getString("sync.device", null) ?: ("quest-" + UUID.randomUUID().toString().take(8)).also {
            prefs.edit().putString("sync.device", it).apply()
        }

    /** Call once from App.onCreate, after the stores are loaded. */
    fun init() {
        _code.value = prefs.getString("sync.code", "") ?: ""
        _on.value = prefs.getBoolean("sync.on", false)
        Stores.onWrite = { file ->
            val name = file.removeSuffix(".json")
            if (name in names) main.launch { touch(name) }
        }
        restart()
    }

    val displayCode: String get() = _code.value.chunked(4).joinToString("-")

    fun createCode() {
        val r = java.security.SecureRandom()
        setCode((1..12).map { ALPHABET[r.nextInt(ALPHABET.length)] }.joinToString(""))
    }

    /** Joins the code shown on the other device. False if it doesn't look like a code. */
    fun join(typed: String): Boolean {
        val clean = typed.uppercase().filter { it in ALPHABET }
        if (clean.length != 12) return false
        setCode(clean)
        return true
    }

    private fun setCode(c: String) {
        _code.value = c
        _on.value = true
        prefs.edit().putString("sync.code", c).putBoolean("sync.on", true).apply()
        forgetHistory()
        restart()
    }

    fun setOn(on: Boolean) {
        _on.value = on
        prefs.edit().putBoolean("sync.on", on).apply()
        if (on) restart() else stop()
    }

    fun leave() {
        stop()
        _code.value = ""
        _on.value = false
        prefs.edit().remove("sync.code").putBoolean("sync.on", false).apply()
        forgetHistory()
    }

    /** After pairing nothing counts as synced yet, so both sides compare XP once. */
    private fun forgetHistory() {
        val e = prefs.edit()
        names.forEach { e.remove("sync.known.$it"); e.remove("sync.hash.$it") }
        e.apply()
        _lastSync.value = null
    }

    /** Called when the app comes to the front: reconnect right away if the line dropped. */
    fun wake() {
        if (_on.value && (stream == null || _status.value is Status.Offline)) { backoff = 2_000; restart() }
        else flushSoon(500)
    }

    fun restart() {
        stop()
        if (!_on.value || _code.value.isEmpty() || databaseURL.isEmpty()) {
            _status.value = if (_on.value) Status.NotSetUp else Status.Off
            return
        }
        _problem.value = null
        stream = main.launch { runStream() }
    }

    private fun stop() {
        stream?.cancel()
        stream = null
        runCatching { connection?.disconnect() }
        ready = false
        _status.value = if (_on.value) Status.Offline("paused") else Status.Off
    }

    // MARK: Local changes

    fun touch(name: String) {
        if (!_on.value || _code.value.isEmpty()) return
        pending += name
        flushSoon(3_000)
    }

    fun syncNow() {
        if (!_on.value) return
        pending += names
        if (stream == null) restart()
        flushSoon(0)
    }

    private fun flushSoon(ms: Long) {
        flushJob?.cancel()
        flushJob = main.launch {
            delay(ms)
            flush()
        }
    }

    private suspend fun flush() {
        // Wait for the server's copy first, so an old local save never overwrites a newer one.
        if (!ready) return
        for (name in names) {
            if (name !in pending) continue
            pending -= name
            if (!upload(name)) pending += name
        }
    }

    private fun readLocal(name: String): String? {
        if (File(Stores.inbox, "$name.json").exists()) return null   // waiting for a restart
        val f = Stores.files["$name.json"]
        return f?.readText() ?: File(Stores.dir, "$name.json").takeIf { it.exists() }?.readText()
    }

    /** False when it should be tried again later. */
    private suspend fun upload(name: String): Boolean {
        val text = readLocal(name) ?: return true
        val h = hash(text)
        if (h == prefs.getString("sync.hash.$name", null)) return true
        val at = maxOf(System.currentTimeMillis().toDouble(), known(name) + 1)
        val body = buildJsonObject {
            put("json", text)
            put("at", at.toLong())
            put("by", deviceID)
            put("xp", Economy.totalXP)
        }.toString()
        val url = "$databaseURL/sync/${_code.value}/$name.json"
        val status = withContext(Dispatchers.IO) {
            runCatching {
                val c = URL(url).openConnection() as HttpURLConnection
                c.requestMethod = "PUT"
                c.doOutput = true
                c.connectTimeout = 15_000
                c.readTimeout = 30_000
                c.setRequestProperty("Content-Type", "application/json")
                c.outputStream.use { it.write(body.toByteArray()) }
                val s = c.responseCode
                runCatching { (if (s < 400) c.inputStream else c.errorStream)?.close() }
                c.disconnect()
                s
            }.getOrDefault(0)
        }
        if (status != 200) {
            if (status != 0) _problem.value = explain(status)
            return false
        }
        setKnown(name, at)
        prefs.edit().putString("sync.hash.$name", h).apply()
        _lastSync.value = System.currentTimeMillis()
        return true
    }

    // MARK: Remote changes

    private suspend fun runStream() {
        while (currentCoroutineContext().isActive) {
            _status.value = Status.Connecting
            try {
                withContext(Dispatchers.IO) { readStream() }
            } catch (e: kotlinx.coroutines.CancellationException) {
                throw e
            } catch (e: Exception) {
                // fall through to retry
            }
            ready = false
            _status.value = Status.Offline(if (_problem.value == null) "no connection" else "error")
            delay(backoff)
            backoff = minOf(backoff * 2, 120_000)
        }
    }

    /** Reads the event stream on the IO thread; events are handled on the main thread. */
    private suspend fun readStream() {
        val c = URL("$databaseURL/sync/${_code.value}.json").openConnection() as HttpURLConnection
        connection = c
        c.setRequestProperty("Accept", "text/event-stream")
        c.connectTimeout = 15_000
        c.readTimeout = 90_000          // Firebase sends a keep-alive every ~30 s
        c.instanceFollowRedirects = true
        try {
            val code = c.responseCode
            if (code != 200) {
                _problem.value = explain(code)
                throw IllegalStateException("HTTP $code")
            }
            var event = ""
            c.inputStream.bufferedReader().useLines { lines ->
                for (line in lines) {
                    if (line.startsWith("event:")) {
                        event = line.substring(6).trim()
                    } else if (line.startsWith("data:")) {
                        val data = line.substring(5).trim()
                        when (event) {
                            "cancel", "auth_revoked" -> {
                                _problem.value = "The database refused access. Check the rules (setup step 4)."
                                throw IllegalStateException(event)
                            }
                            "put", "patch" -> {
                                val ev = event
                                withContext(Dispatchers.Main) { handle(ev, data) }
                            }
                        }
                    }
                }
            }
        } finally {
            runCatching { c.disconnect() }
        }
    }

    private suspend fun handle(event: String, payload: String) {
        val obj = runCatching { Stores.json.parseToJsonElement(payload).jsonObject }.getOrNull() ?: return
        val path = (obj["path"] as? JsonPrimitive)?.content ?: return
        val data = obj["data"]
        val parts = path.split('/').filter { it.isNotEmpty() }

        if (parts.isEmpty()) {
            val dict = data as? JsonObject
            for (name in names) dict?.get(name)?.let { receive(name, it) }
            if (event == "put") {
                // First snapshot: from now on local changes may go up.
                ready = true
                backoff = 2_000
                _status.value = Status.Live
                _problem.value = null
                pending += names
                flush()
            }
        } else if (parts[0] in names) {
            if (parts.size == 1) {
                if (data != null && data !is JsonNull) receive(parts[0], data)
            } else {
                refetch(parts[0])
            }
        }
    }

    private suspend fun refetch(name: String) {
        val text = withContext(Dispatchers.IO) {
            runCatching { URL("$databaseURL/sync/${_code.value}/$name.json").readText() }.getOrNull()
        } ?: return
        runCatching { Stores.json.parseToJsonElement(text) }.getOrNull()?.let { receive(name, it) }
    }

    private fun receive(name: String, node: JsonElement) {
        val n = node as? JsonObject ?: return
        val json = (n["json"] as? JsonPrimitive)?.takeIf { it.isString }?.content ?: return
        val at = (n["at"] as? JsonPrimitive)?.doubleOrNull ?: return
        val by = (n["by"] as? JsonPrimitive)?.content ?: ""
        val theirXP = (n["xp"] as? JsonPrimitive)?.intOrNull ?: 0

        if (by == deviceID) { setKnown(name, maxOf(at, known(name))); return }
        if (at <= known(name)) return

        // Changed here too since the last sync? Then the device with more XP wins.
        val local = readLocal(name)
        val changedHere = local != null && hash(local) != prefs.getString("sync.hash.$name", null)
        if (changedHere && Economy.totalXP > theirXP) {
            setKnown(name, at)
            pending += name
            flushSoon(1_000)
            return
        }

        setKnown(name, at)
        val file = Stores.files["$name.json"]
        val result: Boolean? = if (file != null) {
            file.applyRemote(json)
        } else {
            // No screen has opened this save yet: just put it in place for when it loads.
            runCatching { File(Stores.dir, "$name.json").writeText(json) }.isSuccess
        }
        when (result) {
            false -> { _problem.value = "Couldn't read the $name save from the other device (different app version?)."; return }
            null -> _waiting.value = _waiting.value + name
            true -> {}
        }
        prefs.edit().putString("sync.hash.$name", hash(json)).apply()
        pending -= name
        _lastSync.value = System.currentTimeMillis()
    }

    private fun known(name: String): Double = prefs.getLong("sync.known.$name", 0L).toDouble()
    private fun setKnown(name: String, at: Double) { prefs.edit().putLong("sync.known.$name", at.toLong()).apply() }

    private fun explain(http: Int) = when (http) {
        401, 403 -> "The database refused access. Check the rules (setup step 4)."
        404 -> "Database not found. Check the database URL."
        else -> "Server error $http."
    }

    // MARK: Hashing

    /** Hash of the save's content, ignoring key order and number spelling (1 vs 1.0). */
    fun hash(text: String): String {
        val canon = runCatching { StringBuilder().also { canonical(Stores.json.parseToJsonElement(text), it) }.toString() }
            .getOrDefault(text)
        return MessageDigest.getInstance("SHA-256").digest(canon.toByteArray())
            .joinToString("") { "%02x".format(it) }
    }

    private fun canonical(e: JsonElement, out: StringBuilder) {
        when (e) {
            is JsonObject -> {
                out.append('{')
                e.keys.sorted().forEachIndexed { i, k ->
                    if (i > 0) out.append(',')
                    out.append(JsonPrimitive(k).toString()).append(':')
                    canonical(e.getValue(k), out)
                }
                out.append('}')
            }
            is JsonArray -> {
                out.append('[')
                e.forEachIndexed { i, x -> if (i > 0) out.append(','); canonical(x, out) }
                out.append(']')
            }
            is JsonNull -> out.append("null")
            is JsonPrimitive -> {
                val d = if (e.isString) null else e.content.toDoubleOrNull()
                when {
                    e.isString -> out.append(e.toString())
                    d != null && d == Math.rint(d) && Math.abs(d) < 1e15 -> out.append(d.toLong())
                    d != null -> out.append(d)
                    else -> out.append(e.content)
                }
            }
        }
    }
}
