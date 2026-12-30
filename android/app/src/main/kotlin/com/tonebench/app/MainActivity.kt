package com.tonebench.app

import android.content.Intent
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.net.Uri
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private val channelName = "com.tonebench.app/device"

    private val audioManager: AudioManager
        get() = getSystemService(AUDIO_SERVICE) as AudioManager

    /** The app icon shortcut that has not been opened yet. */
    private var shortcut: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        if (savedInstanceState == null) readShortcut(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        readShortcut(intent)
    }

    private fun readShortcut(intent: Intent) {
        // Opening from the recent apps repeats the old intent.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        shortcut = intent.getStringExtra("shortcut")
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setKeepScreenOn" -> {
                        if (call.argument<Boolean>("enable") == true) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                        result.success(true)
                    }
                    "supportsRawMicrophone" -> result.success(
                        audioManager.getProperty(
                            AudioManager.PROPERTY_SUPPORT_AUDIO_SOURCE_UNPROCESSED,
                        ) == "true",
                    )
                    "activeMicrophone" -> result.success(activeMicrophone())
                    "decodeAudio" -> decodeAudio(call, result)
                    "startNoiseLog" -> service(result) {
                        NoiseLogService.start(this, call.text("title"), call.text("text"))
                    }
                    "moveToBackground" -> result.success(moveTaskToBack(true))
                    "takeShortcut" -> result.success(shortcut.also { shortcut = null })
                    "openWebPage" -> service(result) {
                        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(call.text("url"))))
                    }
                    "stopNoiseLog" -> service(result) { NoiseLogService.stop(this) }
                    "noiseAlert" -> service(result) {
                        NoiseLogService.alert(this, call.text("title"), call.text("text"))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        // Nothing measures once the screen is gone for good.
        if (isFinishing) NoiseLogService.stop(this)
        super.onDestroy()
    }

    private fun MethodCall.text(name: String) = argument<String>(name).orEmpty()

    /** Android refuses a background microphone in some states; report that. */
    private fun service(result: MethodChannel.Result, action: () -> Unit) {
        runCatching(action).fold(
            { result.success(true) },
            { result.error("service", it.message, null) },
        )
    }

    private fun activeMicrophone(): String? {
        val device = audioManager.activeRecordingConfigurations
            .firstNotNullOfOrNull { it.audioDevice } ?: return null
        val name = device.productName?.toString().orEmpty()
        return when (device.type) {
            // The product name of a built-in microphone is just the phone model.
            AudioDeviceInfo.TYPE_BUILTIN_MIC -> "builtin"
            else -> name.ifBlank { "external" }
        }
    }

    private fun decodeAudio(call: MethodCall, result: MethodChannel.Result) {
        val source = call.argument<String>("source")
        val output = call.argument<String>("output")
        val maxSeconds = call.argument<Int>("maxSeconds") ?: 180
        if (source == null || output == null) {
            result.error("arguments", "source and output are required", null)
            return
        }
        thread(name = "decode-audio") {
            val outcome = runCatching { AudioFileDecoder.decode(source, output, maxSeconds) }
            runOnUiThread {
                outcome.fold(
                    { result.success(it) },
                    { result.error("decode", it.message, null) },
                )
            }
        }
    }
}
