package `in`.godview.godview

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.SharedPreferences
import android.content.res.ColorStateList
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.TimeUnit

// The home screen widget: a ring for attendance and up to three figures, as
// on Home. The app saves them when Home loads (lib/data/widget_sync.dart);
// GodviewRefresh fetches them every 15 minutes with the app closed. A tap
// opens the app.
class GodviewWidget : HomeWidgetProvider() {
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
            // Wide: the school's building too, at the top right (WidgetLook).
            val views = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                RemoteViews(mapOf(SizeF(110f, 100f) to build(context, widgetData, false), SizeF(230f, 100f) to build(context, widgetData, true)))
            } else {
                build(context, widgetData, true)
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }

    private fun build(context: Context, widgetData: SharedPreferences, wide: Boolean): RemoteViews {
        run {
            val v = RemoteViews(context.packageName, R.layout.godview_widget)
            fun s(key: String) = widgetData.getString(key, null) ?: ""
            val title = s("gv_title")
            // A tap opens the page it's about (the app routes ?go= as a notification's).
            fun open(go: String) = HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("in.godview.app://widget?homeWidget&go=$go"))
            v.setOnClickPendingIntent(R.id.widget_root, open("home"))
            if (title.isEmpty()) {
                v.setTextViewText(R.id.title, "Godview")
                v.setViewVisibility(R.id.body, View.GONE)
                v.setViewVisibility(R.id.signed_out, View.VISIBLE)
                WidgetLook.apply(v, widgetData, false, false, false, R.id.updated)
                return v
            }
            v.setViewVisibility(R.id.body, View.VISIBLE)
            v.setViewVisibility(R.id.signed_out, View.GONE)
            v.setTextViewText(R.id.title, title)
            v.setTextViewText(R.id.ring_text, s("gv_ring_text"))
            v.setTextViewText(R.id.ring_label, s("gv_ring_label"))
            v.setTextViewText(R.id.updated, s("gv_updated"))
            v.setViewVisibility(R.id.updated, View.VISIBLE)
            WidgetLook.apply(v, widgetData, true, wide, false, R.id.updated)
            val share = s("gv_ring").toDoubleOrNull() ?: 0.0
            v.setOnClickPendingIntent(R.id.ring_box, open("attendance"))
            v.setProgressBar(R.id.ring, 100, Math.round(share * 100).toInt(), false)
            val color = try { Color.parseColor(s("gv_color")) } catch (e: Exception) { context.getColor(R.color.godview_accent) }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                v.setColorStateList(R.id.ring, "setProgressTintList", ColorStateList.valueOf(color))
            }
            val labels = intArrayOf(R.id.s1_label, R.id.s2_label, R.id.s3_label)
            val values = intArrayOf(R.id.s1_value, R.id.s2_value, R.id.s3_value)
            val rows = intArrayOf(R.id.s1, R.id.s2, R.id.s3)
            for (i in 0..2) {
                val label = s("gv_s${i + 1}_label")
                v.setViewVisibility(rows[i], if (label.isEmpty()) View.GONE else View.VISIBLE)
                v.setTextViewText(labels[i], label)
                v.setTextViewText(values[i], s("gv_s${i + 1}_value"))
                v.setOnClickPendingIntent(rows[i], open(s("gv_s${i + 1}_go").ifEmpty { "home" }))
            }
            return v
        }
    }
}

// Every 15 minutes (Android's shortest), while online: asks the widget
// function for this person's figures and redraws the widget.
class GodviewRefresh(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    companion object {
        const val NAME = "godview-widget"

        fun schedule(context: Context) {
            val work = PeriodicWorkRequestBuilder<GodviewRefresh>(15, TimeUnit.MINUTES)
                .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
                .build()
            WorkManager.getInstance(context).enqueueUniquePeriodicWork(NAME, ExistingPeriodicWorkPolicy.KEEP, work)
        }

        // Every Godview widget kind, for redrawing them all after a fetch.
        val kinds = listOf(GodviewWidget::class.java, GodviewFeesWidget::class.java, GodviewAttendanceWidget::class.java, GodviewPlanWidget::class.java, GodviewMessagesWidget::class.java)

        // The last Godview widget removed: no more refreshing.
        fun cancelIfNone(context: Context) {
            val m = AppWidgetManager.getInstance(context)
            if (kinds.all { m.getAppWidgetIds(ComponentName(context, it)).isEmpty() }) WorkManager.getInstance(context).cancelUniqueWork(NAME)
        }
    }

    override suspend fun doWork(): Result = withContext(Dispatchers.IO) {
        val prefs = applicationContext.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)
        val key = prefs.getString("gv_key", null) ?: ""
        val api = prefs.getString("gv_api", null) ?: ""
        if (key.isEmpty() || api.isEmpty()) return@withContext Result.success()
        try {
            val c = URL(api).openConnection() as HttpURLConnection
            c.requestMethod = "POST"
            c.connectTimeout = 15000
            c.readTimeout = 20000
            c.doOutput = true
            c.setRequestProperty("Content-Type", "application/json")
            c.setRequestProperty("apikey", prefs.getString("gv_apikey", null) ?: "")
            c.outputStream.use { it.write(JSONObject().put("key", key).toString().toByteArray()) }
            val code = c.responseCode
            if (code == 401) {
                // Signed out elsewhere, or the key was forgotten.
                prefs.edit().putString("gv_title", "").putString("gv_key", "").apply()
            } else if (code == 200) {
                val j = JSONObject(c.inputStream.bufferedReader().use { it.readText() })
                val e = prefs.edit()
                e.putString("gv_title", j.optString("title"))
                e.putString("gv_ring_label", j.optString("ring_label"))
                if (j.isNull("ring")) {
                    e.putString("gv_ring", "").putString("gv_ring_text", "–")
                } else {
                    val r = j.getDouble("ring").coerceIn(0.0, 1.0)
                    e.putString("gv_ring", String.format(Locale.US, "%.3f", r)).putString("gv_ring_text", j.optString("ring_text", "–"))
                }
                val stats = j.optJSONArray("stats")
                for (i in 0..2) {
                    val s = stats?.optJSONObject(i)
                    e.putString("gv_s${i + 1}_label", s?.optString("label") ?: "")
                    e.putString("gv_s${i + 1}_value", s?.optString("value") ?: "")
                    e.putString("gv_s${i + 1}_go", s?.optString("go") ?: "")
                }
                e.putString("gv_updated", "Updated " + SimpleDateFormat("h:mm a", Locale.ENGLISH).format(Date()).lowercase())
                val cards = j.optJSONObject("cards")
                for (k in listOf("fees", "attendance", "plan", "messages")) {
                    cards?.optJSONObject(k)?.let { e.putString("gv_card_$k", it.toString()) }
                }
                e.putString("gv_fetched", System.currentTimeMillis().toString())
                e.apply()
            } else {
                return@withContext Result.retry()
            }
            c.disconnect()
        } catch (e: Exception) {
            return@withContext Result.retry()
        }
        val manager = AppWidgetManager.getInstance(applicationContext)
        for (kind in kinds) {
            val ids = manager.getAppWidgetIds(ComponentName(applicationContext, kind))
            if (ids.isEmpty()) continue
            applicationContext.sendBroadcast(
                android.content.Intent(applicationContext, kind)
                    .setAction(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
                    .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
            )
        }
        Result.success()
    }
}
