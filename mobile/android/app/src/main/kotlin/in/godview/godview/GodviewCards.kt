package `in`.godview.godview

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONObject

// The Fees, Attendance, Today's plan and Messages widgets: one look, filled
// in by the widget function for the person (saved as gv_card_<kind> by the
// app and by GodviewRefresh). Narrow: just the figure. A tap opens the page.
abstract class GodviewCardWidget(private val kind: String) : HomeWidgetProvider() {
    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        GodviewRefresh.schedule(context)
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        GodviewRefresh.cancelIfNone(context)
    }

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        GodviewRefresh.schedule(context)
        for (id in appWidgetIds) {
            val views = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                RemoteViews(mapOf(
                    SizeF(100f, 100f) to build(context, widgetData, true, false),
                    SizeF(230f, 100f) to build(context, widgetData, false, false),
                    SizeF(230f, 260f) to build(context, widgetData, false, true),
                ))
            } else {
                build(context, widgetData, false, false)
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }

    private fun build(context: Context, data: SharedPreferences, narrow: Boolean, tall: Boolean): RemoteViews {
        val v = RemoteViews(context.packageName, R.layout.godview_card)
        fun open(go: String) = HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("in.godview.app://widget?homeWidget&go=${go.ifEmpty { "home" }}"))
        val json = data.getString("gv_card_$kind", null) ?: ""
        val signedIn = (data.getString("gv_title", null) ?: "").isNotEmpty()
        val card = if (json.isEmpty() || !signedIn) null else try { JSONObject(json) } catch (e: Exception) { null }
        val color = try { Color.parseColor(data.getString("gv_color", null) ?: "") } catch (e: Exception) { context.getColor(R.color.godview_accent) }
        if (card == null) {
            v.setTextViewText(R.id.card_title, "Godview")
            v.setTextColor(R.id.card_title, Color.parseColor("#FF111111"))
            v.setViewVisibility(R.id.card_body, View.GONE)
            v.setViewVisibility(R.id.card_note, View.VISIBLE)
            v.setOnClickPendingIntent(R.id.card_root, open("home"))
            WidgetLook.apply(v, data, false, false, false, R.id.card_updated)
            return v
        }
        v.setTextViewText(R.id.card_title, card.optString("title"))
        v.setTextColor(R.id.card_title, color)
        v.setOnClickPendingIntent(R.id.card_root, open(card.optString("go")))
        v.setTextViewText(R.id.card_updated, if (narrow) "" else data.getString("gv_updated", null) ?: "")
        v.setViewVisibility(R.id.card_updated, View.VISIBLE)
        WidgetLook.apply(v, data, true, !narrow, tall, R.id.card_updated)
        val note = card.optString("note")
        val big = card.optString("big")
        if (big.isEmpty() && note.isNotEmpty()) {
            // Not part of their access, or nothing to show.
            v.setViewVisibility(R.id.card_body, View.GONE)
            v.setViewVisibility(R.id.card_note, View.VISIBLE)
            v.setTextViewText(R.id.card_note, note)
            return v
        }
        v.setViewVisibility(R.id.card_body, View.VISIBLE)
        v.setViewVisibility(R.id.card_note, View.GONE)
        v.setTextViewText(R.id.card_big, big)
        v.setTextViewText(R.id.card_big_label, card.optString("big_label"))
        v.setViewVisibility(R.id.card_rows, if (narrow) View.GONE else View.VISIBLE)
        val rows = card.optJSONArray("rows")
        val ids = arrayOf(
            Triple(R.id.r1, R.id.r1_label, R.id.r1_value), Triple(R.id.r2, R.id.r2_label, R.id.r2_value),
            Triple(R.id.r3, R.id.r3_label, R.id.r3_value), Triple(R.id.r4, R.id.r4_label, R.id.r4_value),
        )
        for ((i, id) in ids.withIndex()) {
            val r = rows?.optJSONObject(i)
            v.setViewVisibility(id.first, if (r == null) View.GONE else View.VISIBLE)
            if (r == null) continue
            v.setTextViewText(id.second, r.optString("label"))
            v.setTextViewText(id.third, r.optString("value"))
            v.setOnClickPendingIntent(id.first, open(r.optString("go").ifEmpty { card.optString("go") }))
        }
        return v
    }
}

class GodviewFeesWidget : GodviewCardWidget("fees")
class GodviewAttendanceWidget : GodviewCardWidget("attendance")
class GodviewPlanWidget : GodviewCardWidget("plan")
class GodviewMessagesWidget : GodviewCardWidget("messages")
