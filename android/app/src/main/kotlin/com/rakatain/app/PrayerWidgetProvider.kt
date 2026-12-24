package com.rakatain.app

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import android.widget.RemoteViews
import org.json.JSONObject
import java.time.Instant
import java.time.ZoneId
import java.time.ZonedDateTime

/**
 * The payload the app pushes: two weeks of prayer instants, the place and the
 * verse of the day.
 *
 * Times cross the bridge as epoch milliseconds and are formatted here, when the
 * widget draws. That is deliberate: formatting at push time baked the device's
 * zone into the text, so after a timezone change or a daylight-saving step the
 * home screen kept showing the old clock time.
 */
class WidgetData(
    val prayers: List<Prayer>,
    val locationLabel: String,
    val calcMethod: String,
    val verse: String,
    val reference: String,
) {
    class Prayer(val name: String, val at: Long)

    fun next(now: Long): Prayer? = prayers.firstOrNull { it.at > now }

    /** The five prayers of [date]'s day that the payload covers. */
    fun dayOf(now: Long): List<Prayer> {
        val zone = ZoneId.systemDefault()
        val today = Instant.ofEpochMilli(now).atZone(zone).toLocalDate()
        val same = prayers.filter { Instant.ofEpochMilli(it.at).atZone(zone).toLocalDate() == today }
        if (same.size >= 5) return same.take(5)
        // Before the payload's first day or on a gap: show the next five.
        return prayers.filter { it.at > now }.take(5)
    }

    companion object {
        const val PREFS = "rakatain_widget"
        const val KEY = "data"

        /** Must match HomeWidgetBridge.payloadVersion on the Dart side. */
        const val VERSION = 2

        fun load(context: Context): WidgetData? {
            val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, null) ?: return null
            return runCatching {
                val json = JSONObject(raw)
                // An older build's payload is not read as if it were current.
                if (json.optInt("version", 0) != VERSION) return null
                val array = json.getJSONArray("prayers")
                val prayers = ArrayList<Prayer>(array.length())
                for (i in 0 until array.length()) {
                    val item = array.getJSONObject(i)
                    prayers.add(Prayer(item.getString("name"), item.getLong("at")))
                }
                if (prayers.isEmpty()) return null
                WidgetData(
                    prayers = prayers,
                    locationLabel = json.optString("locationLabel"),
                    calcMethod = json.optString("calcMethod"),
                    verse = json.optString("verse"),
                    reference = json.optString("ref"),
                )
            }.getOrNull()
        }
    }
}

/** Clock text for an instant, in whatever zone the device is in right now. */
internal fun clockText(epochMillis: Long): String {
    val t = ZonedDateTime.ofInstant(Instant.ofEpochMilli(epochMillis), ZoneId.systemDefault())
    val hour = t.hour % 12
    val hour12 = if (hour == 0) 12 else hour
    val suffix = if (t.hour < 12) "ص" else "م"
    return "$hour12:${t.minute.toString().padStart(2, '0')} $suffix"
}

/** "غدًا" when the instant falls on another day than now, so the card is clear. */
internal fun daySuffix(epochMillis: Long, now: Long): String {
    val zone = ZoneId.systemDefault()
    val at = Instant.ofEpochMilli(epochMillis).atZone(zone).toLocalDate()
    val today = Instant.ofEpochMilli(now).atZone(zone).toLocalDate()
    return if (at == today) "" else " غدًا"
}

/**
 * Shared drawing and alarm handling for both widget sizes. The wide one shows
 * the five times of the day; the small one shows the next prayer and its
 * countdown.
 */
abstract class BasePrayerWidget : AppWidgetProvider() {

