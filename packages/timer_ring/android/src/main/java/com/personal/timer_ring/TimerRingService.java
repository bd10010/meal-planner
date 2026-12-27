package com.personal.timer_ring;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.media.AudioAttributes;
import android.media.AudioFocusRequest;
import android.media.AudioManager;
import android.media.MediaPlayer;
import android.media.RingtoneManager;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.os.SystemClock;
import android.os.VibrationAttributes;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.os.VibratorManager;
import android.provider.Settings;
import android.service.notification.StatusBarNotification;
import android.util.Log;
import androidx.annotation.RequiresApi;
import java.util.HashMap;
import java.util.Iterator;
import java.util.Map;

/**
 * Plays the alarm sound, and vibrates, while a finished timer's notification
 * shows (D-100). The notification itself is silent: Samsung's One UI mutes a
 * notification's own sound when the phone is on vibrate, even one with alarm
 * usage, so a timer only vibrated there (D-060). A sound the app plays with
 * alarm usage rings on vibrate and silent too, at alarm volume, as the Clock
 * app's timers do.
 *
 * It rings for as long as the notification shows: Stop or +1 min (on the
 * notification or in the app), or a swipe, takes the notification away, and
 * the ring stops within half a second. Opening the shade doesn't stop it.
 * If the notification doesn't show within a few seconds (notifications off,
 * or the timer was moved), it doesn't ring at all.
 *
 * <p>Android 8 and later only: before that the ring isn't scheduled.
 */
@RequiresApi(26)
public class TimerRingService extends Service {
    /** Its own notification: outside the timers' ids (0x01000001 to 0x01FFFFFF). */
    private static final int NOTIFICATION_ID = 0x02000000;

    private static final String CHANNEL = "timer_ring_service";
    private static final long POLL_MS = 250;
    private static final long GRACE_MS = 5000;

    private static final AudioAttributes ALARM = new AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build();

    /** A timer it rings for: which notification to watch, since when. */
    private static final class Ring {
        final String channel;
        final String tag;
        final long since = SystemClock.elapsedRealtime();
        boolean seen;

        Ring(String channel, String tag) {
            this.channel = channel;
            this.tag = tag;
        }
    }

