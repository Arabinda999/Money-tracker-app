package com.dhandiary.app

import android.Manifest
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Telephony
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// FlutterFragmentActivity is required by local_auth's BiometricPrompt.
class MainActivity : FlutterFragmentActivity() {
    private val screenSecurityChannel = "com.dhandiary.app/screen_security"
    private val smsChannel = "com.dhandiary.app/sms"
    private val widgetChannel = "com.dhandiary.app/widget"
    private val linksChannel = "com.dhandiary.app/links"
    private val appInfoChannel = "com.dhandiary.app/app_info"
    private val shareChannelName = "com.dhandiary.app/share"
    private val smsPermissionRequestCode = 4310
    private val receiveSmsPermissionRequestCode = 4311

    private var pendingSmsPermissionResult: MethodChannel.Result? = null
    private var pendingReceiveSmsPermissionResult: MethodChannel.Result? = null
    private var shareChannel: MethodChannel? = null

    /// Text shared into the app while it was not running. Consumed once by
    /// the Dart side (`getSharedText`), then cleared so it is never replayed.
    private var pendingSharedText: String? = null

    /// Installed build identity for Settings > About: package, version, build
    /// number and the SHA-256 of the signing certificate actually on the phone.
    @Suppress("DEPRECATION")
    private fun buildIdentity(): Map<String, Any> {
        var versionName = ""
        var versionCode = 0L
        var certSha256 = ""
        try {
            val pkg = packageName
            val pm = packageManager
            val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                pm.getPackageInfo(pkg, PackageManager.GET_SIGNING_CERTIFICATES)
            } else {
                pm.getPackageInfo(pkg, PackageManager.GET_SIGNATURES)
            }
            versionName = info.versionName ?: ""
            versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                info.longVersionCode
            } else {
                info.versionCode.toLong()
            }
            val signatures = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                val signingInfo = info.signingInfo
                if (signingInfo != null && signingInfo.hasMultipleSigners()) {
                    signingInfo.apkContentsSigners
                } else {
                    signingInfo?.signingCertificateHistory
                }
            } else {
                info.signatures
            }
            val first = signatures?.firstOrNull()
            if (first != null) {
                val digest = java.security.MessageDigest.getInstance("SHA-256")
                    .digest(first.toByteArray())
                certSha256 = digest.joinToString("") { "%02x".format(it) }
            }
        } catch (_: Exception) {
            // Return whatever was collected; the Dart side tolerates blanks.
        }
        val flavor = if (packageName.endsWith(".sideload")) "sideload" else "play"
        return mapOf(
            "packageName" to packageName,
            "versionName" to versionName,
            "versionCode" to versionCode,
            "certSha256" to certSha256,
            "flavor" to flavor
        )
    }

    /// True only when this build actually declares READ_SMS + RECEIVE_SMS.
    /// The Play flavor declares neither, so the UI hides inbox scanning and
    /// offers paste / share import instead.
    private fun hasInboxCapability(): Boolean {
        return try {
            val info = packageManager.getPackageInfo(
                packageName,
                android.content.pm.PackageManager.GET_PERMISSIONS
            )
            val requested = info.requestedPermissions?.toSet() ?: emptySet()
            requested.contains(Manifest.permission.READ_SMS) &&
                requested.contains(Manifest.permission.RECEIVE_SMS)
        } catch (_: Exception) {
            false
        }
    }

    /// ACTION_SEND text/plain only. Returns null for any other intent.
    private fun sharedTextFrom(intent: Intent?): String? {
        if (intent == null) return null
        if (intent.action != Intent.ACTION_SEND) return null
        val type = intent.type ?: return null
        if (!type.startsWith("text/")) return null
        val text = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim()
        return if (text.isNullOrEmpty()) null else text
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            screenSecurityChannel
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "setSecure" -> {
                    val enabled = call.arguments as? Boolean ?: false
                    if (enabled) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            smsChannel
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasPermission" -> result.success(hasSmsPermission())
                "hasInboxCapability" -> result.success(hasInboxCapability())
                "requestPermission" -> requestSmsPermission(result)
                "hasReceivePermission" -> result.success(hasReceiveSmsPermission())
                "requestReceivePermission" -> requestReceiveSmsPermission(result)
                "readMessages" -> {
                    val days = (call.arguments as? Number)?.toInt() ?: 30
                    readSmsMessages(days, result)
                }
                "readPendingMessages" -> readPendingMessages(result)
                "clearPendingMessages" -> clearPendingMessages(result)
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            widgetChannel
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "update" -> {
                    val payload = call.arguments as? String
                    if (payload == null) {
                        result.error(
                            "bad_args",
                            "Widget payload must be a JSON string",
                            null
                        )
                    } else {
                        // The provider owns this prefs file; it renders the
                        // last snapshot even when the Flutter engine is gone.
                        getSharedPreferences("money_widget", MODE_PRIVATE)
                            .edit()
                            .putString("data", payload)
                            .apply()
                        MoneyWidgetProvider.updateAll(this)
                        result.success(true)
                    }
                }
                "isSupported" -> result.success(true)
                "requestPin" -> result.success(requestWidgetPin())
                else -> result.notImplemented()
            }
        }
        // Open the published privacy policy (or any future https link) in the
        // user's browser. Only http(s) is accepted: no file:// or intent://.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            linksChannel
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "openUrl" -> {
                    val url = call.arguments as? String
                    if (url.isNullOrBlank() ||
                        (!url.startsWith("https://") && !url.startsWith("http://"))
                    ) {
                        result.error("bad_url", "Only http(s) URLs are allowed", null)
                    } else {
                        try {
                            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("no_handler", e.message, null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
        // Build identity for Settings > About.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            appInfoChannel
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getBuildIdentity" -> result.success(buildIdentity())
                else -> result.notImplemented()
            }
        }
        // Share-to-app: a bank/UPI text shared from another app. No SMS
        // permission is involved; the user chose exactly what to share.
        pendingSharedText = sharedTextFrom(intent) ?: pendingSharedText
        shareChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            shareChannelName
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "getSharedText" -> {
                        result.success(pendingSharedText)
                        pendingSharedText = null
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val text = sharedTextFrom(intent) ?: return
        pendingSharedText = text
        shareChannel?.invokeMethod("onSharedText", text)
    }

    /// Opens the launcher's "pin widget" prompt on Android 8+.
    ///
    /// Returns false when the launcher does not support pinning, so the Dart
    /// side can fall back to a hint instead of failing silently.
    private fun requestWidgetPin(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        val manager = AppWidgetManager.getInstance(this) ?: return false
        if (!manager.isRequestPinAppWidgetSupported) return false
        val provider = ComponentName(this, MoneyWidgetProvider::class.java)
        return manager.requestPinAppWidget(provider, null, null)
    }

    // ---------- SMS capture ----------

    private fun hasSmsPermission(): Boolean =
        checkSelfPermission(Manifest.permission.READ_SMS) ==
            PackageManager.PERMISSION_GRANTED

    private fun requestSmsPermission(result: MethodChannel.Result) {
        if (hasSmsPermission()) {
            result.success(true)
            return
        }
        if (pendingSmsPermissionResult != null) {
            result.error(
                "permission_pending",
                "Another SMS permission request is already in progress",
                null
            )
            return
        }
        pendingSmsPermissionResult = result
        requestPermissions(
            arrayOf(Manifest.permission.READ_SMS),
            smsPermissionRequestCode
        )
    }

    private fun hasReceiveSmsPermission(): Boolean =
        checkSelfPermission(Manifest.permission.RECEIVE_SMS) ==
            PackageManager.PERMISSION_GRANTED

    private fun requestReceiveSmsPermission(result: MethodChannel.Result) {
        if (hasReceiveSmsPermission()) {
            result.success(true)
            return
        }
        if (pendingReceiveSmsPermissionResult != null) {
            result.error(
                "permission_pending",
                "Another RECEIVE_SMS permission request is already in progress",
                null
            )
            return
        }
        pendingReceiveSmsPermissionResult = result
        requestPermissions(
            arrayOf(Manifest.permission.RECEIVE_SMS),
            receiveSmsPermissionRequestCode
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == smsPermissionRequestCode) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingSmsPermissionResult?.success(granted)
            pendingSmsPermissionResult = null
        } else if (requestCode == receiveSmsPermissionRequestCode) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingReceiveSmsPermissionResult?.success(granted)
            pendingReceiveSmsPermissionResult = null
        }
    }

    /// Reads the SMS inbox for the last [days] days, newest first.
    ///
    /// Only sender, body and timestamp are returned — nothing is written or
    /// sent. The Dart side parses candidates and asks the user to confirm
    /// before anything is stored in the local database.
    private fun readSmsMessages(days: Int, result: MethodChannel.Result) {
        if (!hasSmsPermission()) {
            result.error(
                "permission_denied",
                "READ_SMS permission has not been granted",
                null
            )
            return
        }
        try {
            val window = days.coerceIn(1, 365).toLong() * 24L * 60L * 60L * 1000L
            val cutoff = System.currentTimeMillis() - window
            val projection = arrayOf(
                Telephony.Sms._ID,
                Telephony.Sms.ADDRESS,
                Telephony.Sms.BODY,
                Telephony.Sms.DATE
            )
            val messages = ArrayList<Map<String, Any>>()
            contentResolver.query(
                Telephony.Sms.Inbox.CONTENT_URI,
                projection,
                "${Telephony.Sms.DATE} >= ?",
                arrayOf(cutoff.toString()),
                "${Telephony.Sms.DATE} DESC"
            )?.use { cursor ->
                val idIdx = cursor.getColumnIndexOrThrow(Telephony.Sms._ID)
                val addressIdx = cursor.getColumnIndexOrThrow(Telephony.Sms.ADDRESS)
                val bodyIdx = cursor.getColumnIndexOrThrow(Telephony.Sms.BODY)
                val dateIdx = cursor.getColumnIndexOrThrow(Telephony.Sms.DATE)
                // A hard cap keeps a huge inbox from stalling the UI thread.
                while (cursor.moveToNext() && messages.size < 2000) {
                    messages.add(
                        mapOf(
                            "id" to cursor.getLong(idIdx).toString(),
                            "sender" to (cursor.getString(addressIdx) ?: ""),
                            "body" to (cursor.getString(bodyIdx) ?: ""),
                            "dateMillis" to cursor.getLong(dateIdx)
                        )
                    )
                }
            }
            result.success(messages)
        } catch (e: SecurityException) {
            result.error("permission_denied", e.message, null)
        } catch (e: Exception) {
            result.error("sms_read_failed", e.message, null)
        }
    }

    /// Reads the native SMS queue populated by SmsReceiver.
    /// Returns messages as a list of maps with id, sender, body, dateMillis.
    ///
    /// Only the known fields are copied so a malformed or foreign entry can
    /// never leak a `JSONObject.NULL` (or an unexpected type) into the channel.
    private fun readPendingMessages(result: MethodChannel.Result) {
        val prefs = getSharedPreferences("com.dhandiary.app.sms_queue", MODE_PRIVATE)
        val json = prefs.getString("pending_messages_json", "[]") ?: "[]"
        try {
            val array = org.json.JSONArray(json)
            val messages = ArrayList<Map<String, Any>>()
            for (i in 0 until array.length()) {
                val obj = array.optJSONObject(i) ?: continue
                val id = obj.optString("id")
                val body = obj.optString("body")
                if (id.isEmpty() || body.isBlank()) continue
                messages.add(
                    mapOf(
                        "id" to id,
                        "sender" to obj.optString("sender"),
                        "body" to body,
                        "dateMillis" to obj.optLong("dateMillis", 0L)
                    )
                )
            }
            result.success(messages)
        } catch (e: Exception) {
            result.error("parse_failed", e.message, null)
        }
    }

    /// Clears the native SMS queue.
    private fun clearPendingMessages(result: MethodChannel.Result) {
        val prefs = getSharedPreferences("com.dhandiary.app.sms_queue", MODE_PRIVATE)
        prefs.edit().remove("pending_messages_json").apply()
        result.success(true)
    }

    override fun onDestroy() {
        // FLAG_SECURE is per-window, but clear it explicitly so a recreated
        // activity never inherits a stale protected state from a hot restart.
        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        pendingSmsPermissionResult?.error(
            "activity_destroyed",
            "The app closed before the permission result arrived",
            null
        )
        pendingSmsPermissionResult = null
        pendingReceiveSmsPermissionResult?.error(
            "activity_destroyed",
            "The app closed before the permission result arrived",
            null
        )
        pendingReceiveSmsPermissionResult = null
        super.onDestroy()
    }
}
