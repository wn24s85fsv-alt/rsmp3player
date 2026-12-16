package com.rsmp3.player.update

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.provider.Settings
import com.rsmp3.player.BuildConfig
import com.rsmp3.player.data.Stores
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import java.io.File
import java.net.HttpURLConnection
import java.net.URL

/**
 * In-app updater, like Settings › Updates on iOS.
 *
 * CI publishes every `main` build as the GitHub release `android-latest` with two files:
 * `rsmp3-quest.apk` and `version.json` (`{"build": N, "version": "0.1.N", "notes": "…"}`).
 * We compare `build` with our own versionCode (= GitHub run number), download the APK and
 * hand it to Android's PackageInstaller. The first update needs the "install unknown apps"
 * permission and a tap on the system's Update button. From then on this app is the installer
 * of record, so on Android 12+ later updates may go through without asking.
 *
 * The APK is signed with the same key every build (android/keystore), so it installs over
 * the old app and keeps every save.
 */
object Updater {
    private const val BASE = "https://github.com/wn24s85fsv-alt/rsmp3player/releases/download/android-latest"
    private const val VERSION_URL = "$BASE/version.json"
    private const val APK_URL = "$BASE/rsmp3-quest.apk"
    const val RELEASE_PAGE = "https://github.com/wn24s85fsv-alt/rsmp3player/releases/tag/android-latest"

    private const val PREF_AUTO = "update.auto"
    private const val ACTION_STATUS = "com.rsmp3.player.UPDATE_STATUS"

    @Serializable
    data class Remote(val build: Int = 0, val version: String = "", val notes: String = "")

    sealed interface State {
        data object Idle : State
        data object Checking : State
        data object UpToDate : State
        data class Available(val remote: Remote) : State
        data class Downloading(val remote: Remote, val progress: Float) : State
        /** Downloaded, but Android needs "install unknown apps" for this app first. */
        data class NeedsPermission(val remote: Remote) : State
        data class Installing(val remote: Remote) : State
        data class Failed(val message: String) : State
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val _state = MutableStateFlow<State>(State.Idle)
    val state: StateFlow<State> = _state.asStateFlow()

    private var job: Job? = null
    private var checkedAtLaunch = false

    val currentBuild: Int get() = BuildConfig.VERSION_CODE

    /** Download and install by itself when a new build is found at launch. On by default. */
    var autoUpdate: Boolean
        get() = Stores.prefs.getBoolean(PREF_AUTO, true)
        set(value) { Stores.prefs.edit().putBoolean(PREF_AUTO, value).apply() }

    private fun apkFile(context: Context) = File(context.cacheDir, "update/rsmp3-quest.apk")

    /** Once per app start: quiet check, and with auto update on, download + install. */
    fun checkAtLaunch(context: Context) {
        if (checkedAtLaunch) return
        checkedAtLaunch = true
        // leftover from the last update
        runCatching { apkFile(context).delete() }
        check(context.applicationContext, install = autoUpdate, quiet = true)
    }

    /** The "Check for updates" button. */
    fun checkNow(context: Context) = check(context.applicationContext, install = false, quiet = false)

    private fun check(context: Context, install: Boolean, quiet: Boolean) {
        if (job?.isActive == true) return
        job = scope.launch {
            _state.value = State.Checking
            val remote = try {
                withContext(Dispatchers.IO) { fetchRemote() }
            } catch (e: Exception) {
                _state.value = if (quiet) State.Idle else State.Failed("Couldn't reach GitHub. Check the Wi-Fi.")
                return@launch
            }
            if (remote == null || remote.build <= currentBuild) {
                _state.value = State.UpToDate
                return@launch
            }
            _state.value = State.Available(remote)
            if (install) downloadAndInstall(context, remote)
        }
    }

    /** The "Install update" button, and the auto update. */
    fun install(context: Context) {
        val remote = when (val s = _state.value) {
            is State.Available -> s.remote
            is State.NeedsPermission -> s.remote
            is State.Failed, State.Idle, State.UpToDate -> null
            else -> return  // already busy
        }
        val app = context.applicationContext
        if (remote == null) { check(app, install = true, quiet = false); return }
        if (job?.isActive == true) return
        job = scope.launch { downloadAndInstall(app, remote) }
    }

    private suspend fun downloadAndInstall(context: Context, remote: Remote) {
        val file = apkFile(context)
        try {
            if (!isGoodApk(context, file, remote)) {
                _state.value = State.Downloading(remote, 0f)
                withContext(Dispatchers.IO) {
                    download(APK_URL, file) { p -> _state.value = State.Downloading(remote, p) }
                }
                if (!isGoodApk(context, file, remote)) {
                    file.delete()
                    _state.value = State.Failed("The download looks broken. Try again in a minute.")
                    return
                }
            }
            if (!context.packageManager.canRequestPackageInstalls()) {
                _state.value = State.NeedsPermission(remote)
                return
            }
            _state.value = State.Installing(remote)
            withContext(Dispatchers.IO) { commit(context, file) }
        } catch (e: Exception) {
            _state.value = State.Failed("Update failed: ${e.message ?: e.javaClass.simpleName}")
        }
    }

