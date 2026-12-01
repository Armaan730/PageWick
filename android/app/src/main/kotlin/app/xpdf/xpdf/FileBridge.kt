package app.xpdf.xpdf

import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileNotFoundException
import java.io.FileOutputStream
import java.io.IOException
import java.util.concurrent.Executors

/**
 * Dart's window onto files that come from other apps (PLAN.md, design rule 1).
 *
 * - MethodChannel `app.xpdf/file_bridge`: takeInitialFile, resolvePath, importCopy.
 * - EventChannel `app.xpdf/incoming_files`: files that arrive while the app runs.
 * - EventChannel `app.xpdf/import_progress`: copy progress for importCopy.
 */
class FileBridge(
    private val context: Context,
    messenger: BinaryMessenger,
    initialIntent: Intent?,
) : MethodChannel.MethodCallHandler {

    private val main = Handler(Looper.getMainLooper())
    private val io = Executors.newSingleThreadExecutor()

    /** The file the app was started with. Handed to Dart once, then cleared. */
    private var initialFile: Map<String, Any?>? = initialIntent?.let(::describe)

    private var incomingSink: EventChannel.EventSink? = null
    private var progressSink: EventChannel.EventSink? = null

    /** Files that arrived before Dart started listening. */
    private val pending = mutableListOf<Map<String, Any?>>()

    /** True once Dart has taken the start-up file, or there was none. */
    val initialFileTaken: Boolean get() = initialFile == null

    init {
        MethodChannel(messenger, "app.xpdf/file_bridge").setMethodCallHandler(this)
        EventChannel(messenger, "app.xpdf/incoming_files").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
                    incomingSink = sink
                    pending.forEach(sink::success)
                    pending.clear()
                }

                override fun onCancel(arguments: Any?) {
                    incomingSink = null
                }
            },
        )
        EventChannel(messenger, "app.xpdf/import_progress").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
                    progressSink = sink
                }

                override fun onCancel(arguments: Any?) {
                    progressSink = null
                }
            },
        )
    }

    /** Called from MainActivity.onNewIntent: a file arrived while the app runs. */
    fun onNewIntent(intent: Intent) {
        val file = describe(intent) ?: return
        incomingSink?.success(file) ?: pending.add(file)
    }

    fun dispose() = io.shutdown()

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "takeInitialFile" -> {
                result.success(initialFile)
                initialFile = null
            }
            "resolvePath" -> runInBackground(result) {
                resolvePath(Uri.parse(call.argument<String>("uri")))
            }
            "importCopy" -> runInBackground(result) {
                importCopy(
                    Uri.parse(call.argument<String>("uri")),
                    call.argument<String>("displayName"),
                )
            }
            "queryAllPdfs" -> runInBackground(result) { queryAllPdfs() }
            else -> result.notImplemented()
        }
    }

    // ---- Incoming intents -------------------------------------------------

    /** Turns a VIEW or SEND intent into the map Dart reads as IncomingFile. */
    private fun describe(intent: Intent): Map<String, Any?>? {
        val uri: Uri = when (intent.action) {
            Intent.ACTION_VIEW -> intent.data
            Intent.ACTION_SEND -> streamExtra(intent)
            else -> null
        } ?: return null

        var name: String? = null
        var size: Long? = null
        if (uri.scheme == "content") {
            runCatching {
                context.contentResolver.query(
                    uri,
                    arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE),
                    null, null, null,
                )?.use { c ->
                    if (c.moveToFirst()) {
                        if (!c.isNull(0)) name = c.getString(0)
                        if (!c.isNull(1)) size = c.getLong(1)
                    }
                }
            }
        }
        return mapOf(
            "uri" to uri.toString(),
            "mimeType" to (intent.type ?: context.contentResolver.getType(uri)),
            "displayName" to (name ?: uri.lastPathSegment?.substringAfterLast('/')),
            "sizeBytes" to size,
        )
    }

    private fun streamExtra(intent: Intent): Uri? =
        if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }

    // ---- resolvePath --------------------------------------------------------

    /**
     * The real file path behind [uri], or null when there is none we can read
     * (Gmail, WhatsApp, Drive, or no All files access). Null means "import it".
     */
    private fun resolvePath(uri: Uri): String? {
        val candidate = when (uri.scheme) {
            "file" -> uri.path
            "content" -> pathFromDocumentId(uri) ?: queryDataColumn(uri)
            else -> null
        }
        return candidate?.takeIf { File(it).let { f -> f.isFile && f.canRead() } }
    }

    private fun pathFromDocumentId(uri: Uri): String? {
        if (!DocumentsContract.isDocumentUri(context, uri)) return null
        val id = DocumentsContract.getDocumentId(uri)
        return when (uri.authority) {
            // "primary:Download/a.pdf" or "1A2B-3C4D:Books/a.pdf"
            "com.android.externalstorage.documents" -> {
                val volume = id.substringBefore(':')
                val relative = id.substringAfter(':', "")
                if (volume == "primary") {
                    File(Environment.getExternalStorageDirectory(), relative).path
                } else {
                    "/storage/$volume/$relative"
                }
            }
            // "raw:/storage/emulated/0/Download/a.pdf" or "msf:123"
            "com.android.providers.downloads.documents" -> when {
                id.startsWith("raw:") -> id.removePrefix("raw:")
                id.startsWith("msf:") -> mediaStorePath(id.removePrefix("msf:"))
                else -> null
            }
            // "document:123" (also "image:", "video:" ...)
            "com.android.providers.media.documents" -> mediaStorePath(id.substringAfter(':'))
            else -> null
        }
    }

    private fun mediaStorePath(id: String): String? {
        val rowId = id.toLongOrNull() ?: return null
        return queryDataColumn(
            ContentUris.withAppendedId(MediaStore.Files.getContentUri("external"), rowId),
        )
    }

    /** MediaStore's `_data` column holds the real path. Deprecated, but with
     *  All files access it is still filled in and readable. */
    private fun queryDataColumn(uri: Uri): String? = runCatching {
        @Suppress("DEPRECATION")
        context.contentResolver.query(
            uri, arrayOf(MediaStore.MediaColumns.DATA), null, null, null,
        )?.use { c -> if (c.moveToFirst() && !c.isNull(0)) c.getString(0) else null }
    }.getOrNull()

    // ---- importCopy ---------------------------------------------------------

    /**
     * Copies [uri] into filesDir/imported/ (app storage, never the cache, so
     * Android doesn't delete it) and returns the new path.
     */
    private fun importCopy(uri: Uri, displayName: String?): String {
        val dir = File(context.filesDir, "imported").apply { mkdirs() }
        val total = querySize(uri)
        if (total != null && StatFs(dir.path).availableBytes < total + SPACE_MARGIN) {
            throw BridgeError("no_space", "Not enough free space")
        }

        val name = safeFileName(displayName ?: uri.lastPathSegment ?: "document.pdf")
        val target = File(dir, name)
        // The same file shared again: reuse the earlier copy.
        if (target.isFile && total != null && target.length() == total) return target.path

        val finalTarget = if (target.exists()) uniqueFile(dir, name) else target
        val partial = File(dir, finalTarget.name + ".part")
        try {
            val input = context.contentResolver.openInputStream(uri)
                ?: throw BridgeError("not_found", "No data")
            input.use { inp ->
                FileOutputStream(partial).use { out ->
                    val buffer = ByteArray(256 * 1024)
                    var copied = 0L
                    var lastReport = 0L
                    while (true) {
                        val n = inp.read(buffer)
                        if (n < 0) break
                        out.write(buffer, 0, n)
                        copied += n
                        val now = System.currentTimeMillis()
                        if (now - lastReport >= PROGRESS_INTERVAL_MS) {
                            lastReport = now
                            reportProgress(uri, copied, total)
                        }
                    }
                    reportProgress(uri, copied, total ?: copied)
                }
            }
            if (!partial.renameTo(finalTarget)) throw IOException("Rename failed")
            return finalTarget.path
        } catch (e: Exception) {
            partial.delete() // never leave half a file behind
            throw e
        }
    }

    private fun querySize(uri: Uri): Long? = runCatching {
        context.contentResolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)
            ?.use { c -> if (c.moveToFirst() && !c.isNull(0)) c.getLong(0) else null }
    }.getOrNull()

    private fun reportProgress(uri: Uri, copied: Long, total: Long?) {
        val event = mapOf("uri" to uri.toString(), "copied" to copied, "total" to (total ?: -1L))
        main.post { progressSink?.success(event) }
    }

    // ---- queryAllPdfs -------------------------------------------------------

    /**
     * Every PDF Android's media index knows about, on all storage volumes.
     * Needs All files access to see other apps' files (without it, MediaStore
     * only returns this app's own). Files that are gone are skipped: the
     * index can lag behind deletions.
     */
    private fun queryAllPdfs(): List<Map<String, Any?>> {
        val projection = arrayOf(
            MediaStore.MediaColumns.DATA,
            MediaStore.MediaColumns.DISPLAY_NAME,
            MediaStore.MediaColumns.SIZE,
            MediaStore.MediaColumns.DATE_MODIFIED,
        )
        // By type, or by name for files indexed with a generic type.
        val selection =
            "${MediaStore.MediaColumns.MIME_TYPE} = ? OR ${MediaStore.MediaColumns.DATA} LIKE ?"
        val args = arrayOf("application/pdf", "%.pdf")
        val seen = HashSet<String>()
        val found = mutableListOf<Map<String, Any?>>()
        @Suppress("DEPRECATION")
        context.contentResolver.query(
            MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL),
            projection, selection, args, null,
        )?.use { c ->
            while (c.moveToNext()) {
                val path = c.getString(0) ?: continue
                if (!seen.add(path) || !File(path).isFile) continue
                found.add(
                    mapOf(
                        "path" to path,
                        "name" to (c.getString(1) ?: File(path).name),
                        "size" to c.getLong(2),
                        "modified" to c.getLong(3) * 1000, // seconds -> ms
                    ),
                )
            }
        }
        return found
    }

    // ---- Helpers ------------------------------------------------------------

    /** Runs [work] off the main thread and reports the outcome to Dart. */
    private fun runInBackground(result: MethodChannel.Result, work: () -> Any?) {
        io.execute {
            val outcome = runCatching(work)
            main.post {
                outcome.fold(
                    onSuccess = { result.success(it) },
                    onFailure = { e ->
                        val (code, message) = errorCode(e)
                        result.error(code, message, null)
                    },
                )
            }
        }
    }

    private fun errorCode(e: Throwable): Pair<String, String?> = when {
        e is BridgeError -> e.code to e.message
        // Java reports "access denied" as FileNotFoundException with EACCES.
        e.message?.contains("EACCES") == true -> "permission" to e.message
        e is FileNotFoundException -> "not_found" to e.message
        e is SecurityException -> "permission" to e.message
        e.message?.contains("ENOSPC") == true -> "no_space" to e.message
        else -> "io" to e.message
    }

    private class BridgeError(val code: String, message: String) : Exception(message)

    companion object {
        /** Keep this much free after a copy, so the phone isn't left full. */
        private const val SPACE_MARGIN = 50L * 1024 * 1024
        private const val PROGRESS_INTERVAL_MS = 100L

        fun safeFileName(name: String): String =
            name.replace(Regex("[\\\\/:*?\"<>|\\u0000-\\u001f]"), "_").ifBlank { "document.pdf" }

        fun uniqueFile(dir: File, name: String): File {
            val base = name.substringBeforeLast('.')
            val ext = name.substringAfterLast('.', "")
            var i = 1
            while (true) {
                val candidate = File(dir, if (ext.isEmpty()) "$base ($i)" else "$base ($i).$ext")
                if (!candidate.exists()) return candidate
                i++
            }
        }
    }
}
