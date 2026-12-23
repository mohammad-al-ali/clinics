package com.clinics.mobile

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest

/** Where the in-app update keeps its files (D94): app-private, and not the cache, which Android may empty. */
object UpdateFiles {
    fun directory(context: Context): File = File(context.filesDir, "updates").apply { mkdirs() }

    /** Only ever a file directly inside that folder, whatever [path] says. */
    fun file(context: Context, path: String): File = File(directory(context), File(path).name)
}

/**
 * What the Dart downloader cannot do itself: the folder, the SHA-256 of a file, the "install unknown apps"
 * permission, and handing the APK to Android's installer, which asks the user to confirm.
 */
class UpdateChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
    private val onScreen: () -> Boolean,
) {
    private val handler = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(messenger, "clinics/update")

    init {
        channel.setMethodCallHandler { call, result ->
            val path = call.arguments as? String ?: ""
            when (call.method) {
                "directory" -> result.success(UpdateFiles.directory(activity).absolutePath)
                "sha256" -> sha256(UpdateFiles.file(activity, path), result)
                "canInstall" -> result.success(
                    Build.VERSION.SDK_INT < 26 || activity.packageManager.canRequestPackageInstalls(),
                )
                "openInstallSettings" -> openInstallSettings(result)
                "install" -> install(UpdateFiles.file(activity, path), result)
                else -> result.notImplemented()
            }
        }
    }

    fun close() = channel.setMethodCallHandler(null)

    /** Read in pieces on its own thread: the APK is never held in memory. */
    private fun sha256(file: File, reply: MethodChannel.Result) {
        Thread {
            val hash = try {
                val digest = MessageDigest.getInstance("SHA-256")
                file.inputStream().use { input ->
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        val read = input.read(buffer)
                        if (read < 0) break
                        digest.update(buffer, 0, read)
                    }
                }
                digest.digest().joinToString("") { "%02x".format(it) }
            } catch (_: Exception) {
                null
            }
            handler.post { if (hash != null) reply.success(hash) else reply.error("sha256", null, null) }
        }.start()
    }

    private fun openInstallSettings(reply: MethodChannel.Result) {
        // Android refuses to open a screen from the background; the button in the app asks again.
        if (Build.VERSION.SDK_INT < 26 || !onScreen()) {
            reply.success(null)
            return
        }
        try {
            activity.startActivity(
                Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${activity.packageName}")),
            )
            reply.success(null)
        } catch (_: RuntimeException) {
            reply.error("settings", null, null)
        }
    }

    private fun install(apk: File, reply: MethodChannel.Result) {
        if (!apk.isFile) {
            reply.error("missing", null, null)
            return
        }
        if (!onScreen()) {
            reply.success(null)
            return
        }
        val uri = Uri.Builder().scheme("content").authority("${activity.packageName}.updates")
            .appendPath(apk.name).build()
        try {
            activity.startActivity(
                Intent(Intent.ACTION_VIEW)
                    .setDataAndType(uri, UpdateFileProvider.APK_TYPE)
                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION),
            )
            reply.success(null)
        } catch (_: RuntimeException) {
            reply.error("install", null, null)
        }
    }
}
