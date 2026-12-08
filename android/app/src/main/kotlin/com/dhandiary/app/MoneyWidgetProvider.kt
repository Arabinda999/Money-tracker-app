package com.dhandiary.app

import com.dhandiary.app.R

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import org.json.JSONObject
import java.math.BigDecimal
import java.math.RoundingMode
import java.text.DecimalFormat
import java.text.DecimalFormatSymbols
import java.util.Locale
import kotlin.math.abs

/**
 * Glanceable month summary on the Android home screen.
 *
 * Dart pushes a small JSON payload (month spend / income / savings + privacy
 * flag) over the `com.dhandiary.app/widget` channel. This provider keeps the
 * last snapshot in its own prefs and renders it in a RemoteViews layout.
 * Tapping the widget opens the app.
 */
class MoneyWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        appWidgetManager.updateAppWidget(appWidgetIds, buildViews(context))
    }

    companion object {
        private const val PREFS = "money_widget"
        private const val KEY_DATA = "data"

        /** Push the latest payload to every placed widget. */
        @JvmStatic
        fun updateAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            val component = ComponentName(context, MoneyWidgetProvider::class.java)
            val ids = manager.getAppWidgetIds(component)
            if (ids.isEmpty()) return
            manager.updateAppWidget(ids, buildViews(context))
        }

        private fun buildViews(context: Context): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.money_widget)
            val raw = context
                .getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .getString(KEY_DATA, null)

            var month = "This month"
            var spent = "—"
            var income = "—"
            var saved = "—"

            if (raw != null) {
                try {
                    val json = JSONObject(raw)
                    val privacy = json.optBoolean("privacy", false)
                    month = json.optString("monthLabel", month)
                    spent = money(json.optLong("monthExpenseMinor", 0L), privacy)
                    income = money(json.optLong("monthIncomeMinor", 0L), privacy)
                    saved = money(json.optLong("savingsMinor", 0L), privacy)
                } catch (_: Exception) {
                    // Corrupt payload: keep the placeholders above.
                }
            }

            views.setTextViewText(R.id.widget_month, month)
            views.setTextViewText(R.id.widget_spent, spent)
            views.setTextViewText(R.id.widget_income, income)
            views.setTextViewText(R.id.widget_saved, saved)

            val intent = Intent(context, MainActivity::class.java)
            val pending = PendingIntent.getActivity(
                context,
                0,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_root, pending)
            return views
        }

        /** Indian lakh/crore grouping with privacy masking. */
        private fun money(minor: Long, privacy: Boolean): String {
            if (privacy) return "₹••••"
            val negative = minor < 0
            val rupees = abs(minor) / 100.0
            val body = when {
                rupees >= 10_000_000 -> "${oneDecimal(rupees / 10_000_000)}Cr"
                rupees >= 100_000 -> "${oneDecimal(rupees / 100_000)}L"
                else -> DecimalFormat(
                    "#,##,###",
                    DecimalFormatSymbols(Locale.US)
                ).format(
                    BigDecimal(rupees).setScale(0, RoundingMode.HALF_UP).toLong()
                )
            }
            return (if (negative) "-₹" else "₹") + body
        }

        private fun oneDecimal(value: Double): String =
            String.format(Locale.US, "%.1f", value).removeSuffix(".0")
    }
}
