package __PKG__

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.widget.RemoteViews

/** Home screen widget: today's tasks and what is overdue. The app pushes the text; this only shows it. */
class SabaarWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) manager.updateAppWidget(id, build(context))
    }

    companion object {
        fun build(context: Context): RemoteViews {
            val sp = context.getSharedPreferences("sabaar_widget", Context.MODE_PRIVATE)
            val v = RemoteViews(context.packageName, context.resources.getIdentifier("sabaar_widget", "layout", context.packageName))
            fun id(n: String) = context.resources.getIdentifier(n, "id", context.packageName)
            v.setTextViewText(id("w_title"), sp.getString("title", "Sabaar") ?: "Sabaar")
            v.setTextViewText(id("w_l1"), sp.getString("l1", "Open Sabaar to load today") ?: "")
            v.setTextViewText(id("w_l2"), sp.getString("l2", "") ?: "")
            v.setTextViewText(id("w_l3"), sp.getString("l3", "") ?: "")
            v.setTextViewText(id("w_foot"), sp.getString("foot", "") ?: "")
            val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)
            if (launch != null) {
                val flags = if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE else PendingIntent.FLAG_UPDATE_CURRENT
                v.setOnClickPendingIntent(id("w_root"), PendingIntent.getActivity(context, 0, launch, flags))
            }
            return v
        }

        fun refresh(context: Context) {
            val m = AppWidgetManager.getInstance(context)
            val ids = m.getAppWidgetIds(ComponentName(context, SabaarWidget::class.java))
            for (i in ids) m.updateAppWidget(i, build(context))
        }
    }
}
