package __PKG__

import android.app.AlarmManager
import android.app.KeyguardManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.media.Ringtone
import android.media.RingtoneManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView

object Alarms {
    fun prefs(ctx: Context) = ctx.getSharedPreferences("sabaar_alarms", Context.MODE_PRIVATE)

    fun pending(ctx: Context, id: Int, extras: Bundle?): PendingIntent {
        val i = Intent(ctx, AlarmReceiver::class.java)
        if (extras != null) i.putExtras(extras)
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0)
        return PendingIntent.getBroadcast(ctx, id, i, flags)
    }

    fun schedule(ctx: Context, id: Int, atMs: Long, extras: Bundle, snooze: Boolean) {
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val show = PendingIntent.getActivity(ctx, 0, Intent(ctx, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0))
        am.setAlarmClock(AlarmManager.AlarmClockInfo(atMs, show), pending(ctx, id, extras))
        val key = if (snooze) "snz" else "ids"
        val set = prefs(ctx).getStringSet(key, HashSet<String>())!!.toMutableSet()
        set.add(id.toString())
        prefs(ctx).edit().putStringSet(key, set).apply()
    }

    fun clearAll(ctx: Context) {
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val set = prefs(ctx).getStringSet("ids", HashSet<String>())!!
        for (e in set) {
            val id = e.split("|")[0].toIntOrNull() ?: continue
            am.cancel(pending(ctx, id, null))
        }
        prefs(ctx).edit().remove("ids").apply()
    }

    fun snoozeId(taskId: String): Int = 700000 + (taskId.hashCode() and 0xFFFF)

    fun record(ctx: Context, taskId: String, act: String, until: Long) {
        val set = prefs(ctx).getStringSet("actions", HashSet<String>())!!.toMutableSet()
        set.add(taskId + "|" + act + "|" + until.toString())
        prefs(ctx).edit().putStringSet("actions", set).apply()
    }

    /** Actions taken on the floating card while the app was closed. */
    fun takeActions(ctx: Context): ArrayList<String> {
        val set = prefs(ctx).getStringSet("actions", HashSet<String>())!!
        val out = ArrayList<String>(set)
        prefs(ctx).edit().remove("actions").apply()
        // the app takes over the snoozes again: drop the native copies
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        for (e in out) {
            val p = e.split("|")
            if (p.size >= 2 && p[1] == "snooze") am.cancel(pending(ctx, snoozeId(p[0]), null))
        }
        return out
    }
}

object ReminderOverlay {
    private var view: View? = null
    private var ringtone: Ringtone? = null
    @Volatile var appVisible = false

    private fun dp(ctx: Context, v: Int): Int = (v * ctx.resources.displayMetrics.density).toInt()

    private fun pill(ctx: Context, text: String, bg: Int, fg: Int): TextView {
        val t = TextView(ctx)
        t.text = text
        t.setTextColor(fg)
        t.setTypeface(Typeface.DEFAULT_BOLD)
        t.textSize = 14f
        t.gravity = Gravity.CENTER
        val g = GradientDrawable()
        g.setColor(bg)
        g.cornerRadius = dp(ctx, 26).toFloat()
        t.background = g
        t.setPadding(dp(ctx, 14), dp(ctx, 13), dp(ctx, 14), dp(ctx, 13))
        return t
    }

    private fun tint(t: TextView, bg: Int, fg: Int) {
        (t.background as GradientDrawable).setColor(bg)
        t.setTextColor(fg)
    }

    fun hide(ctx: Context) {
        try {
            val v = view
            if (v != null) {
                val wm = ctx.applicationContext.getSystemService(Context.WINDOW_SERVICE) as WindowManager
                wm.removeView(v)
            }
        } catch (e: Exception) { }
        view = null
        try { ringtone?.stop() } catch (e: Exception) { }
        ringtone = null
    }

    fun show(context: Context, x: Bundle) {
        val ctx = context.applicationContext
        hide(ctx)
        val wm = ctx.getSystemService(Context.WINDOW_SERVICE) as WindowManager
        val ar = x.getBoolean("ar", false)
        val taskId = x.getString("taskId") ?: ""
        val nid = x.getInt("id", 0)
        val navy = Color.parseColor("#1F2E4D")
        val lime = Color.parseColor("#D6F36B")
        val grey = Color.parseColor("#EEF0F3")

        val root = FrameLayout(ctx)
        root.setBackgroundColor(Color.parseColor("#99000000"))
        root.layoutDirection = if (ar) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR

        val card = LinearLayout(ctx)
        card.orientation = LinearLayout.VERTICAL
        card.gravity = Gravity.CENTER_HORIZONTAL
        val bg = GradientDrawable()
        bg.setColor(Color.WHITE)
        val r = dp(ctx, 36).toFloat()
        bg.cornerRadii = floatArrayOf(r, r, r, r, 0f, 0f, 0f, 0f)
        card.background = bg
        card.setPadding(dp(ctx, 22), dp(ctx, 28), dp(ctx, 22), dp(ctx, 28))

        val badge = TextView(ctx)
        badge.text = "⏰"
        badge.textSize = 34f
        badge.gravity = Gravity.CENTER
        val bgb = GradientDrawable()
        bgb.shape = GradientDrawable.OVAL
        bgb.setColor(lime)
        badge.background = bgb
        card.addView(badge, LinearLayout.LayoutParams(dp(ctx, 84), dp(ctx, 84)))

        fun label(text: String, size: Float, color: Int, bold: Boolean, topDp: Int): TextView {
            val t = TextView(ctx)
            t.text = text
            t.textSize = size
            t.setTextColor(color)
            t.gravity = Gravity.CENTER
            if (bold) t.setTypeface(Typeface.DEFAULT_BOLD)
            val lp = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT)
            lp.topMargin = dp(ctx, topDp)
            card.addView(t, lp)
            return t
        }
        label(x.getString("lTitle") ?: "TASK REMINDER", 12f, Color.parseColor("#8A93A3"), true, 14)
        label(x.getString("name") ?: "", 24f, navy, true, 6)
        val sub = (x.getString("project") ?: "") + (if ((x.getString("time") ?: "").isNotEmpty()) "  ·  " + x.getString("time") else "")
        label(sub, 15f, Color.parseColor("#5B6577"), false, 6)

