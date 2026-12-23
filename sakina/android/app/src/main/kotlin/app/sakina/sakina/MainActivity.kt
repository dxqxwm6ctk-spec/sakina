package app.sakina.sakina

import android.content.Intent
import android.os.Build
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// AudioServiceActivity keeps recitation playing in the background with media controls.
class MainActivity : AudioServiceActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // «التسبيح بزر الصوت» (lib/services/tasbeeh_remote.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sakina/tasbeeh").setMethodCallHandler { call, result ->
            val intent = Intent(this, TasbeehService::class.java)
            when (call.method) {
                "start" -> {
                    for (k in listOf("name", "stop", "channel")) intent.putExtra(k, call.argument<String>(k))
                    intent.putExtra("target", call.argument<Int>("target") ?: 0)
                    try {
                        if (Build.VERSION.SDK_INT >= 26) startForegroundService(intent) else startService(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("start", e.message, null)
                    }
                }
                "stop" -> {
                    stopService(intent)
                    result.success(true)
                }
                "state" -> result.success(mapOf("running" to TasbeehService.running, "total" to TasbeehService.total(this)))
                else -> result.notImplemented()
            }
        }
    }
}