    /** Opens Android's "install unknown apps" switch for this app. */
    fun openPermissionSettings(context: Context) {
        val intent = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${context.packageName}"))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            context.startActivity(intent)
        } catch (e: Exception) {
            // some headsets don't have that screen; the general one may still work
            runCatching { context.startActivity(Intent(Settings.ACTION_SECURITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
        }
    }

    /** Back from the permission screen: carry on with the install if it was granted. */
    fun onResume(context: Context) {
        val s = _state.value
        if (s is State.NeedsPermission && context.packageManager.canRequestPackageInstalls()) install(context)
    }

    // ---- network ----

    private fun open(url: String): HttpURLConnection {
        var current = url
        repeat(5) {
            val c = URL(current).openConnection() as HttpURLConnection
            c.connectTimeout = 15_000
            c.readTimeout = 30_000
            c.useCaches = false
            c.instanceFollowRedirects = false
            c.setRequestProperty("User-Agent", "rsmp3-quest/${BuildConfig.VERSION_CODE}")
            c.setRequestProperty("Cache-Control", "no-cache")
            val code = c.responseCode
            if (code in 300..399) {
                val next = c.getHeaderField("Location") ?: throw IllegalStateException("redirect without location")
                c.disconnect()
                current = URL(URL(current), next).toString()
            } else {
                return c
            }
        }
        throw IllegalStateException("too many redirects")
    }

    /** null = no release yet (404). */
    private fun fetchRemote(): Remote? {
        val c = open("$VERSION_URL?t=${System.currentTimeMillis()}")
        try {
            if (c.responseCode == 404) return null
            if (c.responseCode !in 200..299) throw IllegalStateException("HTTP ${c.responseCode}")
            val text = c.inputStream.bufferedReader().use { it.readText() }
            return Stores.json.decodeFromString(Remote.serializer(), text)
        } finally {
            c.disconnect()
        }
    }

    private fun download(url: String, target: File, progress: (Float) -> Unit) {
        target.parentFile?.mkdirs()
        val tmp = File(target.path + ".part")
        val c = open(url)
        try {
            if (c.responseCode !in 200..299) throw IllegalStateException("HTTP ${c.responseCode}")
            val total = c.contentLengthLong
            var done = 0L
            var lastShown = 0f
            c.inputStream.use { input ->
                tmp.outputStream().use { out ->
                    val buf = ByteArray(64 * 1024)
                    while (true) {
                        val n = input.read(buf)
                        if (n < 0) break
                        out.write(buf, 0, n)
                        done += n
                        if (total > 0) {
                            val p = done.toFloat() / total
                            if (p - lastShown >= 0.02f) { lastShown = p; progress(p) }
                        }
                    }
                }
            }
            if (total > 0 && done != total) throw IllegalStateException("download stopped early")
            target.delete()
            if (!tmp.renameTo(target)) throw IllegalStateException("couldn't save the download")
        } finally {
            c.disconnect()
            tmp.delete()
        }
    }

    /** Same app, newer build: guards against a half or wrong download. */
    @Suppress("DEPRECATION")
    private fun isGoodApk(context: Context, file: File, remote: Remote): Boolean {
        if (!file.exists() || file.length() == 0L) return false
        val info = context.packageManager.getPackageArchiveInfo(file.path, 0) ?: return false
        val code = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode.toInt() else info.versionCode
        return info.packageName == context.packageName && code > currentBuild && code >= remote.build
    }

    // ---- install ----

    private fun commit(context: Context, file: File) {
        val installer = context.packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL).apply {
            setAppPackageName(context.packageName)
            setSize(file.length())
            if (Build.VERSION.SDK_INT >= 31) setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
        }
        val id = installer.createSession(params)
        installer.openSession(id).use { session ->
            file.inputStream().use { input ->
                session.openWrite("rsmp3-quest.apk", 0, file.length()).use { out ->
                    input.copyTo(out, 64 * 1024)
                    session.fsync(out)
                }
            }
            val intent = Intent(context, InstallReceiver::class.java).setAction(ACTION_STATUS)
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
            val pending = PendingIntent.getBroadcast(context, id, intent, flags)
            session.commit(pending.intentSender)
        }
    }

    internal fun onInstallStatus(context: Context, intent: Intent) {
        val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
        when (status) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                @Suppress("DEPRECATION")
                val confirm = if (Build.VERSION.SDK_INT >= 33)
                    intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                else intent.getParcelableExtra(Intent.EXTRA_INTENT)
                if (confirm != null) {
                    confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    runCatching { context.startActivity(confirm) }
                        .onFailure { _state.value = State.Failed("Couldn't open the installer. Tap Install update again.") }
                }
            }
            PackageInstaller.STATUS_SUCCESS -> {
                // normally the app is restarted before this arrives
                _state.value = State.UpToDate
            }
            PackageInstaller.STATUS_FAILURE_ABORTED -> {
                val s = _state.value
                _state.value = if (s is State.Installing) State.Available(s.remote) else State.Idle
            }
            else -> {
                val msg = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)
                _state.value = State.Failed(
                    if (status == PackageInstaller.STATUS_FAILURE_CONFLICT || status == PackageInstaller.STATUS_FAILURE_INCOMPATIBLE)
                        "Android refused the update (different signing key?). ${msg ?: ""}".trim()
                    else "Install failed: ${msg ?: "code $status"}"
                )
            }
        }
    }
}

/** Gets PackageInstaller's answer: show the system confirm, or report the result. */
class InstallReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = Updater.onInstallStatus(context, intent)
}
