package com.nutrix.nutrix

import android.Manifest
import android.content.ContentValues
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException

/// Saves the diet-report PDF straight into the phone's public Downloads folder
/// (channel "nutrix/downloads", method "saveToDownloads"), so it shows up in
/// the Files app without a share sheet. Android 10+ uses MediaStore and needs
/// no permission; Android 7-9 asks for storage access first.
class MainActivity : FlutterActivity() {
    private val channelName = "nutrix/downloads"
    private val storageRequest = 4711
    private var pending: Pair<MethodCall, MethodChannel.Result>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            if (call.method != "saveToDownloads") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q &&
                checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED
            ) {
                pending = call to result
                requestPermissions(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE), storageRequest)
            } else {
                save(call, result)
            }
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != storageRequest) return
        val (call, result) = pending ?: return
        pending = null
        if (grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED) {
            save(call, result)
        } else {
            result.error("permission_denied", "Storage access is needed to save the report.", null)
        }
    }

    private fun save(call: MethodCall, result: MethodChannel.Result) {
        val name = call.argument<String>("name")
        val bytes = call.argument<ByteArray>("bytes")
        val mimeType = call.argument<String>("mimeType") ?: "application/pdf"
        if (name == null || bytes == null) {
            result.error("bad_args", "name and bytes are required", null)
            return
        }
        try {
            val savedName = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                saveWithMediaStore(name, bytes, mimeType)
            } else {
                saveToPublicFolder(name, bytes, mimeType)
            }
            result.success(mapOf("folder" to "Downloads", "name" to savedName))
        } catch (e: Exception) {
            result.error("save_failed", e.message, null)
        }
    }

    // Android 10+: the system picks a free name (adds " (1)" if taken).
    private fun saveWithMediaStore(name: String, bytes: ByteArray, mimeType: String): String {
        val values = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, name)
            put(MediaStore.Downloads.MIME_TYPE, mimeType)
            put(MediaStore.Downloads.IS_PENDING, 1)
        }
        val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: throw IOException("Could not create the file in Downloads")
        contentResolver.openOutputStream(uri)?.use { it.write(bytes) }
            ?: throw IOException("Could not write the file")
        values.clear()
        values.put(MediaStore.Downloads.IS_PENDING, 0)
        contentResolver.update(uri, values, null, null)
        contentResolver.query(uri, arrayOf(MediaStore.Downloads.DISPLAY_NAME), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) return cursor.getString(0)
        }
        return name
    }

    // Android 7-9: write the file into Downloads and tell the media scanner.
    @Suppress("DEPRECATION")
    private fun saveToPublicFolder(name: String, bytes: ByteArray, mimeType: String): String {
        val dir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
        if (!dir.exists() && !dir.mkdirs()) throw IOException("Downloads folder is not available")
        val dot = name.lastIndexOf('.')
        val base = if (dot > 0) name.substring(0, dot) else name
        val ext = if (dot > 0) name.substring(dot) else ""
        var file = File(dir, name)
        var n = 1
        while (file.exists()) {
            file = File(dir, "$base ($n)$ext")
            n++
        }
        file.writeBytes(bytes)
        MediaScannerConnection.scanFile(this, arrayOf(file.absolutePath), arrayOf(mimeType), null)
        return file.name
    }
}
