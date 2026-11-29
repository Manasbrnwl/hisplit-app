package `in`.hisplit.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony
import android.util.Log

/**
 * Receives incoming SMS. Only bank-style sender IDs are kept; multi-part
 * messages are joined. Each message is queued for Flutter and, if the app is
 * open, also streamed live. Duplicates are dropped on the Dart side by hash.
 *
 * When the app is in the background, a debit also updates today's running
 * spend (for the budget nudge) and shows the live popup over other apps.
 */
class SmsReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        val parts = Telephony.Sms.Intents.getMessagesFromIntent(intent) ?: return
        parts.groupBy { it.originatingAddress ?: "" }.forEach { (address, group) ->
            if (!SmsFilter.isLikelyBank(address)) return@forEach
            val body = group.joinToString("") { it.messageBody ?: "" }
            val date = group.first().timestampMillis
            SmsStore.append(context, address, body, date)
            SmsEvents.emit(address, body, date)
            // Decisions only (no message text), so a bug report can say why a popup didn't show.
            Log.i(TAG, "bank sms from $address, app in foreground=${MainActivity.inForeground}")
            if (!MainActivity.inForeground) handleInBackground(context, address, body, date)
        }
    }

    private fun handleInBackground(context: Context, address: String, body: String, date: Long) {
        val txn = QuickParse.parse(address, body)
        if (txn == null || !txn.isDebit) {
            Log.i(TAG, "no popup: ${if (txn == null) "not a payment" else "money in"}")
            return
        }
        BudgetTracker.addSpend(context, txn.amountPaise)
        val enabled = BudgetTracker.popupsEnabled(context)
        val min = BudgetTracker.popupMinPaise(context)
        val allowed = PaymentOverlay.canShow(context)
        Log.i(TAG, "debit ${txn.amountPaise}p, popups=$enabled min=${min}p overlayAllowed=$allowed")
        if (!enabled || txn.amountPaise < min) return
        // The popup and the notification ask the same question, so only one
        // of them asks it. The overlay goes first when it can; the
        // notification is what is left when it cannot, or when the popup
        // closed without an answer.
        if (allowed) {
            PaymentOverlay.show(context, txn, address, date)
        } else {
            Log.i(TAG, "overlay not permitted, notifying instead")
            PaymentNotification.show(context, txn, address, date)
        }
    }

    companion object {
        const val TAG = "Hisplit"
    }
}
