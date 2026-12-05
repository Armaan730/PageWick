package com.armaan730.pagewick

import android.os.Bundle
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.print.PageRange
import android.print.PrintAttributes
import android.print.PrintDocumentAdapter
import android.print.PrintDocumentInfo
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.util.concurrent.Executors

/**
 * Hands an existing PDF to Android's print system, unchanged. The PDF
 * already has its pages laid out, so paper size and margins don't change
 * it; the print system scales it onto the paper and picks the pages the
 * user chose.
 *
 * The file is copied off the main thread (a large PDF would freeze the
 * print dialog). With [deleteWhenDone], it's deleted once printing is
 * finished or cancelled.
 */
class FilePrintAdapter(
    private val file: File,
    private val jobName: String,
    private val pageCount: Int,
    private val deleteWhenDone: Boolean,
) : PrintDocumentAdapter() {

    private val main = Handler(Looper.getMainLooper())
    private val io = Executors.newSingleThreadExecutor()
    private var laidOut = false

    override fun onLayout(
        oldAttributes: PrintAttributes?,
        newAttributes: PrintAttributes,
        cancellationSignal: CancellationSignal,
        callback: LayoutResultCallback,
        extras: Bundle?,
    ) {
        if (cancellationSignal.isCanceled) {
            callback.onLayoutCancelled()
            return
        }
        val info = PrintDocumentInfo.Builder(jobName)
            .setContentType(PrintDocumentInfo.CONTENT_TYPE_DOCUMENT)
            .setPageCount(if (pageCount > 0) pageCount else PrintDocumentInfo.PAGE_COUNT_UNKNOWN)
            .build()
        // The content is the same on any paper, so only the first layout is new.
        callback.onLayoutFinished(info, !laidOut)
        laidOut = true
    }

    override fun onWrite(
        pages: Array<out PageRange>,
        destination: ParcelFileDescriptor,
        cancellationSignal: CancellationSignal,
        callback: WriteResultCallback,
    ) {
        io.execute {
            try {
                FileInputStream(file).use { input ->
                    // Android's FileOutputStream doesn't own a descriptor it's
                    // given, so this doesn't close the print system's copy.
                    FileOutputStream(destination.fileDescriptor).use { output ->
                        val buffer = ByteArray(64 * 1024)
                        while (true) {
                            if (cancellationSignal.isCanceled) {
                                main.post { callback.onWriteCancelled() }
                                return@execute
                            }
                            val read = input.read(buffer)
                            if (read < 0) break
                            output.write(buffer, 0, read)
                        }
                    }
                }
                // The whole document; the print system keeps only the chosen pages.
                main.post { callback.onWriteFinished(arrayOf(PageRange.ALL_PAGES)) }
            } catch (e: Exception) {
                main.post { callback.onWriteFailed(e.message) }
            }
        }
    }

    override fun onFinish() {
        // Queued behind any write still running.
        io.execute { if (deleteWhenDone) file.delete() }
        io.shutdown()
    }
}
