package `in`.godview.godview

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.SharedPreferences
import android.graphics.BitmapFactory
import android.os.Bundle
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import es.antonborri.home_widget.HomeWidgetPlugin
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

// What every Godview widget shares: refreshed every 15 minutes while there is
// one, and drawn again when it's resized.
abstract class GodviewDrawnWidget : HomeWidgetProvider() {
    abstract fun show(context: Context, manager: AppWidgetManager, id: Int, data: SharedPreferences)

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
        for (id in appWidgetIds) show(context, appWidgetManager, id, widgetData)
    }

    override fun onAppWidgetOptionsChanged(context: Context, appWidgetManager: AppWidgetManager, appWidgetId: Int, newOptions: Bundle) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        show(context, appWidgetManager, appWidgetId, HomeWidgetPlugin.getData(context))
    }
}

// The Godview widget: attendance and the figure that matters most, as on
// Home. The app saves them when Home loads (lib/data/widget_sync.dart);
// GodviewRefresh fetches them every 15 minutes with the app closed.
class GodviewWidget : GodviewDrawnWidget() {
    override fun show(context: Context, manager: AppWidgetManager, id: Int, data: SharedPreferences) {
        fun s(key: String) = data.getString(key, null) ?: ""
        val child = s("gv_ring_label") == "Present this month"
        val figure = if (s("gv_s1_label").isEmpty()) null else CardRow(s("gv_s1_label"), s("gv_s1_value"), s("gv_s1_go"))
        val day = if (s("gv_title").isEmpty()) null else Summary(
            s("gv_title"), s("gv_ring").toDoubleOrNull(), figure, s("gv_updated"),
            // A school wears its logo, a child their initials
            if (child || s("gv_logo").isEmpty()) null else BitmapFactory.decodeFile(s("gv_logo")),
        )
        val says = if (day == null) "Open Godview to see your day here." else
            "${day.title}. Attendance ${WidgetArt.percent(day.ring)}. ${figure?.label ?: ""} ${figure?.value ?: ""}"
        val art = WidgetArt.of(context)
        WidgetViews.show(
            context, manager, id, "home", says, large = false,
            halves = if (figure == null) emptyList() else listOf("attendance", figure.go), rows = emptyList(), draw = { w, h, d -> art.summary(day, w, h, d) },
        )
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
