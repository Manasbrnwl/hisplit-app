package `in`.hisplit.app

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/**
 * The spending categories, as Dart knows them.
 *
 * Nothing here is authored: `AlertsChannel.syncCategories` hands over the
 * labels and the merchant keywords from `SmsParser`, and this only looks
 * them up. A second keyword table written in Kotlin would drift away from
 * the Dart one inside a release.
 */
object Categories {
    private const val PREFS = "hisplit_alerts"
    private fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /** Shown when Dart has not synced yet — the parser's own fallback. */
    private const val FALLBACK_ID = "other"

    fun store(ctx: Context, labels: String, keywords: String) =
        prefs(ctx).edit().putString("cat_labels", labels).putString("cat_keywords", keywords).apply()

    /** id to label, in the order Dart sent them. */
    fun all(ctx: Context): List<Pair<String, String>> {
        val raw = prefs(ctx).getString("cat_labels", null) ?: return listOf(FALLBACK_ID to "Other")
        return runCatching {
            val o = JSONObject(raw)
            o.keys().asSequence().map { it to o.getString(it) }.toList()
        }.getOrElse { listOf(FALLBACK_ID to "Other") }
    }

    fun label(ctx: Context, id: String): String = all(ctx).firstOrNull { it.first == id }?.second ?: "Other"

    /**
     * The category Dart would assign this payee, by the same substring scan
     * as `SmsParser.categorise`. Returns [FALLBACK_ID] when nothing matches,
     * which is what Dart does too.
     */
    fun guess(ctx: Context, payee: String?): String {
        if (payee.isNullOrBlank()) return FALLBACK_ID
        val raw = prefs(ctx).getString("cat_keywords", null) ?: return FALLBACK_ID
        val haystack = " ${payee.lowercase()} "
        return runCatching {
            val o = JSONObject(raw)
            for (id in o.keys()) {
                val words = o.getJSONArray(id)
                for (i in 0 until words.length()) {
                    if (haystack.contains(words.getString(i))) return id
                }
            }
            FALLBACK_ID
        }.getOrElse { FALLBACK_ID }
    }
}

/**
 * Choices made on the popup or its notification while Flutter is not
 * running.
 *
 * Native cannot write to the ledger — Drift lives in Dart — so a decision is
 * parked against the message that caused it and applied on the next sync.
 * Keyed by sender and timestamp, which is what `LedgerRepository.findBySms`
 * looks a row up by.
 */
object PopupDecisions {
    private const val PREFS = "hisplit_alerts"
    private const val KEY = "popup_decisions"
    private const val MAX = 50 // a backlog this long means the app has not opened in weeks

    private fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun load(ctx: Context): JSONArray =
        runCatching { JSONArray(prefs(ctx).getString(KEY, "[]")) }.getOrElse { JSONArray() }

    private fun save(ctx: Context, arr: JSONArray) = prefs(ctx).edit().putString(KEY, arr.toString()).apply()

    /**
     * Records a choice, merging into any existing one for the same message:
     * picking a category and then tapping "Mine" must leave both set.
     */
    @Synchronized
    fun record(ctx: Context, sender: String, date: Long, category: String? = null, mine: Boolean? = null) {
        val arr = load(ctx)
        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            if (o.optString("sender") == sender && o.optLong("date") == date) {
                category?.let { o.put("category", it) }
                mine?.let { o.put("mine", it) }
                save(ctx, arr)
                return
            }
        }
        val o = JSONObject().put("sender", sender).put("date", date)
        category?.let { o.put("category", it) }
        mine?.let { o.put("mine", it) }
        arr.put(o)
        // Drop the oldest rather than growing without bound.
        val trimmed = if (arr.length() <= MAX) arr else JSONArray().also {
            for (i in arr.length() - MAX until arr.length()) it.put(arr.get(i))
        }
        save(ctx, trimmed)
    }

    /**
     * The user has answered for this payment, by whichever route. The popup
     * and the notification ask the same question, so the first answer closes
     * it and the other one must not ask again.
     */
    @Synchronized
    fun markAnswered(ctx: Context, sender: String, date: Long) {
        prefs(ctx).edit().putString("answered", "$sender|$date").apply()
    }

    fun isAnswered(ctx: Context, sender: String, date: Long): Boolean =
        prefs(ctx).getString("answered", null) == "$sender|$date"

    /** What the user chose for this message so far, if anything. */
    fun categoryFor(ctx: Context, sender: String, date: Long): String? {
        val arr = load(ctx)
        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            if (o.optString("sender") == sender && o.optLong("date") == date) {
                return o.optString("category").ifEmpty { null }
            }
        }
        return null
    }

    /** Hands everything to Dart and clears it; Dart owns them from here. */
    @Synchronized
    fun take(ctx: Context): List<Map<String, Any?>> {
        val arr = load(ctx)
        if (arr.length() == 0) return emptyList()
        val out = ArrayList<Map<String, Any?>>(arr.length())
        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            out.add(
                mapOf(
                    "sender" to o.optString("sender"),
                    "date" to o.optLong("date"),
                    "category" to o.optString("category").ifEmpty { null },
                    "mine" to o.optBoolean("mine", false),
                )
            )
        }
        save(ctx, JSONArray())
        return out
    }
}
