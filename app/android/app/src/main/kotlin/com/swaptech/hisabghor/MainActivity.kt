package com.swaptech.hisabghor

import android.Manifest
import android.content.pm.PackageManager
import android.database.Cursor
import android.net.Uri
import android.provider.Telephony
import android.telephony.SmsManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// নেটিভ SMS চ্যানেল — "hisabghor/sms"।
/// pub.dev-এর SMS প্লাগইনগুলো (another_telephony, flutter_sms,
/// sms_advanced) পুরনো AGP buildscript নিয়ে আসে, যা এই প্রজেক্টের
/// AGP 9.5.0 / Gradle 9.5.0-এ চলে না; তাই ছোট চ্যানেলটি অ্যাপের
/// নিজের Android মডিউলেই লেখা — কোনো থার্ড-পার্টি Android কোড নেই।
/// ব্যবহার: শুধু ব্যবহারকারী Settings-এ চালু করলে তবেই ডাকা হয়।
/// - hasSmsPermission: READ_SMS + SEND_SMS দুটোই আছে কি না
/// - requestSmsPermissions: তিনটি SMS পারমিশন একসাথে চায়
/// - queryInbox {sinceMs}: ওই সময়ের পরের ইনবক্স SMS (id, address, body, date)
/// - sendSms {phone, body}: SmsManager দিয়ে সরাসরি পাঠায় (লম্বা
///   মেসেজ multipart-এ ভাগ করে)
class MainActivity : FlutterActivity() {
    private val channelName = "hisabghor/sms"
    private val permRequestCode = 9001
    private var pendingPermResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasSmsPermission" -> {
                        result.success(
                            hasPermission(Manifest.permission.READ_SMS) &&
                                hasPermission(Manifest.permission.SEND_SMS)
                        )
                    }
                    "requestSmsPermissions" -> {
                        if (hasPermission(Manifest.permission.READ_SMS) &&
                            hasPermission(Manifest.permission.SEND_SMS)
                        ) {
                            result.success(true)
                        } else {
                            pendingPermResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(
                                    Manifest.permission.READ_SMS,
                                    Manifest.permission.RECEIVE_SMS,
                                    Manifest.permission.SEND_SMS
                                ),
                                permRequestCode
                            )
                        }
                    }
                    "queryInbox" -> {
                        val since = (call.argument<Number>("sinceMs")?.toLong()) ?: 0L
                        try {
                            result.success(queryInbox(since))
                        } catch (e: Exception) {
                            result.error("QUERY_FAILED", e.message, null)
                        }
                    }
                    "sendSms" -> {
                        val phone = call.argument<String>("phone") ?: ""
                        val body = call.argument<String>("body") ?: ""
                        try {
                            val smsManager =
                                if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.S) {
                                    getSystemService(SmsManager::class.java)
                                } else {
                                    @Suppress("DEPRECATION")
                                    SmsManager.getDefault()
                                }
                            val parts = smsManager.divideMessage(body)
                            if (parts.size <= 1) {
                                smsManager.sendTextMessage(phone, null, body, null, null)
                            } else {
                                smsManager.sendMultipartTextMessage(phone, null, parts, null, null)
                            }
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("SEND_FAILED", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun hasPermission(perm: String) =
        ContextCompat.checkSelfPermission(this, perm) == PackageManager.PERMISSION_GRANTED

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == permRequestCode) {
            val granted = grantResults.isNotEmpty() &&
                grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            pendingPermResult?.success(granted)
            pendingPermResult = null
        }
    }

    /// ইনবক্স SMS পড়া — শুধু sinceMs-এর পরেরগুলো, নতুন আগে।
    /// READ_SMS না থাকলে SecurityException ছোড়ে (Dart-এ ধরা হয়)।
    private fun queryInbox(sinceMs: Long): List<Map<String, Any>> {
        val out = mutableListOf<Map<String, Any>>()
        val uri: Uri = Telephony.Sms.Inbox.CONTENT_URI
        val cursor: Cursor? = contentResolver.query(
            uri,
            arrayOf(
                Telephony.Sms._ID,
                Telephony.Sms.ADDRESS,
                Telephony.Sms.BODY,
                Telephony.Sms.DATE
            ),
            "${Telephony.Sms.DATE} >= ?",
            arrayOf(sinceMs.toString()),
            "${Telephony.Sms.DATE} DESC"
        )
        cursor?.use {
            val idIdx = it.getColumnIndexOrThrow(Telephony.Sms._ID)
            val addrIdx = it.getColumnIndexOrThrow(Telephony.Sms.ADDRESS)
            val bodyIdx = it.getColumnIndexOrThrow(Telephony.Sms.BODY)
            val dateIdx = it.getColumnIndexOrThrow(Telephony.Sms.DATE)
            while (it.moveToNext()) {
                out.add(
                    mapOf(
                        "id" to it.getLong(idIdx),
                        "address" to (it.getString(addrIdx) ?: ""),
                        "body" to (it.getString(bodyIdx) ?: ""),
                        "date" to it.getLong(dateIdx)
                    )
                )
            }
        }
        return out
    }
}
