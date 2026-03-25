package com.example.instant_replay_recorder

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.ImageReader
import android.graphics.PixelFormat
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.os.IBinder
import androidx.core.app.NotificationCompat
import io.flutter.plugin.common.EventChannel
import android.util.Log
import java.io.File
import java.io.FileOutputStream
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import android.graphics.Paint
import android.graphics.Color
import android.graphics.RectF

class ScreenRecordService : Service() {

    private var mediaProjection: MediaProjection? = null
    private var virtualDisplay: VirtualDisplay? = null
    private var videoEncoder: CircularVideoEncoder? = null
    private var audioEncoder: CircularAudioEncoder? = null

    private var imageReader: ImageReader? = null
    private var imageVirtualDisplay: VirtualDisplay? = null
    private var captureThread: HandlerThread? = null
    private var frameHandler: Handler? = null
    private val frameCaptureInterval = 33L // ~30 FPS for smooth video
    private var frameCount = 0
    private var startTimeMillis = 0L
    private var sessionStartTimeUs = 0L

    private var isRecording = false
    
    private val timeFormat = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.getDefault())
    private val textPaint = Paint().apply {
        color = Color.WHITE
        textSize = 40f
        isAntiAlias = true
        setShadowLayer(3f, 2f, 2f, Color.BLACK)
    }
    private val bgPaint = Paint().apply {
        color = Color.parseColor("#80000000") // Semi-transparent black
    }

    companion object {
        var instance: ScreenRecordService? = null
        var frameEventsSink: EventChannel.EventSink? = null
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
    }

    override fun onDestroy() {
        instance = null
        super.onDestroy()
    }

    fun saveClip(outputPath: String): Long {
        val absoluteStartPts = videoEncoder?.saveClip(
            outputPath,
            audioEncoder?.packetQueue,
            audioEncoder?.outputFormat
        ) ?: -1L
        if (absoluteStartPts == -1L || sessionStartTimeUs == 0L) return -1L
        // Return session-relative microseconds
        return absoluteStartPts - sessionStartTimeUs
    }

    fun updateDuration(duration: Int) {
        videoEncoder?.setMaxDuration(duration)
        audioEncoder?.setMaxDuration(duration)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {

        when (intent?.action) {

            "START_RECORDING" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    startForeground(1, createNotification(), android.content.pm.ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
                } else {
                    startForeground(1, createNotification())
                }

                val resultCode = intent.getIntExtra("resultCode", 0)
                val data = intent.getParcelableExtra<Intent>("data")
                val duration = intent.getIntExtra("duration", 30)

                if (data != null && !isRecording) {
                    startRecording(resultCode, data, duration)
                }
            }

            "STOP_RECORDING" -> {
                stopRecording()
                stopForeground(true)
                stopSelf()
            }
        }

        return START_NOT_STICKY
    }

    private fun startRecording(resultCode: Int, data: Intent, duration: Int) {

        val projectionManager =
            getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager

        mediaProjection = projectionManager.getMediaProjection(resultCode, data)

        // Android 14+ requires registering a callback before creating a VirtualDisplay
        mediaProjection?.registerCallback(object : MediaProjection.Callback() {
            override fun onStop() {
                stopRecording()
            }
        }, Handler(Looper.getMainLooper()))

        videoEncoder = CircularVideoEncoder(720, 1280, duration)
        videoEncoder?.start()

        audioEncoder = CircularAudioEncoder(duration, mediaProjection!!)
        audioEncoder?.start()

        // IMPORTANT: On Android 14, we only create ONE VirtualDisplay to avoid app termination.
        // We use ImageReader as our master capture source.
        setupImageReader()

        isRecording = true
    }

    private fun setupImageReader() {
        // Increased maxImages to 5 for 30fps throughput stability
        imageReader = ImageReader.newInstance(720, 1280, PixelFormat.RGBA_8888, 5)
        
        imageVirtualDisplay = mediaProjection?.createVirtualDisplay(
            "UnifiedCapture",
            720,
            1280,
            resources.displayMetrics.densityDpi,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
            imageReader?.surface,
            null,
            null
        )

        frameCount = 0
        startTimeMillis = System.currentTimeMillis()
        sessionStartTimeUs = 0L // Will be set on first frame
        
        captureThread = HandlerThread("FrameCaptureThread")
        captureThread?.start()
        frameHandler = Handler(captureThread!!.looper)
        frameHandler?.post(captureRunnable)
    }

    private val captureRunnable = object : Runnable {
        override fun run() {
            if (!isRecording) return
            captureFrame()
            frameHandler?.postDelayed(this, frameCaptureInterval)
        }
    }

    private fun captureFrame() {
        try {
            val image = imageReader?.acquireLatestImage()
            if (image != null) {
                val timestampUs = image.timestamp / 1000L
                if (sessionStartTimeUs == 0L) sessionStartTimeUs = timestampUs
                val relativeTsUs = timestampUs - sessionStartTimeUs

                val planes = image.planes
                val buffer = planes[0].buffer
                val pixelStride = planes[0].pixelStride
                val rowStride = planes[0].rowStride
                val rowPadding = rowStride - pixelStride * 720
                
                // Create bitmap from capture buffer
                val bitmap = android.graphics.Bitmap.createBitmap(
                    720 + rowPadding / pixelStride, 1280, android.graphics.Bitmap.Config.ARGB_8888
                )
                bitmap.copyPixelsFromBuffer(buffer)
                image.close()

                val finalBitmap = if (rowPadding > 0) {
                    android.graphics.Bitmap.createBitmap(bitmap, 0, 0, 720, 1280)
                } else {
                    bitmap
                }

                // 1. Distribute to Video Encoder (Every frame)
                val encoderSurface = videoEncoder?.inputSurface
                if (encoderSurface != null && encoderSurface.isValid) {
                    try {
                        val canvas = encoderSurface.lockHardwareCanvas()
                        canvas.drawBitmap(finalBitmap, 0f, 0f, null)
                        
                        // Draw Relative Timestamp (e.g. 00:15)
                        val totalSeconds = relativeTsUs / 1000000L
                        val mins = totalSeconds / 60
                        val secs = totalSeconds % 60
                        val timeStr = String.format(Locale.getDefault(), "%02d:%02d", mins, secs)
                        
                        val textWidth = textPaint.measureText(timeStr)
                        val x = 720f - textWidth - 20f
                        val y = 1280f - 40f
                        
                        // Draw small background pill for legibility
                        val bgRect = RectF(x - 10f, y - 45f, 720f - 10f, y + 10f)
                        canvas.drawRoundRect(bgRect, 10f, 10f, bgPaint)
                        
                        canvas.drawText(timeStr, x, y, textPaint)
                        
                        encoderSurface.unlockCanvasAndPost(canvas)
                    } catch (e: Exception) {
                        Log.e("ScreenRecordService", "Error posting to encoder surface: ${e.message}")
                    }
                }

                // 2. Distribute to OCR Pipeline (Every ~1 second / 30 frames)
                frameCount++
                if (frameCount % 30 == 0) {
                    Log.d("ScreenRecordService", "Passing frame to OCR (frame count: $frameCount)")
                    Thread {
                        val config = finalBitmap.config ?: android.graphics.Bitmap.Config.ARGB_8888
                        saveBitmapAndNotify(finalBitmap.copy(config, true), relativeTsUs)
                    }.start()
                } else {
                    // Recycle bitmap if not used for OCR thread (OCR thread handles its own copy)
                    if (finalBitmap != bitmap) finalBitmap.recycle()
                    bitmap.recycle()
                }
            }
        } catch (e: Exception) {
            Log.e("ScreenRecordService", "Error in multiplexed capture: ${e.message}")
        }
    }

    private fun saveBitmapAndNotify(bitmap: android.graphics.Bitmap, timestampUs: Long) {
        try {
            val file = File(cacheDir, "frame_${timestampUs}.jpg")
            val out = FileOutputStream(file)
            bitmap.compress(android.graphics.Bitmap.CompressFormat.JPEG, 80, out)
            out.flush()
            out.close()
            bitmap.recycle()

            Handler(Looper.getMainLooper()).post {
                Log.d("ScreenRecordService", "Notifying Flutter of new frame: ${file.absolutePath}")
                frameEventsSink?.success(mapOf(
                    "path" to file.absolutePath,
                    "timestamp" to timestampUs
                ))
            }
        } catch (e: Exception) {
            Log.e("ScreenRecordService", "Error saving frame bitmap: ${e.message}")
        }
    }

    private fun stopRecording() {
        Log.d("ScreenRecordService", "Stopping recording service...")
        
        // Remove frame capture callbacks and shut down thread
        frameHandler?.removeCallbacksAndMessages(null)
        captureThread?.quitSafely()
        captureThread = null
        frameHandler = null

        // Release ImageReader resources
        try {
            imageVirtualDisplay?.release()
            imageVirtualDisplay = null
            imageReader?.close()
            imageReader = null
        } catch (e: Exception) {
            Log.e("ScreenRecordService", "Error releasing ImageReader: ${e.message}")
        }

        // Release Video Encoder and Main Virtual Display
        try {
            videoEncoder?.stop()
            videoEncoder = null

            audioEncoder?.stop()
            audioEncoder = null
            
            virtualDisplay?.release()
            virtualDisplay = null
            
            mediaProjection?.stop()
            mediaProjection = null
        } catch (e: Exception) {
            Log.e("ScreenRecordService", "Error releasing Video resources: ${e.message}")
        }

        isRecording = false
        Log.d("ScreenRecordService", "Recording service stopped.")
    }

    private fun createNotification(): Notification {

        val channelId = "screen_record_channel"

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {

            val channel = NotificationChannel(
                channelId,
                "Screen Recording",
                NotificationManager.IMPORTANCE_LOW
            )

            val manager = getSystemService(NotificationManager::class.java)
            manager?.createNotificationChannel(channel)
        }

        return NotificationCompat.Builder(this, channelId)
            .setContentTitle("Screen Recorder")
            .setContentText("Recording screen...")
            .setSmallIcon(android.R.drawable.ic_media_play)
            .build()
    }
}