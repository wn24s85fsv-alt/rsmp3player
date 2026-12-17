package com.rsmp3.player.library

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import com.rsmp3.player.data.Stores
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.text.Collator

/** One song file. [key] is "Playlist/Song.mp3", the same key the iOS stats use. */
data class Track(val uri: Uri, val fileName: String, val playlist: String) {
    val title: String get() = fileName.substringBeforeLast('.')
    val key: String get() = "$playlist/$fileName"
}

/** A folder inside the music folder. Its first image is the cover. */
data class Playlist(val name: String, val folder: Uri, val tracks: List<Track>, val cover: Uri?)

/**
 * The music library. Like on iOS: you pick one music folder (through Android's file picker,
 * which on Quest also reaches the headset storage), and every folder inside it is a playlist.
 * Folders named "Inbox" and "RSFormat" are ignored.
 */
object Library {
    val audioExtensions = setOf("mp3", "m4a", "aac", "wav", "aiff", "aif", "flac", "caf", "ogg", "opus")
    val imageExtensions = setOf("png", "jpg", "jpeg", "heic", "webp")
    private val ignored = setOf("Inbox", "RSFormat")

    private lateinit var app: Context
    private val _playlists = MutableStateFlow<List<Playlist>>(emptyList())
    val playlists: StateFlow<List<Playlist>> = _playlists.asStateFlow()
    private val _scanning = MutableStateFlow(false)
    val scanning: StateFlow<Boolean> = _scanning.asStateFlow()
    private val _root = MutableStateFlow<Uri?>(null)
    /** The picked music folder (a document tree), or null before the first pick. */
    val root: StateFlow<Uri?> = _root.asStateFlow()

    private val _favourites = MutableStateFlow<Set<String>>(emptySet())
    val favourites: StateFlow<Set<String>> = _favourites.asStateFlow()

    fun init(context: Context) {
        app = context.applicationContext
        _root.value = Stores.prefs.getString("library.root", null)?.let(Uri::parse)
        _favourites.value = Stores.prefs.getStringSet("favourites", emptySet())!!.toSet()
        reload()
    }

    /** Called with the folder the user picked. Keeps access to it after restarts. */
    fun setRoot(tree: Uri) {
        runCatching {
            app.contentResolver.takePersistableUriPermission(tree, Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        Stores.prefs.edit().putString("library.root", tree.toString()).apply()
        _root.value = tree
        reload()
    }

    fun reload() {
        val tree = _root.value ?: return
        Stores.io.launch {
            _scanning.value = true
            val result = runCatching { scan(tree) }.getOrDefault(emptyList())
            withContext(Dispatchers.Main) { _playlists.value = result }
            _scanning.value = false
        }
    }

    fun playlist(name: String): Playlist? = _playlists.value.firstOrNull { it.name == name }

    fun isFavourite(track: Track) = track.key in _favourites.value

    fun toggleFavourite(track: Track) {
        val now = _favourites.value.toMutableSet()
        if (!now.add(track.key)) now.remove(track.key)
        _favourites.value = now
        Stores.prefs.edit().putStringSet("favourites", now).apply()
    }

    private class Entry(val id: String, val name: String, val isDir: Boolean)

    private fun children(tree: Uri, parentId: String): List<Entry> {
        val uri = DocumentsContract.buildChildDocumentsUriUsingTree(tree, parentId)
        val cols = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
        )
        val out = mutableListOf<Entry>()
        app.contentResolver.query(uri, cols, null, null, null)?.use { c ->
            while (c.moveToNext()) {
                val name = c.getString(1) ?: continue
                if (name.startsWith(".")) continue
                out += Entry(c.getString(0), name, c.getString(2) == DocumentsContract.Document.MIME_TYPE_DIR)
            }
        }
        return out
    }

    private fun scan(tree: Uri): List<Playlist> {
        val collator = Collator.getInstance().apply { strength = Collator.SECONDARY }
        val rootId = DocumentsContract.getTreeDocumentId(tree)
        return children(tree, rootId)
            .filter { it.isDir && it.name !in ignored }
            .map { folder ->
                val files = children(tree, folder.id).filter { !it.isDir }
                val tracks = files
                    .filter { it.name.substringAfterLast('.', "").lowercase() in audioExtensions }
                    .map { Track(DocumentsContract.buildDocumentUriUsingTree(tree, it.id), it.name, folder.name) }
                    .sortedWith { a, b -> collator.compare(a.title, b.title) }
                val cover = files
                    .filter { it.name.substringAfterLast('.', "").lowercase() in imageExtensions }
                    .minByOrNull { it.name }
                    ?.let { DocumentsContract.buildDocumentUriUsingTree(tree, it.id) }
                Playlist(folder.name, DocumentsContract.buildDocumentUriUsingTree(tree, folder.id), tracks, cover)
            }
            .sortedWith { a, b -> collator.compare(a.name, b.name) }
    }
}
