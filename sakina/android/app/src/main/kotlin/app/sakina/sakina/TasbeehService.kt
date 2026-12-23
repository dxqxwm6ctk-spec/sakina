package app.sakina.sakina

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.VolumeProvider
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.os.SystemClock
import android.os.VibrationEffect
import android.os.Vibrator

/**
 * «التسبيح بزر الصوت»: while it runs, each press of volume-up counts one tasbeeh,
 * the screen locked or not.
 *
 * A media session with a volume of its own receives the volume keys from the
 * system even when the screen is off. Nothing is played, and the phone's volume
 * does not change. The count only ever grows; the app adds what is new to it
 * (lib/services/tasbeeh_remote.dart).
 */
class TasbeehService : Service() {
    private var session: MediaSession? = null
    private var wake: PowerManager.WakeLock? = null
    private var name = ""
    private var stopLabel = ""
    private var target = 0
    private var count = 0
    private var lastTap = 0L

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null || intent.action == STOP) {
            stopSelf()
            return START_NOT_STICKY
        }
        name = intent.getStringExtra("name") ?: ""
        stopLabel = intent.getStringExtra("stop") ?: ""
        target = intent.getIntExtra("target", 0)
        count = 0
        channel(intent.getStringExtra("channel") ?: name)
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(ID, notification(), ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(ID, notification())
        }
        running = true
        if (session == null) listen()
        return START_NOT_STICKY
    }

    private fun listen() {
        session = MediaSession(this, "sakina-tasbeeh").apply {
            // The middle of the range, so both directions stay available.
            setPlaybackToRemote(object : VolumeProvider(VOLUME_CONTROL_RELATIVE, 100, 50) {
                override fun onAdjustVolume(direction: Int) {
                    if (direction > 0) tap()
                }
            })
            // The keys go to the session that is playing.
            setPlaybackState(PlaybackState.Builder().setState(PlaybackState.STATE_PLAYING, 0, 1f).build())
            isActive = true
        }
        // With the processor asleep the first presses would be lost.
        wake = (getSystemService(Context.POWER_SERVICE) as PowerManager)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "sakina:tasbeeh")
            .apply {
                setReferenceCounted(false)
                acquire(IDLE_MS)
            }
    }

    private fun tap() {
        val now = SystemClock.elapsedRealtime()
        if (now - lastTap < 150) return // a held key repeats
        lastTap = now
        count++
        val p = store(this)
        p.edit().putInt(TOTAL, p.getInt(TOTAL, 0) + 1).apply()
        wake?.acquire(IDLE_MS)
        buzz(if (target > 0 && count % target == 0) 350 else 35)
        (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).notify(ID, notification())
    }

    @Suppress("DEPRECATION")
    private fun buzz(ms: Long) {
        val v = getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        if (Build.VERSION.SDK_INT >= 26) v.vibrate(VibrationEffect.createOneShot(ms, VibrationEffect.DEFAULT_AMPLITUDE)) else v.vibrate(ms)
    }

    private fun channel(label: String) {
        if (Build.VERSION.SDK_INT < 26) return
        (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager)
            .createNotificationChannel(NotificationChannel(CHANNEL, label, NotificationManager.IMPORTANCE_LOW))
    }

    @Suppress("DEPRECATION")
    private fun notification(): Notification {
        val stop = PendingIntent.getService(this, 1, Intent(this, TasbeehService::class.java).setAction(STOP), PendingIntent.FLAG_IMMUTABLE)
        val open = PendingIntent.getActivity(this, 2, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        val b = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL) else Notification.Builder(this)
        return b.setSmallIcon(R.drawable.ic_tasbeeh)
            .setContentTitle(name)
            .setContentText(if (target > 0) "$count / $target" else "$count")
            .setContentIntent(open)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .addAction(Notification.Action.Builder(null, stopLabel, stop).build())
            .build()
    }

    override fun onDestroy() {
        running = false
        session?.release()
        session = null
        wake?.let { if (it.isHeld) it.release() }
        wake = null
        super.onDestroy()
    }

    companion object {
        private const val ID = 7331
        private const val CHANNEL = "tasbeeh"
        private const val TOTAL = "total"
        const val STOP = "app.sakina.sakina.TASBEEH_STOP"

        /** The processor is let go this long after the last press. */
        private const val IDLE_MS = 20 * 60 * 1000L

        @Volatile
        var running = false

        private fun store(c: Context) = c.getSharedPreferences("tasbeeh_volume", Context.MODE_PRIVATE)

        fun total(c: Context) = store(c).getInt(TOTAL, 0)
    }
}
