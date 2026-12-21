package `in`.godview.godview

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Handler
import android.os.Looper
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.segmentation.subject.SubjectSegmentation
import com.google.mlkit.vision.segmentation.subject.SubjectSegmenterOptions
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import kotlin.math.max

// Cuts the school's building out of its hero still for the home screen
// widgets (lib/data/widget_sync.dart), with ML Kit on the phone. Null when
// it can't (its model still downloading, say); the app tries again later.
object Cutout {
    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "in.godview.app/cutout").setMethodCallHandler { call, result ->
            if (call.method != "cut") return@setMethodCallHandler result.notImplemented()
            val main = Handler(Looper.getMainLooper())
            cut(call.arguments as ByteArray) { png -> main.post { result.success(png) } }
        }
    }

    private fun cut(bytes: ByteArray, done: (ByteArray?) -> Unit) {
        val src = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: return done(null)
        val scale = 1024f / max(src.width, src.height)
        val image = if (scale < 1) Bitmap.createScaledBitmap(src, (src.width * scale).toInt(), (src.height * scale).toInt(), true) else src
        val segmenter = SubjectSegmentation.getClient(SubjectSegmenterOptions.Builder().enableForegroundBitmap().build())
        segmenter.process(InputImage.fromBitmap(image, 0))
            .addOnSuccessListener { r ->
                val fg = r.foregroundBitmap ?: return@addOnSuccessListener done(null)
                Thread { done(try { png(largest(fg)) } catch (e: Exception) { null }) }.start()
            }
            .addOnFailureListener { done(null) }
            .addOnCompleteListener { segmenter.close() }
    }

    // Only the biggest piece that holds together, cropped to it: the
    // building, without, say, a bus parked apart from it.
    private fun largest(b: Bitmap): Bitmap {
        val w = b.width
        val h = b.height
        val px = IntArray(w * h)
        b.getPixels(px, 0, w, 0, 0, w, h)
        val piece = IntArray(w * h) // 0: see-through or not yet seen
        val queue = IntArray(w * h)
        var best = 0; var bestSize = 0; var n = 0
        for (start in 0 until w * h) {
            if (piece[start] != 0 || (px[start] ushr 24) <= 24) continue
            n++
            var head = 0; var tail = 0
            queue[tail++] = start; piece[start] = n
            while (head < tail) {
                val p = queue[head++]
                val x = p % w
                for (q in intArrayOf(if (x > 0) p - 1 else -1, if (x < w - 1) p + 1 else -1, p - w, p + w)) {
                    if (q < 0 || q >= w * h || piece[q] != 0 || (px[q] ushr 24) <= 24) continue
                    piece[q] = n
                    queue[tail++] = q
                }
            }
            if (tail > bestSize) { bestSize = tail; best = n }
        }
        if (best == 0) return b
        var left = w; var top = h; var right = 0; var bottom = 0
        for (p in 0 until w * h) {
            if (piece[p] != best) {
                // Keep the soft edge around the building; drop the rest.
                if (!near(piece, p, w, h, best)) px[p] = 0
                continue
            }
            val x = p % w; val y = p / w
            if (x < left) left = x
            if (x > right) right = x
            if (y < top) top = y
            if (y > bottom) bottom = y
        }
        val out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        out.setPixels(px, 0, w, 0, 0, w, h)
        val l = maxOf(left - 2, 0); val t = maxOf(top - 2, 0)
        return Bitmap.createBitmap(out, l, t, minOf(right + 2, w - 1) - l + 1, minOf(bottom + 2, h - 1) - t + 1)
    }

    private fun near(piece: IntArray, p: Int, w: Int, h: Int, best: Int): Boolean {
        val x = p % w; val y = p / w
        for (dy in -2..2) for (dx in -2..2) {
            val xx = x + dx; val yy = y + dy
            if (xx in 0 until w && yy in 0 until h && piece[yy * w + xx] == best) return true
        }
        return false
    }

    private fun png(b: Bitmap): ByteArray {
        val out = ByteArrayOutputStream()
        b.compress(Bitmap.CompressFormat.PNG, 100, out)
        return out.toByteArray()
    }
}
