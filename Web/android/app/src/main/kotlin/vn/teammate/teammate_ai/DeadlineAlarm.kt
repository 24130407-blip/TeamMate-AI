package vn.teammate.teammate_ai

import android.Manifest
import android.app.*
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build

/** One local reminder for the next deadline, rescheduled from each dashboard snapshot. */
class DeadlineAlarm : BroadcastReceiver() {
    companion object {
        fun schedule(context: Context, at: Long?) {
            val manager = context.getSystemService(AlarmManager::class.java)
            val pending = PendingIntent.getBroadcast(context, 91, Intent(context, DeadlineAlarm::class.java),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            val prefs = context.getSharedPreferences("next_deadline",Context.MODE_PRIVATE)
            if (at == null || at <= System.currentTimeMillis()) {
                manager.cancel(pending)
                prefs.edit().clear().apply()
                return
            }
            prefs.edit().putLong("at",at).apply()
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        val prefs = context.getSharedPreferences("next_deadline",Context.MODE_PRIVATE)
        val at = prefs.getLong("at",0)
        if (at <= 0 || System.currentTimeMillis() < at - 60000) return
        prefs.edit().clear().apply()
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return
        val manager = context.getSystemService(NotificationManager::class.java)
        val channel = "deadlines"
        if (Build.VERSION.SDK_INT >= 26) manager.createNotificationChannel(
            NotificationChannel(channel, "Hạn chót", NotificationManager.IMPORTANCE_DEFAULT))
        val tap = PendingIntent.getActivity(context,91,Intent(context,MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),PendingIntent.FLAG_IMMUTABLE)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, channel)
            else @Suppress("DEPRECATION") Notification.Builder(context)
        manager.notify(102, builder.setSmallIcon(R.drawable.ic_deadline).setContentTitle("TeamMate AI · Nhắc lịch")
            .setContentText("Mở ứng dụng để kiểm tra nhiệm vụ sắp đến hạn.")
            .setContentIntent(tap).setAutoCancel(true).build())
    }
}
