package com.rakatain.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Fires at the next prayer: redraws every placed widget, which picks the
 * following prayer and arms the alarm for it again. Also the entry point for
 * the system events that invalidate what the card shows.
 */
class WidgetAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != WidgetAlarms.ACTION) return
        BasePrayerWidget.renderAll(context)
        WidgetAlarms.arm(context)
    }
}

/**
 * A reboot, a clock change, a timezone change or an app update all leave the
 * card showing something that may no longer be true.
 *
 * All of them re-arm: the alarm queue does not survive a reboot or an update,
 * and a clock or zone change can move which prayer is next. Re-arming is a
 * single setAndAllowWhileIdle call, so doing it on every event is cheap.
 */
class WidgetSystemReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_DATE_CHANGED,
            "android.intent.action.QUICKBOOT_POWERON",
            "com.htc.intent.action.QUICKBOOT_POWERON" -> {
                BasePrayerWidget.renderAll(context)
                WidgetAlarms.arm(context)
            }
        }
    }
}
