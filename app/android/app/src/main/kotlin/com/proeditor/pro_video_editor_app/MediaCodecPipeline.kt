package com.proeditor.pro_video_editor_app

import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.os.HandlerThread
import android.view.Surface
import java.util.concurrent.atomic.AtomicLong

data class PreviewStats(
    val framesRendered: Long,
    val framesDropped: Long,
    val positionUs: Long
)

data class ExportStats(
    val framesEncoded: Long,
    val framesDropped: Long,
    val bytesWritten: Long,
    val durationUs: Long,
    val hasAudio: Boolean = false
)

class MediaCodecPreviewPlayer(
    private val sourcePath: String,
    private val surface: Surface,
    private val accountant: FrameAccountant,
    private val onError: (Throwable) -> Unit,
    private val onEnded: () -> Unit = {}
) {
    private val framesRendered = AtomicLong(0)
    private val framesDropped = AtomicLong(0)
    private val positionUs = AtomicLong(0)

    @Volatile
    private var running = false

    @Volatile
    private var paused = false

    @Volatile
    private var seekRequestUs = -1L

    @Volatile
    private var inputEos = false

    private var extractor: MediaExtractor? = null
    private var decoder: MediaCodec? = null
    private var worker: Thread? = null
    private var handlerThread: HandlerThread? = null

    fun start() {
        if (running) return
        running = true
        handlerThread = HandlerThread("pve-media-decoder").also { it.start() }
        worker = Thread { decodeLoop() }.also { it.start() }
    }

    fun pause() {
        paused = true
    }

    fun resume() {
        paused = false
    }

    fun seekTo(timestampUs: Long) {
        seekRequestUs = timestampUs
    }

    fun stats(): PreviewStats = PreviewStats(
        framesRendered = framesRendered.get(),
        framesDropped = framesDropped.get(),
        positionUs = positionUs.get()
    )

    fun stop() {
        running = false
        paused = false
        worker?.interrupt()
        worker?.join(3000)
        worker = null
        releaseCodec()
        handlerThread?.quitSafely()
        handlerThread?.join(1000)
        handlerThread = null
    }

    private fun releaseCodec() {
        try {
            decoder?.stop()
        } catch (_: Exception) {
        }
        try {
            decoder?.release()
        } catch (_: Exception) {
        }
        decoder = null
        try {
            extractor?.release()
        } catch (_: Exception) {
        }
        extractor = null
    }

    private fun decodeLoop() {
        try {
            val ex = MediaExtractor()
            ex.setDataSource(sourcePath)
            var trackIndex = -1
            var mime = ""
            var format: MediaFormat? = null
            for (i in 0 until ex.trackCount) {
                val candidate = ex.getTrackFormat(i)
                val candidateMime = candidate.getString(MediaFormat.KEY_MIME) ?: ""
                if (candidateMime.startsWith("video/")) {
                    trackIndex = i
                    mime = candidateMime
                    format = candidate
                    break
                }
            }
            require(trackIndex >= 0 && format != null) { "no video track in $sourcePath" }
            ex.selectTrack(trackIndex)
            extractor = ex
            val codec = MediaCodec.createDecoderByType(mime)
            codec.configure(format, surface, null, 0)
            codec.start()
            decoder = codec
            val info = MediaCodec.BufferInfo()
            inputEos = false
            var ended = false
            while (running) {
                val pendingSeek = seekRequestUs
                if (pendingSeek >= 0) {
                    seekRequestUs = -1
                    ex.seekTo(pendingSeek, MediaExtractor.SEEK_TO_CLOSEST_SYNC)
                    codec.flush()
                    inputEos = false
                    ended = false
                }
                if (paused) {
                    Thread.sleep(10)
                    continue
                }
                if (!inputEos) {
                    pumpInput(ex, codec)
                }
                val outIndex = codec.dequeueOutputBuffer(info, 10000)
                if (outIndex >= 0) {
                    val handle = accountant.acquireFrame()
                    if (handle >= 0) {
                        try {
                            codec.releaseOutputBuffer(outIndex, info.presentationTimeUs)
                            framesRendered.incrementAndGet()
                            positionUs.set(info.presentationTimeUs)
                        } finally {
                            accountant.releaseFrame(handle)
                        }
                    } else {
                        codec.releaseOutputBuffer(outIndex, false)
                        framesDropped.incrementAndGet()
                    }
                    if ((info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0 && !ended) {
                        ended = true
                        onEnded()
                    }
                }
            }
        } catch (t: Throwable) {
            if (running) {
                running = false
                onError(t)
            }
        } finally {
            releaseCodec()
        }
    }

    private fun pumpInput(ex: MediaExtractor, codec: MediaCodec) {
        val inIndex = codec.dequeueInputBuffer(10000)
        if (inIndex < 0) return
        val inputBuffer = codec.getInputBuffer(inIndex) ?: return
        val size = ex.readSampleData(inputBuffer, 0)
        if (size < 0) {
            codec.queueInputBuffer(inIndex, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
            inputEos = true
        } else {
            codec.queueInputBuffer(inIndex, 0, size, ex.sampleTime, 0)
            ex.advance()
        }
    }
}
