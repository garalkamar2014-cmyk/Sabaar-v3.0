package __PKG__

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.widget.RemoteViews
import android.Manifest
import android.app.Activity
import android.app.KeyguardManager
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.provider.CalendarContract
import java.util.TimeZone
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pendingCal: MethodChannel.Result? = null
    private var pendingAuth: MethodChannel.Result? = null

    private fun calOk(): Boolean = Build.VERSION.SDK_INT < 23 ||
        (checkSelfPermission(Manifest.permission.READ_CALENDAR) == PackageManager.PERMISSION_GRANTED &&
            checkSelfPermission(Manifest.permission.WRITE_CALENDAR) == PackageManager.PERMISSION_GRANTED)

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 7710) {
            pendingCal?.success(grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED })
            pendingCal = null
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 7711) {
            pendingAuth?.success(if (resultCode == Activity.RESULT_OK) "ok" else "fail")
            pendingAuth = null
        }
    }

    /** Writes Sabaar's events into the phone calendar, replacing the ones it wrote before. */
    private fun syncCalendar(events: List<Map<String, Any?>>): Int {
        val prefs = getSharedPreferences("sabaar_cal", Context.MODE_PRIVATE)
        val cr = contentResolver
        // remove what we added last time
        for (id in prefs.getStringSet("ids", emptySet()) ?: emptySet()) {
            try { cr.delete(ContentUris.withAppendedId(CalendarContract.Events.CONTENT_URI, id.toLong()), null, null) } catch (e: Exception) {}
        }
        var calId = -1L
        val cur = cr.query(
            CalendarContract.Calendars.CONTENT_URI,
            arrayOf(CalendarContract.Calendars._ID, CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL, CalendarContract.Calendars.IS_PRIMARY),
            null, null, null
        )
        cur?.use {
            while (it.moveToNext()) {
                if (it.getInt(1) >= CalendarContract.Calendars.CAL_ACCESS_CONTRIBUTOR) {
                    if (calId < 0 || it.getInt(2) == 1) calId = it.getLong(0)
                }
            }
        }
        if (calId < 0) return -1
        val ids = HashSet<String>()
        for (e in events) {
            val start = (e["start"] as Number).toLong()
            val v = ContentValues()
            v.put(CalendarContract.Events.CALENDAR_ID, calId)
            v.put(CalendarContract.Events.TITLE, e["title"] as String)
            v.put(CalendarContract.Events.DESCRIPTION, (e["desc"] as? String) ?: "")
            val allDay = (e["allDay"] as? Boolean) ?: true
            if (allDay) {
                v.put(CalendarContract.Events.ALL_DAY, 1)
                v.put(CalendarContract.Events.DTSTART, start)
                v.put(CalendarContract.Events.DTEND, start + 86400000L)
                v.put(CalendarContract.Events.EVENT_TIMEZONE, "UTC")
            } else {
                v.put(CalendarContract.Events.DTSTART, start)
                v.put(CalendarContract.Events.DTEND, start + 30 * 60000L)
                v.put(CalendarContract.Events.EVENT_TIMEZONE, TimeZone.getDefault().id)
            }
            val uri = cr.insert(CalendarContract.Events.CONTENT_URI, v)
            if (uri != null) ids.add(ContentUris.parseId(uri).toString())
        }
        prefs.edit().putStringSet("ids", ids).apply()
        return ids.size
    }

    override fun onResume() {
        super.onResume()
        ReminderOverlay.appVisible = true
        ReminderOverlay.hide(this)
    }

    override fun onPause() {
        ReminderOverlay.appVisible = false
        super.onPause()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sabaar/alarm").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "schedule" -> {
                        val id = (call.argument<Number>("id") ?: 0).toInt()
                        val at = (call.argument<Number>("at") ?: 0).toLong()
                        val b = Bundle()
                        b.putInt("id", id)
                        b.putString("taskId", call.argument<String>("taskId") ?: "")
                        b.putString("name", call.argument<String>("name") ?: "")
                        b.putString("project", call.argument<String>("project") ?: "")
                        b.putString("time", call.argument<String>("time") ?: "")
                        b.putBoolean("ar", call.argument<Boolean>("ar") ?: false)
                        b.putString("lTitle", call.argument<String>("lTitle") ?: "TASK REMINDER")
                        b.putString("lSnoozeFor", call.argument<String>("lSnoozeFor") ?: "SNOOZE FOR")
                        b.putString("lSnooze", call.argument<String>("lSnooze") ?: "SNOOZE")
                        b.putString("lDismiss", call.argument<String>("lDismiss") ?: "DISMISS")
                        b.putString("lOpen", call.argument<String>("lOpen") ?: "OPEN APP")
                        val chips = call.argument<List<String>>("chips")
                        if (chips != null) b.putStringArrayList("chips", ArrayList(chips))
                        Alarms.schedule(this, id, at, b, false)
                        result.success(true)
                    }
                    "clear" -> {
                        Alarms.clearAll(this)
                        result.success(true)
                    }
                    "takeActions" -> result.success(Alarms.takeActions(this))
                    "canOverlay" -> result.success(if (Build.VERSION.SDK_INT >= 23) Settings.canDrawOverlays(this) else true)
                    "openOverlaySettings" -> {
                        val i = Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:" + packageName))
                        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(i)
                        result.success(true)
                    }
                    "openAppSettings" -> {
                        val i = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + packageName))
                        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(i)
                        result.success(true)
                    }
                    "calendarPerm" -> result.success(calOk())
                    "calendarRequest" -> {
                        if (calOk()) {
                            result.success(true)
                        } else {
                            pendingCal = result
                            requestPermissions(arrayOf(Manifest.permission.READ_CALENDAR, Manifest.permission.WRITE_CALENDAR), 7710)
                        }
                    }
                    "calendarSync" -> {
                        if (!calOk()) {
                            result.success(-2)
                        } else {
                            @Suppress("UNCHECKED_CAST")
                            val list = (call.argument<List<Map<String, Any?>>>("events")) ?: emptyList()
                            result.success(syncCalendar(list))
                        }
                    }
                    "calendarClear" -> {
                        if (calOk()) syncCalendar(emptyList())
                        result.success(true)
                    }
                    "widgetUpdate" -> {
                        val sp = getSharedPreferences("sabaar_widget", Context.MODE_PRIVATE).edit()
                        sp.putString("title", call.argument<String>("title") ?: "")
                        sp.putString("l1", call.argument<String>("l1") ?: "")
                        sp.putString("l2", call.argument<String>("l2") ?: "")
                        sp.putString("l3", call.argument<String>("l3") ?: "")
                        sp.putString("foot", call.argument<String>("foot") ?: "")
                        sp.apply()
                        SabaarWidget.refresh(this)
                        result.success(true)
                    }
                    "authenticate" -> {
                        val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
                        if (!km.isDeviceSecure) {
                            result.success("none")
                        } else {
                            @Suppress("DEPRECATION")
                            val i = km.createConfirmDeviceCredentialIntent(call.argument<String>("title") ?: "Sabaar", call.argument<String>("desc") ?: "")
                            if (i == null) {
                                result.success("none")
                            } else {
                                pendingAuth = result
                                @Suppress("DEPRECATION")
                                startActivityForResult(i, 7711)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("alarm", e.message, null)
            }
        }
    }
}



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
