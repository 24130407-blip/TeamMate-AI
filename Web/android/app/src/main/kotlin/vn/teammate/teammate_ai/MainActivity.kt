package vn.teammate.teammate_ai

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val voice = VoiceNotes(this)
    private val channelId = "deadlines"
    private val chatFiles = ChatFiles(this)
    private var pendingReminder: Pair<String, Int>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        voice.register(flutterEngine.dartExecutor.binaryMessenger)
        chatFiles.register(flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vn.teammate/reminders")
            .setMethodCallHandler { call, result ->
                if (call.method == "schedule") {
                    DeadlineAlarm.schedule(this, call.argument<Number>("at")?.toLong())
                    result.success(null)
                    return@setMethodCallHandler
                }
                if (call.method != "deadline") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val uid = call.argument<String>("uid")
                val day = call.argument<String>("day")
                val count = call.argument<Int>("count")
                if (uid != null && day != null && count != null && count > 0) {
                    remind("$uid:$day", count)
                }
                result.success(null)
            }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (!chatFiles.onActivityResult(requestCode, resultCode, data?.data)) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun onStop() {
        voice.close()
        super.onStop()
    }

    private fun remind(key: String, count: Int) {
        val history = getSharedPreferences("deadlines", MODE_PRIVATE)
        if (history.getBoolean(key, false)) return
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            if (!history.getBoolean("asked", false)) {
                history.edit().putBoolean("asked", true).apply()
                pendingReminder = key to count
                requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 71)
            }
            return
        }
        val manager = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(channelId, "Hạn chót", NotificationManager.IMPORTANCE_DEFAULT)
            )
        }
        val app = Intent(this, MainActivity::class.java)
        val tap = PendingIntent.getActivity(this, 0, app, PendingIntent.FLAG_IMMUTABLE)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, channelId)
            else @Suppress("DEPRECATION") Notification.Builder(this)
        manager.notify(101, builder
            .setSmallIcon(R.drawable.ic_deadline)
            .setContentTitle("Hạn chót sắp đến")
            .setContentText("Bạn có $count nhiệm vụ đến hạn trong 24 giờ tới.")
            .setContentIntent(tap)
            .setAutoCancel(true)
            .build())
        history.edit().putBoolean(key, true).apply()
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, results: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, results)
        if (requestCode == 75) {
            voice.permission(results.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            return
        }
        if (requestCode != 71) return
        val reminder = pendingReminder
        pendingReminder = null
        if (reminder != null && results.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
            remind(reminder.first, reminder.second)
        }
    }
}
