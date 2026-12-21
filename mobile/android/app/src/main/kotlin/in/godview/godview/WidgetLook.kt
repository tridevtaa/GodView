package `in`.godview.godview

import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Build
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews

// The school's logo and building on the widgets, from the files the app
// saves (lib/data/widget_sync.dart: gv_logo, gv_building). Every widget
// shows the logo before its title; a wide one also the building, small, at
// the top right, with when it was updated under the title.
object WidgetLook {
    private fun image(data: SharedPreferences, key: String): Bitmap? {
        val path = data.getString(key, null) ?: return null
        if (path.isEmpty()) return null
        return try { BitmapFactory.decodeFile(path) } catch (e: Exception) { null }
    }

    // [wide]: room for the building; [tall]: a large widget, a bigger one.
    // [updated]: the layout's own "Updated" line, moved up under the title.
    fun apply(v: RemoteViews, data: SharedPreferences, signedIn: Boolean, wide: Boolean, tall: Boolean, updated: Int) {
        val logo = if (signedIn) image(data, "gv_logo") else null
        if (logo != null) v.setImageViewBitmap(R.id.head_logo, logo)
        v.setViewVisibility(R.id.head_logo, if (logo != null) View.VISIBLE else View.GONE)
        val building = if (signedIn && wide) image(data, "gv_building") else null
        if (building != null) {
            v.setImageViewBitmap(R.id.head_building, building)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                v.setViewLayoutHeight(R.id.head_building, if (tall) 64f else 40f, TypedValue.COMPLEX_UNIT_DIP)
            }
            v.setTextViewText(R.id.head_updated, data.getString("gv_updated", null) ?: "")
            v.setViewVisibility(R.id.head_updated, View.VISIBLE)
            v.setViewVisibility(updated, View.GONE)
        } else {
            v.setViewVisibility(R.id.head_updated, View.GONE)
        }
        v.setViewVisibility(R.id.head_building, if (building != null) View.VISIBLE else View.GONE)
    }
}
