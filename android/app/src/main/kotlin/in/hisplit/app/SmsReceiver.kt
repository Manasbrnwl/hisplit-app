package `in`.hisplit.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony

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
            if (!MainActivity.inForeground) handleInBackground(context, address, body, date)
        }
    }

    private fun handleInBackground(context: Context, address: String, body: String, date: Long) {
        val txn = QuickParse.parse(address, body) ?: return
        if (!txn.isDebit) return
        BudgetTracker.addSpend(context, txn.amountPaise)
        if (BudgetTracker.popupsEnabled(context) && txn.amountPaise >= BudgetTracker.popupMinPaise(context)) {
            PaymentOverlay.show(context, txn, address, date)
        }
    }
}
