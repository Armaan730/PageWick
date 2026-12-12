package com.armaan730.pagewick

import android.annotation.SuppressLint
import android.app.Activity
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.ext.SdkExtensions
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import android.print.PrintManager
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.DataInputStream
import java.io.File
import java.io.FileNotFoundException
import java.io.FileOutputStream
import java.io.IOException
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

/**
 * Dart's window onto files that come from other apps (PLAN.md, design rule 1).
 *
 * - MethodChannel `pagewick/file_bridge`: takeInitialFile, resolvePath, importCopy,
 *   queryAllPdfs, saveToDownloads, saveToDocuments, pickFile, pickImages, printPdf,
 *   trashFiles.
 * - EventChannel `pagewick/incoming_files`: files that arrive while the app runs.
 * - EventChannel `pagewick/import_progress`: copy progress for importCopy.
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
        MethodChannel(messenger, "pagewick/file_bridge").setMethodCallHandler(this)
        EventChannel(messenger, "pagewick/incoming_files").setStreamHandler(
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
        EventChannel(messenger, "pagewick/import_progress").setStreamHandler(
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
            "saveToDownloads" -> runInBackground(result) {
                saveToDownloads(
                    File(call.argument<String>("path")!!),
                    call.argument<String>("name")!!,
                    call.argument<String>("mimeType")!!,
                )
            }
            "saveToDocuments" -> runInBackground(result) {
                saveToDocuments(
                    File(call.argument<String>("path")!!),
                    call.argument<String>("name")!!,
                )
            }
            "scanFile" -> {
                // Fire and forget: the index catches up in the background.
                MediaScannerConnection.scanFile(
                    context, arrayOf(call.argument<String>("path")!!), null, null,
                )
                result.success(null)
            }
            "scanFiles" -> scanFiles(call.argument<List<String>>("paths")!!, result)
            "pickFile" -> pickFile(call.argument<List<String>>("mimeTypes")!!, result)
            "pickImages" -> pickImages(call.argument<Boolean>("fresh") == true, result)
            "printPdf" -> printPdf(
                File(call.argument<String>("path")!!),
                call.argument<String>("jobName")!!,
                call.argument<Int>("pageCount")!!,
                call.argument<Boolean>("deleteAfter") == true,
                result,
            )
            "trashFiles" -> trashFiles(call.argument<List<String>>("paths")!!, result)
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
        val partial = File(dir, "$name.part")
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
            // The same file shared again: keep the earlier copy instead of a
            // second one. Name and size alone aren't enough (a new month's
            // statement can match both), so the bytes must be the same.
            if (target.isFile && sameBytes(target, partial)) {
                partial.delete()
                return target.path
            }
            val finalTarget = if (target.exists()) uniqueFile(dir, name) else target
            if (!partial.renameTo(finalTarget)) throw IOException("Rename failed")
            return finalTarget.path
        } catch (e: Exception) {
            partial.delete() // never leave half a file behind
            throw e
        }
    }

    /** True when the two files hold exactly the same bytes. */
    private fun sameBytes(a: File, b: File): Boolean {
        val length = a.length()
        if (length != b.length()) return false
        val bufferA = ByteArray(64 * 1024)
        val bufferB = ByteArray(64 * 1024)
        DataInputStream(a.inputStream().buffered()).use { inA ->
            DataInputStream(b.inputStream().buffered()).use { inB ->
                var left = length
                while (left > 0) {
                    val n = minOf(left, bufferA.size.toLong()).toInt()
                    inA.readFully(bufferA, 0, n)
                    inB.readFully(bufferB, 0, n)
                    // Past n both buffers still hold the previous, equal chunk
                    // (or zeros), so comparing them whole is safe.
                    if (!bufferA.contentEquals(bufferB)) return false
                    left -= n
                }
            }
        }
        return true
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

    // ---- saveToDownloads ------------------------------------------------------

    /**
     * Copies [source] into the shared Downloads folder through MediaStore.
     * Since Android 10 an app may add files there without any permission, so
     * this works with All files access off too. Returns the name Android
     * gave the file (it appends " (1)" when the name is taken).
     */
    private fun saveToDownloads(source: File, name: String, mimeType: String): String {
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, safeFileName(name))
            put(MediaStore.Downloads.MIME_TYPE, mimeType)
            put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
            put(MediaStore.Downloads.IS_PENDING, 1) // hidden until complete
        }
        val target = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: throw BridgeError("io", "Downloads refused the file")
        try {
            val output = resolver.openOutputStream(target)
                ?: throw BridgeError("io", "Downloads refused the file")
            output.use { out -> source.inputStream().use { it.copyTo(out) } }
            resolver.update(
                target,
                ContentValues().apply { put(MediaStore.Downloads.IS_PENDING, 0) },
                null,
                null,
            )
        } catch (e: Exception) {
            resolver.delete(target, null, null) // never leave half a file behind
            throw e
        }
        return resolver.query(target, arrayOf(MediaStore.Downloads.DISPLAY_NAME), null, null, null)
            ?.use { c -> if (c.moveToFirst()) c.getString(0) else null }
            ?: name
    }

    /**
     * Copies the PDF [source] into Documents/PageWick through MediaStore and
     * returns the real path of the new file. Like Downloads, an app may add
     * files to Documents without any permission, and may read back the files
     * it added by path, so this works with All files access off too. Android
     * appends " (1)" to [name] when it's taken.
     */
    private fun saveToDocuments(source: File, name: String): String {
        val resolver = context.contentResolver
        val folder = "${Environment.DIRECTORY_DOCUMENTS}/PageWick"
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, safeFileName(name))
            put(MediaStore.MediaColumns.MIME_TYPE, "application/pdf")
            put(MediaStore.MediaColumns.RELATIVE_PATH, folder)
            put(MediaStore.MediaColumns.IS_PENDING, 1) // hidden until complete
        }
        val collection = MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val target = resolver.insert(collection, values)
            ?: throw BridgeError("io", "Documents refused the file")
        try {
            val output = resolver.openOutputStream(target)
                ?: throw BridgeError("io", "Documents refused the file")
            output.use { out -> source.inputStream().use { it.copyTo(out) } }
            resolver.update(
                target,
                ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) },
                null,
                null,
            )
        } catch (e: Exception) {
            resolver.delete(target, null, null) // never leave half a file behind
            throw e
        }
        val savedName = resolver.query(
            target, arrayOf(MediaStore.MediaColumns.DISPLAY_NAME), null, null, null,
        )?.use { c -> if (c.moveToFirst()) c.getString(0) else null } ?: safeFileName(name)
        @Suppress("DEPRECATION") // the primary volume's root, for the real path
        val root = Environment.getExternalStorageDirectory()
        return File(File(root, folder), savedName).path
    }

    // ---- pickFile -------------------------------------------------------------

    /** The Dart call waiting for the system picker to return. */
    private var pendingPick: MethodChannel.Result? = null

    /**
     * Opens the system file picker. The chosen file is copied into
     * cacheDir/picked/ (a content:// file can't be read by path) and its path
     * returned; null when the user backs out.
     */
    private fun pickFile(mimeTypes: List<String>, result: MethodChannel.Result) {
        val activity = context as? Activity
            ?: return result.error("io", "No screen to show the picker on", null)
        if (pendingPick != null) return result.error("io", "A picker is already open", null)
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(Intent.EXTRA_MIME_TYPES, mimeTypes.toTypedArray())
        }
        pendingPick = result
        try {
            @Suppress("DEPRECATION") // FlutterActivity has no ActivityResult API
            activity.startActivityForResult(intent, REQUEST_PICK_FILE)
        } catch (e: Exception) {
            pendingPick = null
            result.error("io", e.message, null)
        }
    }

    /** Called from MainActivity.onActivityResult. True when it was ours. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode == REQUEST_PICK_IMAGES) {
            onImagesPicked(resultCode, data)
            return true
        }
        if (requestCode != REQUEST_PICK_FILE) return false
        val result = pendingPick ?: return true
        pendingPick = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return true
        }
        runInBackground(result) { copyPicked(uri) }
        return true
    }

    private fun copyPicked(uri: Uri): String {
        val dir = File(context.cacheDir, "picked")
        dir.deleteRecursively() // only the latest pick is kept
        dir.mkdirs()
        val name = safeFileName(displayName(uri) ?: "picked")
        val target = File(dir, name)
        val input = context.contentResolver.openInputStream(uri)
            ?: throw BridgeError("not_found", "No data")
        input.use { inp -> FileOutputStream(target).use { inp.copyTo(it) } }
        return target.path
    }

    // ---- pickImages -----------------------------------------------------------

    /** The Dart call waiting for the photo picker to return. */
    private var pendingImages: MethodChannel.Result? = null

    /** Whether to empty cacheDir/photos/ before copying the next pick. */
    private var freshImages = false

    /**
     * Lets the user choose photos: Android's photo picker where the phone has
     * it (Android 13, or 11 and 12 with a recent Google Play system update),
     * otherwise the system file picker. The photos are copied into
     * cacheDir/photos/ in the order they were picked, and their paths
     * returned; an empty list when the user backs out. With [fresh], copies
     * from an earlier pick are deleted first.
     */
    private fun pickImages(fresh: Boolean, result: MethodChannel.Result) {
        val activity = context as? Activity
            ?: return result.error("io", "No screen to show the picker on", null)
        if (pendingImages != null) return result.error("io", "A picker is already open", null)
        val intent = if (hasPhotoPicker()) {
            photoPickerIntent()
        } else {
            Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "image/*"
                putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
            }
        }
        pendingImages = result
        freshImages = fresh
        try {
            @Suppress("DEPRECATION") // FlutterActivity has no ActivityResult API
            activity.startActivityForResult(intent, REQUEST_PICK_IMAGES)
        } catch (e: Exception) {
            pendingImages = null
            result.error("io", e.message, null)
        }
    }

    /** The photo picker came to Android 11 and 12 as SDK extension 2. */
    private fun hasPhotoPicker(): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU ||
            SdkExtensions.getExtensionVersion(Build.VERSION_CODES.R) >= 2

    // Only called after hasPhotoPicker(), which lint can't follow.
    @SuppressLint("NewApi")
    private fun photoPickerIntent() = Intent(MediaStore.ACTION_PICK_IMAGES).apply {
        type = "image/*"
        putExtra(MediaStore.EXTRA_PICK_IMAGES_MAX, MediaStore.getPickImagesMaxLimit())
    }

    private fun onImagesPicked(resultCode: Int, data: Intent?) {
        val result = pendingImages ?: return
        pendingImages = null
        val uris = buildList {
            val clip = data?.clipData
            if (clip != null) {
                for (i in 0 until clip.itemCount) add(clip.getItemAt(i).uri)
            } else {
                data?.data?.let(::add)
            }
        }
        if (resultCode != Activity.RESULT_OK || uris.isEmpty()) {
            result.success(emptyList<String>())
            return
        }
        val fresh = freshImages
        runInBackground(result) {
            val dir = File(context.cacheDir, "photos")
            if (fresh) dir.deleteRecursively()
            dir.mkdirs()
            uris.map { uri -> copyImage(uri, dir) }
        }
    }

    private fun copyImage(uri: Uri, dir: File): String {
        val name = safeFileName(displayName(uri) ?: "photo.jpg")
        val target = File(dir, name).takeUnless { it.exists() } ?: uniqueFile(dir, name)
        val input = context.contentResolver.openInputStream(uri)
            ?: throw BridgeError("not_found", "No data")
        input.use { inp -> FileOutputStream(target).use { inp.copyTo(it) } }
        return target.path
    }

    private fun displayName(uri: Uri): String? = runCatching {
        context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { c -> if (c.moveToFirst() && !c.isNull(0)) c.getString(0) else null }
    }.getOrNull()

    // ---- scanFiles ------------------------------------------------------------

    /**
     * Has the media index look at [paths] again (files moved: the old paths
     * leave the index, the new ones join it) and answers once it has seen
     * all of them, so the lists Dart reads next are up to date.
     */
    private fun scanFiles(paths: List<String>, result: MethodChannel.Result) {
        if (paths.isEmpty()) return result.success(null)
        val left = AtomicInteger(paths.size)
        MediaScannerConnection.scanFile(context, paths.toTypedArray(), null) { _, _ ->
            if (left.decrementAndGet() == 0) main.post { result.success(null) }
        }
    }

    // ---- trashFiles -----------------------------------------------------------

    /**
     * Moves [paths] to Android's trash (MediaStore keeps them 30 days, then
     * deletes them) and returns the paths that went. Android's own trash
     * request (createTrashRequest) only takes photos, videos and audio, so
     * this marks each file trashed itself, which All files access allows.
     * Dart asks the user first. Files MediaStore doesn't know are left out.
     */
    private fun trashFiles(paths: List<String>, result: MethodChannel.Result) =
        runInBackground(result) {
            val values = ContentValues().apply { put(MediaStore.MediaColumns.IS_TRASHED, 1) }
            paths.filter { path ->
                val uri = mediaStoreUri(path) ?: return@filter false
                context.contentResolver.update(uri, values, null, null) > 0
            }
        }

    /** The MediaStore item for the file at [path], if it's indexed. */
    private fun mediaStoreUri(path: String): Uri? {
        val files = MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL)
        @Suppress("DEPRECATION")
        context.contentResolver.query(
            files,
            arrayOf(MediaStore.MediaColumns._ID),
            "${MediaStore.MediaColumns.DATA} = ?",
            arrayOf(path),
            null,
        )?.use { c ->
            if (c.moveToFirst()) return ContentUris.withAppendedId(files, c.getLong(0))
        }
        return null
    }

    // ---- printPdf -------------------------------------------------------------

    /** Opens the system print dialog for [file]; see FilePrintAdapter. */
    private fun printPdf(
        file: File,
        jobName: String,
        pageCount: Int,
        deleteAfter: Boolean,
        result: MethodChannel.Result,
    ) {
        val activity = context as? Activity
            ?: return result.error("io", "No screen to show printing on", null)
        if (!file.canRead()) return result.error("not_found", file.path, null)
        try {
            val manager = activity.getSystemService(Context.PRINT_SERVICE) as PrintManager
            manager.print(jobName, FilePrintAdapter(file, jobName, pageCount, deleteAfter), null)
            result.success(null)
        } catch (e: Exception) {
            if (deleteAfter) file.delete()
            result.error("io", e.message, null)
        }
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
        private const val REQUEST_PICK_FILE = 0x5044 // "PD"
        private const val REQUEST_PICK_IMAGES = 0x5049 // "PI"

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
