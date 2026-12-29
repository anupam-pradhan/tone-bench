package com.tonebench.analyzer

import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private val channelName = "com.tonebench.analyzer/device"

    private val audioManager: AudioManager
        get() = getSystemService(AUDIO_SERVICE) as AudioManager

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
                    else -> result.notImplemented()
                }
            }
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
