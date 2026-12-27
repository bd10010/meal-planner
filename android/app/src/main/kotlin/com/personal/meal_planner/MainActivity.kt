package com.personal.meal_planner

import android.content.ClipData
import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException

/**
 * Receives what's shared to the app, for lib/app/share_receiver.dart: a
 * link (Chrome: Share → Meal Planner), a recipe's text (selected text →
 * Share, or the "Meal Planner" item in the text selection menu), or a
 * recipe file another phone sent (a `.mealplan`, opened from Messages,
 * WhatsApp or Files, or shared to the app; 5a, D-275). What was shared
 * waits here until Dart asks for it ("takeShared"), so a share that starts
 * the app isn't lost while Flutter starts up. A share while the app is
 * running arrives in onNewIntent (launchMode singleTask), and Dart is told
 * to fetch it ("shareWaiting").
 *
 * It also shares out through Android's share sheet, leaving Meal Planner
 * itself off the list: text ("shareText": the shopping list, D-036) and
 * recipe files ("shareFile", D-275).
 */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var shared: Map<String, String?>? = null

    /** A file shared or opened, read only when Dart asks for it. */
    private var sharedFile: Uri? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Recreated after Android stopped the app: that share was handled.
        if (savedInstanceState == null) take(intent)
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
                        val file = sharedFile
                        if (file != null) {
                            sharedFile = null
                            readFile(file, result)
                        } else {
                            result.success(shared)
                            shared = null
                        }
                    }
                    "shareText" -> {
                        shareText(
                            call.argument<String>("text") ?: "",
                            call.argument<String>("subject"),
                        )
                        result.success(true)
                    }
                    "shareFile" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        val name = call.argument<String>("name")
                        if (bytes == null || name == null) {
                            result.success(false)
                        } else {
                            result.success(
                                shareFile(bytes, name, call.argument("subject")),
                            )
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (take(intent)) channel?.invokeMethod("shareWaiting", null)
    }

    /** Keeps what [intent] shares; false when it shares nothing. */
    private fun take(intent: Intent?): Boolean {
        sharedOf(intent)?.let {
            shared = it
            return true
        }
        fileOf(intent)?.let {
            sharedFile = it
            return true
        }
        return false
    }

    private fun shareText(text: String, subject: String?) {
        val send = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, text)
            if (subject != null) putExtra(Intent.EXTRA_SUBJECT, subject)
        }
        startActivity(chooserOf(send))
    }

    /**
     * Writes a recipe file into the cache (`sent/`, emptied first, so
     * only the last one sent stays) and opens the share sheet with it.
     * Sent as application/zip, which messaging apps accept as a document.
     */
    private fun shareFile(bytes: ByteArray, name: String, subject: String?): Boolean {
        return try {
            val dir = File(cacheDir, "sent")
            dir.deleteRecursively()
            dir.mkdirs()
            // Dart gives a plain name; this keeps it inside the folder anyway.
            val file = File(dir, File(name).name)
            file.writeBytes(bytes)
            val uri = FileProvider.getUriForFile(this, "$packageName.files", file)
            val send = Intent(Intent.ACTION_SEND).apply {
                type = "application/zip"
                putExtra(Intent.EXTRA_STREAM, uri)
                if (subject != null) putExtra(Intent.EXTRA_SUBJECT, subject)
                // The share sheet's preview, and the app that's picked,
                // need to be allowed to read it.
                clipData = ClipData.newRawUri(name, uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(chooserOf(send))
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun chooserOf(send: Intent): Intent =
        Intent.createChooser(send, null).apply {
            putExtra(
                Intent.EXTRA_EXCLUDE_COMPONENTS,
                arrayOf(ComponentName(this@MainActivity, MainActivity::class.java)),
            )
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

    /**
     * The file [intent] opens (VIEW, a tap on it in Messages or Files) or
     * shares (SEND with a stream), or null. Text shares are [sharedOf]'s.
     */
    private fun fileOf(intent: Intent?): Uri? {
        if (intent == null) return null
        return when (intent.action) {
            Intent.ACTION_VIEW -> intent.data
            Intent.ACTION_SEND -> {
                if (intent.type?.startsWith("text/") == true) return null
                if (Build.VERSION.SDK_INT >= 33) {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_STREAM)
                }
            }
            else -> null
        }?.takeIf { it.scheme == "content" || it.scheme == "file" }
    }

    /**
     * Reads [uri] off the main thread and answers Dart with its bytes
     * ("file"), or with why it couldn't ("fileError"). The app that opened
     * it only lets this activity read it, so it's read here, not by path.
     */
    private fun readFile(uri: Uri, result: MethodChannel.Result) {
        val main = Handler(Looper.getMainLooper())
        Thread {
            val answer: Map<String, Any?> = try {
                val stream = contentResolver.openInputStream(uri)
                    ?: throw IOException("No stream for $uri")
                val bytes = stream.use { input ->
                    val out = ByteArrayOutputStream()
                    val buffer = ByteArray(64 * 1024)
                    var total = 0
                    while (true) {
                        val n = input.read(buffer)
                        if (n < 0) break
                        total += n
                        if (total > MAX_FILE_BYTES) return@use null
                        out.write(buffer, 0, n)
                    }
                    out.toByteArray()
                }
                if (bytes == null) {
                    mapOf("fileError" to "This file is too big to be a recipe.")
                } else {
                    mapOf("file" to bytes)
                }
            } catch (e: Exception) {
                mapOf("fileError" to "Couldn't open the file.")
            }
            main.post { result.success(answer) }
        }.start()
    }

    private companion object {
        /** As `maxRecipeFileBytes` in recipe_file.dart. */
        const val MAX_FILE_BYTES = 40 * 1024 * 1024
    }
}
