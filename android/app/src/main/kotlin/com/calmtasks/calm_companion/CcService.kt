package com.calmtasks.calm_companion

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/**
 * Build 15: keeps cc running so your phone can reach it any time, with a
 * quiet notification (Android requires one). No wake locks: when the device
 * sleeps deeply, cc answers again as soon as it wakes.
 */
class CcService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val n = notification(this)
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(ID, n)
        }
        CcEngine.get(this)
        return START_STICKY
    }

    companion object {
        private const val ID = 15
        private const val CHANNEL = "cc-background"
        const val EXTRA_UPDATE = "cc.update"
        private const val PREFS = "cc"

        /** A downloaded update's build, shown in the notification. */
        var updateReady: Int? = null

        fun wanted(c: Context): Boolean =
            c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean("background", true)

        fun setWanted(c: Context, on: Boolean) {
            c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putBoolean("background", on).apply()
        }

        fun start(c: Context) {
            val i = Intent(c, CcService::class.java)
            try {
                if (Build.VERSION.SDK_INT >= 26) c.startForegroundService(i) else c.startService(i)
            } catch (_: Exception) {
                // Android said no (e.g. started from the background): the
                // screen starts it next time it opens.
            }
        }

        private fun notification(c: Context): Notification {
            val nm = c.getSystemService(NotificationManager::class.java)
            if (Build.VERSION.SDK_INT >= 26 && nm.getNotificationChannel(CHANNEL) == null) {
                nm.createNotificationChannel(
                    NotificationChannel(CHANNEL, "Running in the background", NotificationManager.IMPORTANCE_MIN)
                        .apply { setShowBadge(false) }
                )
            }
            val build = updateReady
            val open = Intent(c, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                .putExtra(EXTRA_UPDATE, build != null)
            val tap = PendingIntent.getActivity(
                c, 0, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c, CHANNEL)
            else @Suppress("DEPRECATION") Notification.Builder(c)
            return b.setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(if (build != null) "Calm Companion update ready" else "Calm Companion")
                .setContentText(
                    if (build != null) "Build $build is downloaded: tap to install"
                    else "Ready for your phone"
                )
                .setContentIntent(tap)
                .setOngoing(true)
                .setShowWhen(false)
                .build()
        }
    }
}

/** Build 15: start again after the device restarts or cc updates itself. */
class BootReceiver : android.content.BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        if (CcService.wanted(c)) CcService.start(c)
    }
}
