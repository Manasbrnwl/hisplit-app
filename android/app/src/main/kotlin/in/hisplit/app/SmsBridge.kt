package `in`.hisplit.app

import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel
import org.json.JSONObject
import java.io.File

/** Personal texts come from phone numbers; bank alerts come from sender IDs like "VM-HDFCBK". */
object SmsFilter {
    fun isLikelyBank(address: String?): Boolean = !address.isNullOrBlank() && address.any { it.isLetter() }
}

/**
 * Messages that arrive while the app is not running wait here (app-private
 * storage, never uploaded) until Flutter drains them on the next launch.
 */
object SmsStore {
    private const val FILE = "pending_sms.jsonl"
    private const val MAX_PENDING = 2000

    @Synchronized
    fun append(context: Context, address: String, body: String, date: Long) {
        val file = File(context.filesDir, FILE)
        if (file.exists() && file.length() > 0 && file.readLines().size >= MAX_PENDING) return
        val line = JSONObject().put("address", address).put("body", body).put("date", date).toString()
        file.appendText(line + "\n")
    }

    @Synchronized
    fun drain(context: Context): List<Map<String, Any>> {
        val file = File(context.filesDir, FILE)
        if (!file.exists()) return emptyList()
        val rows = file.readLines().filter { it.isNotBlank() }.mapNotNull { line ->
            runCatching {
                val o = JSONObject(line)
                mapOf<String, Any>("address" to o.getString("address"), "body" to o.getString("body"), "date" to o.getLong("date"))
            }.getOrNull()
        }
        file.delete()
        return rows
    }
}

/** Live stream to Flutter while the app is open. */
object SmsEvents {
    @Volatile
    var sink: EventChannel.EventSink? = null
    private val main = Handler(Looper.getMainLooper())

    fun emit(address: String, body: String, date: Long) {
        val s = sink ?: return
        main.post { s.success(mapOf("address" to address, "body" to body, "date" to date)) }
    }
}
