package com.rakatain.app

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle

/**
 * The widget's configure step. Both sizes take their content from the app
 * rather than from a form, so this only accepts the placement and opens the
 * widget screen, which is where the card can be refreshed and explained.
 * `configuration_optional` means a launcher that supports it skips this.
 */
class WidgetConfigureActivity : Activity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val id = intent?.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
            ?: AppWidgetManager.INVALID_APPWIDGET_ID
        val result = Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
        if (id == AppWidgetManager.INVALID_APPWIDGET_ID) {
            // Without an id the host cancels the placement itself.
            setResult(RESULT_CANCELED, result)
            finish()
            return
        }
        setResult(RESULT_OK, result)
        startActivity(
            Intent(this, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                putExtra("route", "/widgets")
            },
        )
        finish()
    }
}
