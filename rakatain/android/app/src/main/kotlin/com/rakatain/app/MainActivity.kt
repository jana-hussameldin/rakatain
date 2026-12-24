package com.rakatain.app

import android.app.AlarmManager
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import com.ryanheise.audioservice.AudioServiceFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceFragmentActivity() {

    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        val widget = MethodChannel(messenger, "rakatain/widget")
        channel = widget
        widget.setMethodCallHandler { call, result ->
            when (call.method) {
                "update" -> {
                    val data = call.arguments as? String
                    // Two weeks of times with Arabic names is a few kilobytes.
                    if (data == null || data.length > 64_000) {
                        result.error("invalid", "payload missing or too large", null)
                    } else {
                        BasePrayerWidget.save(this, data)
                        result.success(true)
                    }
                }
                "canPin" -> result.success(canPinWidget())
                "pin" -> result.success(pinWidget(call.arguments as? String == "small"))
                "placed" -> result.success(placedWidgets())
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, "rakatain/system").setMethodCallHandler { call, result ->
            when (call.method) {
                "exactAlarms" -> result.success(exactAlarmsAllowed())
                "batteryRestricted" -> result.success(batteryRestricted())
                "maker" -> result.success(Build.MANUFACTURER ?: "")
                "openBatterySettings" -> result.success(openBatterySettings())
                else -> result.notImplemented()
            }
        }
    }

    /**
     * The activity is singleTop, so a widget tap while the app is running
     * arrives here instead of starting a new engine. The route is handed to
     * Dart, which opens it on the running router. A cold start needs nothing
     * here: Flutter reads the same "route" extra as the initial route.
     */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        forwardRoute(intent)
    }

    private fun forwardRoute(intent: Intent?) {
        val route = intent?.getStringExtra("route") ?: return
        intent.removeExtra("route")
        channel?.invokeMethod("open", route)
    }

    /** Whether this launcher lets an app place its widget for the reader. */
    private fun canPinWidget(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        return AppWidgetManager.getInstance(this).isRequestPinAppWidgetSupported
    }

    /**
     * Asks the launcher to place the widget, the way the app itself is added:
     * the system shows its own confirmation with a preview. False when the
     * launcher cannot, so the screen falls back to the manual steps.
     */
    private fun pinWidget(small: Boolean): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O || !canPinWidget()) return false
        val provider = if (small) PrayerWidgetSmallProvider::class.java else PrayerWidgetProvider::class.java
        return AppWidgetManager.getInstance(this).requestPinAppWidget(ComponentName(this, provider), null, null)
    }

    /** How many of the app's widgets are on the home screen, both sizes. */
    private fun placedWidgets(): Int {
        val manager = AppWidgetManager.getInstance(this)
        return manager.getAppWidgetIds(ComponentName(this, PrayerWidgetProvider::class.java)).size +
            manager.getAppWidgetIds(ComponentName(this, PrayerWidgetSmallProvider::class.java)).size
    }

    /** Exact alarms are free up to Android 12 and a grant from 12 on. */
    private fun exactAlarmsAllowed(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        val manager = getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return true
        return manager.canScheduleExactAlarms()
    }

    private fun batteryRestricted(): Boolean {
        val power = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return false
        return !power.isIgnoringBatteryOptimizations(packageName)
    }

    /**
     * The maker's own battery screen. Android's generic battery screen is not
     * where Xiaomi, Oppo and Samsung hide the setting that actually stops
     * reminders, so each maker gets its known screen first and the app's
     * system settings page as the fallback.
     */
    private fun openBatterySettings(): Boolean {
        val candidates = listOf(
            ComponentName(
                "com.miui.securitycenter",
                "com.miui.permcenter.autostart.AutoStartManagementActivity",
            ),
            ComponentName(
                "com.coloros.safecenter",
                "com.coloros.safecenter.permission.startup.StartupAppListActivity",
            ),
            ComponentName(
                "com.oplus.safecenter",
                "com.oplus.safecenter.permission.startup.StartupAppListActivity",
            ),
            ComponentName(
                "com.samsung.android.lool",
                "com.samsung.android.sm.ui.battery.BatteryActivity",
            ),
        ).map { component -> Intent().setComponent(component) } + listOf(
            Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS),
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null)),
        )
        for (intent in candidates) {
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            val opened = runCatching {
                if (intent.resolveActivity(packageManager) == null) return@runCatching false
                startActivity(intent)
                true
            }.getOrDefault(false)
            if (opened) return true
        }
        return false
    }
}
