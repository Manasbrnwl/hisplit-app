package `in`.hisplit.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log

/**
 * A notification for a payment that just landed, with **Split** and **Mine**
 * on it.
 *
 * It exists for the moment the overlay cannot: "display over other apps" is
 * off, the OEM refused the window, or the popup timed out while the phone
 * was in a pocket. Before this, those cases left the user with nothing at
 * all. It also gives the decision a second life — the popup is gone in 15
 * seconds, the notification waits in the shade.
 *
 * **Mine** is answered without opening the app: the choice is parked in
 * [PopupDecisions] and written to the ledger on the next sync.
 */
object PaymentNotification {
    private const val CHANNEL = "payments"
    const val ID = 100

    const val ACTION_MINE = "in.hisplit.app.MINE"
    const val EXTRA_SENDER = "sms_sender"
    const val EXTRA_DATE = "sms_date"
    const val EXTRA_NOTIFICATION = "notification_id"

    fun show(ctx: Context, txn: QuickTxn, sender: String, date: Long) {
        if (!Nudges.allowed(ctx)) {
            Log.i(SmsReceiver.TAG, "no payment notification: notifications are off")
            return
        }
        val nm = ctx.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26 && nm.getNotificationChannel(CHANNEL) == null) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, "Payments", NotificationManager.IMPORTANCE_DEFAULT).apply {
                    description = "A payment landed, with Split and Mine"
                    setShowBadge(false)
                },
            )
        }

        // Answered on the popup before this ran: do not ask twice.
        if (PopupDecisions.isAnswered(ctx, sender, date)) {
            Log.i(SmsReceiver.TAG, "already answered on the popup, no notification")
            return
        }
        val id = idFor(date)

        val open = PendingIntent.getActivity(
            ctx, id,
            Intent(ctx, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                putExtra("hisplit_action", "split")
                putExtra(EXTRA_SENDER, sender)
                putExtra(EXTRA_DATE, date)
            },
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val mine = PendingIntent.getBroadcast(
            ctx, id + 500,
            Intent(ctx, PaymentActionReceiver::class.java).apply {
                action = ACTION_MINE
                putExtra(EXTRA_SENDER, sender)
                putExtra(EXTRA_DATE, date)
                putExtra(EXTRA_NOTIFICATION, id)
            },
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

        val category = PopupDecisions.categoryFor(ctx, sender, date) ?: Categories.guess(ctx, txn.payee)
        val title = txn.payee?.let { "${BudgetTracker.inr(txn.amountPaise)} to $it" }
            ?: "${BudgetTracker.inr(txn.amountPaise)} paid"

        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(ctx, CHANNEL) else @Suppress("DEPRECATION") Notification.Builder(ctx)
        val n = builder
            .setSmallIcon(android.R.drawable.ic_menu_send)
            .setContentTitle(title)
            .setContentText("${Categories.label(ctx, category)} · was this shared?")
            .setContentIntent(open)
            .setAutoCancel(true)
            .addAction(Notification.Action.Builder(null, "Split", open).build())
            .addAction(Notification.Action.Builder(null, "Mine", mine).build())
            .build()
        nm.notify(id, n)
        Log.i(SmsReceiver.TAG, "payment notification shown")
    }

    fun cancel(ctx: Context, id: Int) = ctx.getSystemService(NotificationManager::class.java).cancel(id)

    /** One notification per payment, so two payments never answer for each other. */
    fun idFor(date: Long): Int = ID + (date % 1000).toInt()

    fun cancelFor(ctx: Context, date: Long) = cancel(ctx, idFor(date))
}

/**
 * Handles **Mine** from the notification. Parks the decision and clears the
 * notification; the ledger is updated on the next sync, because only Dart
 * can write to it.
 */
class PaymentActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != PaymentNotification.ACTION_MINE) return
        val sender = intent.getStringExtra(PaymentNotification.EXTRA_SENDER) ?: return
        val date = intent.getLongExtra(PaymentNotification.EXTRA_DATE, 0L)
        PopupDecisions.record(context, sender, date, mine = true)
        PopupDecisions.markAnswered(context, sender, date)
        PaymentNotification.cancel(context, intent.getIntExtra(PaymentNotification.EXTRA_NOTIFICATION, PaymentNotification.ID))
        PaymentOverlay.dismiss(context)
        Log.i(SmsReceiver.TAG, "payment kept as mine from the notification")
    }
}
