package com.eliorsasi.calio

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.location.Location
import android.location.LocationManager
import android.os.Build

/** תזכורות לפי מקום: התראת קרבה של LocationManager (בלי Google Play Services). */
object CalioGeo {
    private const val PREFS = "calio_geo"

    @Suppress("MissingPermission")
    fun lastLocation(ctx: Context): Location? {
        val lm = ctx.getSystemService(Context.LOCATION_SERVICE) as LocationManager
        var best: Location? = null
        for (p in lm.getProviders(true)) {
            val l = try { lm.getLastKnownLocation(p) } catch (_: SecurityException) { null } ?: continue
            if (best == null || l.time > best.time) best = l
        }
        return best
    }

    private fun pending(ctx: Context, id: String, title: String, body: String, enter: Boolean): PendingIntent {
        val i = Intent(ctx, GeoReceiver::class.java).apply {
            action = "calio.geo.$id"
            putExtra("title", title)
            putExtra("body", body)
            putExtra("enter", enter)
        }
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or
            (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
        return PendingIntent.getBroadcast(ctx, id.hashCode(), i, flags)
    }

    @Suppress("MissingPermission")
    fun sync(ctx: Context, list: List<Map<String, Any?>>) {
        val lm = ctx.getSystemService(Context.LOCATION_SERVICE) as LocationManager
        val prefs = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        for (old in prefs.getStringSet("ids", emptySet()) ?: emptySet()) {
            try { lm.removeProximityAlert(pending(ctx, old, "", "", true)) } catch (_: Exception) {}
        }
        val ids = HashSet<String>()
        for (r in list.take(20)) {
            val id = r["id"] as? String ?: continue
            val lat = (r["lat"] as? Number)?.toDouble() ?: continue
            val lon = (r["lon"] as? Number)?.toDouble() ?: continue
            val radius = (r["radius"] as? Number)?.toFloat() ?: 200f
            val enter = r["enter"] as? Boolean ?: true
            try {
                lm.addProximityAlert(lat, lon, radius, -1,
                    pending(ctx, id, r["title"] as? String ?: "Calio", r["body"] as? String ?: "", enter))
                ids.add(id)
            } catch (_: SecurityException) {}
        }
        prefs.edit().putStringSet("ids", ids).apply()
    }
}

class GeoReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        val entering = intent.getBooleanExtra(LocationManager.KEY_PROXIMITY_ENTERING, false)
        if (entering != intent.getBooleanExtra("enter", true)) return
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(NotificationChannel("calio_geo", "תזכורות לפי מקום", NotificationManager.IMPORTANCE_HIGH))
        }
        val open = PendingIntent.getActivity(ctx, 0, Intent(ctx, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE)
        @Suppress("DEPRECATION")
        val b = if (Build.VERSION.SDK_INT >= 26) android.app.Notification.Builder(ctx, "calio_geo")
                else android.app.Notification.Builder(ctx)
        val n = b.setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(intent.getStringExtra("title") ?: "Calio")
            .setContentText(intent.getStringExtra("body") ?: "")
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        nm.notify((intent.action ?: "geo").hashCode(), n)
    }
}
