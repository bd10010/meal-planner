package com.personal.meal_planner

import android.content.ComponentName
import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Receives what's shared to the app, for lib/app/share_receiver.dart: a
 * link (Chrome: Share → Meal Planner), or a recipe's text (selected text →
 * Share, or the "Meal Planner" item in the text selection menu). The text
 * and the share's subject wait here until Dart asks for them
 * ("takeShared"), so a share that starts the app isn't lost while Flutter
 * starts up. A share while the app is running arrives in onNewIntent
 * (launchMode singleTask), and Dart is told to fetch it ("shareWaiting").
 *
 * It also shares text out ("shareText": the shopping list, D-036) through
 * Android's share sheet, leaving Meal Planner itself off the list.
 */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var shared: Map<String, String?>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Recreated after Android stopped the app: that share was handled.
        if (savedInstanceState == null) shared = sharedOf(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "meal_planner/share",
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "takeShared" -> {
                        result.success(shared)
                        shared = null
                    }
                    "shareText" -> {
                        shareText(
                            call.argument<String>("text") ?: "",
                            call.argument<String>("subject"),
                        )
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        shared = sharedOf(intent) ?: return
        channel?.invokeMethod("shareWaiting", null)
    }

    private fun shareText(text: String, subject: String?) {
        val send = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, text)
            if (subject != null) putExtra(Intent.EXTRA_SUBJECT, subject)
        }
        val chooser = Intent.createChooser(send, null).apply {
            putExtra(
                Intent.EXTRA_EXCLUDE_COMPONENTS,
                arrayOf(ComponentName(this@MainActivity, MainActivity::class.java)),
            )
        }
        startActivity(chooser)
    }

    /** The shared text and subject, or null when [intent] isn't a share. */
    private fun sharedOf(intent: Intent?): Map<String, String?>? {
        if (intent?.type?.startsWith("text/") != true) return null
        val text = when (intent.action) {
            // getCharSequenceExtra: some apps share styled text, which
            // getStringExtra would miss.
            Intent.ACTION_SEND -> intent.getCharSequenceExtra(Intent.EXTRA_TEXT)
            Intent.ACTION_PROCESS_TEXT ->
                intent.getCharSequenceExtra(Intent.EXTRA_PROCESS_TEXT)
            else -> null
        }?.toString() ?: return null
        return mapOf(
            "text" to text,
            "subject" to intent.getCharSequenceExtra(Intent.EXTRA_SUBJECT)
                ?.toString(),
        )
    }
}
