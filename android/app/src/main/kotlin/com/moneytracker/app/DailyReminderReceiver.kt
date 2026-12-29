package com.moneytracker.app

import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZonedDateTime

class DailyReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val now = ZonedDateTime.now()
        val settings = preferences(context)
        if (intent.action == FIRE) {
            val scheduled = intent.getLongExtra(TRIGGER, 0)
            if (scheduled == 0L || scheduled != settings.getLong(TRIGGER, 0)) return
            val scheduledDay = Instant.ofEpochMilli(scheduled).atZone(now.zone).toLocalDate()
            scheduleNext(context, now)
            if (scheduledDay == now.toLocalDate() &&
                settings.getString(SKIP_DAY, null) != scheduledDay.toString()
            ) {
                showReminder(context)
            }
        } else {
            scheduleNext(context, now)
        }
    }

    companion object {
        private const val FIRE = "com.moneytracker.app.DAILY_REMINDER"
        private const val TRIGGER = "trigger"
        private const val TIMES = "times"
        private const val SKIP_DAY = "skip_day"
        private const val NOTIFICATION_ID = 8888

        private fun preferences(context: Context) =
            context.getSharedPreferences("yotro_daily_reminders", Context.MODE_PRIVATE)

        fun replace(context: Context, times: List<String>, skipDay: String?) {
            preferences(context).edit()
                .putStringSet(TIMES, times.toSet())
                .putString(SKIP_DAY, skipDay)
                .apply()
            if (times.isEmpty() || skipDay == LocalDate.now().toString()) {
                context.getSystemService(NotificationManager::class.java).cancel(NOTIFICATION_ID)
            }
            scheduleNext(context, ZonedDateTime.now())
        }

        @SuppressLint("ScheduleExactAlarm")
        private fun scheduleNext(context: Context, now: ZonedDateTime) {
            val settings = preferences(context)
            val alarms = context.getSystemService(AlarmManager::class.java)
            val intent = Intent(context, DailyReminderReceiver::class.java).setAction(FIRE)
            val flags = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            val next = nextReminder(
                settings.getStringSet(TIMES, emptySet()).orEmpty(),
                now,
                settings.getString(SKIP_DAY, null)
            )
            val trigger = next?.toInstant()?.toEpochMilli() ?: 0
            settings.edit().putLong(TRIGGER, trigger).apply()
            val alarm = PendingIntent.getBroadcast(context, NOTIFICATION_ID, intent.putExtra(TRIGGER, trigger), flags)
            if (next == null) {
                alarms.cancel(alarm)
                alarm.cancel()
                return
            }

            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarms.canScheduleExactAlarms()) {
                try {
                    alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, trigger, alarm)
                    return
                } catch (_: SecurityException) {
                    // Exact access may have changed since the capability check.
                }
            }
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, trigger, alarm)
        }

        internal fun nextReminder(
            times: Set<String>,
            now: ZonedDateTime,
            skipDay: String?
        ): ZonedDateTime? {
            val today = now.toLocalDate()
            return times.mapNotNull { time ->
                runCatching { LocalTime.parse(time) }.getOrNull()?.let { slot ->
                    val candidate = today.atTime(slot).atZone(now.zone)
                    if (skipDay == today.toString() || !candidate.isAfter(now)) {
                        today.plusDays(1).atTime(slot).atZone(now.zone)
                    } else {
                        candidate
                    }
                }
            }.minOrNull()
        }

        @Suppress("DEPRECATION")
        private fun showReminder(context: Context) {
            val notifications = context.getSystemService(NotificationManager::class.java)
            if (!notifications.areNotificationsEnabled()) return
            val openApp = PendingIntent.getActivity(
                context, NOTIFICATION_ID,
                Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                // The existing Flutter notification service creates this channel.
                Notification.Builder(context, "yotro_daily_reminder")
            } else {
                Notification.Builder(context).setPriority(Notification.PRIORITY_HIGH)
            }
            notifications.notify(NOTIFICATION_ID, builder
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle("Pengingat Transaksi Harian")
                .setContentText("Kamu belum mencatat transaksi hari ini. Yuk catat di Yotro!")
                .setContentIntent(openApp)
                .setAutoCancel(true)
                .build())
        }
    }
}
