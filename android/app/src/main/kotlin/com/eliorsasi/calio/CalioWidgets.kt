package com.eliorsasi.calio

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import android.icu.text.DateFormat
import android.icu.util.HebrewCalendar
import android.icu.util.ULocale
import android.provider.CalendarContract
import android.widget.RemoteViews
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import kotlin.math.acos
import kotlin.math.asin
import kotlin.math.cos
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.tan

/** ווידג׳טים לאנדרואיד (סעיף 9): תאריך עברי, זמני שבת, האירועים הבאים. */
object WidgetSupport {
    fun openApp(context: Context): PendingIntent {
        val i = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return PendingIntent.getActivity(context, 0, i, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    fun hebrewDate(d: Date): String {
        val loc = ULocale("he_IL@calendar=hebrew;numbers=hebr")
        val f = DateFormat.getDateInstance(HebrewCalendar(loc), DateFormat.LONG)
        return f.format(d)
    }

    fun gregorian(d: Date): String = SimpleDateFormat("EEEE, d בMMMM", Locale("he")).format(d)

    fun hhmm(d: Date, tz: TimeZone = TimeZone.getDefault()): String =
        SimpleDateFormat("HH:mm", Locale("he")).apply { timeZone = tz }.format(d)

    /** הגדרות Calio (מיקום, דקות הדלקה) מתוך המסד המקומי של האפליקציה. */
    fun settings(context: Context): JSONObject? = try {
        val f = File(context.filesDir, "calio.db")
        if (!f.exists()) null else SQLiteDatabase.openDatabase(f.path, null, SQLiteDatabase.OPEN_READONLY).use { db ->
            db.rawQuery("SELECT value FROM settings WHERE key='app'", null).use { c ->
                if (c.moveToFirst()) JSONObject(c.getString(0)) else null
            }
        }
    } catch (e: Exception) { null }

    private fun rad(d: Double) = d * Math.PI / 180
    private fun deg(r: Double) = r * 180 / Math.PI

    /** NOAA - כמו lib/domain/zmanim.dart. */
    fun sunBelow(year: Int, month: Int, day: Int, lat: Double, lon: Double, zenith: Double): Date? {
        val utc = Calendar.getInstance(TimeZone.getTimeZone("UTC")).apply { clear(); set(year, month - 1, day) }
        val midnight = utc.timeInMillis
        val jd = midnight / 86400000.0 + 2440587.5
        var est = 720 - 4 * lon
        repeat(3) {
            val t = (jd + est / 1440 - 2451545) / 36525
            val l0 = (280.46646 + t * (36000.76983 + t * 0.0003032)) % 360
            val m = 357.52911 + t * (35999.05029 - 0.0001537 * t)
            val e = 0.016708634 - t * (0.000042037 + 0.0000001267 * t)
            val c = sin(rad(m)) * (1.914602 - t * (0.004817 + 0.000014 * t)) + sin(rad(2 * m)) * (0.019993 - 0.000101 * t) + sin(rad(3 * m)) * 0.000289
            val omega = 125.04 - 1934.136 * t
            val app = l0 + c - 0.00569 - 0.00478 * sin(rad(omega))
            val eps0 = 23 + (26 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60) / 60
            val eps = eps0 + 0.00256 * cos(rad(omega))
            val decl = asin(sin(rad(eps)) * sin(rad(app)))
            val y = tan(rad(eps) / 2).pow(2)
            val eq = 4 * deg(y * sin(2 * rad(l0)) - 2 * e * sin(rad(m)) + 4 * e * y * sin(rad(m)) * cos(2 * rad(l0)) - 0.5 * y * y * sin(4 * rad(l0)) - 1.25 * e * e * sin(2 * rad(m)))
            val cosH = cos(rad(zenith)) / (cos(rad(lat)) * cos(decl)) - tan(rad(lat)) * tan(decl)
            if (cosH < -1 || cosH > 1) return null
            est = 720 - 4 * (lon - deg(acos(cosH))) - eq
        }
        return Date(midnight + (est * 60000).toLong())
    }

    fun updateAll(context: Context) {
        val m = AppWidgetManager.getInstance(context)
        for (cls in listOf(HebrewDateWidget::class.java, ShabbatWidget::class.java, NextEventsWidget::class.java)) {
            val ids = m.getAppWidgetIds(ComponentName(context, cls))
            if (ids.isNotEmpty()) {
                context.sendBroadcast(Intent(context, cls).setAction(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
                    .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids))
            }
        }
    }
}

class HebrewDateWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val now = Date()
        for (id in ids) {
            val v = RemoteViews(context.packageName, R.layout.widget_date)
            v.setTextViewText(R.id.w_hebrew, WidgetSupport.hebrewDate(now))
            v.setTextViewText(R.id.w_gregorian, WidgetSupport.gregorian(now))
            v.setOnClickPendingIntent(R.id.w_root, WidgetSupport.openApp(context))
            manager.updateAppWidget(id, v)
        }
    }
}

class ShabbatWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val s = WidgetSupport.settings(context)
        val loc = s?.optJSONObject("location")
        val name = loc?.optString("name") ?: "ירושלים"
        val lat = loc?.optDouble("lat") ?: 31.7683
        val lng = loc?.optDouble("lng") ?: 35.2137
        val tzId = loc?.optString("tz") ?: "Asia/Jerusalem"
        val minutes = s?.optInt("candleMinutes", 30) ?: 30
        val tz = TimeZone.getTimeZone(tzId)
        val cal = Calendar.getInstance(tz)
        val dow = cal.get(Calendar.DAY_OF_WEEK) // 1=ראשון ... 7=שבת
        cal.add(Calendar.DAY_OF_MONTH, if (dow == Calendar.SATURDAY) -1 else Calendar.FRIDAY - dow)
        val fri = Triple(cal.get(Calendar.YEAR), cal.get(Calendar.MONTH) + 1, cal.get(Calendar.DAY_OF_MONTH))
        cal.add(Calendar.DAY_OF_MONTH, 1)
        val sat = Triple(cal.get(Calendar.YEAR), cal.get(Calendar.MONTH) + 1, cal.get(Calendar.DAY_OF_MONTH))
        val sunset = WidgetSupport.sunBelow(fri.first, fri.second, fri.third, lat, lng, 90.833)
        val tzeit = WidgetSupport.sunBelow(sat.first, sat.second, sat.third, lat, lng, 98.5)
        val candle = sunset?.let { WidgetSupport.hhmm(Date(it.time - minutes * 60000L), tz) } ?: "-"
        val hav = tzeit?.let { WidgetSupport.hhmm(Date(((it.time + 59999) / 60000) * 60000), tz) } ?: "-"
        for (id in ids) {
            val v = RemoteViews(context.packageName, R.layout.widget_shabbat)
            v.setTextViewText(R.id.w_city, "שבת · $name")
            v.setTextViewText(R.id.w_candle, "הדלקת נרות  $candle")
            v.setTextViewText(R.id.w_havdalah, "הבדלה  $hav")
            v.setOnClickPendingIntent(R.id.w_root, WidgetSupport.openApp(context))
            manager.updateAppWidget(id, v)
        }
    }
}

class NextEventsWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val lines = StringBuilder()
        val allowed = context.checkSelfPermission(android.Manifest.permission.READ_CALENDAR) ==
            android.content.pm.PackageManager.PERMISSION_GRANTED
        if (!allowed) {
            lines.append("פתח את Calio וחבר את יומני המכשיר")
        } else {
            val now = System.currentTimeMillis()
            val uri = CalendarContract.Instances.CONTENT_URI.buildUpon().also {
                ContentUris.appendId(it, now); ContentUris.appendId(it, now + 2 * 86400000L)
            }.build()
            context.contentResolver.query(uri,
                arrayOf(CalendarContract.Instances.TITLE, CalendarContract.Instances.BEGIN, CalendarContract.Instances.ALL_DAY),
                null, null, CalendarContract.Instances.BEGIN + " ASC")?.use { c ->
                var n = 0
                while (c.moveToNext() && n < 4) {
                    val allDay = c.getInt(2) == 1
                    val time = if (allDay) "כל היום" else WidgetSupport.hhmm(Date(c.getLong(1)))
                    lines.append(time).append("  ").append(c.getString(0) ?: "").append('\n')
                    n++
                }
            }
            if (lines.isEmpty()) lines.append("אין אירועים קרובים")
        }
        for (id in ids) {
            val v = RemoteViews(context.packageName, R.layout.widget_events)
            v.setTextViewText(R.id.w_events, lines.toString().trimEnd())
            v.setOnClickPendingIntent(R.id.w_root, WidgetSupport.openApp(context))
            manager.updateAppWidget(id, v)
        }
    }
}
