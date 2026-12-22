package `in`.godview.godview

import android.app.Activity
import android.content.Intent
import io.flutter.plugin.common.MethodChannel
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private val saveQrRequest = 0x4751
    private var pendingQr: Pair<ByteArray, MethodChannel.Result>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        Cutout.register(messenger)
        MethodChannel(messenger, "in.godview.app/upi").setMethodCallHandler { call, result ->
            val png = call.arguments as? ByteArray
            when {
                call.method != "saveQr" -> result.notImplemented()
                png == null || png.isEmpty() -> result.error("invalid", "Missing QR image", null)
                pendingQr != null -> result.error("busy", "Save already in progress", null)
                else -> {
                    // Let the parent select Downloads or another folder without storage permissions.
                    val save = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "image/png"
                        putExtra(Intent.EXTRA_TITLE, "school-fees-qr.png")
                    }
                    pendingQr = Pair(png, result)
                    try {
                        startActivityForResult(save, saveQrRequest)
                    } catch (_: Exception) {
                        pendingQr = null
                        result.error("save", "Could not open file picker", null)
                    }
                }
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != saveQrRequest) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val (bytes, result) = pendingQr ?: return
        pendingQr = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(false)
            return
        }
        Thread {
            val saved = runCatching {
                requireNotNull(contentResolver.openOutputStream(uri)).use { it.write(bytes) }
            }
            runOnUiThread {
                if (saved.isSuccess) result.success(true)
                else result.error("save", "Could not write QR image", null)
            }
        }.start()
    }
}
