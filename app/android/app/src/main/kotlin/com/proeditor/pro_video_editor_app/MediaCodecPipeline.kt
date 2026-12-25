package com.proeditor.pro_video_editor_app

import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.os.HandlerThread
import android.view.Surface
import java.io.File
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
    val durationUs: Long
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
                    ex.seekTo(pendingSeek, MediaExtractor.SEEK_TO_PREVIOUS_SYNC_FRAME)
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

class MediaCodecFrameExporter(
    private val sourcePath: String,
    private val outputPath: String,
    private val accountant: FrameAccountant,
    private val width: Int,
    private val height: Int,
    private val bitRate: Int = 8_000_000,
    private val frameRate: Int = 30,
    private val onProgress: (currentUs: Long, durationUs: Long) -> Unit = { _, _ -> }
) {
    fun export(): ExportStats {
        require(width > 0 && height > 0) { "invalid export dimensions" }
        val extractor = MediaExtractor()
        var decoder: MediaCodec? = null
        var encoder: MediaCodec? = null
        var muxer: MediaMuxer? = null
        var inputSurface: Surface? = null
        val framesEncoded = AtomicLong(0)
        val framesDropped = AtomicLong(0)
        try {
            extractor.setDataSource(sourcePath)
            var trackIndex = -1
            var mime = ""
            var sourceFormat: MediaFormat? = null
            for (i in 0 until extractor.trackCount) {
                val candidate = extractor.getTrackFormat(i)
                val candidateMime = candidate.getString(MediaFormat.KEY_MIME) ?: ""
                if (candidateMime.startsWith("video/")) {
                    trackIndex = i
                    mime = candidateMime
                    sourceFormat = candidate
                    break
                }
            }
            require(trackIndex >= 0 && sourceFormat != null) { "no video track in $sourcePath" }
            extractor.selectTrack(trackIndex)
            val durationUs = sourceFormat.getLong(MediaFormat.KEY_DURATION)
            File(outputPath).parentFile?.mkdirs()

            val encoderFormat = MediaFormat.createVideoFormat("video/avc", width, height).apply {
                setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
                setInteger(MediaFormat.KEY_BIT_RATE, bitRate)
                setInteger(MediaFormat.KEY_FRAME_RATE, frameRate)
                setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
            }
            val enc = MediaCodec.createEncoderByType("video/avc")
            enc.configure(encoderFormat, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            inputSurface = enc.createInputSurface()
            enc.start()
            encoder = enc

            val encSurface = inputSurface ?: error("encoder surface missing")
            val dec = MediaCodec.createDecoderByType(mime)
            dec.configure(sourceFormat, encSurface, null, 0)
            dec.start()
            decoder = dec

            val mx = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            muxer = mx
            var muxerTrack = -1
            var muxerStarted = false
            var decoderEos = false
            var encoderEos = false
            var encoderSignalled = false
            val decInfo = MediaCodec.BufferInfo()
            val encInfo = MediaCodec.BufferInfo()
            var lastPts = 0L

            while (!encoderEos) {
                if (!decoderEos) {
                    val inIndex = dec.dequeueInputBuffer(10000)
                    if (inIndex >= 0) {
                        val inputBuffer = dec.getInputBuffer(inIndex)
                        if (inputBuffer == null) {
                            dec.queueInputBuffer(inIndex, 0, 0, 0, 0)
                        } else {
                            val size = extractor.readSampleData(inputBuffer, 0)
                            if (size < 0) {
                                dec.queueInputBuffer(inIndex, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                                decoderEos = true
                            } else {
                                dec.queueInputBuffer(inIndex, 0, size, extractor.sampleTime, 0)
                                extractor.advance()
                            }
                        }
                    }
                }

                val decOut = dec.dequeueOutputBuffer(decInfo, 0)
                if (decOut >= 0) {
                    val handle = accountant.acquireFrame()
                    if (handle >= 0) {
                        try {
                            dec.releaseOutputBuffer(decOut, decInfo.presentationTimeUs)
                        } finally {
                            accountant.releaseFrame(handle)
                        }
                    } else {
                        dec.releaseOutputBuffer(decOut, false)
                        framesDropped.incrementAndGet()
                    }
                    if ((decInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                        decoderEos = true
                    }
                } else if (decOut == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    Unit
                }

                if (decoderEos && !encoderSignalled) {
                    enc.signalEndOfInputStream()
                    encoderSignalled = true
                }

                val encOut = enc.dequeueOutputBuffer(encInfo, 10000)
                if (encOut == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    if (!muxerStarted) {
                        muxerTrack = mx.addTrack(enc.outputFormat)
                        mx.start()
                        muxerStarted = true
                    }
                } else if (encOut >= 0) {
                    val outBuffer = enc.getOutputBuffer(encOut)
                    if (outBuffer != null && encInfo.size > 0) {
                        outBuffer.position(encInfo.offset)
                        outBuffer.limit(encInfo.offset + encInfo.size)
                        if (muxerStarted) {
                            mx.writeSampleData(muxerTrack, outBuffer, encInfo)
                        }
                        lastPts = encInfo.presentationTimeUs
                        framesEncoded.incrementAndGet()
                        onProgress(lastPts, durationUs)
                    }
                    enc.releaseOutputBuffer(encOut, false)
                    if ((encInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                        encoderEos = true
                    }
                }
            }

            if (muxerStarted) {
                mx.stop()
            }
            val written = File(outputPath).length()
            require(written > 0) { "export produced no data" }
            return ExportStats(
                framesEncoded = framesEncoded.get(),
                framesDropped = framesDropped.get(),
                bytesWritten = written,
                durationUs = durationUs
            )
        } finally {
            try {
                decoder?.stop()
            } catch (_: Exception) {
            }
            try {
                decoder?.release()
            } catch (_: Exception) {
            }
            try {
                encoder?.stop()
            } catch (_: Exception) {
            }
            try {
                encoder?.release()
            } catch (_: Exception) {
            }
            try {
                muxer?.release()
            } catch (_: Exception) {
            }
            try {
                inputSurface?.release()
            } catch (_: Exception) {
            }
            extractor.release()
        }
    }
}
