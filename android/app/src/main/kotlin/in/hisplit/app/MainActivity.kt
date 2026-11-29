package `in`.hisplit.app

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import android.provider.Telephony
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pendingPermission: MethodChannel.Result? = null
    private var pendingNotifications: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        captureLaunchAction(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        captureLaunchAction(intent)
    }

    override fun onResume() {
        super.onResume()
        inForeground = true
        PaymentOverlay.dismiss(this, animate = false)
    }

    override fun onPause() {
        inForeground = false
        super.onPause()
    }

    private fun captureLaunchAction(intent: Intent?) {
        val action = intent?.getStringExtra("hisplit_action") ?: return
        launchAction = mapOf(
            "action" to action,
            "sender" to (intent.getStringExtra("sms_sender") ?: ""),
            "date" to intent.getLongExtra("sms_date", 0L),
        )
        intent.removeExtra("hisplit_action")
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, "hisplit/sms").setMethodCallHandler { call, result ->
            when (call.method) {
                "hasPermission" -> result.success(hasSmsPermission())
                "requestPermission" -> requestSmsPermission(result)
                "readInbox" -> {
                    val since = call.argument<Number>("sinceMillis")?.toLong() ?: 0L
                    Thread {
                        val rows = runCatching { readInbox(since) }
                        runOnUiThread {
                            rows.fold({ result.success(it) }, { result.error("read_failed", it.message, null) })
                        }
                    }.start()
                }
                "drainPending" -> result.success(SmsStore.drain(this))
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, "hisplit/alerts").setMethodCallHandler { call, result ->
            when (call.method) {
                "canDrawOverlays" -> result.success(PaymentOverlay.canShow(this))
                "openOverlaySettings" -> {
                    startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")))
                    result.success(null)
                }
                "notificationsAllowed" -> result.success(Nudges.allowed(this))
                "overlayBlockedAt" -> result.success(PaymentOverlay.blockedAt(this))
                // Battery optimisation off: the OS won't defer the 11:59 pm alarm or
                // hold back the SMS receiver. (Asked for in Settings, not via the
                // restricted REQUEST_IGNORE_BATTERY_OPTIMIZATIONS permission.)
                "batteryUnrestricted" -> result.success(
                    Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
                        (getSystemService(POWER_SERVICE) as PowerManager).isIgnoringBatteryOptimizations(packageName),
                )
                // The app's own Settings page: OEMs (ColorOS, MIUI) keep "Battery usage"
                // and "Auto launch" there.
                "openAppSettings" -> {
                    startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
                    result.success(null)
                }
                "requestNotifications" -> requestNotifications(result)
                "syncBudget" -> {
                    BudgetTracker.sync(
                        this,
                        budget = (call.argument<Number>("budgetPaise") ?: 120_000).toLong(),
                        spent = (call.argument<Number>("spentTodayPaise") ?: 0).toLong(),
                        popups = call.argument<Boolean>("popupsEnabled") ?: true,
                        popupMin = (call.argument<Number>("popupMinPaise") ?: 20_000).toLong(),
                        nudges = call.argument<Boolean>("nudgesEnabled") ?: true,
                    )
                    result.success(null)
                }
                "syncCategories" -> {
                    // Dart owns categorisation; native only looks it up.
                    Categories.store(
                        this,
                        labels = org.json.JSONObject(call.argument<Map<String, Any?>>("labels") ?: emptyMap<String, Any?>()).toString(),
                        keywords = org.json.JSONObject(call.argument<Map<String, Any?>>("keywords") ?: emptyMap<String, Any?>()).toString(),
                    )
                    result.success(null)
                }
                "takeDecisions" -> result.success(PopupDecisions.take(this))
                "syncMonthWrap" -> {
                    // Dart composes the wrap because the plan lives there;
                    // the alarm fires whether or not the app is running.
                    MonthEnd.store(
                        this,
                        month = call.argument<String>("month") ?: "",
                        title = call.argument<String>("title") ?: "",
                        body = call.argument<String>("body") ?: "",
                    )
                    MonthEnd.schedule(this)
                    result.success(null)
                }
                "takeLaunchAction" -> {
                    result.success(launchAction)
                    launchAction = null
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, "hisplit/sms/events").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                SmsEvents.sink = events
            }

            override fun onCancel(arguments: Any?) {
                SmsEvents.sink = null
            }
        })
    }

    private fun hasSmsPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        return checkSelfPermission(Manifest.permission.READ_SMS) == PackageManager.PERMISSION_GRANTED &&
            checkSelfPermission(Manifest.permission.RECEIVE_SMS) == PackageManager.PERMISSION_GRANTED
    }

    private fun requestSmsPermission(result: MethodChannel.Result) {
        if (hasSmsPermission()) {
            result.success(true)
            return
        }
        pendingPermission?.success(false)
        pendingPermission = result
        requestPermissions(arrayOf(Manifest.permission.READ_SMS, Manifest.permission.RECEIVE_SMS), SMS_REQUEST)
    }

    private fun requestNotifications(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33 || Nudges.allowed(this)) {
            result.success(Nudges.allowed(this))
            return
        }
        pendingNotifications?.success(false)
        pendingNotifications = result
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIFY_REQUEST)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        val granted = grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED }
        when (requestCode) {
            SMS_REQUEST -> { pendingPermission?.success(granted); pendingPermission = null }
            NOTIFY_REQUEST -> { pendingNotifications?.success(granted); pendingNotifications = null }
        }
    }

    /** Bank-style messages since [sinceMillis], newest first. */
    private fun readInbox(sinceMillis: Long): List<Map<String, Any>> {
        val rows = mutableListOf<Map<String, Any>>()
        contentResolver.query(
            Telephony.Sms.Inbox.CONTENT_URI,
            arrayOf(Telephony.Sms.ADDRESS, Telephony.Sms.BODY, Telephony.Sms.DATE, Telephony.Sms.DATE_SENT),
            "${Telephony.Sms.DATE} >= ?",
            arrayOf(sinceMillis.toString()),
            "${Telephony.Sms.DATE} DESC",
        )?.use { c ->
            val a = c.getColumnIndexOrThrow(Telephony.Sms.ADDRESS)
            val b = c.getColumnIndexOrThrow(Telephony.Sms.BODY)
            val d = c.getColumnIndexOrThrow(Telephony.Sms.DATE)
            val ds = c.getColumnIndexOrThrow(Telephony.Sms.DATE_SENT)
            while (c.moveToNext() && rows.size < MAX_IMPORT) {
                val address = c.getString(a) ?: continue
                if (!SmsFilter.isLikelyBank(address)) continue
                // DATE_SENT is the PDU timestamp, which is what SmsReceiver
                // stores for a message that arrived live. Using DATE here
                // instead gave the same message two different timestamps and
                // so two different smsHashes -- a duplicate on re-import.
                // It is 0 on some carriers, hence the fallback.
                val sent = c.getLong(ds)
                rows.add(mapOf("address" to address, "body" to (c.getString(b) ?: ""), "date" to if (sent > 0) sent else c.getLong(d)))
            }
        }
        return rows
    }

    companion object {
        private const val SMS_REQUEST = 4821
        private const val NOTIFY_REQUEST = 4822
        private const val MAX_IMPORT = 5000

        @Volatile
        var inForeground = false

        /** Set when the live popup or a notification opens the app. */
        @Volatile
        var launchAction: Map<String, Any>? = null
    }
}
