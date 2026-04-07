package com.example.misinfo_guard

import android.util.Log
import android.graphics.Bitmap
import android.util.Base64
import java.io.ByteArrayOutputStream
import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityService.ScreenshotResult
import android.view.Display
import java.util.concurrent.Executor
import android.os.Build
import androidx.annotation.RequiresApi
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.view.KeyEvent
import android.view.accessibility.AccessibilityEvent
import io.flutter.plugin.common.MethodChannel
import android.accessibilityservice.AccessibilityService.TakeScreenshotCallback

class MisinfoAccessibilityService : AccessibilityService() {

    private var volumeUpClickCount = 0
    private val handler = Handler(Looper.getMainLooper())
    private val resetCounterRunnable = Runnable { volumeUpClickCount = 0 }

    override fun onKeyEvent(event: KeyEvent): Boolean {
        val keyCode = event.keyCode
        val action = event.action

        if (keyCode == KeyEvent.KEYCODE_VOLUME_UP && action == KeyEvent.ACTION_DOWN) {
            volumeUpClickCount++
            handler.removeCallbacks(resetCounterRunnable)
            handler.postDelayed(resetCounterRunnable, 2000) // Reset after 2 seconds

            if (volumeUpClickCount == 3) {
                volumeUpClickCount = 0
                // Open Flutter Overlay or App
                triggerBot()
            }
        }
        return super.onKeyEvent(event)
    }

    private fun triggerBot() {
        try {
            val intent = Intent(Intent.ACTION_VIEW)
            intent.data = android.net.Uri.parse("sudarshana://toggle")
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            startActivity(intent)
        } catch (e: Exception) {
            Log.e("MisinfoScan", "Failed to trigger bot via URL: ${e.message}")
        }
    }

    companion object {
        var instance: MisinfoAccessibilityService? = null
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
    }

    override fun onDestroy() {
        super.onDestroy()
        instance = null
    }

    fun readScreen(): String {
        val windowsList = windows 
        val collectedText = mutableSetOf<String>()
        Log.d("MisinfoScan", "Starting scan on ${windowsList.size} windows")
        
        for (window in windowsList) {
            val root = try { window.root } catch (e: Exception) { null }
            if (root != null) {
                traverseNodes(root, collectedText, 0)
                root.recycle()
            }
        }
        
        if (collectedText.isEmpty()) {
            val rootNode = try { rootInActiveWindow } catch (e: Exception) { null }
            if (rootNode != null) {
                traverseNodes(rootNode, collectedText, 0)
                rootNode.recycle()
            }
        }
        
        val result = collectedText.joinToString(" ").trim()
        val finalResult = if (result.length > 2000) result.substring(0, 2000) else result
        Log.d("MisinfoScan", "Extracted unique text length: ${finalResult.length}")
        return finalResult
    }

    private fun traverseNodes(node: android.view.accessibility.AccessibilityNodeInfo?, collectedText: MutableSet<String>, depth: Int) {
        if (node == null || depth > 50) return // Safety depth
        
        val text = node.text?.toString()?.trim()
        if (!text.isNullOrEmpty() && text.length > 5) {
            collectedText.add(text)
        }
        
        for (i in 0 until node.childCount) {
            val child = try { node.getChild(i) } catch (e: Exception) { null }
            if (child != null) {
                traverseNodes(child, collectedText, depth + 1)
                child.recycle()
            }
        }
    }

    @RequiresApi(Build.VERSION_CODES.R)
    fun takeScreenshot(result: MethodChannel.Result) {
        takeScreenshot(Display.DEFAULT_DISPLAY, Executor { it.run() }, object : TakeScreenshotCallback {
            override fun onSuccess(screenshotResult: ScreenshotResult) {
                val bitmap = Bitmap.wrapHardwareBuffer(screenshotResult.hardwareBuffer, screenshotResult.colorSpace)
                if (bitmap != null) {
                    Log.d("MisinfoScan", "Screenshot captured successfully")
                    val out = ByteArrayOutputStream()
                    bitmap.compress(Bitmap.CompressFormat.JPEG, 50, out)
                    val base64 = Base64.encodeToString(out.toByteArray(), Base64.NO_WRAP)
                    Log.d("MisinfoScan", "Screenshot encoded to Base64: ${base64.length} chars")
                    result.success(base64)
                } else {
                    result.error("SCREENSHOT_ERROR", "Failed to wrap hardware buffer", null)
                }
            }
            override fun onFailure(errorCode: Int) {
                result.error("SCREENSHOT_ERROR", "Error code: $errorCode", null)
            }
        })
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {}
    override fun onInterrupt() {}
}
