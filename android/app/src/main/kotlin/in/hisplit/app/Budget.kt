package `in`.hisplit.app

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import java.text.NumberFormat
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/**
 * Today's spend and the user's alert settings, kept natively so the SMS
 * receiver and the evening alarm can act while the app is not running.
 * The app overwrites these with ledger-accurate values whenever it opens.
 */
object BudgetTracker {
    private const val PREFS = "hisplit"
    private fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    fun dayKey(at: Date): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(at)
    fun today(): String = dayKey(Date())

    fun budget(ctx: Context): Long = prefs(ctx).getLong("budget_paise", 120_000L)
    fun popupsEnabled(ctx: Context) = prefs(ctx).getBoolean("popups_enabled", true)
    fun popupMinPaise(ctx: Context) = prefs(ctx).getLong("popup_min_paise", 20_000L)
    fun nudgesEnabled(ctx: Context) = prefs(ctx).getBoolean("nudges_enabled", true)

    /** What was spent on [day] (yyyy-MM-dd), if that's the day the running total is for. */
    fun spentOn(ctx: Context, day: String): Long {
        val p = prefs(ctx)
        return if (p.getString("spent_day", null) == day) p.getLong("spent_paise", 0L) else 0L
    }

    fun spentToday(ctx: Context): Long {
        val p = prefs(ctx)
        return if (p.getString("spent_day", null) == today()) p.getLong("spent_paise", 0L) else 0L
    }

    /** From the app: settings plus the ledger's true spend for today. */
    fun sync(ctx: Context, budget: Long, spent: Long, popups: Boolean, popupMin: Long, nudges: Boolean) {
        prefs(ctx).edit()
            .putLong("budget_paise", budget)
            .putBoolean("popups_enabled", popups)
            .putLong("popup_min_paise", popupMin)
            .putBoolean("nudges_enabled", nudges)
            .apply()
        setSpent(ctx, spent)
        EveningAlarm.schedule(ctx)
    }

    /** From the SMS receiver: a best-effort running total until the app corrects it. */
    fun addSpend(ctx: Context, paise: Long) {
        setSpent(ctx, spentToday(ctx) + paise)
    }

    private fun setSpent(ctx: Context, spent: Long) {
        prefs(ctx).edit().putString("spent_day", today()).putLong("spent_paise", spent).apply()
        val budget = budget(ctx)
        val alreadyTold = prefs(ctx).getString("over_notified_day", null) == today()
        // Over budget but not yet told today (e.g. notifications were off at the
        // moment of crossing): tell once, and only count it as told if it showed.
        if (spent > budget && !alreadyTold && nudgesEnabled(ctx)) {
            val shown = Nudges.show(
                ctx, id = 1,
                title = "You've crossed today's ${inr(budget)} budget",
                body = "${inr(spent)} spent so far. Splitting a shared bill brings it back down.",
            )
            if (shown) prefs(ctx).edit().putString("over_notified_day", today()).apply()
        }
    }

    fun inr(paise: Long): String = "₹" + NumberFormat.getIntegerInstance(Locale("en", "IN")).format(paise / 100)
}

object Nudges {
    private const val CHANNEL = "budget"

    fun allowed(ctx: Context): Boolean =
        Build.VERSION.SDK_INT < 33 || ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    /** Returns whether the notification was posted. */
    fun show(ctx: Context, id: Int, title: String, body: String): Boolean {
        if (!allowed(ctx)) return false
        val nm = ctx.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26 && nm.getNotificationChannel(CHANNEL) == null) {
            nm.createNotificationChannel(NotificationChannel(CHANNEL, "Daily budget", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "A nudge when you cross your daily budget, and a note when you stay under it"
            })
        }
        val open = PendingIntent.getActivity(
            ctx, id, Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= 26) android.app.Notification.Builder(ctx, CHANNEL) else android.app.Notification.Builder(ctx)
        val n = builder
            .setSmallIcon(R.drawable.ic_stat_hisplit)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(android.app.Notification.BigTextStyle().bigText(body))
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        nm.notify(id, n)
        return true
    }
}

/**
 * 11:59 pm each day: a short note if the user stayed under budget. Inexact (no
 * exact-alarm permission), so it can land after midnight: the alarm carries the
 * day it is for, and the receiver reports that day.
 */
object EveningAlarm {
    const val EXTRA_DAY = "day"

