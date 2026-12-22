package `in`.godview.godview

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.plugin.common.MethodChannel
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        Cutout.register(messenger)
        MethodChannel(messenger, "in.godview.app/upi").setMethodCallHandler { call, result ->
            if (call.method != "choose") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val uri = Uri.parse(call.arguments as? String ?: "")
            if (uri.scheme != "upi" || uri.authority != "pay") {
                result.success(false)
                return@setMethodCallHandler
            }
            val payment = Intent(Intent.ACTION_VIEW, uri)
            try {
                if (payment.resolveActivity(packageManager) == null) {
                    result.error("no_app", "No UPI payment handler", null)
                } else {
                    // Explicit chooser even if the device has a default UPI app.
                    startActivity(Intent.createChooser(payment, "Choose a UPI app"))
                    result.success(true)
                }
            } catch (_: ActivityNotFoundException) {
                result.success(false)
            } catch (_: SecurityException) {
                result.success(false)
            }
        }
    }
}
