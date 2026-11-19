package app.sakina.sakina

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/** Data is written by lib/services/widgets_sync.dart. */
private fun SharedPreferences.str(key: String, fallback: String = "") = getString(key, null) ?: fallback

private fun SharedPreferences.num(key: String): Long =
    try { getLong(key, 0L) } catch (_: ClassCastException) { try { getInt(key, 0).toLong() } catch (_: ClassCastException) { 0L } }

private val digits = "٠١٢٣٤٥٦٧٨٩"
private fun ar(n: Long): String = n.toString().map { if (it.isDigit()) digits[it - '0'] else it }.joinToString("")

/** «بعد ١:٢٤» from the stored epoch of the next prayer. */
private fun countdown(epoch: Long): String {
    val mins = ((epoch - System.currentTimeMillis()) / 60000).coerceAtLeast(0)
    val h = mins / 60
    val m = mins % 60
    return if (h > 0) "بعد ${ar(h)}:${ar(m).padStart(2, '٠')}" else "بعد ${ar(m)} د"
}

private fun launch(context: Context, views: RemoteViews) {
    views.setOnClickPendingIntent(R.id.widget_root, HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java))
}

class NextPrayerWidget : HomeWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        for (id in appWidgetIds) {
            val v = RemoteViews(context.packageName, R.layout.widget_next_prayer)
            v.setTextViewText(R.id.prayer_name, widgetData.str("next_name", "—"))
            v.setTextViewText(R.id.prayer_time, widgetData.str("next_time"))
            v.setTextViewText(R.id.prayer_left, countdown(widgetData.num("next_epoch")))
            launch(context, v)
            appWidgetManager.updateAppWidget(id, v)
        }
    }
}

class WirdWidget : HomeWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        for (id in appWidgetIds) {
            val v = RemoteViews(context.packageName, R.layout.widget_wird)
            val pct = widgetData.num("wird_pct").toInt().coerceIn(0, 100)
            v.setProgressBar(R.id.wird_progress, 100, pct, false)
            v.setTextViewText(R.id.wird_pct, "${ar(pct.toLong())}٪")
            v.setTextViewText(R.id.wird_label, widgetData.str("wird_label", "ورد اليوم"))
            launch(context, v)
            appWidgetManager.updateAppWidget(id, v)
        }
    }
}

class AyahWidget : HomeWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        for (id in appWidgetIds) {
            val v = RemoteViews(context.packageName, R.layout.widget_ayah)
            v.setTextViewText(R.id.ayah_text, widgetData.str("ayah_text", "أَلَا بِذِكۡرِ ٱللَّهِ تَطۡمَئِنُّ ٱلۡقُلُوبُ"))
            v.setTextViewText(R.id.ayah_ref, widgetData.str("ayah_ref", "الرعد · ٢٨"))
            launch(context, v)
            appWidgetManager.updateAppWidget(id, v)
        }
    }
}

class PrayerDayWidget : HomeWidgetProvider() {
    private val rows = listOf(
        Triple(R.id.row1, R.id.name1, R.id.time1), Triple(R.id.row2, R.id.name2, R.id.time2), Triple(R.id.row3, R.id.name3, R.id.time3),
        Triple(R.id.row4, R.id.name4, R.id.time4), Triple(R.id.row5, R.id.name5, R.id.time5),
    )

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        val prayers = widgetData.str("prayers").split(";").filter { it.isNotBlank() }.map { it.split("|") }
        for (id in appWidgetIds) {
            val v = RemoteViews(context.packageName, R.layout.widget_prayer_day)
            v.setTextViewText(R.id.city, widgetData.str("city"))
            rows.forEachIndexed { i, (row, name, time) ->
                val p = prayers.getOrNull(i)
                if (p == null || p.size < 3) {
                    v.setViewVisibility(row, View.GONE)
                } else {
                    v.setViewVisibility(row, View.VISIBLE)
                    v.setTextViewText(name, p[0])
                    v.setTextViewText(time, p[1])
                    val next = p[2] == "1"
                    v.setInt(row, "setBackgroundResource", if (next) R.drawable.widget_row_next else android.R.color.transparent)
                    val color = if (next) 0xFFF6F2EA.toInt() else 0xFF4A4E48.toInt()
                    v.setTextColor(name, color)
                    v.setTextColor(time, color)
                }
            }
            v.setTextViewText(R.id.continue_label, widgetData.str("continue_label"))
            v.setProgressBar(R.id.continue_progress, 100, widgetData.num("wird_pct").toInt().coerceIn(0, 100), false)
            launch(context, v)
            appWidgetManager.updateAppWidget(id, v)
        }
    }
}
