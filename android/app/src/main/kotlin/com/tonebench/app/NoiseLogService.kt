package com.tonebench.app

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
 * Keeps the microphone available while a noise log runs with the screen off.
 * It records nothing itself: the app measures, and this shows that it does.
 */
class NoiseLogService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        createChannels(this, intent?.getStringExtra(EXTRA_TITLE).orEmpty())
        val notification = build(
            this,
            CHANNEL_RUNNING,
            intent?.getStringExtra(EXTRA_TITLE).orEmpty(),
            intent?.getStringExtra(EXTRA_TEXT).orEmpty(),
            ongoing = true,
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            startForeground(ID_RUNNING, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE)
        } else {
            startForeground(ID_RUNNING, notification)
        }
        // Without the app there is nothing to measure, so do not come back alone.
        return START_NOT_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        stopSelf()
        super.onTaskRemoved(rootIntent)
    }

    companion object {
        private const val CHANNEL_RUNNING = "noise_log"
        private const val CHANNEL_ALERT = "noise_alert"
        private const val EXTRA_TITLE = "title"
        private const val EXTRA_TEXT = "text"
        private const val ID_RUNNING = 1
        private const val ID_ALERT = 2

        fun start(context: Context, title: String, text: String) {
            val intent = Intent(context, NoiseLogService::class.java)
                .putExtra(EXTRA_TITLE, title)
                .putExtra(EXTRA_TEXT, text)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, NoiseLogService::class.java))
        }

        fun alert(context: Context, title: String, text: String) {
            createChannels(context, title)
            manager(context).notify(ID_ALERT, build(context, CHANNEL_ALERT, title, text, ongoing = false))
        }

        private fun manager(context: Context) =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        private fun createChannels(context: Context, name: String) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val label = name.ifBlank { "ToneBench" }
            val manager = manager(context)
            if (manager.getNotificationChannel(CHANNEL_RUNNING) == null) {
                manager.createNotificationChannel(
                    NotificationChannel(CHANNEL_RUNNING, label, NotificationManager.IMPORTANCE_LOW),
                )
            }
            if (manager.getNotificationChannel(CHANNEL_ALERT) == null) {
                manager.createNotificationChannel(
                    NotificationChannel(CHANNEL_ALERT, label, NotificationManager.IMPORTANCE_HIGH).apply {
                        // A sound would be measured as noise.
                        setSound(null, null)
                        enableVibration(true)
                    },
                )
            }
        }

        private fun build(
            context: Context,
            channel: String,
            title: String,
            text: String,
            ongoing: Boolean,
        ): Notification {
            val open = PendingIntent.getActivity(
                context,
                0,
                Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, channel)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context)
            }
            return builder
                .setSmallIcon(R.drawable.ic_stat_noise)
                .setContentTitle(title)
                .setContentText(text)
                .setContentIntent(open)
                .setOngoing(ongoing)
                .setAutoCancel(!ongoing)
                .build()
        }
    }
}
