package `in`.hisplit.app

/**
 * A minimal read of a bank SMS, just enough for the live popup and the
 * budget nudge while the app is not running. The full parser lives in Dart
 * (lib/sms/sms_parser.dart) and is authoritative: the app recomputes today's
 * spend from the ledger every time it opens.
 */
data class QuickTxn(val amountPaise: Long, val isDebit: Boolean, val payee: String?, val bank: String?)

object QuickParse {
    private val I = setOf(RegexOption.IGNORE_CASE)
    private val otp = Regex("""\b(otp|one[- ]time password|verification code)\b""", I)
    private val completed = Regex("""\b(debited|credited|spent|sent rs|received rs)\b""", I)
    private val skip = Regex("""has requested|collect request|is due on|due date|will be debited|auto-?pay (?:is )?scheduled|\b(failed|declined|unsuccessful|reversed)\b|pre-?approved|\boffer\b|apply now""", I)
    private val amount = Regex("""(?:rs\.?|inr|₹)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)""", I)
    private val amountBy = Regex("""(?:debited|credited)\s+by\s+(?:rs\.?|inr|₹)?\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)""", I)
    private val balanceContext = Regex("""(bal|balance|limit|avl|available)[^0-9]{0,12}$""", I)
    private val debitVerb = Regex("""\b(debited|spent|sent|paid|withdrawn|purchase|debit|transferred from|txn of)\b""", I)
    private val creditVerb = Regex("""\b(credited|received|deposited|refund(?:ed)?|added)\b""", I)
    /** Money the user moves to themselves or to their card bill is not spending. */
    private val notSpend = Regex("""own (?:a/c|acct|account)|self[- ]transfer|\bto self\b|\bto\s+(?:your\s+)?(?:a/c|acct|account)\s*(?:no\.?)?\s*[x*.]*\s*\d{3,6}|\bcred\b|credit ?card|\bcc (?:bill|payment)""", I)

    private const val NAME = """[a-z0-9][a-z0-9 &.'*_@\-]{1,40}?"""
    private const val END = """\s*(?=\bon\b|\bref|\brrn\b|\bupi\b|\bvia\b|\bavl\b|\bif\b|\bnot\b|\.\s|\.$|\n|;|,|$)"""
    private val payees = listOf(
        Regex("""\b(?:trf\s+)?to\s+(?:vpa\s+)?(?!your\b|own\b|a/c|acct|account)($NAME)$END""", I),
        Regex("""\bat\s+($NAME)$END""", I),
        Regex(""";\s*($NAME)\s+credited""", I),
    )
    private val banks = linkedMapOf(
        "HDFC" to "HDFC", "ICICI" to "ICICI", "SBI" to "SBI", "AXIS" to "Axis", "KOTAK" to "Kotak", "YESB" to "Yes Bank",
        "IDFC" to "IDFC First", "PNB" to "PNB", "BOB" to "Bank of Baroda", "INDUS" to "IndusInd", "PAYTM" to "Paytm",
    )

    fun parse(sender: String, body: String): QuickTxn? {
        if (otp.containsMatchIn(body) && !completed.containsMatchIn(body)) return null
        if (skip.containsMatchIn(body)) return null
        val paise = findAmount(body) ?: return null
        val d = debitVerb.find(body)?.range?.first
        val c = creditVerb.find(body)?.range?.first
        val isDebit = when {
            d == null && c == null -> return null
            c == null -> true
            d == null -> false
            else -> d < c
        }
        if (isDebit && notSpend.containsMatchIn(body)) return null
        val payee = if (isDebit) payees.firstNotNullOfOrNull { it.find(body)?.groupValues?.get(1)?.trim() }?.let(::pretty) else null
        val upper = sender.uppercase()
        val bank = banks.entries.firstOrNull { upper.contains(it.key) }?.value
        return QuickTxn(paise, isDebit, payee, bank)
    }

    private fun findAmount(text: String): Long? {
        val matches = (amountBy.findAll(text) + amount.findAll(text)).sortedBy { it.range.first }
        for (m in matches) {
            val before = text.substring(maxOf(0, m.range.first - 20), m.range.first)
            if (balanceContext.containsMatchIn(before)) continue
            val v = m.groupValues[1].replace(",", "").toDoubleOrNull() ?: continue
            return Math.round(v * 100)
        }
        return null
    }

    private fun pretty(raw: String): String? {
        var s = raw
        if (s.contains('@')) s = s.substringBefore('@').replace(Regex("""[._\-\d]+"""), " ")
        s = s.replace(Regex("""\s+"""), " ").trim().trimEnd('.', '-', '*', '\'')
        if (s.isEmpty()) return null
        val shouting = s == s.uppercase() || s == s.lowercase()
        return if (!shouting) s else s.split(' ').joinToString(" ", transform = ::titleWord)
    }

    private val keepUpper = setOf("IRCTC", "ATM", "LIC", "ACT", "UPI", "IKEA")

    /** Same rule as the Dart parser: acronyms like PVR, KFC, HPCL stay upper case. */
    private fun titleWord(w: String): String {
        if (w.isEmpty()) return w
        val upper = w.uppercase()
        if (upper in keepUpper || (w.length <= 5 && upper.none { it in "AEIOUY" })) return upper
        return upper.first() + w.substring(1).lowercase()
    }
}
