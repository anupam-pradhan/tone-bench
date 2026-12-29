package com.spectralscan.pro

import android.content.Context
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.spectralscan.pro/audio_hw"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInputDevices" -> {
                        val devices = queryInputDevices()
                        result.success(devices)
                    }
                    "setKeepScreenOn" -> {
                        val enable = call.argument<Boolean>("enable") ?: false
                        runOnUiThread {
                            if (enable) {
                                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            } else {
                                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            }
                        }
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun queryInputDevices(): List<Map<String, Any>> {
        val audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val list = mutableListOf<Map<String, Any>>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val inputs = audioManager.getDevices(AudioManager.GET_DEVICES_INPUTS)
            for (d in inputs) {
                val typeLabel = when (d.type) {
                    AudioDeviceInfo.TYPE_BUILTIN_MIC -> "Internal Mic"
                    AudioDeviceInfo.TYPE_USB_DEVICE,
                    AudioDeviceInfo.TYPE_USB_HEADSET,
                    AudioDeviceInfo.TYPE_USB_ACCESSORY -> "USB Audio / Calibrated Mic"
                    AudioDeviceInfo.TYPE_WIRED_HEADSET -> "Wired Headset Mic"
                    AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
                    AudioDeviceInfo.TYPE_BLUETOOTH_A2DP -> "Bluetooth Mic"
                    else -> "External Input"
                }
                val rates = d.sampleRates.toList()
                list.add(
                    mapOf(
                        "id" to d.id,
                        "name" to (d.productName?.toString()?.takeIf { it.isNotBlank() } ?: typeLabel),
                        "type" to typeLabel,
                        "isUsb" to (d.type == AudioDeviceInfo.TYPE_USB_DEVICE || d.type == AudioDeviceInfo.TYPE_USB_HEADSET),
                        "maxSampleRate" to (rates.maxOrNull() ?: 48000),
                    ),
                )
            }
        }
        return list
    }
}
