package com.personal.meal_planner

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Receives links shared to the app (Chrome: Share → Meal Planner), for
 * lib/app/share_receiver.dart. The shared text waits here until Dart asks
 * for it ("takeSharedText"), so a share that starts the app isn't lost
 * while Flutter starts up. A share while the app is running arrives in
 * onNewIntent (launchMode singleTask), and Dart is told to fetch it
 * ("shareWaiting").
 */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var sharedText: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Recreated after Android stopped the app: that share was handled.
        if (savedInstanceState == null) sharedText = sharedTextOf(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "meal_planner/share",
        ).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "takeSharedText") {
                    result.success(sharedText)
                    sharedText = null
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val text = sharedTextOf(intent) ?: return
        sharedText = text
        channel?.invokeMethod("shareWaiting", null)
    }

    private fun sharedTextOf(intent: Intent?): String? =
        if (intent?.action == Intent.ACTION_SEND &&
            intent.type?.startsWith("text/") == true
        ) {
            intent.getStringExtra(Intent.EXTRA_TEXT)
        } else {
            null
        }
}
