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

// ------------------------------------------------------------------ timeline

/** One prayer slot from the `tl_n` blocks written by widgets_sync.dart. */
private data class Slot(val key: String, val name: String, val time: String, val epoch: Long)
private data class Day(val date: String, val hijriDay: String, val hijriMonth: String, val label: String, val slots: List<Slot>)

private fun SharedPreferences.days(): List<Day> = (0..2).mapNotNull { i ->
    val lines = str("tl_$i").split("\n").filter { it.isNotBlank() }
    val head = lines.firstOrNull()?.split("|") ?: return@mapNotNull null
    if (head.size < 4) return@mapNotNull null
    val slots = lines.drop(1).mapNotNull { l ->
        val p = l.split("|")
        if (p.size == 4) Slot(p[0], p[1], p[2], p[3].toLongOrNull() ?: 0L) else null
    }
    Day(head[0], head[1], head[2], head[3], slots)
}

private fun today(): String = java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.US).format(java.util.Date())

class PrayerTimelineWidget : HomeWidgetProvider() {
    private val cells = listOf(
        Triple(R.id.cell1, R.id.cname1, R.id.ctime1), Triple(R.id.cell2, R.id.cname2, R.id.ctime2),
        Triple(R.id.cell3, R.id.cname3, R.id.ctime3), Triple(R.id.cell4, R.id.cname4, R.id.ctime4),
        Triple(R.id.cell5, R.id.cname5, R.id.ctime5), Triple(R.id.cell6, R.id.cname6, R.id.ctime6),
    )

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        val days = widgetData.days()
        val now = System.currentTimeMillis()
        val idx = days.indexOfFirst { it.date == today() }.let { if (it < 0) 0 else it }
        val day = days.getOrNull(idx)
        val all = days.drop(idx).flatMap { it.slots }
        val next = all.firstOrNull { it.epoch > now }
        val current = day?.slots?.lastOrNull { it.epoch <= now }
        val gold = context.getColor(R.color.wt_gold)
        val ink = context.getColor(R.color.wt_ink)

        for (id in appWidgetIds) {
            val v = RemoteViews(context.packageName, R.layout.widget_prayer_timeline)
            v.setTextViewText(R.id.next_name, next?.name ?: "—")
            v.setTextViewText(R.id.next_time, next?.time ?: "")
            v.setTextViewText(R.id.hijri_day, day?.hijriDay ?: "")
            v.setTextViewText(R.id.hijri_month, day?.hijriMonth ?: "")
            v.setTextViewText(R.id.footer, listOfNotNull(day?.label, widgetData.str("city").ifBlank { null }).joinToString(" · "))
            if (next != null && android.os.Build.VERSION.SDK_INT >= 24) {
                v.setChronometer(R.id.countdown, android.os.SystemClock.elapsedRealtime() + (next.epoch - now), null, true)
                v.setChronometerCountDown(R.id.countdown, true)
                v.setViewVisibility(R.id.countdown, View.VISIBLE)
                v.setViewVisibility(R.id.countdown_text, View.GONE)
            } else {
                v.setViewVisibility(R.id.countdown, View.GONE)
                v.setViewVisibility(R.id.countdown_text, View.VISIBLE)
                v.setTextViewText(R.id.countdown_text, if (next != null) countdown(next.epoch).removePrefix("بعد ") else "")
            }
            cells.forEachIndexed { i, (cell, name, time) ->
                val s = day?.slots?.getOrNull(i)
                if (s == null) {
                    v.setViewVisibility(cell, View.INVISIBLE)
                    return@forEachIndexed
                }
                v.setViewVisibility(cell, View.VISIBLE)
                v.setTextViewText(name, s.name)
                v.setTextViewText(time, s.time)
                val isNext = next != null && s.epoch == next.epoch
                val isCurrent = current != null && s.epoch == current.epoch
                v.setInt(cell, "setBackgroundResource", when {
                    isNext -> R.drawable.wt_next
                    isCurrent -> R.drawable.wt_cell
                    else -> android.R.color.transparent
                })
                v.setTextColor(name, if (isNext) gold else ink)
                v.setTextColor(time, if (isNext) gold else ink)
            }
            launch(context, v)
            appWidgetManager.updateAppWidget(id, v)
        }
        // Redraw right after the next prayer starts so the highlight moves on without opening the app.
        if (next != null) scheduleRefresh(context, appWidgetIds, next.epoch + 1000)
    }

    private fun scheduleRefresh(context: Context, ids: IntArray, at: Long) {
        val intent = android.content.Intent(context, PrayerTimelineWidget::class.java)
            .setAction(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
        val pi = android.app.PendingIntent.getBroadcast(
            context, 7101, intent,
            android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE,
        )
        val am = context.getSystemService(Context.ALARM_SERVICE) as android.app.AlarmManager
        am.setAndAllowWhileIdle(android.app.AlarmManager.RTC, at, pi)
    }
}

class ContinueWidget : HomeWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        for (id in appWidgetIds) {
            val v = RemoteViews(context.packageName, R.layout.widget_continue)
            v.setTextViewText(R.id.surah, widgetData.str("continue_surah", "سورة الفاتحة"))
            v.setTextViewText(R.id.sub, widgetData.str("continue_sub"))
            v.setProgressBar(R.id.progress, 100, widgetData.num("wird_pct").toInt().coerceIn(0, 100), false)
            v.setTextViewText(R.id.wird, widgetData.str("wird_label", "ورد اليوم"))
            launch(context, v)
            appWidgetManager.updateAppWidget(id, v)
        }
    }
}
