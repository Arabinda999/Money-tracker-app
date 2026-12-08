package `in`.arabinda.arabinda_money

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony
import android.telephony.SmsMessage
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject

/// BroadcastReceiver that captures incoming SMS and stores them in a
/// native SharedPreferences queue for the Dart side to drain later.
///
/// This runs even when the app is not open. The queue is capped and
/// de-duplicated by SMS _ID so we never grow without bound.
///
/// The receiver is registered in AndroidManifest.xml with RECEIVE_SMS
/// permission (signature|privileged on modern Android; the app only
/// receives SMS it has permission to read).
class SmsReceiver : BroadcastReceiver() {

    companion object {
        private const val PREFS_NAME = "com.dhandiary.app.sms_queue"
        private const val KEY_MESSAGES = "pending_messages_json"
        private const val MAX_MESSAGES = 200
        private const val TAG = "ArabindaSmsReceiver"
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return

        val bundle = intent.extras ?: return
        val pdus = bundle.get("pdus") as? Array<Any> ?: return

        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val existingJson = prefs.getString(KEY_MESSAGES, "[]")
        val existingList = mutableListOf<Map<String, Any>>()

        try {
            // Parse existing queue
            val array = JSONArray(existingJson)
            for (i in 0 until array.length()) {
                val obj = array.getJSONObject(i)
                val map = mutableMapOf<String, Any>()
                val names = obj.names()
                if (names != null) {
                    for (j in 0 until names.length()) {
                        val key = names.getString(j)
                        map[key] = obj.get(key)
                    }
                    existingList.add(map)
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "Failed to parse existing SMS queue, starting fresh", e)
            existingList.clear()
        }

        // Track existing IDs for dedup (defensive: drop malformed entries)
        val existingIds = mutableSetOf<String>()
        existingList.forEach { entry ->
            (entry["id"] as? String)?.let { existingIds.add(it) }
        }

        var added = 0

        for (pdu in pdus) {
            val msg = SmsMessage.createFromPdu(pdu as ByteArray)
            val sender = msg.originatingAddress ?: ""
            val body = msg.messageBody ?: ""
            val dateMillis = msg.timestampMillis

            if (body.trim().isEmpty()) continue

            // Dedup by sender+body+timestamp hash
            val dedupKey = "$sender|$body|$dateMillis"
            if (existingIds.contains(dedupKey)) continue

            existingIds.add(dedupKey)
            existingList.add(mapOf(
                "id" to dedupKey,
                "sender" to sender,
                "body" to body,
                "dateMillis" to dateMillis
            ))
            added++
        }

        // Cap to newest MAX_MESSAGES
        if (existingList.size > MAX_MESSAGES) {
            existingList.sortByDescending { (it["dateMillis"] as? Number)?.toLong() ?: 0L }
            while (existingList.size > MAX_MESSAGES) {
                existingList.removeAt(existingList.size - 1)
            }
        }

        if (added > 0) {
            // Write back as JSON
            val array = JSONArray()
            for (item in existingList) {
                val obj = JSONObject()
                item.forEach { (k, v) -> obj.put(k, v) }
                array.put(obj)
            }
            prefs.edit().putString(KEY_MESSAGES, array.toString()).apply()
            Log.d(TAG, "Queued ${existingList.size} SMS messages (added $added)")
        }
    }
}
