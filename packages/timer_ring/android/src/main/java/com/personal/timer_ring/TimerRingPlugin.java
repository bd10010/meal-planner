package com.personal.timer_ring;

import android.content.Context;
import android.os.Build;
import androidx.annotation.NonNull;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/**
 * The channel `meal_planner/timer_ring` (D-100), in every Flutter engine of
 * the app's process: the app's, and the one the notification plugin starts
 * for a button tap.
 *
 * - `schedule` {id, at (ms since the epoch), channel, tag}: at that moment,
 *   ring for as long as the notification with that id, tag and channel shows.
 * - `cancel` {id}: no ring for it. A ring already going stops by itself once
 *   its notification is gone.
 */
public class TimerRingPlugin implements FlutterPlugin, MethodChannel.MethodCallHandler {
    private MethodChannel channel;
    private Context context;

    @Override
    public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {
        context = binding.getApplicationContext();
        channel = new MethodChannel(binding.getBinaryMessenger(), "meal_planner/timer_ring");
        channel.setMethodCallHandler(this);
    }

    @Override
    public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
        channel.setMethodCallHandler(null);
        channel = null;
    }

    @Override
    public void onMethodCall(@NonNull MethodCall call, @NonNull MethodChannel.Result result) {
        Number id = call.argument("id");
        if (id == null) {
            result.error("bad_args", "No id", null);
            return;
        }
        switch (call.method) {
            case "schedule": {
                if (Build.VERSION.SDK_INT < 26) { // no ring before Android 8
                    result.success(null);
                    return;
                }
                Number at = call.argument("at");
                String ch = call.argument("channel");
                String tag = call.argument("tag");
                if (at == null || ch == null || tag == null) {
                    result.error("bad_args", "schedule needs at, channel and tag", null);
                    return;
                }
                Rings.schedule(context, id.intValue(), new Rings.Entry(at.longValue(), ch, tag));
                result.success(null);
                break;
            }
            case "cancel":
                Rings.cancel(context, id.intValue());
                result.success(null);
                break;
            default:
                result.notImplemented();
        }
    }
}