        val mins = intArrayOf(5, 10, 30, 60)
        val chipLabels = x.getStringArrayList("chips") ?: arrayListOf("5", "10", "30", "60")
        var sel = 1
        val chips = ArrayList<TextView>()
        val row = LinearLayout(ctx)
        row.orientation = LinearLayout.HORIZONTAL
        row.gravity = Gravity.CENTER
        label(x.getString("lSnoozeFor") ?: "SNOOZE FOR", 11f, Color.parseColor("#8A93A3"), true, 22)
        for (k in 0 until 4) {
            val c = pill(ctx, if (k < chipLabels.size) chipLabels[k] else mins[k].toString(), if (k == sel) navy else grey, if (k == sel) Color.WHITE else navy)
            val lp = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
            lp.setMargins(dp(ctx, 4), dp(ctx, 8), dp(ctx, 4), 0)
            row.addView(c, lp)
            chips.add(c)
            c.setOnClickListener {
                sel = k
                for (j in 0 until 4) tint(chips[j], if (j == sel) navy else grey, if (j == sel) Color.WHITE else navy)
            }
        }
        card.addView(row, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))

        val btns = LinearLayout(ctx)
        btns.orientation = LinearLayout.HORIZONTAL
        val snooze = pill(ctx, x.getString("lSnooze") ?: "SNOOZE", lime, navy)
        val dismiss = pill(ctx, x.getString("lDismiss") ?: "DISMISS", Color.parseColor("#2B2B2B"), Color.WHITE)
        val l1 = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        l1.setMargins(dp(ctx, 4), 0, dp(ctx, 4), 0)
        btns.addView(snooze, l1)
        btns.addView(dismiss, LinearLayout.LayoutParams(l1))
        val bl = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT)
        bl.topMargin = dp(ctx, 18)
        card.addView(btns, bl)

        val open = TextView(ctx)
        open.text = x.getString("lOpen") ?: "OPEN APP"
        open.setTextColor(Color.parseColor("#5B6577"))
        open.setTypeface(Typeface.DEFAULT_BOLD)
        open.textSize = 12f
        open.gravity = Gravity.CENTER
        open.setPadding(0, dp(ctx, 14), 0, dp(ctx, 4))
        card.addView(open, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))

        root.addView(card, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM))

        fun cancelNotification() {
            try { (ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(nid) } catch (e: Exception) { }
        }
        snooze.setOnClickListener {
            val at = System.currentTimeMillis() + mins[sel] * 60000L
            Alarms.schedule(ctx, Alarms.snoozeId(taskId), at, Bundle(x), true)
            Alarms.record(ctx, taskId, "snooze", at)
            cancelNotification()
            hide(ctx)
        }
        dismiss.setOnClickListener {
            Alarms.record(ctx, taskId, "dismiss", 0L)
            cancelNotification()
            hide(ctx)
        }
        open.setOnClickListener {
            cancelNotification()
            hide(ctx)
            val i = Intent(ctx, MainActivity::class.java)
            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            try { ctx.startActivity(i) } catch (e: Exception) { }
        }

        val type = if (Build.VERSION.SDK_INT >= 26) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY else WindowManager.LayoutParams.TYPE_PHONE
        val lp = WindowManager.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT, type,
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON,
            PixelFormat.TRANSLUCENT
        )
        wm.addView(root, lp)
        view = root

        try {
            val rt = RingtoneManager.getRingtone(ctx, RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM))
            rt.play()
            ringtone = rt
            Handler(Looper.getMainLooper()).postDelayed({ try { rt.stop() } catch (e: Exception) { } }, 25000)
        } catch (e: Exception) { }
        try {
            val vib = ctx.getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
            if (Build.VERSION.SDK_INT >= 26) vib.vibrate(VibrationEffect.createWaveform(longArrayOf(0, 500, 300, 500, 300, 500), -1))
            else vib.vibrate(longArrayOf(0, 500, 300, 500, 300, 500), -1)
        } catch (e: Exception) { }
    }
}

class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // the app is open on screen: its own reminder card handles it
        if (ReminderOverlay.appVisible) return
        try {
            val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
            @Suppress("DEPRECATION")
            val wl = pm.newWakeLock(PowerManager.SCREEN_BRIGHT_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP, "sabaar:reminder")
            wl.acquire(10000L)
        } catch (e: Exception) { }
        val km = context.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        val canOverlay = Build.VERSION.SDK_INT < 23 || Settings.canDrawOverlays(context)
        val extras = intent.extras
        if (!km.isKeyguardLocked && canOverlay && extras != null) {
            try {
                ReminderOverlay.show(context, extras)
                return
            } catch (e: Exception) { }
        }
        // locked phone (or no overlay permission): open the app over the lock screen
        val i = Intent(context, MainActivity::class.java)
        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        i.putExtra("sabaar_task", intent.getStringExtra("taskId"))
        try { context.startActivity(i) } catch (e: Exception) { }
    }
}
