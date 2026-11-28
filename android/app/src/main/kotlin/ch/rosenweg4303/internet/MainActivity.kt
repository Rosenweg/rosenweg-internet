package ch.rosenweg4303.internet

import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Haus-WLAN-Passwort, Haus-QR und WireGuard-Schluessel: keine Bildschirmfotos und
        // keine Vorschau in der App-Uebersicht, solange sie zu sehen sind (lib/dienste.dart).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ch.rosenweg4303.internet/schutz")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "an" -> { window.addFlags(WindowManager.LayoutParams.FLAG_SECURE); result.success(null) }
                    "aus" -> { window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE); result.success(null) }
                    else -> result.notImplemented()
                }
            }
    }
}
