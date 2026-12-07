package com.armaan730.pagewick

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailability
import com.google.mlkit.vision.documentscanner.GmsDocumentScannerOptions
import com.google.mlkit.vision.documentscanner.GmsDocumentScanning
import com.google.mlkit.vision.documentscanner.GmsDocumentScanningResult
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.Executors

/**
 * The camera scanner (PLAN.md Phase 10, design rule 10): Google's ML Kit
 * Document Scanner. Its screens and models live in Google Play services; it
 * finds the page's edges, straightens it and cleans it up, and hands back
 * one JPEG per page. Everything Google-only is in this file and in its one
 * Gradle dependency, so a build without them only has to drop both.
 *
 * ML Kit's usage logging is taken out of the app in AndroidManifest.xml
 * (docs/decisions.md, 2026-12-07): PageWick itself sends nothing.
 *
 * Methods on "pagewick/scanner":
 * - isAvailable → Boolean: Google Play services is on the phone and usable
 * - scan(fresh) → List<String>: the pages scanned, copied as JPEGs into
 *   cacheDir/photos/ (emptied first when fresh), in order; an empty list
 *   when the user backs out. Error "unavailable" when the scanner can't
 *   start.
 */
class DocumentScanner(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, CHANNEL)
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    /** The Dart call waiting for the scanner to return. */
    private var pending: MethodChannel.Result? = null
    private var fresh = false

    init {
        channel.setMethodCallHandler(this)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        io.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isAvailable" -> result.success(isAvailable())
            "scan" -> scan(call.argument<Boolean>("fresh") == true, result)
            else -> result.notImplemented()
        }
    }

    private fun isAvailable(): Boolean = runCatching {
        GoogleApiAvailability.getInstance()
            .isGooglePlayServicesAvailable(activity) == ConnectionResult.SUCCESS
    }.getOrDefault(false)

    private fun scan(fresh: Boolean, result: MethodChannel.Result) {
        if (pending != null) return result.error("io", "The scanner is already open", null)
        val options = GmsDocumentScannerOptions.Builder()
            // Edges, straightening, filters and clean-up, all on the phone.
            .setScannerMode(GmsDocumentScannerOptions.SCANNER_MODE_FULL)
            // Its own photo picker finds the page's edges in a photo too.
            .setGalleryImportAllowed(true)
            .setResultFormats(GmsDocumentScannerOptions.RESULT_FORMAT_JPEG)
            .build()
        val start = try {
            GmsDocumentScanning.getClient(options).getStartScanIntent(activity)
        } catch (e: Exception) {
            // Not yet waiting, so the next tap can try again.
            return result.error("unavailable", e.message, null)
        }
        pending = result
        this.fresh = fresh
        start
            .addOnSuccessListener { sender ->
                try {
                    @Suppress("DEPRECATION") // FlutterActivity has no ActivityResult API
                    activity.startIntentSenderForResult(sender, REQUEST_SCAN, null, 0, 0, 0)
                } catch (e: Exception) {
                    fail("unavailable", e.message)
                }
            }
            .addOnFailureListener { e -> fail("unavailable", e.message) }
    }

    private fun fail(code: String, message: String?) {
        val result = pending ?: return
        pending = null
        result.error(code, message, null)
    }

    /** Called from MainActivity.onActivityResult. True when it was ours. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_SCAN) return false
        val result = pending ?: return true
        pending = null
        val scanned = if (resultCode == Activity.RESULT_OK) {
            GmsDocumentScanningResult.fromActivityResultIntent(data)
        } else {
            null
        }
        val pages = scanned?.pages?.map { it.imageUri }.orEmpty()
        if (pages.isEmpty()) {
            result.success(emptyList<String>())
            return true
        }
        val fresh = this.fresh
        io.execute {
            val outcome = runCatching {
                val dir = File(activity.cacheDir, "photos")
                if (fresh) dir.deleteRecursively()
                dir.mkdirs()
                pages.map { uri -> copyPage(uri, dir) }
            }
            main.post {
                outcome.fold(
                    onSuccess = { result.success(it) },
                    onFailure = { e -> result.error("io", e.message, null) },
                )
            }
        }
        return true
    }

    /**
     * Copies one scanned page next to the picked photos, and deletes the
     * scanner's own copy when it's in PageWick's cache (it usually is).
     */
    private fun copyPage(uri: Uri, dir: File): String {
        val target = File(dir, "Scan.jpg").takeUnless { it.exists() }
            ?: FileBridge.uniqueFile(dir, "Scan.jpg")
        val input = activity.contentResolver.openInputStream(uri)
            ?: throw IllegalStateException("No data")
        input.use { inp -> FileOutputStream(target).use { inp.copyTo(it) } }
        if (uri.scheme == "file") {
            val source = File(uri.path ?: "")
            if (source.canonicalPath.startsWith(activity.cacheDir.canonicalPath)) source.delete()
        }
        return target.path
    }

    private companion object {
        const val CHANNEL = "pagewick/scanner"
        const val REQUEST_SCAN = 0x5053 // "PS"
    }
}
