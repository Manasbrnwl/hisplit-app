package `in`.hisplit.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony

/**
 * Receives incoming SMS. Only bank-style sender IDs are kept; multi-part
 * messages are joined. Each message is queued for Flutter and, if the app is
 * open, also streamed live. Duplicates are dropped on the Dart side by hash.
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
        }
    }
}
