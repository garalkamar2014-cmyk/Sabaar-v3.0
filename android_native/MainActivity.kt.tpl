package __PKG__

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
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
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("alarm", e.message, null)
            }
        }
    }
}
