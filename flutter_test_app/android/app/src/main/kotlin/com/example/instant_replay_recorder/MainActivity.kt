package com.example.instant_replay_recorder

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.media.projection.MediaProjectionManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.EventChannel

class MainActivity: FlutterActivity() {
    private val CHANNEL = "com.instant_replay.recording"
    private val EVENTS_CHANNEL = "com.instant_replay.frames"
    private val SCREEN_RECORD_REQUEST_CODE = 1000

    private var pendingResult: MethodChannel.Result? = null
    private var intentDuration = 30

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENTS_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    ScreenRecordService.frameEventsSink = events
                }
                override fun onCancel(arguments: Any?) {
                    ScreenRecordService.frameEventsSink = null
                }
            }
        )

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "startRecording" -> {
                    intentDuration = call.argument<Int>("duration") ?: 30
                    pendingResult = result
                    startScreenCaptureIntent()
                }
                "stopRecording" -> {
                    val intent = Intent(this, ScreenRecordService::class.java)
                    intent.action = "STOP_RECORDING"
                    startService(intent)
                    result.success(true)
                }
                "updateDuration" -> {
                    val duration = call.argument<Int>("duration") ?: 30
                    intentDuration = duration
                    ScreenRecordService.instance?.updateDuration(duration)
                    result.success(true)
                }
                "saveClip" -> {
                    if (ScreenRecordService.instance != null) {
                        val path = call.argument<String>("path")
                        if (path != null) {
                            val startPtsUs = ScreenRecordService.instance!!.saveClip(path)
                            result.success(startPtsUs)
                        } else {
                            result.success(-1L)
                        }
                    } else {
                        result.success(-1L)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun startScreenCaptureIntent() {
        val projectionManager = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
        startActivityForResult(projectionManager.createScreenCaptureIntent(), SCREEN_RECORD_REQUEST_CODE)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == SCREEN_RECORD_REQUEST_CODE) {
            if (resultCode == Activity.RESULT_OK && data != null) {
                val serviceIntent = Intent(this, ScreenRecordService::class.java).apply {
                    action = "START_RECORDING"
                    putExtra("resultCode", resultCode)
                    putExtra("data", data)
                    putExtra("duration", intentDuration)
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    startForegroundService(serviceIntent)
                } else {
                    startService(serviceIntent)
                }
                pendingResult?.success(true)
            } else {
                pendingResult?.success(false)
            }
            pendingResult = null
        } else {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }
}
