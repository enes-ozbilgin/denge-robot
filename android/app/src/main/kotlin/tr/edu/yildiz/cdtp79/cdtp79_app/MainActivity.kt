package tr.edu.yildiz.cdtp79.cdtp79_app

import android.content.Intent
import android.os.Bundle
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Telefon tripodda izlerken ekran kararmasın (kamera + test kronometresi).
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    // report.html'i tarayıcıda açar (yeni paket eklememek için tek kanal).
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cdtp79/open")
            .setMethodCallHandler { call, result ->
                try {
                    val uri = FileProvider.getUriForFile(
                        this, "$packageName.reports", File(call.arguments as String),
                    )
                    startActivity(
                        Intent(Intent.ACTION_VIEW)
                            .setDataAndType(uri, "text/html")
                            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION),
                    )
                    result.success(null)
                } catch (e: Exception) {
                    result.error("open", e.message, null)
                }
            }
    }
}
