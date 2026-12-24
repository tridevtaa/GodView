package `in`.godview.godview

import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import java.io.File

// Draws the widgets with sample figures to look at, and the pictures the
// widget picker shows (res/drawable-nodpi/widget_preview_*). Debug builds only:
//   adb shell am broadcast -n in.godview.app.dev/in.godview.godview.WidgetPreview
//   adb exec-out run-as in.godview.app.dev cat cache/widget_preview_fees.png
class WidgetPreview : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // --es pin GodviewFeesWidget: offers it to the home screen (with the app open)
        intent.getStringExtra("pin")?.let {
            AppWidgetManager.getInstance(context).requestPinAppWidget(ComponentName(context, "in.godview.godview.$it"), null, null)
            return
        }
        val dir = context.cacheDir.path
        val art = WidgetArt.of(context)
        fun save(b: Bitmap, name: String) = File("$dir/$name.png").outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 100, it) }
        fun rows(vararg r: Pair<String, String>) = r.map { CardRow(it.first, it.second) }

        val child = Summary("Aarav Shah", 0.944, CardRow("Fees due", "₹11,860"), "Updated 10:01 am")
        val school = Summary("Mavericks International School", 0.71, CardRow("Collected today", "₹1,24,500"), "Updated 12:41 pm")
        val fees = Card("fees", "Fees", "₹11,860", "Due now", "Due 10 Sep", rows = rows("Tuition" to "₹9,000", "Transport" to "₹2,000", "Other" to "₹860"))
        val days = Card("attendance", "Attendance", "17/18", "days", who = "Aarav Shah", ring = 0.944, rows = rows("Absent" to "1", "Late" to "0", "On leave" to "0"))
        val news = Card("messages", "What’s new", "3", "updates", top = "PTM tomorrow", more = "+ 2 more", rows = rows("Notices" to "1 new", "Homework" to "1 new", "Results" to "1 new"))
        val plan = Card("plan", "Today’s periods", "6", "periods", top = "Maths", more = "+ 5 more", rows = rows("Period 1" to "Maths", "Period 2" to "English", "Period 3" to "Science", "Period 4" to "Hindi", "Period 5" to "Art", "Period 6" to "Games"))
        val classes = Card("attendance", "Attendance", "1212/1530", "present", ring = 0.71, rows = rows("Still to mark" to "2 classes", "Grade 5 · Mercury" to "Not marked", "KG 2 · Venus" to "Not marked"))
        val soon = Card("plan", "Coming up", "2", "this week", top = "Annual Day rehearsal", more = "+ 4 more", rows = rows("Today" to "Christmas celebration", "28 Dec" to "Winter break", "12 Jan" to "Unit test"))
        val done = Card("messages", "What’s new", "0", note = "All caught up.")
        val out = Card("fees", note = "Open Godview to see this here.", signedOut = true)

        save(art.summary(child, 338f, 158f, 2f), "widget_preview_day")
        save(art.card(fees, 338f, 158f, 2f), "widget_preview_fees")
        save(art.card(days, 164f, 164f, 2f), "widget_preview_attendance")
        save(art.card(news, 164f, 164f, 2f), "widget_preview_messages")
        save(art.card(plan, 338f, 158f, 2f), "widget_preview_plan")

        // Every widget at the sizes phones give them: wide, square, squat and tall.
        for ((name, wide, high, side) in listOf(listOf("pixel", 364, 202, 176), listOf("old", 300, 118, 130), listOf("fold", 420, 170, 190))) {
            val (w, h, s) = listOf(wide, high, side).map { (it as Int).toFloat() }
            val sheet = Bitmap.createBitmap(((w * 3 + 80) * 2).toInt(), ((h * 5 + 120 + h * 2) * 2).toInt(), Bitmap.Config.ARGB_8888)
            val c = Canvas(sheet)
            c.drawColor(0xFFBFA392.toInt())
            fun put(b: Bitmap, x: Float, y: Float) = c.drawBitmap(b, x * 2, y * 2, null)
            val smalls = listOf(art.card(news, s, h, 2f), art.card(days, s, h, 2f), art.card(fees, s, h, 2f), art.summary(child, s, h, 2f), art.card(plan, s, h, 2f), art.card(classes, s, h, 2f))
            smalls.forEachIndexed { i, b -> put(b, 20 + (i / 2) * (w + 20) + (i % 2) * (w - s), 20f) }
            val wides = listOf(art.card(fees, w, h, 2f), art.summary(child, w, h, 2f), art.card(days, w, h, 2f), art.card(news, w, h, 2f), art.card(plan, w, h, 2f), art.summary(school, w, h, 2f), art.card(classes, w, h, 2f), art.card(soon, w, h, 2f), art.card(done, w, h, 2f), art.card(out, w, h, 2f), art.summary(null, w, h, 2f))
            wides.forEachIndexed { i, b -> put(b, 20 + (i % 3) * (w + 20), 20 + (h + 20) * (1 + i / 3)) }
            put(art.card(plan, w, h * 2.1f, 2f), 60 + w * 2, 20 + (h + 20) * 4)
            save(sheet, "sheet-$name")
        }
    }
}
