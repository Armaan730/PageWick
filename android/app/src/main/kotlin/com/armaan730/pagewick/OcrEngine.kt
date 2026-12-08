package com.armaan730.pagewick

import android.graphics.BitmapFactory
import android.graphics.Rect
import android.os.Handler
import android.os.Looper
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.Text
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.TextRecognizer
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Text recognition (PLAN.md Phase 12, design rule 10): Google's ML Kit, with
 * its Latin model bundled in the APK, so it runs on the phone, offline and
 * without Google Play services. Everything Google-only is in this file and
 * its one Gradle dependency, like the scanner.
 *
 * Methods on "pagewick/ocr":
 * - isAvailable → Boolean: the recognizer can be created
 * - recognize(path) → Map: the text in the image at path, as
 *   { width, height, lines: [ { block, text, box, words: [ { text, box } ] } ] }
 *   with each box [left, top, right, bottom] in the image's pixels. Error
 *   "unreadable" when the image can't be decoded, "failed" when ML Kit fails.
 */
class OcrEngine(messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, CHANNEL)
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    /** Made on first use: loading the model takes a moment. */
    private var recognizer: TextRecognizer? = null

    init {
        channel.setMethodCallHandler(this)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        recognizer?.close()
        recognizer = null
        io.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isAvailable" -> result.success(runCatching { client() }.isSuccess)
            "recognize" -> {
                val path = call.argument<String>("path")
                    ?: return result.error("unreadable", "No path", null)
                recognize(path, result)
            }
            else -> result.notImplemented()
        }
    }

    private fun client() = recognizer
        ?: TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
            .also { recognizer = it }

    private fun recognize(path: String, result: MethodChannel.Result) {
        val recognizer = try {
            client()
        } catch (e: Exception) {
            return result.error("failed", e.message, null)
        }
        // Decoding a page-sized image takes long enough to stutter the UI.
        io.execute {
            val bitmap = runCatching { BitmapFactory.decodeFile(path) }.getOrNull()
            main.post {
                if (bitmap == null) {
                    result.error("unreadable", "Can't decode the image", null)
                    return@post
                }
                val width = bitmap.width
                val height = bitmap.height
                recognizer.process(InputImage.fromBitmap(bitmap, 0))
                    .addOnSuccessListener { text ->
                        result.success(
                            mapOf("width" to width, "height" to height, "lines" to linesOf(text)),
                        )
                    }
                    .addOnFailureListener { e -> result.error("failed", e.message, null) }
                    .addOnCompleteListener { bitmap.recycle() }
            }
        }
    }

    private fun linesOf(text: Text): List<Map<String, Any>> =
        text.textBlocks.flatMapIndexed { block, textBlock ->
            textBlock.lines.mapNotNull { line ->
                val box = line.boundingBox ?: return@mapNotNull null
                mapOf(
                    "block" to block,
                    "text" to line.text,
                    "box" to boxOf(box),
                    "words" to line.elements.mapNotNull { word ->
                        word.boundingBox?.let { mapOf("text" to word.text, "box" to boxOf(it)) }
                    },
                )
            }
        }

    private fun boxOf(rect: Rect) = listOf(rect.left, rect.top, rect.right, rect.bottom)

    private companion object {
        const val CHANNEL = "pagewick/ocr"
    }
}
