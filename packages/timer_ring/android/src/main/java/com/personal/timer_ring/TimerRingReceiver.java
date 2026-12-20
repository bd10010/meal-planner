package com.personal.timer_ring;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.os.Build;
import android.util.Log;

/** A ring's moment came (start the service), or the phone restarted. */
public class TimerRingReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context c, Intent intent) {
        String action = intent.getAction();
        if (Rings.ACTION_RING.equals(action)) {
            int id = intent.getIntExtra(Rings.EXTRA_ID, 0);
            Rings.Entry e = Rings.take(c, id);
            // Cancelled meanwhile; or before Android 8, where it never rings.
            if (e == null || Build.VERSION.SDK_INT < 26) return;
            Intent ring = new Intent(c, TimerRingService.class)
                    .putExtra(Rings.EXTRA_ID, id)
                    .putExtra(Rings.EXTRA_CHANNEL, e.channel)
                    .putExtra(Rings.EXTRA_TAG, e.tag);
            try {
                c.startForegroundService(ring);
            } catch (RuntimeException ex) {
                // Android refused: the notification still shows, silently.
                Log.e(Rings.TAG, "Couldn't start the ring", ex);
            }
        } else if (Intent.ACTION_BOOT_COMPLETED.equals(action)
                || Intent.ACTION_MY_PACKAGE_REPLACED.equals(action)) {
            Rings.restore(c);
        }
    }
}
