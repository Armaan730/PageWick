package com.armaan730.pagewick

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Installs a downloaded PageWick update with Android's PackageInstaller.
 * Android always shows its own "Update this app?" screen, and only accepts
 * the APK if it is PageWick (same package name) signed with the same key.
 *
 * Methods on "pagewick/installer":
 * - canInstall → Boolean: the user allowed PageWick to install apps
 * - openInstallSettings: opens that setting
 * - install(path) → String: success, cancelled, conflict, storage or failed
 */
class UpdateInstaller(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, CHANNEL)
    private val main = Handler(Looper.getMainLooper())
    private val action = "${activity.packageName}.UPDATE_INSTALL_STATUS"

    /** The Dart call waiting for the current install to finish. */
    private var pending: MethodChannel.Result? = null

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            val status = intent.getIntExtra(
                PackageInstaller.EXTRA_STATUS,
                PackageInstaller.STATUS_FAILURE,
            )
            if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
                // Android's confirmation screen; the final status follows.
                val confirm = if (Build.VERSION.SDK_INT >= 33) {
                    intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_INTENT)
                }
                if (confirm == null) {
                    finish("failed")
                    return
                }
                // An exception here would crash the app (this runs in a
                // broadcast receiver) and leave the install hanging, e.g. on
                // a device whose policy has no installer screen.
                try {
                    activity.startActivity(confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                } catch (e: Exception) {
                    finish("failed")
                }
                return
            }
            finish(
                when (status) {
                    PackageInstaller.STATUS_SUCCESS -> "success"
                    PackageInstaller.STATUS_FAILURE_ABORTED -> "cancelled"
                    PackageInstaller.STATUS_FAILURE_CONFLICT -> "conflict"
                    PackageInstaller.STATUS_FAILURE_STORAGE -> "storage"
                    else -> "failed"
                },
            )
        }
    }

    init {
        channel.setMethodCallHandler(this)
        val filter = IntentFilter(action)
        if (Build.VERSION.SDK_INT >= 33) {
            activity.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            activity.registerReceiver(receiver, filter)
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        activity.unregisterReceiver(receiver)
        pending?.success("failed")
        pending = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "canInstall" -> result.success(activity.packageManager.canRequestPackageInstalls())
            "openInstallSettings" -> {
                activity.startActivity(
                    Intent(
                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:${activity.packageName}"),
                    ),
                )
                result.success(null)
            }
            "install" -> install(call.argument<String>("path"), result)
            else -> result.notImplemented()
        }
    }

    private fun install(path: String?, result: MethodChannel.Result) {
        val file = path?.let(::File)
        if (file == null || !file.isFile) {
            result.success("failed")
            return
        }
        if (pending != null) {
            result.error("busy", "An install is already running", null)
            return
        }
        pending = result
        // Copying the APK into the session is disk work: off the main thread.
        Thread {
            var installer: PackageInstaller? = null
            var sessionId: Int? = null
            try {
                installer = activity.packageManager.packageInstaller
                val params = PackageInstaller.SessionParams(
                    PackageInstaller.SessionParams.MODE_FULL_INSTALL,
                ).apply {
                    // Refuse anything that isn't PageWick itself.
                    setAppPackageName(activity.packageName)
                    setSize(file.length())
                }
                val id = installer.createSession(params)
                sessionId = id
                installer.openSession(id).use { session ->
                    file.inputStream().use { input ->
                        session.openWrite("update.apk", 0, file.length()).use { output ->
                            input.copyTo(output)
                            session.fsync(output)
                        }
                    }
                    val callback = PendingIntent.getBroadcast(
                        activity,
                        id,
                        Intent(action).setPackage(activity.packageName),
                        // Mutable: the installer adds the status extras.
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE,
                    )
                    session.commit(callback.intentSender)
                }
            } catch (e: Exception) {
                // Abandoning the session deletes what was copied into it;
                // otherwise a half-copied APK holds space for days, which
                // hurts most when the copy failed because the phone is full.
                sessionId?.let { id -> runCatching { installer?.abandonSession(id) } }
                finish(if (e is java.io.IOException) "storage" else "failed")
            }
        }.start()
    }

    private fun finish(status: String) {
        main.post {
            pending?.success(status)
            pending = null
        }
    }

    private companion object {
        const val CHANNEL = "pagewick/installer"
    }
}
