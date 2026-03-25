package com.example.instant_replay_recorder

import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import android.view.Surface
import android.util.Log
import java.nio.ByteBuffer
import java.util.LinkedList

class CircularVideoEncoder(private val width: Int, private val height: Int, private var maxDurationSeconds: Int) {

    private var mediaCodec: MediaCodec? = null
    var inputSurface: Surface? = null
        private set

    private var isRecording = false
    private var encoderThread: Thread? = null

    class Packet(val data: ByteBuffer, val info: MediaCodec.BufferInfo)

    private val packetQueue = LinkedList<Packet>()
    private var outputFormat: MediaFormat? = null

    fun setMaxDuration(seconds: Int) {
        maxDurationSeconds = seconds
    }

    fun start() {
        val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, width, height)
        format.setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
        format.setInteger(MediaFormat.KEY_BIT_RATE, 3000000)
        format.setInteger(MediaFormat.KEY_FRAME_RATE, 30)
        format.setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)

        mediaCodec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
        mediaCodec?.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        inputSurface = mediaCodec?.createInputSurface()

        mediaCodec?.start()

        isRecording = true
        packetQueue.clear()

        encoderThread = Thread {
            val bufferInfo = MediaCodec.BufferInfo()
            while (isRecording) {
                try {
                    val outputBufferIndex = mediaCodec!!.dequeueOutputBuffer(bufferInfo, 10000)
                    if (outputBufferIndex == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        outputFormat = mediaCodec!!.outputFormat
                    } else if (outputBufferIndex >= 0) {
                        val outputBuffer = mediaCodec!!.getOutputBuffer(outputBufferIndex)
                        if (outputBuffer != null && bufferInfo.size > 0) {
                            // Copy data so we can release the codec buffer
                            val data = ByteBuffer.allocateDirect(bufferInfo.size)
                            outputBuffer.position(bufferInfo.offset)
                            outputBuffer.limit(bufferInfo.offset + bufferInfo.size)
                            data.put(outputBuffer)
                            data.flip()

                            val infoCopy = MediaCodec.BufferInfo()
                            infoCopy.set(0, bufferInfo.size, bufferInfo.presentationTimeUs, bufferInfo.flags)

                            // Ignore Config frames inside the queue, or keep them?
                            // SPS/PPS (Config flag) must be the first buffer of an MP4, but MediaMuxer handles that from outputFormat.
                            if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0) {
                                synchronized(packetQueue) {
                                    packetQueue.add(Packet(data, infoCopy))
                                    enforceBufferLimit()
                                }
                            }
                        }
                        mediaCodec!!.releaseOutputBuffer(outputBufferIndex, false)
                    }
                } catch (e: Exception) {
                    if (isRecording) e.printStackTrace()
                }
            }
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
                while (packetQueue.isNotEmpty() && (packetQueue.first.info.flags and MediaCodec.BUFFER_FLAG_KEY_FRAME) == 0) {
                    packetQueue.removeFirst()
                }
            } else {
                break
            }
        }
    }

    fun saveClip(outputPath: String, audioPackets: List<CircularAudioEncoder.Packet>? = null, audioFormat: MediaFormat? = null): Long {
        synchronized(packetQueue) {
            if (packetQueue.isEmpty() || outputFormat == null) {
                Log.e("CircularVideoEncoder", "Cannot save clip: packetQueue empty or outputFormat null")
                return -1L
            }
            try {
                Log.d("CircularVideoEncoder", "Starting muxing to $outputPath")
                val muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
                
                // Add Tracks
                val videoTrack = muxer.addTrack(outputFormat!!)
                Log.d("CircularVideoEncoder", "Added video track: $videoTrack")
                
                val audioTrack = if (audioPackets != null && audioFormat != null) {
                    val track = muxer.addTrack(audioFormat)
                    Log.d("CircularVideoEncoder", "Added audio track: $track")
                    track
                } else {
                    -1
                }
                
                muxer.start()

                var startPts = packetQueue.first.info.presentationTimeUs
                
                // If we have audio, use the earliest timestamp from either stream to align
                if (audioPackets != null) {
                    synchronized(audioPackets) {
                        if (audioPackets.isNotEmpty()) {
                            val audioStartPts = audioPackets.first().info.presentationTimeUs
                            startPts = Math.min(startPts, audioStartPts)
                        }
                    }
                }

                Log.d("CircularVideoEncoder", "Muxing video samples (base PTS: $startPts)...")
                // Write Video
                var videoCount = 0
                for (packet in packetQueue) {
                    val info = MediaCodec.BufferInfo()
                    info.set(packet.info.offset, packet.info.size, packet.info.presentationTimeUs - startPts, packet.info.flags)
                    muxer.writeSampleData(videoTrack, packet.data, info)
                    videoCount++
                }
                Log.d("CircularVideoEncoder", "Wrote $videoCount video samples")

                // Write Audio
                if (audioTrack != -1 && audioPackets != null) {
                    Log.d("CircularVideoEncoder", "Muxing audio samples...")
                    var audioCount = 0
                    synchronized(audioPackets) {
                        for (packet in audioPackets) {
                            val info = MediaCodec.BufferInfo()
                            info.set(packet.info.offset, packet.info.size, packet.info.presentationTimeUs - startPts, packet.info.flags)
                            muxer.writeSampleData(audioTrack, packet.data, info)
                            audioCount++
                        }
                    }
                    Log.d("CircularVideoEncoder", "Wrote $audioCount audio samples")
                }

                muxer.stop()
                muxer.release()
                Log.d("CircularVideoEncoder", "Muxing complete")
                return startPts
            } catch (e: Exception) {
                Log.e("CircularVideoEncoder", "Muxing failed: ${e.message}")
                e.printStackTrace()
                return -1L
            }
        }
    }
    fun stop() {
        isRecording = false
        encoderThread?.interrupt() // Interrupt to wake from dequeueOutputBuffer
        try {
            encoderThread?.join(500)
        } catch (e: InterruptedException) {
            Thread.currentThread().interrupt()
        }
        
        try {
            mediaCodec?.stop()
            mediaCodec?.release()
        } catch (e: Exception) {
            // Ignore already released or stopped codec
        }
        
        mediaCodec = null
        inputSurface = null
        encoderThread = null
        
        synchronized(packetQueue) {
            packetQueue.clear() // Clear old frames to prevent "ghost" footage in next session
        }
    }
}
