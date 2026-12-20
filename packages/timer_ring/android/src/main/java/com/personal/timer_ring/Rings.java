package com.personal.timer_ring;

import android.app.AlarmManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.Build;
import android.util.Log;
import java.util.Map;

/**
 * The rings waiting for their moment (D-100). Each one is an exact alarm
 * (the same kind the notification plugin sets for the timer's "Time's up"
 * notification) and an entry in SharedPreferences, so a restart can set it
 * again. The entry says which notification to watch: the timer's id, its
 * channel and its tag.
 */
final class Rings {
    private Rings() {}

    static final String TAG = "TimerRing";
    static final String ACTION_RING = "com.personal.timer_ring.RING";
    static final String EXTRA_ID = "id";
    static final String EXTRA_CHANNEL = "channel";
    static final String EXTRA_TAG = "tag";

    private static final String PREFS = "timer_ring";

    /** A waiting ring: when, and which notification it rings for. */
    static final class Entry {
        final long at;
        final String channel;
        final String tag;

        Entry(long at, String channel, String tag) {
            this.at = at;
            this.channel = channel;
            this.tag = tag;
        }

        String encode() {
            return at + "|" + channel + "|" + tag;
        }

        static Entry decode(String s) {
            if (s == null) return null;
            String[] p = s.split("\\|", 3);
            if (p.length != 3) return null;
            try {
                return new Entry(Long.parseLong(p[0]), p[1], p[2]);
            } catch (NumberFormatException e) {
                return null;
            }
        }
    }

    static void schedule(Context c, int id, Entry e) {
        prefs(c).edit().putString(String.valueOf(id), e.encode()).apply();
        setAlarm(c, id, e.at);
    }

    static void cancel(Context c, int id) {
        prefs(c).edit().remove(String.valueOf(id)).apply();
        alarms(c).cancel(operation(c, id));
    }

    /** The entry for [id], removed: its moment has come. */
    static Entry take(Context c, int id) {
        String key = String.valueOf(id);
        Entry e = Entry.decode(prefs(c).getString(key, null));
        prefs(c).edit().remove(key).apply();
        return e;
    }

    /** After a restart or an update: Android forgot the alarms. */
    static void restore(Context c) {
        // A moment that passed while the phone was off rings a few seconds
        // from now; the service rings only if the plugin shows the timer's
        // "Time's up" notification by then.
        long soonest = System.currentTimeMillis() + 3000;
        for (Map.Entry<String, ?> kv : prefs(c).getAll().entrySet()) {
            Entry e = Entry.decode(String.valueOf(kv.getValue()));
            try {
                int id = Integer.parseInt(kv.getKey());
                if (e != null) setAlarm(c, id, Math.max(e.at, soonest));
            } catch (NumberFormatException ignored) {
                // Not one of ours.
            }
        }
    }

    static void setAlarm(Context c, int id, long at) {
        AlarmManager am = alarms(c);
        PendingIntent op = operation(c, id);
        try {
            if (Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms()) {
                // Exact, also in Doze; and an exact alarm is what allows the
                // receiver to start the foreground service.
                am.setAlarmClock(new AlarmManager.AlarmClockInfo(at, showApp(c)), op);
                return;
            }
        } catch (SecurityException e) {
            Log.w(TAG, "No exact alarms", e);
        }
        am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, op);
    }

    private static PendingIntent operation(Context c, int id) {
        Intent i = new Intent(c, TimerRingReceiver.class)
                .setAction(ACTION_RING)
                .putExtra(EXTRA_ID, id);
        return PendingIntent.getBroadcast(
                c, id, i, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
    }

    /** Opens the app: what the system shows for an alarm clock. */
    static PendingIntent showApp(Context c) {
        Intent launch = c.getPackageManager().getLaunchIntentForPackage(c.getPackageName());
        if (launch == null) launch = new Intent();
        return PendingIntent.getActivity(
                c, 0, launch, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
    }

    private static AlarmManager alarms(Context c) {
        return (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
    }

    private static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }
}
