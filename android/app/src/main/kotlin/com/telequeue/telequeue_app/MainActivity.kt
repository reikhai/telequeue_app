package com.telequeue.telequeue_app

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val ringer by lazy { Ringer(applicationContext) }
    private val pdfFiles by lazy { PdfFiles(this) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "telequeue/ringer")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> { ringer.start(); result.success(null) }
                    "stop" -> { ringer.stop(); result.success(null) }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "telequeue/pdf")
            .setMethodCallHandler { call, result -> pdfFiles.handle(call, result) }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (!pdfFiles.onResult(requestCode, resultCode, data)) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun onDestroy() {
        ringer.stop()
        super.onDestroy()
    }
}