    fun schedule(ctx: Context) {
        val am = ctx.getSystemService(AlarmManager::class.java)
        val next = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 23); set(Calendar.MINUTE, 59); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
            if (timeInMillis <= System.currentTimeMillis()) add(Calendar.DAY_OF_YEAR, 1)
        }
        val intent = Intent(ctx, EveningReceiver::class.java).putExtra(EXTRA_DAY, BudgetTracker.dayKey(next.time))
        val pi = PendingIntent.getBroadcast(ctx, 21, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        // A 10-minute window ending at 11:59 (the shortest Android honours without the
        // exact-alarm permission). Plain inexact alarms got a ~1 h window and slipped past midnight.
        val window = 10 * 60 * 1000L
        am.setWindow(AlarmManager.RTC_WAKEUP, next.timeInMillis - window, window, pi)
    }
}

class EveningReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val day = intent.getStringExtra(EveningAlarm.EXTRA_DAY) ?: BudgetTracker.today()
        val late = day != BudgetTracker.today()
        // Landed after midnight: still about that day. Hours late (phone off): skip it.
        val stale = late && Calendar.getInstance().get(Calendar.HOUR_OF_DAY) >= 3
        val spent = BudgetTracker.spentOn(context, day)
        val budget = BudgetTracker.budget(context)
        if (!stale && BudgetTracker.nudgesEnabled(context) && spent in 1..budget) {
            Nudges.show(
                context, id = 2,
                title = if (late) "You stayed under budget yesterday" else "You stayed under budget today",
                body = "${BudgetTracker.inr(spent)} of ${BudgetTracker.inr(budget)} spent, ${BudgetTracker.inr(budget - spent)} to spare.",
            )
        }
        EveningAlarm.schedule(context)
    }
}

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED) return
        EveningAlarm.schedule(context)
        MonthEnd.schedule(context)
    }
}

/**
 * The month-end wrap: a single notification on the 1st reporting how the month
 * that just ended went.
 *
 * People judge a stretch of time by its end (peak-end rule), so this is the
 * screen the next month's habit is built on. The text is composed in Dart,
 * where the plan lives, and parked here: the alarm fires whether or not the
 * app is running.
 */
object MonthEnd {
    private const val PREFS = "hisplit_alerts"
    private fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun monthKey(at: Date): String = SimpleDateFormat("yyyy-MM", Locale.US).format(at)

    /** Stores the wrap Dart composed for [month] ("2026-11"). */
    fun store(ctx: Context, month: String, title: String, body: String) {
        prefs(ctx).edit().putString("wrap_month", month).putString("wrap_title", title).putString("wrap_body", body).apply()
    }

    fun storedMonth(ctx: Context): String? = prefs(ctx).getString("wrap_month", null)
    fun storedTitle(ctx: Context): String? = prefs(ctx).getString("wrap_title", null)
    fun storedBody(ctx: Context): String? = prefs(ctx).getString("wrap_body", null)

    /** Marks a month's wrap as delivered, so it is never shown twice. */
    fun markShown(ctx: Context, month: String) = prefs(ctx).edit().putString("wrap_shown", month).apply()
    fun alreadyShown(ctx: Context, month: String) = prefs(ctx).getString("wrap_shown", null) == month

    /** 9 am on the 1st of next month. Inexact: a wrap is not time-critical. */
    fun schedule(ctx: Context) {
        val am = ctx.getSystemService(AlarmManager::class.java)
        val next = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 9); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
            set(Calendar.DAY_OF_MONTH, 1)
            if (timeInMillis <= System.currentTimeMillis()) add(Calendar.MONTH, 1)
        }
        val pi = PendingIntent.getBroadcast(
            ctx, 22, Intent(ctx, MonthEndReceiver::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val window = 60 * 60 * 1000L
        am.setWindow(AlarmManager.RTC_WAKEUP, next.timeInMillis, window, pi)
    }
}

class MonthEndReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // The month that just ended is the one the stored wrap is about.
        val ended = Calendar.getInstance().apply { add(Calendar.MONTH, -1) }.let { MonthEnd.monthKey(it.time) }
        val title = MonthEnd.storedTitle(context)
        val body = MonthEnd.storedBody(context)
        if (BudgetTracker.nudgesEnabled(context) &&
            MonthEnd.storedMonth(context) == ended &&
            !MonthEnd.alreadyShown(context, ended) &&
            title != null && body != null
        ) {
            if (Nudges.show(context, id = 3, title = title, body = body)) MonthEnd.markShown(context, ended)
        }
        MonthEnd.schedule(context)
    }
}
