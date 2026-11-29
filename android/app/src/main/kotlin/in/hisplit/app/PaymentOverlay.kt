package `in`.hisplit.app

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.LayerDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.util.Log
import android.view.WindowManager
import android.view.animation.PathInterpolator
import android.widget.FrameLayout
import android.widget.HorizontalScrollView
import android.widget.LinearLayout
import android.widget.TextView

/**
 * The live popup: a dark sheet that slides up over whatever app is open the
 * moment a payment SMS lands. Native, so it works while Flutter is not running.
 * Visual spec matches lib/features/payment_popup/live_payment_sheet.dart.
 */
object PaymentOverlay {
    private val main = Handler(Looper.getMainLooper())
    private var current: View? = null
    private val enter = PathInterpolator(0.32f, 0.72f, 0f, 1f)
    private val exit = PathInterpolator(0.23f, 1f, 0.32f, 1f)

    fun canShow(ctx: Context): Boolean = Build.VERSION.SDK_INT < 23 || Settings.canDrawOverlays(ctx)

    /**
     * ColorOS and several other skins refuse an overlay started from the
     * background even with "display over other apps" granted: the gate is a
     * separate "auto launch" setting the system does not expose to apps. So
     * it cannot be read, only observed failing, and that is worth telling
     * the user rather than letting them think the feature is broken.
     */
    private const val BLOCKED_AT = "overlay_blocked_at"

    fun noteBlocked(ctx: Context) = ctx.getSharedPreferences("hisplit_alerts", Context.MODE_PRIVATE)
        .edit().putLong(BLOCKED_AT, System.currentTimeMillis()).apply()

    fun noteWorked(ctx: Context) = ctx.getSharedPreferences("hisplit_alerts", Context.MODE_PRIVATE)
        .edit().remove(BLOCKED_AT).apply()

    fun blockedAt(ctx: Context): Long =
        ctx.getSharedPreferences("hisplit_alerts", Context.MODE_PRIVATE).getLong(BLOCKED_AT, 0L)

    fun show(ctx: Context, txn: QuickTxn, sender: String, date: Long) = main.post { showNow(ctx.applicationContext, txn, sender, date) }

    @SuppressLint("ClickableViewAccessibility")
    private fun showNow(ctx: Context, txn: QuickTxn, sender: String, date: Long) {
        if (!canShow(ctx)) {
            Log.w(SmsReceiver.TAG, "popup blocked: display over other apps is off")
            PaymentNotification.show(ctx, txn, sender, date)
            return
        }
        dismiss(ctx, animate = false)
        val wm = ctx.getSystemService(WindowManager::class.java)
        fun dp(v: Float) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, ctx.resources.displayMetrics)
        fun dpi(v: Float) = dp(v).toInt()

        val budget = BudgetTracker.budget(ctx)
        val spent = BudgetTracker.spentToday(ctx)
        val overBy = spent - budget

