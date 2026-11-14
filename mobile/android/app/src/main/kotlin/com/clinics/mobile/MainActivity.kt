package com.clinics.mobile

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val handler = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null
    private var active: Capture? = null
    private var permissionPending = false
    private val timeout = Runnable { cancel("no_speech") }

    private class Capture(val reply: MethodChannel.Result) {
        var recognizer: SpeechRecognizer? = null
        var transcript: String? = null
        var released = false
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "clinics/patient_speech")
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "recognize" -> recognize(result)
                "stop" -> { stopCapture(); result.success(null) }
                "cancel" -> { cancel("cancelled"); result.success(null) }
                else -> result.notImplemented()
            }
        }
    }

    private fun recognize(reply: MethodChannel.Result) {
        if (active != null || permissionPending) {
            reply.error("busy", null, null)
            return
        }
        if (Build.VERSION.SDK_INT < 31 || !SpeechRecognizer.isOnDeviceRecognitionAvailable(this)) {
            reply.error("unavailable", null, null)
            return
        }
        val capture = Capture(reply)
        active = capture
        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            permissionPending = true
            requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), 101)
            return
        }
        try {
            val recognizer = SpeechRecognizer.createOnDeviceSpeechRecognizer(this)
            capture.recognizer = recognizer
            recognizer.setRecognitionListener(object : RecognitionListener {
                override fun onResults(results: Bundle) {
                    if (active !== capture) return
                    capture.transcript = results.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                        ?.firstOrNull()?.take(1000).orEmpty()
                    if (capture.released) finish(capture)
                }

                override fun onError(error: Int) {
                    if (active !== capture) return
                    cancel(when (error) {
                        SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED,
                        SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE -> "language"
                        SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "permission_denied"
                        else -> "no_speech"
                    })
                }

                override fun onReadyForSpeech(params: Bundle?) = Unit
                override fun onBeginningOfSpeech() = Unit
                override fun onRmsChanged(rmsdB: Float) = Unit
                override fun onBufferReceived(buffer: ByteArray?) = Unit
                override fun onEndOfSpeech() = Unit
                override fun onPartialResults(partialResults: Bundle?) = Unit
                override fun onEvent(eventType: Int, params: Bundle?) = Unit
            })
            recognizer.startListening(Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                putExtra(RecognizerIntent.EXTRA_LANGUAGE, "ar-SA")
                putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
                putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, false)
            })
        } catch (_: RuntimeException) {
            cancel("unavailable")
        }
    }

    private fun stopCapture() {
        val capture = active ?: return
        val recognizer = capture.recognizer ?: return  // Permission requires a new press.
        if (capture.released) return
        capture.released = true
        if (capture.transcript != null) {
            finish(capture)
        } else {
            handler.postDelayed(timeout, 5000)
            recognizer.stopListening()
        }
    }

    private fun finish(capture: Capture) {
        clear(capture)
        capture.reply.success(capture.transcript)
    }

    private fun cancel(code: String) {
        val capture = active ?: return
        clear(capture)
        capture.reply.error(code, null, null)
    }

    private fun clear(capture: Capture) {
        active = null
        handler.removeCallbacks(timeout)
        capture.recognizer?.destroy()
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != 101) return
        permissionPending = false
        cancel(if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) "permission_granted" else "permission_denied")
    }

    override fun onStop() {
        if (!permissionPending) cancel("cancelled")
        super.onStop()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        cancel("cancelled")
        channel?.setMethodCallHandler(null)
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
