package com.example.misinfo_guard

import android.content.Intent
import android.os.Bundle
import android.widget.Toast
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.example.misinfo_guard/screen_scanner"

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
                val intent = Intent(this, MainActivity::class.java)
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                startActivity(intent)
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
    }
}
