package com.audiostudio.app

import android.app.ActivityManager
import android.content.Context
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val deviceChannel = "com.audiostudio.app/device"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, deviceChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getMemoryInfo" -> {
                        val activityManager =
                            getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                        val memInfo = ActivityManager.MemoryInfo()
                        activityManager.getMemoryInfo(memInfo)
                        val totalMb = (memInfo.totalMem / (1024L * 1024L)).toInt()
                        val availableMb = (memInfo.availMem / (1024L * 1024L)).toInt()
                        result.success(
                            mapOf(
                                "totalRamMb" to totalMb,
                                "availableRamMb" to availableMb,
                                "lowMemory" to memInfo.lowMemory,
                                "cpuCores" to Runtime.getRuntime().availableProcessors()
                            )
                        )
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
