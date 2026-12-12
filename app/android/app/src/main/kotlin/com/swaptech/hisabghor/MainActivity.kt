package com.swaptech.hisabghor

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.database.Cursor
import android.net.Uri
import android.os.Build
import android.provider.ContactsContract
import android.provider.Settings
import android.provider.Telephony
import android.telephony.SmsManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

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
// FlutterFragmentActivity — local_auth (ফিঙ্গারপ্রিন্ট আনলক) এর জন্য লাগে।
class MainActivity : FlutterFragmentActivity() {
    private val channelName = "hisabghor/sms"
    private val installChannelName = "hisabghor/install"
    private val permChannelName = "hisabghor/permissions"
    private val contactsChannelName = "hisabghor/contacts"
    private val contactPickRequestCode = 9003
    private var pendingContactResult: MethodChannel.Result? = null
    private val contactsPermRequestCode = 9004
    private var pendingContactsListResult: MethodChannel.Result? = null
    private val permRequestCode = 9001
    private val genericPermRequestCode = 9002
    private var pendingPermResult: MethodChannel.Result? = null
    private var pendingGenericPermResult: MethodChannel.Result? = null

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

        // --- ইন-অ্যাপ আপডেটের ইনস্টল চ্যানেল — "hisabghor/install"।
        // ota_update প্লাগইন সরানো হয়েছে: ওটা FileProvider ম্যানিফেস্টে
        // না থাকায় ডাউনলোডের পর getUriForFile() ক্র্যাশ করত (অ্যাপ
        // বন্ধ হয়ে যেত, ইনস্টলের পর্দা আসত না)। এখন নিজের কোড:
        // ডাউনলোড Dart-এ (HttpClient), ইনস্টল intent এখানে — সব
        // try/catch-এর ভেতরে, তাই নীরবে মরবে না।
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, installChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // Android 8+ — "অজানা অ্যাপ ইনস্টল" চালু আছে কি না।
                    // API 26-এর নিচে এমন সেটিং নেই — সবসময় true।
                    "canInstall" -> {
                        val ok = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            packageManager.canRequestPackageInstalls()
                        } else {
                            true
                        }
                        result.success(ok)
                    }
                    // "অজানা অ্যাপ ইনস্টল"-এর সিস্টেম সেটিংস খোলো।
                    "openInstallSettings" -> {
                        try {
                            val intent = Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName")
                            )
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("SETTINGS_FAILED", e.message, null)
                        }
                    }
                    // ডাউনলোড করা APK রাখার পথ (অ্যাপের external files)।
                    "apkFilePath" -> {
                        val dir = getExternalFilesDir("updates")
                        dir?.mkdirs()
                        result.success(File(dir, "hisab-ghor.apk").absolutePath)
                    }
                    // ডাউনলোড করা APK-র ইনস্টল intent চালাও।
                    // true = intent শুরু হয়েছে; false = শুরু হয়নি
                    // (ফাইল নেই বা intent ছোড়া যায়নি)।
                    "installApk" -> {
                        val path = call.argument<String>("path") ?: ""
                        try {
                            val file = File(path)
                            if (!file.exists()) {
                                result.success(false)
                            } else {
                                val uri = FileProvider.getUriForFile(
                                    this,
                                    "$packageName.hisabghor_fileprovider",
                                    file
                                )
                                val intent = Intent(Intent.ACTION_INSTALL_PACKAGE).apply {
                                    data = uri
                                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                startActivity(intent)
                                result.success(true)
                            }
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        // --- সাধারণ রানটাইম পারমিশন চ্যানেল — "hisabghor/permissions"।
        // শুরুর পারমিশন স্ক্রিন + Settings-এর "পারমিশন" থেকে ব্যবহৃত হয়।
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, permChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasPermissions" -> {
                        val perms = call.argument<List<String>>("permissions")
                            ?: emptyList()
                        result.success(perms.all { hasPermission(it) })
                    }
                    "requestPermissions" -> {
                        val wanted = call.argument<List<String>>("permissions")
                            ?: emptyList()
                        val missing = wanted.filter { !hasPermission(it) }
                        if (missing.isEmpty()) {
                            result.success(true)
                        } else {
                            pendingGenericPermResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                missing.toTypedArray(),
                                genericPermRequestCode
                            )
                        }
                    }
                    // ছবি/গ্যালারির পারমিশন Android সংস্করণ অনুযায়ী
                    // (13+ এ READ_MEDIA_IMAGES, তার নিচে READ_EXTERNAL_STORAGE)।
                    "photoPermission" -> {
                        result.success(
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                Manifest.permission.READ_MEDIA_IMAGES
                            } else {
                                Manifest.permission.READ_EXTERNAL_STORAGE
                            }
                        )
                    }
                    // অ্যাপের সিস্টেম সেটিংস পাতা খোলো (পারমিশন বদলাতে)।
                    "openAppSettings" -> {
                        try {
                            val intent = Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:$packageName")
                            )
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("SETTINGS_FAILED", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        // --- কন্টাক্ট বাছাই চ্যানেল — "hisabghor/contacts"।
        // সিস্টেম কন্টাক্ট পিকার (ACTION_PICK): ব্যবহারকারী নিজে
        // একজনকে বাছেন, তাই READ_CONTACTS পারমিশন লাগে না।
        // বাছা কন্টাক্টের নাম + প্রথম নম্বর Dart-এ ফেরে; বাতিল
        // করলে null (ফর্মে কিছু বদলায় না)।
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, contactsChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickContact" -> {
                        if (pendingContactResult != null) {
                            result.success(null)
                        } else {
                            try {
                                pendingContactResult = result
                                val intent = Intent(
                                    Intent.ACTION_PICK,
                                    ContactsContract.CommonDataKinds.Phone.CONTENT_URI
                                )
                                @Suppress("DEPRECATION")
                                startActivityForResult(intent, contactPickRequestCode)
                            } catch (e: Exception) {
                                pendingContactResult = null
                                result.success(null)
                            }
                        }
                    }
                    // সব কন্টাক্টের তালিকা — একসাথে অনেক কাস্টমার
                    // যোগের জন্য। এখানে READ_CONTACTS অনুমতি লাগে;
                    // না থাকলে সিস্টেমের কাছে চাওয়া হয়, না দিলে
                    // ফাঁকা তালিকা ফেরে (অ্যাপ আটকায় না)।
                    "listContacts" -> {
                        if (hasPermission(Manifest.permission.READ_CONTACTS)) {
                            result.success(queryAllContacts())
                        } else if (pendingContactsListResult != null) {
                            result.success(emptyList<Map<String, String>>())
                        } else {
                            pendingContactsListResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.READ_CONTACTS),
                                contactsPermRequestCode
                            )
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /// ফোনের সব কন্টাক্টের নাম + নম্বর (Phone টেবিল থেকে)।
    /// পরিষ্কার/ছাঁটাই Dart-এর দিকে হয়।
    private fun queryAllContacts(): List<Map<String, String>> {
        val out = mutableListOf<Map<String, String>>()
        try {
            contentResolver.query(
                ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
                arrayOf(
                    ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                    ContactsContract.CommonDataKinds.Phone.NUMBER
                ),
                null, null,
                ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME + " ASC"
            )?.use { cursor ->
                while (cursor.moveToNext()) {
                    val name = cursor.getString(0) ?: ""
                    val phone = cursor.getString(1) ?: ""
                    if (phone.isNotEmpty()) {
                        out.add(mapOf("name" to name, "phone" to phone))
                    }
                }
            }
        } catch (e: Exception) {
            return emptyList()
        }
        return out
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != contactPickRequestCode) return
        val result = pendingContactResult
        pendingContactResult = null
        if (result == null) return
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        try {
            var name = ""
            var phone = ""
            contentResolver.query(
                uri,
                arrayOf(
                    ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                    ContactsContract.CommonDataKinds.Phone.NUMBER
                ),
                null, null, null
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    name = cursor.getString(0) ?: ""
                    phone = cursor.getString(1) ?: ""
                }
            }
            if (name.isEmpty() && phone.isEmpty()) {
                result.success(null)
            } else {
                result.success(mapOf("name" to name, "phone" to phone))
            }
        } catch (e: Exception) {
            result.success(null)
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
        } else if (requestCode == genericPermRequestCode) {
            val granted = grantResults.isNotEmpty() &&
                grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            pendingGenericPermResult?.success(granted)
            pendingGenericPermResult = null
        } else if (requestCode == contactsPermRequestCode) {
            val granted = grantResults.isNotEmpty() &&
                grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            pendingContactsListResult?.success(
                if (granted) queryAllContacts()
                else emptyList<Map<String, String>>()
            )
            pendingContactsListResult = null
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
