package com.example.instant_replay_recorder

import android.annotation.SuppressLint
import android.media.*
import android.media.projection.MediaProjection
import android.util.Log
import java.nio.ByteBuffer
import java.util.LinkedList

class CircularAudioEncoder(private var maxDurationSeconds: Int, private val mediaProjection: MediaProjection) {

    private var audioRecord: AudioRecord? = null
    private var mediaCodec: MediaCodec? = null
    private var isRecording = false
    private var audioThread: Thread? = null
    private var encoderThread: Thread? = null

    class Packet(val data: ByteBuffer, val info: MediaCodec.BufferInfo)

    val packetQueue = LinkedList<Packet>()
    var outputFormat: MediaFormat? = null
        private set

    fun setMaxDuration(seconds: Int) {
        maxDurationSeconds = seconds
    }

    @SuppressLint("MissingPermission")
    fun start() {
        val sampleRate = 44100
        val channelConfig = AudioFormat.CHANNEL_IN_MONO
        val audioFormat = AudioFormat.ENCODING_PCM_16BIT
        val bufferSize = AudioRecord.getMinBufferSize(sampleRate, channelConfig, audioFormat)

        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.Q) {
            val config = AudioPlaybackCaptureConfiguration.Builder(mediaProjection)
                .addMatchingUsage(AudioAttributes.USAGE_MEDIA)
                .addMatchingUsage(AudioAttributes.USAGE_GAME)
                .addMatchingUsage(AudioAttributes.USAGE_UNKNOWN)
                .build()

            audioRecord = AudioRecord.Builder()
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setEncoding(audioFormat)
                        .setSampleRate(sampleRate)
                        .setChannelMask(channelConfig)
                        .build()
                )
                .setBufferSizeInBytes(bufferSize)
                .setAudioPlaybackCaptureConfig(config)
                .build()
        } else {
            // Fallback to MIC for older versions, though the user requested internal audio
            audioRecord = AudioRecord(
                MediaRecorder.AudioSource.MIC,
                sampleRate,
                channelConfig,
                audioFormat,
                bufferSize
            )
        }

        val format = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, sampleRate, 1)
        format.setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
        format.setInteger(MediaFormat.KEY_BIT_RATE, 64000)
        format.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, bufferSize * 2)

        mediaCodec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC)
        mediaCodec?.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        mediaCodec?.start()

        isRecording = true
        packetQueue.clear()

        // Thread 1: Capture PCM and feed to encoder
        audioThread = Thread {
            val audioBuffer = ByteBuffer.allocateDirect(bufferSize)
            audioRecord?.startRecording()
            Log.d("CircularAudioEncoder", "AudioRecord started")
            var totalRead = 0L
            while (isRecording) {
                val read = audioRecord?.read(audioBuffer, bufferSize) ?: 0
                if (read > 0) {
                    totalRead += read
                    if (totalRead % (bufferSize * 100) == 0L) {
                        Log.d("CircularAudioEncoder", "Captured ${totalRead / 1024} KB of PCM data")
                    }
                    val inputBufferIndex = mediaCodec?.dequeueInputBuffer(10000) ?: -1
                    if (inputBufferIndex >= 0) {
                        val inputBuffer = mediaCodec?.getInputBuffer(inputBufferIndex)
                        inputBuffer?.clear()
                        audioBuffer.position(0)
                        audioBuffer.limit(read)
                        inputBuffer?.put(audioBuffer)
                        
                        val presentationTimeUs = System.nanoTime() / 1000L
                        mediaCodec?.queueInputBuffer(inputBufferIndex, 0, read, presentationTimeUs, 0)
                    }
                } else if (read < 0) {
                    Log.e("CircularAudioEncoder", "AudioRecord read error: $read")
                }
            }
            audioRecord?.stop()
            audioRecord?.release()
            Log.d("CircularAudioEncoder", "AudioRecord stopped. Total captured: $totalRead bytes")
        }
        audioThread?.start()

        // Thread 2: Collect AAC packets from encoder
        encoderThread = Thread {
            val bufferInfo = MediaCodec.BufferInfo()
            var packetCount = 0
            while (isRecording) {
                try {
                    val outputBufferIndex = mediaCodec?.dequeueOutputBuffer(bufferInfo, 10000) ?: -1
                    if (outputBufferIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        outputFormat = mediaCodec?.outputFormat
                        Log.d("CircularAudioEncoder", "Audio output format changed: $outputFormat")
                    } else if (outputBufferIndex >= 0) {
                        val outputBuffer = mediaCodec?.getOutputBuffer(outputBufferIndex)
                        if (outputBuffer != null && bufferInfo.size > 0) {
                            val data = ByteBuffer.allocateDirect(bufferInfo.size)
                            outputBuffer.position(bufferInfo.offset)
                            outputBuffer.limit(bufferInfo.offset + bufferInfo.size)
                            data.put(outputBuffer)
                            data.flip()

                            val infoCopy = MediaCodec.BufferInfo()
                            infoCopy.set(0, bufferInfo.size, bufferInfo.presentationTimeUs, bufferInfo.flags)

                            if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0) {
                                synchronized(packetQueue) {
                                    packetQueue.add(Packet(data, infoCopy))
                                    enforceBufferLimit()
                                    packetCount++
                                    if (packetCount % 100 == 0) {
                                        Log.d("CircularAudioEncoder", "Encoded $packetCount audio packets")
                                    }
                                }
                            }
                        }
                        mediaCodec?.releaseOutputBuffer(outputBufferIndex, false)
                    }
                } catch (e: Exception) {
                    if (isRecording) Log.e("CircularAudioEncoder", "Encoder error", e)
                }
            }
            Log.d("CircularAudioEncoder", "Audio encoder thread finished. Total packets: $packetCount")
        }
        encoderThread?.start()
    }

    private fun enforceBufferLimit() {
        if (packetQueue.isEmpty()) return
        val maxDurationUs = maxDurationSeconds.toLong() * 1000000L
        while (packetQueue.isNotEmpty()) {
            val first = packetQueue.first
            val last = packetQueue.last
            if (last.info.presentationTimeUs - first.info.presentationTimeUs > maxDurationUs) {
                packetQueue.removeFirst()
            } else {
                break
            }
        }
    }

    fun stop() {
        isRecording = false
        audioThread?.interrupt()
        encoderThread?.interrupt()
        try {
            audioThread?.join(500)
            encoderThread?.join(500)
        } catch (e: InterruptedException) {
            Thread.currentThread().interrupt()
        }

        try {
            mediaCodec?.stop()
            mediaCodec?.release()
        } catch (e: Exception) {}

        mediaCodec = null
        audioRecord = null
        audioThread = null
        encoderThread = null

        synchronized(packetQueue) {
            packetQueue.clear()
        }
    }
}
