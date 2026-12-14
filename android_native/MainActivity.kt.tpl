package __PKG__

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private fun prefs() = getSharedPreferences("sabaar_alarms", Context.MODE_PRIVATE)

    private fun pending(id: Int, taskId: String): PendingIntent {
        val i = Intent(this, AlarmReceiver::class.java)
        i.putExtra("taskId", taskId)
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0)
        return PendingIntent.getBroadcast(this, id, i, flags)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sabaar/alarm").setMethodCallHandler { call, result ->
            try {
                val am = getSystemService(Context.ALARM_SERVICE) as AlarmManager
                when (call.method) {
                    "schedule" -> {
                        val id = (call.argument<Number>("id") ?: 0).toInt()
                        val at = (call.argument<Number>("at") ?: 0).toLong()
                        val tid = call.argument<String>("taskId") ?: ""
                        val show = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java),
                            PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0))
                        am.setAlarmClock(AlarmManager.AlarmClockInfo(at, show), pending(id, tid))
                        val set = prefs().getStringSet("ids", HashSet<String>())!!.toMutableSet()
                        set.add(id.toString() + "|" + tid)
                        prefs().edit().putStringSet("ids", set).apply()
                        result.success(true)
                    }
                    "clear" -> {
                        val set = prefs().getStringSet("ids", HashSet<String>())!!
                        for (e in set) {
                            val p = e.split("|")
                            am.cancel(pending(p[0].toInt(), if (p.size > 1) p[1] else ""))
                        }
                        prefs().edit().remove("ids").apply()
                        result.success(true)
                    }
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
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("alarm", e.message, null)
            }
        }
    }
}
