package com.telequeue.telequeue_app

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException

/** Shows a PDF in the user's own viewer, or saves a copy where they choose. */
class PdfFiles(private val activity: Activity) {
    private var saving: Pair<ByteArray, MethodChannel.Result>? = null

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        val name = File(call.argument<String>("name")!!).name
        val bytes = call.argument<ByteArray>("bytes")!!
        try {
            when (call.method) {
                "view" -> { view(name, bytes); result.success(null) }
                "save" -> {
                    finishSaving(null)
                    saving = bytes to result
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
                        .addCategory(Intent.CATEGORY_OPENABLE)
                        .setType(PDF)
                        .putExtra(Intent.EXTRA_TITLE, name)
                    @Suppress("DEPRECATION") // its replacement needs another activity class
                    activity.startActivityForResult(intent, SAVE)
                }
                else -> result.notImplemented()
            }
        } catch (error: ActivityNotFoundException) {
            saving = null
            result.error("unavailable", null, null)
        } catch (error: IOException) {
            result.error("write-failed", null, null)
        }
    }

    /** Returns whether the result was for this. */
    fun onResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != SAVE) return false
        finishSaving(if (resultCode == Activity.RESULT_OK) data?.data else null)
        return true
    }

    private fun finishSaving(target: Uri?) {
        val (bytes, result) = saving ?: return
        saving = null
        if (target == null) return result.success(false)
        try {
            activity.contentResolver.openOutputStream(target)!!.use { it.write(bytes) }
            result.success(true)
        } catch (error: IOException) {
            result.error("write-failed", null, null)
        }
    }

    private fun view(name: String, bytes: ByteArray) {
        // Private to this app. The viewer gets permission to read this one file.
        val folder = File(activity.cacheDir, "sample_mc")
        folder.deleteRecursively()
        folder.mkdirs()
        val file = File(folder, name).apply { writeBytes(bytes) }
        val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.files", file)
        activity.startActivity(
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, PDF)
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION),
        )
    }

    private companion object {
        const val PDF = "application/pdf"
        const val SAVE = 4101
    }
}
