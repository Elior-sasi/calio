package com.eliorsasi.calio

import android.Manifest
import android.content.ContentUris
import android.content.ContentValues
import android.content.pm.PackageManager
import android.database.ContentObserver
import android.os.Handler
import android.os.Looper
import android.provider.CalendarContract
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.TimeZone

/** גישה ליומני המכשיר דרך Calendar Provider (Google ושאר החשבונות במכשיר). ערוץ: calio/device_calendar */
class MainActivity : FlutterFragmentActivity() {
    private lateinit var channel: MethodChannel
    private var pendingPermission: MethodChannel.Result? = null
    private val permCode = 4711
    private val contactsCode = 4712
    private val pickCode = 4713
    private val locCode = 4714
    private var pendingLoc: MethodChannel.Result? = null
    private var pendingRegions: List<Map<String, Any?>>? = null
    private var pendingPick: MethodChannel.Result? = null

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: android.content.Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != pickCode) return
        val r = pendingPick ?: return
        pendingPick = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) { r.success(null); return }
        try {
            contentResolver.query(uri, arrayOf(
                android.provider.ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                android.provider.ContactsContract.CommonDataKinds.Phone.NUMBER), null, null, null)?.use { c ->
                if (c.moveToFirst()) {
                    r.success(mapOf("name" to (c.getString(0) ?: ""), "phone" to c.getString(1)))
                    return
                }
            }
        } catch (_: Exception) {}
        r.success(null)
    }
    private var pendingContacts: MethodChannel.Result? = null

    private fun readBirthdays(): List<Map<String, Any?>> {
        val out = ArrayList<Map<String, Any?>>()
        val projection = arrayOf(
            android.provider.ContactsContract.Data.CONTACT_ID,
            android.provider.ContactsContract.Data.DISPLAY_NAME,
            android.provider.ContactsContract.CommonDataKinds.Event.START_DATE,
        )
        val sel = "${android.provider.ContactsContract.Data.MIMETYPE}=? AND ${android.provider.ContactsContract.CommonDataKinds.Event.TYPE}=?"
        val args = arrayOf(
            android.provider.ContactsContract.CommonDataKinds.Event.CONTENT_ITEM_TYPE,
            android.provider.ContactsContract.CommonDataKinds.Event.TYPE_BIRTHDAY.toString(),
        )
        try {
            contentResolver.query(android.provider.ContactsContract.Data.CONTENT_URI, projection, sel, args, null)?.use { c ->
                while (c.moveToNext()) {
                    val date = c.getString(2) ?: continue
                    // 1990-05-12 / --05-12 / 19900512
                    val m = Regex("^(\\d{4}|--)-?(\\d{2})-?(\\d{2})").find(date) ?: continue
                    val y = m.groupValues[1].toIntOrNull()
                    out.add(mapOf(
                        "id" to c.getLong(0).toString(),
                        "name" to (c.getString(1) ?: ""),
                        "year" to y,
                        "month" to m.groupValues[2].toInt(),
                        "day" to m.groupValues[3].toInt(),
                    ))
                }
            }
        } catch (_: Exception) {}
        return out
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        openChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "calio/open_file").also { ch ->
            ch.setMethodCallHandler { call, result ->
                if (call.method == "pending") { result.success(pendingIcs); pendingIcs = null }
                else if (call.method == "pendingShare") { result.success(pendingShare); pendingShare = null }
                else result.notImplemented()
            }
        }
        readIcs(intent)
        // מיקום נוכחי ותזכורות לפי מקום
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "calio/location").setMethodCallHandler { call, result ->
            val fine = Manifest.permission.ACCESS_FINE_LOCATION
            when (call.method) {
                "current" -> {
                    if (checkSelfPermission(fine) != PackageManager.PERMISSION_GRANTED) {
                        pendingLoc = result
                        requestPermissions(arrayOf(fine, Manifest.permission.ACCESS_COARSE_LOCATION), locCode)
                    } else {
                        val l = CalioGeo.lastLocation(this)
                        result.success(l?.let { mapOf("lat" to it.latitude, "lon" to it.longitude) })
                    }
                }
                "syncRegions" -> {
                    @Suppress("UNCHECKED_CAST")
                    val list = (call.arguments as? List<Map<String, Any?>>) ?: emptyList()
                    if (list.isNotEmpty() && checkSelfPermission(fine) != PackageManager.PERMISSION_GRANTED) {
                        pendingRegions = list
                        requestPermissions(arrayOf(fine, Manifest.permission.ACCESS_COARSE_LOCATION), locCode)
                    } else {
                        CalioGeo.sync(this, list)
                        if (list.isNotEmpty() && android.os.Build.VERSION.SDK_INT >= 29 &&
                            checkSelfPermission(Manifest.permission.ACCESS_BACKGROUND_LOCATION) != PackageManager.PERMISSION_GRANTED) {
                            requestPermissions(arrayOf(Manifest.permission.ACCESS_BACKGROUND_LOCATION), locCode + 1)
                        }
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
        // ימי הולדת מאנשי הקשר
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "calio/contacts").setMethodCallHandler { call, result ->
            when (call.method) {
                "pick" -> {
                    pendingPick = result
                    @Suppress("DEPRECATION")
                    startActivityForResult(
                        android.content.Intent(android.content.Intent.ACTION_PICK,
                            android.provider.ContactsContract.CommonDataKinds.Phone.CONTENT_URI),
                        pickCode)
                }
                "birthdays" -> {
                    if (checkSelfPermission(Manifest.permission.READ_CONTACTS) != PackageManager.PERMISSION_GRANTED) {
                        pendingContacts = result
                        requestPermissions(arrayOf(Manifest.permission.READ_CONTACTS), contactsCode)
                    } else result.success(readBirthdays())
                }
                else -> result.notImplemented()
            }
        }
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "calio/device_calendar")
        channel.setMethodCallHandler { call, result ->
            try {
                handle(call, result)
            } catch (e: Exception) {
                result.error("native", e.message, null)
            }
        }
    }

    // פתיחת קובץ יומן (‎.ics) מהמייל / מהקבצים
    private var openChannel: MethodChannel? = null
    private var pendingIcs: String? = null

    // שיתוף ל-Calio (וואטסאפ, מייל, גלריה): טקסט או תמונה
    private var pendingShare: Map<String, Any>? = null

    private fun readShare(intent: android.content.Intent?) {
        if (intent?.action != android.content.Intent.ACTION_SEND) return
        try {
            val payload: Map<String, Any>? = if (intent.type?.startsWith("image/") == true) {
                @Suppress("DEPRECATION")
                val uri = intent.getParcelableExtra<android.net.Uri>(android.content.Intent.EXTRA_STREAM)
                val bytes = uri?.let { contentResolver.openInputStream(it)?.use { s -> s.readBytes() } }
                bytes?.let { mapOf("image" to it) }
            } else {
                val t = listOfNotNull(
                    intent.getStringExtra(android.content.Intent.EXTRA_SUBJECT),
                    intent.getStringExtra(android.content.Intent.EXTRA_TEXT)
                ).joinToString("\n")
                if (t.isBlank()) null else mapOf("text" to t)
            }
            if (payload != null) {
                pendingShare = payload
                openChannel?.invokeMethod("shared", payload)
            }
        } catch (_: Exception) {}
    }

    private fun readIcs(intent: android.content.Intent?) {
        readShare(intent)
        val uri = intent?.data ?: return
        if (intent.action != android.content.Intent.ACTION_VIEW) return
        try {
            val text = contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() } ?: return
            pendingIcs = text
            openChannel?.invokeMethod("openIcs", text)
        } catch (_: Exception) {}
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        readIcs(intent)
    }

    private var observerRegistered = false
    private fun registerObserver() {
        if (observerRegistered || !hasPermission()) return
        contentResolver.registerContentObserver(
            CalendarContract.Events.CONTENT_URI, true,
            object : ContentObserver(Handler(Looper.getMainLooper())) {
                override fun onChange(selfChange: Boolean) {
                    channel.invokeMethod("changed", null)
                }
            })
        observerRegistered = true
    }

    private fun hasPermission(): Boolean =
        checkSelfPermission(Manifest.permission.READ_CALENDAR) == PackageManager.PERMISSION_GRANTED &&
            checkSelfPermission(Manifest.permission.WRITE_CALENDAR) == PackageManager.PERMISSION_GRANTED

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == contactsCode) {
            val ok = checkSelfPermission(Manifest.permission.READ_CONTACTS) == PackageManager.PERMISSION_GRANTED
            pendingContacts?.success(if (ok) readBirthdays() else null)
            pendingContacts = null
        }
        if (requestCode == locCode) {
            val ok = checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
            pendingLoc?.success(if (ok) CalioGeo.lastLocation(this)?.let { mapOf("lat" to it.latitude, "lon" to it.longitude) } else null)
            pendingLoc = null
            pendingRegions?.let { if (ok) CalioGeo.sync(this, it) }
            pendingRegions = null
        }
        if (requestCode == permCode) {
            val ok = hasPermission()
            if (ok) registerObserver()
            pendingPermission?.success(ok)
            pendingPermission = null
        }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> result.success(if (hasPermission()) "full" else "notDetermined")
            // משימות סמסונג: טבלאות המשימות של ספק היומן של סמסונג, ואפליקציית
            // Samsung Reminder. לא מתועד - מנסים כל מקור, ומחזירים את מה שנקרא בהצלחה.
            "samsungTasks" -> {
                val out = ArrayList<Map<String, Any?>>()
                val sources = listOf(
                    "content://com.android.calendar/syncTasks",
                    "content://com.samsung.android.app.reminder/open/reminder",
                )
                val errors = ArrayList<String>()
                for (src in sources) {
                    try {
                        contentResolver.query(android.net.Uri.parse(src), null, null, null, null)?.use { c ->
                            while (c.moveToNext()) {
                                val row = HashMap<String, Any?>()
                                row["_source"] = src
                                for (i in 0 until c.columnCount) {
                                    row[c.getColumnName(i)] = when (c.getType(i)) {
                                        android.database.Cursor.FIELD_TYPE_INTEGER -> c.getLong(i)
                                        android.database.Cursor.FIELD_TYPE_FLOAT -> c.getDouble(i)
                                        android.database.Cursor.FIELD_TYPE_STRING -> c.getString(i)
                                        else -> null
                                    }
                                }
                                out.add(row)
                            }
                        }
                    } catch (e: Exception) {
                        errors.add("$src: ${e.javaClass.simpleName}")
                    }
                }
                result.success(mapOf("rows" to out, "errors" to errors))
            }
            "requestAccess" -> {
                if (hasPermission()) {
                    registerObserver(); result.success(true)
                } else {
                    pendingPermission = result
                    requestPermissions(
                        arrayOf(Manifest.permission.READ_CALENDAR, Manifest.permission.WRITE_CALENDAR), permCode)
                }
            }
            "calendars" -> {
                registerObserver()
                val out = ArrayList<Map<String, Any?>>()
                val proj = arrayOf(
                    CalendarContract.Calendars._ID,
                    CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
                    CalendarContract.Calendars.CALENDAR_COLOR,
                    CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL,
                    CalendarContract.Calendars.ACCOUNT_NAME)
                contentResolver.query(CalendarContract.Calendars.CONTENT_URI, proj, null, null, null)?.use { c ->
                    while (c.moveToNext()) {
                        out.add(mapOf(
                            "id" to c.getLong(0).toString(),
                            "title" to (c.getString(1) ?: ""),
                            "color" to (c.getInt(2).toLong() or 0xFF000000L).toInt(),
                            "writable" to (c.getInt(3) >= CalendarContract.Calendars.CAL_ACCESS_CONTRIBUTOR),
                            "source" to (c.getString(4) ?: "")))
                    }
                }
                result.success(out)
            }
            "events" -> {
                val from = (call.argument<Number>("from"))!!.toLong()
                val to = (call.argument<Number>("to"))!!.toLong()
                val ids = call.argument<List<String>>("calendarIds") ?: emptyList()
                val uri = CalendarContract.Instances.CONTENT_URI.buildUpon().also {
                    ContentUris.appendId(it, from); ContentUris.appendId(it, to)
                }.build()
                val proj = arrayOf(
                    CalendarContract.Instances.EVENT_ID,
                    CalendarContract.Instances.CALENDAR_ID,
                    CalendarContract.Instances.TITLE,
                    CalendarContract.Instances.DESCRIPTION,
                    CalendarContract.Instances.EVENT_LOCATION,
                    CalendarContract.Instances.ALL_DAY,
                    CalendarContract.Instances.BEGIN,
                    CalendarContract.Instances.END,
                    CalendarContract.Instances.EVENT_TIMEZONE,
                    CalendarContract.Instances.RRULE)
                val out = ArrayList<Map<String, Any?>>()
                // התראות של כל אירוע (דקות לפני), כדי ש-Calio יתריע במקום היומן המקורי
                val alarms = HashMap<Long, MutableList<Int>>()
                try {
                    contentResolver.query(CalendarContract.Reminders.CONTENT_URI,
                        arrayOf(CalendarContract.Reminders.EVENT_ID, CalendarContract.Reminders.MINUTES),
                        null, null, null)?.use { r ->
                        while (r.moveToNext()) {
                            val m = r.getInt(1)
                            alarms.getOrPut(r.getLong(0)) { ArrayList() }.add(if (m < 0) 10 else m)
                        }
                    }
                } catch (_: Exception) {}
                contentResolver.query(uri, proj, null, null, null)?.use { c ->
                    while (c.moveToNext()) {
                        val calId = c.getLong(1).toString()
                        if (ids.isNotEmpty() && !ids.contains(calId)) continue
                        out.add(mapOf(
                            "id" to c.getLong(0).toString(),
                            "calendarId" to calId,
                            "title" to (c.getString(2) ?: ""),
                            "notes" to c.getString(3),
                            "location" to c.getString(4),
                            "allDay" to (c.getInt(5) == 1),
                            "start" to c.getLong(6),
                            "end" to c.getLong(7),
                            "tz" to c.getString(8),
                            "recurring" to (c.getString(9) != null),
                            // יום שלם: ההתראה כאן יחסית לחצות, ב-Calio לפני 9:00 של היום
                            "alarms" to (alarms[c.getLong(0)] ?: emptyList<Int>())
                                .map { if (c.getInt(5) == 1) it + 540 else it }))
                    }
                }
                result.success(out)
            }
            "saveEvent" -> {
                val v = ContentValues()
                val allDay = call.argument<Boolean>("allDay") ?: false
                call.argument<String>("calendarId")?.let { v.put(CalendarContract.Events.CALENDAR_ID, it.toLong()) }
                v.put(CalendarContract.Events.TITLE, call.argument<String>("title") ?: "")
                v.put(CalendarContract.Events.DESCRIPTION, call.argument<String>("notes"))
                v.put(CalendarContract.Events.EVENT_LOCATION, call.argument<String>("location"))
                v.put(CalendarContract.Events.ALL_DAY, if (allDay) 1 else 0)
                v.put(CalendarContract.Events.DTSTART, (call.argument<Number>("start"))!!.toLong())
                v.put(CalendarContract.Events.DTEND, (call.argument<Number>("end"))!!.toLong())
                v.put(CalendarContract.Events.EVENT_TIMEZONE, if (allDay) "UTC" else TimeZone.getDefault().id)
                val id = call.argument<String>("id")
                if (id == null) {
                    val uri = contentResolver.insert(CalendarContract.Events.CONTENT_URI, v)
                    result.success(uri?.lastPathSegment)
                } else {
                    contentResolver.update(
                        ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, id.toLong()), v, null, null)
                    result.success(id)
                }
            }
            "deleteEvent" -> {
                val id = call.argument<String>("id")!!
                val n = contentResolver.delete(
                    ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, id.toLong()), null, null)
                result.success(n > 0)
            }
            else -> result.notImplemented()
        }
    }
}