    protected abstract val small: Boolean

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { manager.updateAppWidget(it, render(context, small)) }
        WidgetAlarms.arm(context)
    }

    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        WidgetAlarms.arm(context)
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        WidgetAlarms.cancel(context)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        id: Int,
        newOptions: android.os.Bundle,
    ) {
        super.onAppWidgetOptionsChanged(context, manager, id, newOptions)
        manager.updateAppWidget(id, render(context, small))
        WidgetAlarms.arm(context)
    }

    companion object {
        private const val ROUTE = "/prayer/log"

        /** Stores a payload pushed by the app, then redraws and re-arms. */
        fun save(context: Context, data: String) {
            context.getSharedPreferences(WidgetData.PREFS, Context.MODE_PRIVATE)
                .edit()
                .putString(WidgetData.KEY, data)
                .apply()
            renderAll(context)
            WidgetAlarms.arm(context)
        }

        fun componentNames(context: Context): List<ComponentName> = listOf(
            ComponentName(context, PrayerWidgetProvider::class.java),
            ComponentName(context, PrayerWidgetSmallProvider::class.java),
        )

        /** Every placed widget of either size, so a push updates all of them. */
        fun allIds(context: Context): IntArray {
            val manager = AppWidgetManager.getInstance(context)
            return componentNames(context)
                .flatMap { manager.getAppWidgetIds(it).toList() }
                .toIntArray()
        }

        fun renderAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            for (component in componentNames(context)) {
                val small = component.className == PrayerWidgetSmallProvider::class.java.name
                manager.getAppWidgetIds(component).forEach { manager.updateAppWidget(it, render(context, small)) }
            }
        }

        fun render(context: Context, small: Boolean): RemoteViews {
            val layout = if (small) R.layout.prayer_widget_small else R.layout.prayer_widget
            val views = RemoteViews(context.packageName, layout)
            val now = System.currentTimeMillis()

            val open = Intent(context, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                // Flutter reads this as the initial route, so the tap opens the
                // prayer screen instead of whatever screen was last open.
                putExtra("route", ROUTE)
            }
            val pending = PendingIntent.getActivity(
                context,
                0,
                open,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            views.setOnClickPendingIntent(R.id.widget_root, pending)

            val data = WidgetData.load(context)
            if (data == null) {
                views.setTextViewText(R.id.widget_prayer, "ركعتين")
                views.setTextViewText(R.id.widget_time, "")
                views.setTextViewText(R.id.widget_countdown, "افتح التطبيق لتحديث المواقيت")
                if (!small) {
                    for (id in timeIds) views.setTextViewText(id, "")
                    views.setTextViewText(R.id.widget_verse, "")
                    views.setTextViewText(R.id.widget_ref, "")
                }
                return views
            }

            views.setTextViewText(R.id.widget_label, data.locationLabel.ifEmpty { "ركعتين" })

            val next = data.next(now)
            if (next == null) {
                // Only reachable if the app has not been opened for two weeks.
                views.setTextViewText(R.id.widget_prayer, "افتح التطبيق لتحديث المواقيت")
                views.setTextViewText(R.id.widget_time, "")
                views.setTextViewText(R.id.widget_countdown, "")
                return views
            }

            views.setTextViewText(R.id.widget_prayer, next.name)
            views.setTextViewText(R.id.widget_time, clockText(next.at) + daySuffix(next.at, now))

            // Ticks down on its own, with no wakeups: the system updates the
            // chronometer and stops at zero.
            val base = SystemClock.elapsedRealtime() + (next.at - now)
            views.setChronometerCountDown(R.id.widget_countdown, true)
            views.setChronometer(R.id.widget_countdown, base, null, true)

            if (!small) {
                val today = data.dayOf(now)
                for ((index, id) in timeIds.withIndex()) {
                    val prayer = today.getOrNull(index)
                    views.setTextViewText(
                        id,
                        if (prayer == null) "" else "${prayer.name}\n${clockText(prayer.at)}",
                    )
                }
                views.setTextViewText(R.id.widget_verse, data.verse)
                views.setTextViewText(R.id.widget_ref, data.reference)
            }
            return views
        }

        private val timeIds = intArrayOf(
            R.id.widget_p1,
            R.id.widget_p2,
            R.id.widget_p3,
            R.id.widget_p4,
            R.id.widget_p5,
        )
    }
}

/** 4x2: the next prayer with its countdown, and the five times of the day. */
class PrayerWidgetProvider : BasePrayerWidget() {
    override val small: Boolean get() = false
}

/** 2x2: the next prayer and how long is left until the adhan. */
class PrayerWidgetSmallProvider : BasePrayerWidget() {
    override val small: Boolean get() = true
}

/**
 * One alarm at the next prayer, re-armed for the following one each time it
 * fires. `setAndAllowWhileIdle` needs no exact-alarm permission, which is what
 * keeps the app publishable: Play restricts exact alarms to clock and calendar
 * apps. The wake-up can drift by a few minutes in deep Doze, and the countdown
 * chronometer keeps running regardless, so the card stays correct either way.
 */
object WidgetAlarms {
    const val ACTION = "com.rakatain.app.PRAYER_WIDGET_TICK"
    private const val REQUEST = 7301

    /** A couple of seconds after the prayer, so the countdown has reached zero. */
    private const val SETTLE_MILLIS = 2_000L

    fun arm(context: Context) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val data = WidgetData.load(context)
        val next = data?.next(System.currentTimeMillis())
        if (next == null || BasePrayerWidget.allIds(context).isEmpty()) {
            manager.cancel(pending(context))
            return
        }
        val at = next.at + SETTLE_MILLIS
        runCatching {
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending(context))
        }.onFailure {
            manager.set(AlarmManager.RTC_WAKEUP, at, pending(context))
        }
    }

    fun cancel(context: Context) {
        val manager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        manager.cancel(pending(context))
    }

    private fun pending(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        REQUEST,
        Intent(context, WidgetAlarmReceiver::class.java).setAction(ACTION),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
}