    private final Map<Integer, Ring> rings = new HashMap<>();
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final Runnable check = this::check;
    private MediaPlayer player;
    private Vibrator vibrator;
    private AudioFocusRequest focus;

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        // Android wants this at once after startForegroundService.
        if (!goForeground()) {
            stopSelf();
            return START_NOT_STICKY;
        }
        if (intent != null && intent.hasExtra(Rings.EXTRA_ID)) {
            String ch = intent.getStringExtra(Rings.EXTRA_CHANNEL);
            String tag = intent.getStringExtra(Rings.EXTRA_TAG);
            if (ch != null && tag != null) {
                rings.put(intent.getIntExtra(Rings.EXTRA_ID, 0), new Ring(ch, tag));
            }
        }
        handler.removeCallbacks(check);
        check();
        return START_NOT_STICKY;
    }

    /** Rings while a watched notification shows; stops when none is left. */
    private void check() {
        NotificationManager nm = getSystemService(NotificationManager.class);
        StatusBarNotification[] shown;
        try {
            shown = nm.getActiveNotifications();
        } catch (RuntimeException e) {
            shown = new StatusBarNotification[0];
        }
        long now = SystemClock.elapsedRealtime();
        boolean any = false;
        for (Iterator<Map.Entry<Integer, Ring>> it = rings.entrySet().iterator(); it.hasNext(); ) {
            Map.Entry<Integer, Ring> kv = it.next();
            Ring r = kv.getValue();
            if (showing(shown, kv.getKey(), r)) {
                r.seen = true;
                any = true;
            } else if (r.seen || now - r.since > GRACE_MS) {
                it.remove();
            }
        }
        if (rings.isEmpty()) {
            stopSelf();
            return;
        }
        if (any) startRinging();
        handler.postDelayed(check, POLL_MS);
    }

    private static boolean showing(StatusBarNotification[] shown, int id, Ring r) {
        for (StatusBarNotification s : shown) {
            if (s.getId() == id
                    && r.tag.equals(s.getTag())
                    && r.channel.equals(s.getNotification().getChannelId())) {
                return true;
            }
        }
        return false;
    }

    private void startRinging() {
        if (player == null) player = play();
        if (vibrator == null) vibrator = vibrate();
    }

    private MediaPlayer play() {
        AudioManager am = getSystemService(AudioManager.class);
        focus = new AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                .setAudioAttributes(ALARM)
                .build();
        am.requestAudioFocus(focus);
        // The phone's alarm sound, as the Clock app uses; its ringtone if
        // there's none.
        Uri[] sounds = {
            Settings.System.DEFAULT_ALARM_ALERT_URI,
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM),
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE),
        };
        for (Uri sound : sounds) {
            if (sound == null) continue;
            MediaPlayer p = new MediaPlayer();
            try {
                p.setAudioAttributes(ALARM);
                p.setDataSource(this, sound);
                p.setLooping(true);
                p.prepare();
                p.start();
                return p;
            } catch (Exception e) {
                Log.w(Rings.TAG, "Couldn't play " + sound, e);
                p.release();
            }
        }
        return null;
    }

    private Vibrator vibrate() {
        Vibrator v = Build.VERSION.SDK_INT >= 31
                ? getSystemService(VibratorManager.class).getDefaultVibrator()
                : getSystemService(Vibrator.class);
        if (v == null || !v.hasVibrator()) return null;
        // As the notification used to: 0.8 s on, 0.4 s off, 0.8 s on, a
        // pause, again.
        VibrationEffect effect =
                VibrationEffect.createWaveform(new long[] {0, 800, 400, 800, 1000}, 0);
        if (Build.VERSION.SDK_INT >= 33) {
            v.vibrate(effect, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_ALARM));
        } else {
            v.vibrate(effect, ALARM);
        }
        return v;
    }

    private boolean goForeground() {
        NotificationManager nm = getSystemService(NotificationManager.class);
        NotificationChannel ch =
                new NotificationChannel(CHANNEL, "Timer ringing", NotificationManager.IMPORTANCE_MIN);
        ch.setDescription("Shown while a finished timer rings. Stop it from the timer's own notification.");
        ch.setShowBadge(false);
        ch.setSound(null, null);
        ch.enableVibration(false);
        nm.createNotificationChannel(ch);
        int icon = getResources().getIdentifier("ic_stat_timer", "drawable", getPackageName());
        Notification n = new Notification.Builder(this, CHANNEL)
                .setSmallIcon(icon != 0 ? icon : android.R.drawable.ic_lock_idle_alarm)
                .setContentTitle("Timer ringing")
                .setContentIntent(Rings.showApp(this))
                .setOngoing(true)
                .build();
        if (Build.VERSION.SDK_INT < 34) {
            startForeground(NOTIFICATION_ID, n);
            return true;
        }
        int[] types = {
            ServiceInfo.FOREGROUND_SERVICE_TYPE_SYSTEM_EXEMPTED,
            ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK,
        };
        for (int type : types) {
            try {
                startForeground(NOTIFICATION_ID, n, type);
                return true;
            } catch (RuntimeException e) {
                Log.w(Rings.TAG, "Foreground type " + type + " refused", e);
            }
        }
        return false;
    }

    @Override
    public void onDestroy() {
        handler.removeCallbacks(check);
        if (player != null) {
            try {
                player.stop();
            } catch (IllegalStateException ignored) {
                // Already stopped.
            }
            player.release();
            player = null;
        }
        if (vibrator != null) {
            vibrator.cancel();
            vibrator = null;
        }
        if (focus != null) {
            getSystemService(AudioManager.class).abandonAudioFocusRequest(focus);
            focus = null;
        }
        super.onDestroy();
    }
}