        val card = LinearLayout(ctx).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dpi(18f), dpi(12f), dpi(18f), dpi(16f))
            val base = GradientDrawable().apply { setColor(0xFF121216.toInt()); cornerRadius = dp(34f) }
            val glow = GradientDrawable().apply {
                gradientType = GradientDrawable.RADIAL_GRADIENT
                colors = intArrayOf(0xBFFF7A1A.toInt(), 0x2EFF7A1A, 0x00FF7A1A)
                gradientRadius = dp(230f)
                setGradientCenter(0.5f, 0f)
                cornerRadius = dp(34f)
            }
            background = LayerDrawable(arrayOf(base, glow))
            elevation = dp(24f)
            clipToOutline = true
        }

        fun text(s: String, sizeSp: Float, color: Int, bold: Boolean = false) = TextView(ctx).apply {
            text = s
            setTextSize(TypedValue.COMPLEX_UNIT_SP, sizeSp)
            setTextColor(color)
            typeface = Typeface.create("sans-serif", if (bold) Typeface.BOLD else Typeface.NORMAL)
            gravity = Gravity.CENTER
            includeFontPadding = false
        }
        fun pill(s: String, bg: Int, fg: Int, stroke: Int? = null) = text(s, 12.5f, fg).apply {
            setPadding(dpi(12f), dpi(6f), dpi(12f), dpi(6f))
            background = GradientDrawable().apply { setColor(bg); cornerRadius = dp(20f); stroke?.let { setStroke(dpi(1f), it) } }
        }
        fun button(label: String, bg: Int, fg: Int, stroke: Int?, onTap: () -> Unit) = text(label, 16f, fg, bold = true).apply {
            minHeight = dpi(54f)
            background = GradientDrawable().apply { setColor(bg); cornerRadius = dp(18f); stroke?.let { setStroke(dpi(1f), it) } }
            isClickable = true
            setOnClickListener { onTap() }
            setOnTouchListener { v, e ->
                when (e.action) {
                    MotionEvent.ACTION_DOWN -> v.animate().scaleX(0.97f).scaleY(0.97f).setDuration(120).start()
                    MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> v.animate().scaleX(1f).scaleY(1f).setDuration(160).start()
                }
                false
            }
        }
        fun lp(top: Float, full: Boolean = false) = LinearLayout.LayoutParams(
            if (full) LinearLayout.LayoutParams.MATCH_PARENT else LinearLayout.LayoutParams.WRAP_CONTENT,
            LinearLayout.LayoutParams.WRAP_CONTENT,
        ).apply { topMargin = dpi(top) }

        val white = Color.WHITE
        val dim = 0xA8FFFFFF.toInt()

        card.addView(View(ctx).apply {
            background = GradientDrawable().apply { setColor(0x40FFFFFF); cornerRadius = dp(4f) }
        }, LinearLayout.LayoutParams(dpi(36f), dpi(4f)))
        card.addView(pill("Detected from your ${txn.bank ?: "bank"} SMS", 0x1AFFFFFF, white, 0x24FFFFFF), lp(16f))
        card.addView(text(txn.payee?.let { "You paid $it" } ?: "You just paid", 16f, dim), lp(16f))
        card.addView(text(BudgetTracker.inr(txn.amountPaise), 48f, white, bold = true).apply { letterSpacing = -0.03f }, lp(4f))
        if (overBy > 0) card.addView(pill("${BudgetTracker.inr(overBy)} over today's budget", 0x2EFF5B2E, 0xFFFFA07F.toInt()), lp(10f))

        // Category picker. The detected one starts selected, so the common
        // case is "glance and move on" and only a wrong guess costs a tap.
        // The choice is recorded the moment it is made, so swiping the popup
        // away afterwards still keeps it.
        var chosen = PopupDecisions.categoryFor(ctx, sender, date) ?: Categories.guess(ctx, txn.payee)
        val chips = linkedMapOf<String, TextView>()
        fun paintChips() = chips.forEach { (id, v) ->
            val on = id == chosen
            v.background = GradientDrawable().apply {
                setColor(if (on) white else 0x14FFFFFF)
                cornerRadius = dp(18f)
                if (!on) setStroke(dpi(1f), 0x1FFFFFFF)
            }
            v.setTextColor(if (on) 0xFF0B0B0F.toInt() else white)
        }
        val categories = Categories.all(ctx)
        if (categories.size > 1) {
            val strip = LinearLayout(ctx).apply { orientation = LinearLayout.HORIZONTAL }
            for ((id, label) in categories) {
                val chip = text(label, 13f, white, bold = true).apply {
                    minHeight = dpi(40f)
                    minWidth = dpi(48f)
                    setPadding(dpi(14f), dpi(9f), dpi(14f), dpi(9f))
                    isClickable = true
                    setOnClickListener {
                        chosen = id
                        PopupDecisions.record(ctx, sender, date, category = id)
                        paintChips()
                    }
                }
                chips[id] = chip
                strip.addView(chip, LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                ).apply { rightMargin = dpi(8f) })
            }
            paintChips()
            card.addView(
                HorizontalScrollView(ctx).apply {
                    isHorizontalScrollBarEnabled = false
                    addView(strip)
                    // Opens on the selected chip rather than always at "Food".
                    post {
                        chips[chosen]?.let { scrollTo(maxOf(0, it.left - dpi(12f)), 0) }
                    }
                },
                lp(14f, full = true),
            )
        }

        card.addView(button("Split this bill", white, 0xFF0B0B0F.toInt(), null) {
            PopupDecisions.markAnswered(ctx, sender, date)
            PaymentNotification.cancelFor(ctx, date)
            openApp(ctx, "split", sender, date)
        }, lp(14f, full = true))
        card.addView(button("Keep as mine", 0x14FFFFFF, white, 0x1FFFFFFF) {
            // Records the choice rather than only closing the window: before
            // this, "Keep as mine" on the native popup was forgotten the
            // moment it was tapped.
            PopupDecisions.record(ctx, sender, date, mine = true)
            PopupDecisions.markAnswered(ctx, sender, date)
            PaymentNotification.cancelFor(ctx, date)
            dismiss(ctx)
        }, lp(8f, full = true))
        card.addView(text("Read on this phone. Never uploaded.", 12f, 0x8CFFFFFF.toInt()), lp(14f))

        val root = FrameLayout(ctx).apply {
            setPadding(dpi(8f), 0, dpi(8f), dpi(8f))
            addView(card, FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT))
            contentDescription = "New payment: ${BudgetTracker.inr(txn.amountPaise)}${txn.payee?.let { " to $it" } ?: ""}"
        }

        // Swipe down to dismiss; a quick flick is enough.
        var downY = 0f
        var downAt = 0L
        card.setOnTouchListener { v, e ->
            when (e.actionMasked) {
                MotionEvent.ACTION_DOWN -> { downY = e.rawY; downAt = e.eventTime; true }
                MotionEvent.ACTION_MOVE -> { v.translationY = maxOf(0f, e.rawY - downY); true }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    val dy = e.rawY - downY
                    val velocity = dy / maxOf(1L, e.eventTime - downAt)
                    if (dy > dp(80f) || velocity > 0.5f) dismiss(ctx) else v.animate().translationY(0f).setDuration(200).setInterpolator(exit).start()
                    true
                }
                else -> false
            }
        }

        val type = if (Build.VERSION.SDK_INT >= 26) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY else @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            type,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT,
        ).apply { gravity = Gravity.BOTTOM }

        try {
            wm.addView(root, params)
            Log.i(SmsReceiver.TAG, "popup shown")
        } catch (e: Exception) {
            // Some OEMs (ColorOS among them) refuse an overlay started from
            // the background even with the permission granted. That is the
            // case the notification exists for, so hand over rather than
            // leaving the payment unannounced.
            Log.w(SmsReceiver.TAG, "popup refused by the system: ${e.javaClass.simpleName}: ${e.message}")
            noteBlocked(ctx)
            PaymentNotification.show(ctx, txn, sender, date)
            return
        }
        noteWorked(ctx)
        current = root
        root.translationY = dp(420f)
        root.animate().translationY(0f).setDuration(480).setInterpolator(enter).start()
        main.postDelayed({ if (current === root) dismiss(ctx) }, 15_000)
        // A popup nobody answered is a payment nobody saw, so the question
        // moves to the notification, which waits in the shade. Answered, it
        // never appears.
        main.postDelayed({
            if (!PopupDecisions.isAnswered(ctx, sender, date)) {
                Log.i(SmsReceiver.TAG, "popup closed unanswered, notifying instead")
                PaymentNotification.show(ctx, txn, sender, date)
            }
        }, 15_500)
    }

    fun dismiss(ctx: Context, animate: Boolean = true) {
        val v = current ?: return
        current = null
        val wm = ctx.getSystemService(WindowManager::class.java)
        if (!animate) { runCatching { wm.removeView(v) }; return }
        v.animate().translationY(v.height.toFloat() + 40f).alpha(0.6f).setDuration(220).setInterpolator(exit)
            .withEndAction { runCatching { wm.removeView(v) } }.start()
    }

    private fun openApp(ctx: Context, action: String, sender: String, date: Long) {
        dismiss(ctx)
        ctx.startActivity(Intent(ctx, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            putExtra("hisplit_action", action)
            putExtra("sms_sender", sender)
            putExtra("sms_date", date)
        })
    }
}
