package `in`.godview.godview

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import org.json.JSONObject

// The Fees, Attendance, Today's plan and Messages widgets: filled in by the
// widget function for the person (saved as gv_card_<kind> by the app and by
// GodviewRefresh) and drawn by WidgetArt.kt.
abstract class GodviewCardWidget(private val kind: String) : GodviewDrawnWidget() {
    override fun show(context: Context, manager: AppWidgetManager, id: Int, data: SharedPreferences) {
        val card = load(data)
        val art = WidgetArt.of(context)
        val says = if (card.quiet) "${card.title}. ${card.note}" else
            (listOf("${card.who.ifEmpty { card.title }}. ${card.big} ${card.unit}. ${card.tag}") + card.rows.map { "${it.label} ${it.value}" }).joinToString(". ")
        WidgetViews.show(
            context, manager, id, card.go, says, large = kind == "plan" || kind == "messages",
            halves = emptyList(), rows = card.rows.map { it.go }, draw = { w, h, d -> art.card(card, w, h, d) },
        )
    }

    private fun load(data: SharedPreferences): Card {
        val signedIn = !data.getString("gv_title", null).isNullOrEmpty()
        val j = if (!signedIn) null else try { JSONObject(data.getString("gv_card_$kind", null) ?: "") } catch (e: Exception) { null }
        if (j == null) return Card(kind, note = "Open Godview to see this here.", signedOut = true)
        val rows = j.optJSONArray("rows")
        return Card(
            kind, title = j.optString("title"), big = j.optString("big"), unit = j.optString("unit").ifEmpty { j.optString("big_label").replaceFirstChar { it.uppercase() } },
            tag = j.optString("tag"), top = j.optString("top"), more = j.optString("more"), who = j.optString("who"),
            ring = if (j.isNull("ring")) null else j.optDouble("ring"),
            rows = (0 until (rows?.length() ?: 0)).mapNotNull { rows?.optJSONObject(it) }.map { CardRow(it.optString("label"), it.optString("value"), it.optString("go")) },
            go = j.optString("go").ifEmpty { "home" }, note = j.optString("note"),
        )
    }
}

class GodviewFeesWidget : GodviewCardWidget("fees")
class GodviewAttendanceWidget : GodviewCardWidget("attendance")
class GodviewPlanWidget : GodviewCardWidget("plan")
class GodviewMessagesWidget : GodviewCardWidget("messages")
