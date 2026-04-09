package com.example.misinfo_guard

import android.content.Intent
import android.os.Bundle
import android.widget.Toast
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.app.Activity
import android.net.Uri
import android.provider.OpenableColumns
import java.io.File
import java.io.FileOutputStream
import java.io.InputStream

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.example.misinfo_guard/screen_scanner"
    private var pendingResult: MethodChannel.Result? = null
    private val PICK_APK_REQUEST_CODE = 1234

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "scanScreen") {
                val service = MisinfoAccessibilityService.instance
                if (service != null) {
                    val screenText = service.readScreen()
                    result.success(screenText)
                } else {
                    Toast.makeText(this, "Please enable Accessibility Service!", Toast.LENGTH_LONG).show()
                    result.error("SERVICE_ERROR", "Accessibility service not running", null)
                }
            } else if (call.method == "openApp") {
                val intent = packageManager.getLaunchIntentForPackage(packageName)
                if (intent != null) {
                    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT)
                    startActivity(intent)
                    Toast.makeText(this, "Opening Sudarshana Bot Gallery...", Toast.LENGTH_SHORT).show()
                    result.success(null)
                } else {
                    result.error("INTENT_ERROR", "Could not find launch intent", null)
                }
            } else if (call.method == "moveToBackground") {
                moveTaskToBack(true)
                result.success(null)
            } else if (call.method == "pickApkFile") {
                pendingResult = result
                val intent = Intent(Intent.ACTION_GET_CONTENT).apply {
                    type = "application/vnd.android.package-archive"
                    addCategory(Intent.CATEGORY_OPENABLE)
                }
                startActivityForResult(intent, PICK_APK_REQUEST_CODE)
            } else {
                result.notImplemented()
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == PICK_APK_REQUEST_CODE) {
            val result = pendingResult
            if (resultCode == Activity.RESULT_OK && data != null) {
                val uri = data.data
                if (uri != null) {
                    val path = getFilePathFromUri(uri)
                    result?.success(path)
                } else {
                    result?.error("PICK_ERROR", "No URI returned", null)
                }
            } else {
                result?.success(null)
            }
            pendingResult = null
        }
    }

    private fun getFilePathFromUri(uri: Uri): String? {
        val returnCursor = contentResolver.query(uri, null, null, null, null)
        val nameIndex = returnCursor?.getColumnIndex(OpenableColumns.DISPLAY_NAME)
        returnCursor?.moveToFirst()
        val name = returnCursor?.getString(nameIndex ?: 0)
        returnCursor?.close()

        val file = File(cacheDir, name ?: "temp.apk")
        try {
            val inputStream: InputStream? = contentResolver.openInputStream(uri)
            val outputStream = FileOutputStream(file)
            val buffers = ByteArray(16384)
            var bytesRead: Int
            if (inputStream != null) {
                var read = inputStream.read(buffers)
                while (read != -1) {
                    outputStream.write(buffers, 0, read)
                    read = inputStream.read(buffers)
                }
            }
            inputStream?.close()
            outputStream.close()
            return file.absolutePath
        } catch (e: Exception) {
            return null
        }
    }
}
