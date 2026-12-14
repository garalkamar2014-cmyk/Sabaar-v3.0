package __PKG__

import android.app.AlarmManager
import android.app.KeyguardManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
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

    private class BadgeView(ctx: Context) : View(ctx) {
        private val fill = Paint(Paint.ANTI_ALIAS_FLAG)
        private val edge = Paint(Paint.ANTI_ALIAS_FLAG)
        private val ink = Paint(Paint.ANTI_ALIAS_FLAG)
        init {
            fill.color = Color.parseColor("#CDF58F")
            edge.style = Paint.Style.STROKE
            edge.strokeWidth = 3f
            edge.color = Color.parseColor("#A9E25E")
            ink.style = Paint.Style.STROKE
            ink.color = Color.parseColor("#0E4D2E")
            ink.strokeCap = Paint.Cap.ROUND
        }
        override fun onDraw(c: Canvas) {
            val w = width.toFloat()
            val cx = w / 2f
            val cy = height / 2f
            val r = w / 2f - 6f
            val path = Path()
            for (i in 0..360) {
                val a = i / 360.0 * 2.0 * Math.PI
                val rr = (r * (1.0 + 0.055 * Math.cos(a * 10.0)) - 6.0).toFloat()
                val x = (cx + Math.cos(a) * rr).toFloat()
                val y = (cy + Math.sin(a) * rr).toFloat()
                if (i == 0) path.moveTo(x, y) else path.lineTo(x, y)
            }
            path.close()
            c.drawPath(path, fill)
            c.drawPath(path, edge)
            ink.strokeWidth = w * 0.05f
            val oy = cy + w * 0.02f
            c.drawCircle(cx, oy, w * 0.19f, ink)
            c.drawLine(cx, oy, cx, oy - w * 0.11f, ink)
            c.drawLine(cx, oy, cx + w * 0.08f, oy + w * 0.06f, ink)
            c.drawLine(cx - w * 0.2f, cy - w * 0.12f, cx - w * 0.27f, cy - w * 0.19f, ink)
            c.drawLine(cx + w * 0.2f, cy - w * 0.12f, cx + w * 0.27f, cy - w * 0.19f, ink)
        }
    }

    private class FolderView(ctx: Context) : View(ctx) {
        private val p = Paint(Paint.ANTI_ALIAS_FLAG)
        init { p.color = Color.parseColor("#8A93A3") }
        override fun onDraw(c: Canvas) {
            val w = width.toFloat()
            val h = height.toFloat()
            c.drawRoundRect(RectF(0f, h * 0.15f, w * 0.45f, h * 0.5f), 3f, 3f, p)
            c.drawRoundRect(RectF(0f, h * 0.28f, w, h * 0.88f), 4f, 4f, p)
        }
    }

    fun show(context: Context, x: Bundle) {
        val ctx = context.applicationContext
        hide(ctx)
        val wm = ctx.getSystemService(Context.WINDOW_SERVICE) as WindowManager
        val ar = x.getBoolean("ar", false)
        val taskId = x.getString("taskId") ?: ""
        val nid = x.getInt("id", 0)
        val dark = Color.parseColor("#2B2B2B")
        val lime = Color.parseColor("#E5F7B8")
        val limeInk = Color.parseColor("#1B3A12")
        val muted = Color.parseColor("#8A93A3")
        val grey = Color.parseColor("#F0F0F0")

        val root = FrameLayout(ctx)
        root.setBackgroundColor(Color.parseColor("#55000000"))
        root.layoutDirection = if (ar) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR

        val card = LinearLayout(ctx)
        card.orientation = LinearLayout.VERTICAL
        card.gravity = Gravity.CENTER_HORIZONTAL
        val bg = GradientDrawable()
        bg.setColor(Color.WHITE)
        bg.cornerRadius = dp(ctx, 40).toFloat()
        card.background = bg
        card.elevation = dp(ctx, 12).toFloat()
        card.setPadding(dp(ctx, 22), dp(ctx, 26), dp(ctx, 22), dp(ctx, 18))

        card.addView(BadgeView(ctx), LinearLayout.LayoutParams(dp(ctx, 92), dp(ctx, 92)))

        fun label(text: String, size: Float, color: Int, bold: Boolean, topDp: Int): TextView {
            val t = TextView(ctx)
            t.text = text
            t.textSize = size
            t.setTextColor(color)
            t.gravity = Gravity.CENTER
            t.setTypeface(if (bold) Typeface.DEFAULT_BOLD else Typeface.DEFAULT)
            val l = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT)
            l.topMargin = dp(ctx, topDp)
            card.addView(t, l)
            return t
        }
        label(x.getString("lTitle") ?: "TASK REMINDER", 11f, muted, true, 14)
        val title = label(x.getString("name") ?: "", 26f, Color.parseColor("#111111"), false, 8)
        title.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL))
        title.maxLines = 3

        // folder icon + project name + time pill
        val info = LinearLayout(ctx)
        info.orientation = LinearLayout.HORIZONTAL
        info.gravity = Gravity.CENTER
        info.addView(FolderView(ctx), LinearLayout.LayoutParams(dp(ctx, 18), dp(ctx, 18)))
        val proj = TextView(ctx)
        proj.text = x.getString("project") ?: ""
        proj.textSize = 14f
        proj.setTextColor(Color.parseColor("#555555"))
        proj.maxLines = 1
        proj.ellipsize = android.text.TextUtils.TruncateAt.END
        val pl = LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT)
        pl.setMargins(dp(ctx, 6), 0, dp(ctx, 10), 0)
        info.addView(proj, pl)
        val timePill = TextView(ctx)
        timePill.text = x.getString("time") ?: ""
        timePill.textSize = 11.5f
        timePill.setTypeface(Typeface.DEFAULT_BOLD)
        timePill.setTextColor(limeInk)
        val tg = GradientDrawable()
        tg.setColor(lime)
        tg.cornerRadius = dp(ctx, 12).toFloat()
        timePill.background = tg
        timePill.setPadding(dp(ctx, 10), dp(ctx, 4), dp(ctx, 10), dp(ctx, 4))
        info.addView(timePill, LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        val il = LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT)
        il.topMargin = dp(ctx, 10)
        card.addView(info, il)

        // snooze chips on one row, label first
        val mins = intArrayOf(5, 10, 30, 60)
        val chipLabels = x.getStringArrayList("chips") ?: arrayListOf("5 M", "10 M", "30 M", "1 H")
        var sel = 1
        val chips = ArrayList<TextView>()
        val row = LinearLayout(ctx)
        row.orientation = LinearLayout.HORIZONTAL
        row.gravity = Gravity.CENTER
        val sl = TextView(ctx)
        sl.text = x.getString("lSnoozeFor") ?: "SNOOZE FOR"
        sl.textSize = 9.5f
        sl.setTypeface(Typeface.DEFAULT_BOLD)
        sl.setTextColor(muted)
        val sll = LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT)
        sll.setMargins(0, 0, dp(ctx, 10), 0)
        row.addView(sl, sll)
        for (k in 0 until 4) {
            val c = TextView(ctx)
            c.text = if (k < chipLabels.size) chipLabels[k] else mins[k].toString()
            c.textSize = 10.5f
            c.setTypeface(Typeface.DEFAULT_BOLD)
            c.gravity = Gravity.CENTER
            val g = GradientDrawable()
            g.cornerRadius = dp(ctx, 12).toFloat()
            c.background = g
            c.setPadding(dp(ctx, 11), dp(ctx, 7), dp(ctx, 11), dp(ctx, 7))
            val cl = LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT)
            cl.setMargins(dp(ctx, 3), 0, dp(ctx, 3), 0)
            row.addView(c, cl)
            chips.add(c)
        }
        fun paintChips() {
            for (j in 0 until 4) {
                (chips[j].background as GradientDrawable).setColor(if (j == sel) dark else grey)
                chips[j].setTextColor(if (j == sel) Color.WHITE else Color.parseColor("#444444"))
            }
        }
        paintChips()
        for (k in 0 until 4) {
            chips[k].setOnClickListener {
                sel = k
                paintChips()
            }
        }
        val rl = LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT)
        rl.topMargin = dp(ctx, 18)
        card.addView(row, rl)

        fun button(text: String, bgc: Int, fg: Int): TextView {
            val t = TextView(ctx)
            t.text = text
            t.textSize = 13f
            t.setTypeface(Typeface.DEFAULT_BOLD)
            t.setTextColor(fg)
            t.gravity = Gravity.CENTER
            val g = GradientDrawable()
            g.setColor(bgc)
            g.cornerRadius = dp(ctx, 16).toFloat()
            t.background = g
            return t
        }
        val btns = LinearLayout(ctx)
        btns.orientation = LinearLayout.HORIZONTAL
        val snooze = button(x.getString("lSnooze") ?: "SNOOZE", lime, limeInk)
        val dismiss = button(x.getString("lDismiss") ?: "DISMISS", dark, Color.WHITE)
        val b1 = LinearLayout.LayoutParams(0, dp(ctx, 52), 1f)
        b1.setMargins(0, 0, dp(ctx, 5), 0)
        val b2 = LinearLayout.LayoutParams(0, dp(ctx, 52), 1f)
        b2.setMargins(dp(ctx, 5), 0, 0, 0)
        btns.addView(snooze, b1)
        btns.addView(dismiss, b2)
        val bl = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT)
        bl.topMargin = dp(ctx, 14)
        card.addView(btns, bl)

        val open = TextView(ctx)
        open.text = x.getString("lOpen") ?: "OPEN SABAAR"
        open.setTextColor(muted)
        open.setTypeface(Typeface.DEFAULT_BOLD)
        open.textSize = 10.5f
        open.gravity = Gravity.CENTER
        open.setPadding(dp(ctx, 12), dp(ctx, 10), dp(ctx, 12), dp(ctx, 4))
        val ol = LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT)
        ol.topMargin = dp(ctx, 4)
        card.addView(open, ol)

        val cardLp = FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM)
        cardLp.setMargins(dp(ctx, 14), 0, dp(ctx, 14), dp(ctx, 30))
        root.addView(card, cardLp)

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
        if (Build.VERSION.SDK_INT >= 31) {
            try {
                lp.flags = lp.flags or WindowManager.LayoutParams.FLAG_BLUR_BEHIND
                lp.blurBehindRadius = 40
            } catch (e: Exception) { }
        }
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
