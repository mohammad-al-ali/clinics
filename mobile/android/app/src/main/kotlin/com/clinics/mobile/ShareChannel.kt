package com.clinics.mobile

import android.app.Activity
import android.content.ClipData
import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileNotFoundException

/** The one patient document being handed over (D111), in the app's private cache. The next one replaces it. */
object SharedDocuments {
    private fun directory(context: Context) = File(context.cacheDir, "documents")

    fun clear(context: Context) {
        directory(context).deleteRecursively()
    }

    fun write(context: Context, name: String, bytes: ByteArray): File {
        clear(context)
        return file(context, name).apply { parentFile?.mkdirs(); writeBytes(bytes) }
    }

    /** Only ever a file directly inside that folder, whatever [name] says. */
    fun file(context: Context, name: String): File = File(directory(context), File(name).name)
}

/** Hands a PDF to WhatsApp ("send"), or to the phone's viewer, which also prints it ("open"). */
class ShareChannel(private val activity: Activity, messenger: BinaryMessenger, private val onScreen: () -> Boolean) {
    init {
        // A document left from the last run was handed over long ago.
        SharedDocuments.clear(activity)
        MethodChannel(messenger, "clinics/share").setMethodCallHandler { call, result ->
            val bytes = call.argument<ByteArray>("bytes")
            val name = call.argument<String>("name")
            if (call.method != "send" && call.method != "open") {
                result.notImplemented()
            } else if (bytes == null || name == null || !name.endsWith(".pdf") || !onScreen()) {
                result.error("share", null, null)
            } else {
                try {
                    val file = SharedDocuments.write(activity, name, bytes)
                    val uri = Uri.Builder().scheme("content").authority("${activity.packageName}.documents")
                        .appendPath(file.name).build()
                    activity.startActivity(if (call.method == "send") send(uri, call.argument("number")) else view(uri))
                    result.success(null)
                } catch (_: Exception) {
                    result.error("share", null, null)
                }
            }
        }
    }

    private fun view(uri: Uri) = Intent(Intent.ACTION_VIEW)
        .setDataAndType(uri, DocumentProvider.PDF)
        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)

    /**
     * Straight to the only WhatsApp installed, on the patient's chat when it honours the number ("jid" is not a
     * documented extra: without it WhatsApp asks for the chat). With both or none, Android asks for the app.
     */
    private fun send(uri: Uri, number: String?): Intent {
        val intent = Intent(Intent.ACTION_SEND).setType(DocumentProvider.PDF)
            .putExtra(Intent.EXTRA_STREAM, uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        intent.clipData = ClipData.newRawUri(null, uri)
        val installed = listOf("com.whatsapp", "com.whatsapp.w4b")
            .filter { activity.packageManager.getLaunchIntentForPackage(it) != null }
        if (number != null && installed.isNotEmpty()) intent.putExtra("jid", "$number@s.whatsapp.net")
        return if (installed.size == 1) intent.setPackage(installed.single()) else Intent.createChooser(intent, null)
    }
}

/** Lends the document, read-only, to the app that received the one-time permission of the intent. Not exported. */
class DocumentProvider : ContentProvider() {
    companion object {
        const val PDF = "application/pdf"
    }

    private fun document(uri: Uri): File? =
        uri.lastPathSegment?.let { SharedDocuments.file(context ?: return null, it) }?.takeIf { it.isFile }

    override fun onCreate(): Boolean = true

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        if (mode != "r") throw SecurityException("read only")
        return ParcelFileDescriptor.open(document(uri) ?: throw FileNotFoundException(), ParcelFileDescriptor.MODE_READ_ONLY)
    }

    override fun getType(uri: Uri): String = PDF

    override fun query(uri: Uri, projection: Array<out String>?, selection: String?, selectionArgs: Array<out String>?,
        sortOrder: String?): Cursor? {
        val file = document(uri) ?: return null
        val columns = projection ?: arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
        return MatrixCursor(columns).apply {
            addRow(columns.map<String, Any?> {
                when (it) {
                    OpenableColumns.DISPLAY_NAME -> file.name
                    OpenableColumns.SIZE -> file.length()
                    else -> null
                }
            })
        }
    }

    override fun insert(uri: Uri, values: ContentValues?): Uri? = null

    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?): Int = 0

    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<out String>?): Int = 0
}
