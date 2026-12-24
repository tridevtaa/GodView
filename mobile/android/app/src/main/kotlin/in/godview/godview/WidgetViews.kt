package `in`.godview.godview

import android.appwidget.AppWidgetManager
import android.content.Context
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent

// Puts a drawn widget (WidgetArt.kt) on the home screen, once for each size
// it's shown at, with the places on it that open their own page.
object WidgetViews {
    // A tap opens the page it's about (the app routes ?go= as a notification's).
    private fun open(context: Context, go: String) =
        HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("in.godview.app://widget?homeWidget&go=${go.ifEmpty { "home" }}"))

    // [says]: read aloud in place of the picture. [spots]: the pages under
    // the two halves (the Godview widget) or the rows, for this size.
    fun show(
        context: Context, manager: AppWidgetManager, id: Int, go: String, says: String,
        large: Boolean, halves: List<String>, rows: List<String>, draw: (Float, Float, Float) -> Bitmap,
    ) {
        val density = context.resources.displayMetrics.density
        fun build(size: SizeF): RemoteViews {
            val v = RemoteViews(context.packageName, R.layout.godview_art)
            v.setImageViewBitmap(R.id.art, draw(size.width, size.height, density))
            v.setContentDescription(R.id.art, says)
            v.setOnClickPendingIntent(R.id.art_root, open(context, go))
            val shape = WidgetArt.sizeOf(size.width, size.height, large)
            fun spots(group: Int, on: Boolean, ids: IntArray, pages: List<String>) {
                v.setViewVisibility(group, if (on && pages.isNotEmpty()) View.VISIBLE else View.GONE)
                if (on) ids.zip(pages).forEach { (spot, page) -> v.setOnClickPendingIntent(spot, open(context, page.ifEmpty { go })) }
            }
            spots(R.id.halves, shape == Size.MEDIUM, intArrayOf(R.id.half1, R.id.half2), halves)
            spots(R.id.rows, shape == Size.MEDIUM, intArrayOf(R.id.row1, R.id.row2, R.id.row3), rows)
            spots(R.id.tall_rows, shape == Size.LARGE, intArrayOf(R.id.tall1, R.id.tall2, R.id.tall3, R.id.tall4, R.id.tall5, R.id.tall6), rows)
            return v
        }
        val options = manager.getAppWidgetOptions(id)
        fun dp(key: String, other: Int) = options.getInt(key).let { if (it > 0) it else other }.toFloat()
        val upright = SizeF(dp(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 320), dp(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 150))
        val views = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            @Suppress("DEPRECATION")
            val sizes = options.getParcelableArrayList<SizeF>(AppWidgetManager.OPTION_APPWIDGET_SIZES).orEmpty().filter { it.width > 0 && it.height > 0 }.distinct().take(4)
            RemoteViews(sizes.ifEmpty { listOf(upright) }.associateWith { build(it) })
        } else {
            build(upright)
        }
        manager.updateAppWidget(id, views)
    }
}
