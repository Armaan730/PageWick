package com.armaan730.pagewick

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var bridge: FileBridge? = null
    private var installer: UpdateInstaller? = null
    private var scanner: DocumentScanner? = null
    private var ocr: OcrEngine? = null

    /**
     * True when the launch intent was already handled before this activity
     * instance existed: after Android recreated the activity (saved state), or
     * when the user reopens the app from Recents, which replays the old intent.
     * Without this, an old share would open again (PLAN.md, design rule 7).
     */
    private var launchIntentConsumed = false

    override fun onCreate(savedInstanceState: Bundle?) {
        launchIntentConsumed =
            savedInstanceState?.getBoolean(KEY_INTENT_CONSUMED) == true ||
                (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0
        super.onCreate(savedInstanceState) // calls configureFlutterEngine
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        bridge = FileBridge(
            this,
            flutterEngine.dartExecutor.binaryMessenger,
            if (launchIntentConsumed) null else intent,
        )
        installer = UpdateInstaller(this, flutterEngine.dartExecutor.binaryMessenger)
        scanner = DocumentScanner(this, flutterEngine.dartExecutor.binaryMessenger)
        ocr = OcrEngine(flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        bridge?.dispose()
        bridge = null
        installer?.dispose()
        installer = null
        scanner?.dispose()
        scanner = null
        ocr?.dispose()
        ocr = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    // singleTop: a file opened while PageWick is in front arrives here.
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        bridge?.onNewIntent(intent)
    }

    // The system file picker, the photo picker (FileBridge) and the scanner
    // (DocumentScanner) report back here.
    @Deprecated("FlutterActivity still delivers results this way")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        val handled = bridge?.onActivityResult(requestCode, resultCode, data) == true ||
            scanner?.onActivityResult(requestCode, resultCode, data) == true
        if (!handled) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putBoolean(
            KEY_INTENT_CONSUMED,
            launchIntentConsumed || bridge?.initialFileTaken == true,
        )
    }

    private companion object {
        const val KEY_INTENT_CONSUMED = "pagewick.launchIntentConsumed"
    }
}
