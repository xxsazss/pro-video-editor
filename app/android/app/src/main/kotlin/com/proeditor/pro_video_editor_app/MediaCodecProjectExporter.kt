package com.proeditor.pro_video_editor_app

import android.media.Image
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.media.MediaMuxer
import org.json.JSONObject
import java.io.File
import java.nio.ByteBuffer

class ExportCancelledException : Exception("Export cancelled")

data class VideoSegment(
    val clipId: String,
    val sourcePath: String,
    val startUs: Long,
    val inUs: Long,
    val outUs: Long,
    val speed: Double
)

data class AudioSegment(
    val clipId: String,
    val sourcePath: String,
    val startUs: Long,
    val inUs: Long,
    val outUs: Long,
    val speed: Double
)

data class ProjectSpec(
    val width: Int,
    val height: Int,
    val frameRate: Int,
    val videoClips: List<VideoSegment>,
    val audioSegments: List<AudioSegment>,
    val durationUs: Long
)

class PlanarFrame(
    val width: Int,
    val height: Int,
    val y: ByteArray,
    val u: ByteArray,
    val v: ByteArray
)

object YuvFrames {
    fun imageToPlanar(image: Image): PlanarFrame {
        val width = image.width
        val height = image.height
        val chromaWidth = (width + 1) / 2
        val chromaHeight = (height + 1) / 2
        val planes = Array(3) { index ->
            val plane = image.planes[index]
            val planeWidth = if (index == 0) width else chromaWidth
            val planeHeight = if (index == 0) height else chromaHeight
            val buffer = plane.buffer.duplicate()
            buffer.position(0)
            val out = ByteArray(planeWidth * planeHeight)
            val rowStride = plane.rowStride
            val pixelStride = plane.pixelStride
            for (row in 0 until planeHeight) {
                val rowBase = row * rowStride
                for (col in 0 until planeWidth) {
                    out[row * planeWidth + col] = buffer.get(rowBase + col * pixelStride)
                }
            }
            out
        }
        return PlanarFrame(width, height, planes[0], planes[1], planes[2])
    }

    private fun rotatedDims(width: Int, height: Int, rotation: Int): Pair<Int, Int> {
        return if (rotation == 90 || rotation == 270) Pair(height, width) else Pair(width, height)
    }

    private fun rotatePlane(src: ByteArray, srcWidth: Int, srcHeight: Int, rotation: Int): ByteArray {
        if (rotation == 0) return src.copyOf()
        val dims = rotatedDims(srcWidth, srcHeight, rotation)
        val dstWidth = dims.first
        val dst = ByteArray(srcWidth * srcHeight)
        for (y in 0 until srcHeight) {
            for (x in 0 until srcWidth) {
                val dx: Int
                val dy: Int
                when (rotation) {
                    90 -> {
                        dx = srcHeight - 1 - y
                        dy = x
                    }
                    180 -> {
                        dx = srcWidth - 1 - x
                        dy = srcHeight - 1 - y
                    }
                    270 -> {
                        dx = y
                        dy = srcWidth - 1 - x
                    }
                    else -> {
                        dx = x
                        dy = y
                    }
                }
                dst[dy * dstWidth + dx] = src[y * srcWidth + x]
            }
        }
        return dst
    }

    private fun rotate(frame: PlanarFrame, rotation: Int): PlanarFrame {
        if (rotation == 0) return frame
        val dims = rotatedDims(frame.width, frame.height, rotation)
        val cw = (frame.width + 1) / 2
        val ch = (frame.height + 1) / 2
        val newDims = rotatedDims(cw, ch, rotation)
        val rotatedU = rotatePlane(frame.u, cw, ch, rotation)
        val rotatedV = rotatePlane(frame.v, cw, ch, rotation)
        return PlanarFrame(
            dims.first,
            dims.second,
            rotatePlane(frame.y, frame.width, frame.height, rotation),
            rotatedU.copyOf(newDims.first * newDims.second),
            rotatedV.copyOf(newDims.first * newDims.second)
        )
    }

    private fun scalePlane(src: ByteArray, srcWidth: Int, srcHeight: Int, dstWidth: Int, dstHeight: Int): ByteArray {
        if (srcWidth == dstWidth && srcHeight == dstHeight) return src.copyOf()
        val dst = ByteArray(dstWidth * dstHeight)
        for (y in 0 until dstHeight) {
            val srcY = (y * srcHeight) / dstHeight
            for (x in 0 until dstWidth) {
                val srcX = (x * srcWidth) / dstWidth
                dst[y * dstWidth + x] = src[srcY * srcWidth + srcX]
            }
        }
        return dst
    }

    fun transform(frame: PlanarFrame, rotation: Int, dstWidth: Int, dstHeight: Int): PlanarFrame {
        val rotated = rotate(frame, rotation)
        return PlanarFrame(
            dstWidth,
            dstHeight,
            scalePlane(rotated.y, rotated.width, rotated.height, dstWidth, dstHeight),
            scalePlane(
                rotated.u,
                (rotated.width + 1) / 2,
                (rotated.height + 1) / 2,
                (dstWidth + 1) / 2,
                (dstHeight + 1) / 2
            ),
            scalePlane(
                rotated.v,
                (rotated.width + 1) / 2,
                (rotated.height + 1) / 2,
                (dstWidth + 1) / 2,
                (dstHeight + 1) / 2
            )
        )
    }

    fun toLayout(frame: PlanarFrame, semiPlanar: Boolean): ByteArray {
        if (!semiPlanar) {
            val out = ByteArray(frame.y.size + frame.u.size + frame.v.size)
            frame.y.copyInto(out, 0)
            frame.u.copyInto(out, frame.y.size)
            frame.v.copyInto(out, frame.y.size + frame.u.size)
            return out
        }
        val chromaCount = frame.u.size
        val out = ByteArray(frame.y.size + chromaCount * 2)
        frame.y.copyInto(out, 0)
        var dstIndex = frame.y.size
        for (i in 0 until chromaCount) {
            out[dstIndex] = frame.u[i]
            out[dstIndex + 1] = frame.v[i]
            dstIndex += 2
        }
        return out
    }
}

class MediaCodecProjectExporter(
    private val projectPath: String,
    private val outputPath: String,
    private val accountant: FrameAccountant,
    private val onProgress: (Float, String) -> Unit = { _, _ -> },
    private val isCancelled: () -> Boolean = { false }
) {
    private val rotationCache = HashMap<String, Int>()

    private fun checkCancelled() {
        if (isCancelled()) throw ExportCancelledException()
    }

    private fun progress(fraction: Float, stage: String) {
        onProgress(fraction.coerceIn(0f, 1f), stage)
    }

    fun export(): ExportStats {
        val spec = parseProject()
        val outFile = File(outputPath)
        outFile.parentFile?.mkdirs()
        val workDir = outFile.parentFile ?: File(".")
        val stamp = System.currentTimeMillis()
        val tempVideo = File(workDir, ".export_video_$stamp.mp4")
        val tempAudio = File(workDir, ".export_audio_$stamp.m4a")
        try {
            progress(0.02f, "Encoding video")
            val videoStats = encodeVideo(spec, tempVideo)
            progress(0.7f, "Encoding audio")
            val hasAudio = encodeAudio(spec, tempAudio)
            progress(0.92f, "Muxing final file")
            checkCancelled()
            remux(tempVideo, if (hasAudio) tempAudio else null, outFile)
            progress(1f, "Done")
            return ExportStats(
                framesEncoded = videoStats.first,
                framesDropped = videoStats.second,
                bytesWritten = outFile.length(),
                durationUs = spec.durationUs,
                hasAudio = hasAudio
            )
        } catch (t: Throwable) {
            try {
                if (outFile.exists()) outFile.delete()
            } catch (_: Exception) {
            }
            throw t
        } finally {
            try {
                if (tempVideo.exists()) tempVideo.delete()
            } catch (_: Exception) {
            }
            try {
                if (tempAudio.exists()) tempAudio.delete()
            } catch (_: Exception) {
            }
        }
    }

    private fun timelineEndUs(startUs: Long, inUs: Long, outUs: Long, speed: Double): Long {
        return startUs + (((outUs - inUs).toDouble() / speed).toLong())
    }

    private fun parseProject(): ProjectSpec {
        val projectFile = File(projectPath)
        require(projectFile.exists()) { "Project file not found: $projectPath" }
        val root = JSONObject(projectFile.readText())
        val schema = root.optInt("schema_version", -1)
        require(schema == 1) { "Unsupported project schema version: $schema" }
        val width = root.optInt("width", 0)
        val height = root.optInt("height", 0)
        require(width > 0 && height > 0) { "Invalid canvas size ${width}x$height" }
        require(width % 2 == 0 && height % 2 == 0) { "Canvas dimensions must be even, got ${width}x$height" }
        val frameRate = root.optDouble("frame_rate", 30.0).toInt().coerceIn(1, 60)
        val tracks = root.optJSONArray("tracks") ?: throw IllegalArgumentException("Project has no tracks")
        val videoClips = ArrayList<VideoSegment>()
        val audioSegments = ArrayList<AudioSegment>()
        for (t in 0 until tracks.length()) {
            val track = tracks.getJSONObject(t)
            val kind = track.optString("kind", "")
            val muted = track.optBoolean("muted", false)
            if (muted) continue
            val clips = track.optJSONArray("clips") ?: continue
            for (c in 0 until clips.length()) {
                val clip = clips.getJSONObject(c)
                val seg = segmentFrom(clip)
                when (kind) {
                    "Video" -> {
                        videoClips.add(seg)
                        audioSegments.add(
                            AudioSegment(seg.clipId, seg.sourcePath, seg.startUs, seg.inUs, seg.outUs, seg.speed)
                        )
                    }
                    "Audio" -> audioSegments.add(
                        AudioSegment(seg.clipId, seg.sourcePath, seg.startUs, seg.inUs, seg.outUs, seg.speed)
                    )
                    else -> Unit
                }
            }
        }
        videoClips.sortBy { it.startUs }
        audioSegments.sortBy { it.startUs }
        require(videoClips.isNotEmpty()) { "Project has no video clips to export." }
        val durationUs = videoClips.maxOf { timelineEndUs(it.startUs, it.inUs, it.outUs, it.speed) }
        return ProjectSpec(width, height, frameRate, videoClips, audioSegments, durationUs)
    }

    private fun segmentFrom(clip: JSONObject): VideoSegment {
        val clipId = clip.optString("id", "clip")
        val sourcePath = clip.optString("source_path", "")
        require(sourcePath.isNotEmpty()) { "Clip $clipId has no source path." }
        require(File(sourcePath).exists()) {
            "Source clip is missing on this device: ${File(sourcePath).name} ($sourcePath)"
        }
        require(!clip.optBoolean("reversed", false)) {
            "Clip $clipId uses reverse playback, which native export does not support yet. Remove reverse to export."
        }
        require(!clip.optBoolean("frozen", false)) {
            "Clip $clipId uses a frozen frame, which native export does not support yet. Unfreeze the clip to export."
        }
        val speed = clip.optDouble("speed", 1.0)
        require(speed > 0.0) { "Clip $clipId has an invalid speed: $speed" }
        val inSec = clip.optDouble("in_sec", Double.NaN)
        val outSec = clip.optDouble("out_sec", Double.NaN)
        val startSec = clip.optDouble("start_sec", Double.NaN)
        require(!inSec.isNaN() && !outSec.isNaN() && !startSec.isNaN()) { "Clip $clipId has missing timing fields." }
        require(outSec > inSec) { "Clip $clipId has an empty trim range." }
        require(inSec >= 0.0 && startSec >= 0.0) { "Clip $clipId has a negative time." }
        return VideoSegment(
            clipId = clipId,
            sourcePath = sourcePath,
            startUs = (startSec * 1_000_000).toLong(),
            inUs = (inSec * 1_000_000).toLong(),
            outUs = (outSec * 1_000_000).toLong(),
            speed = speed
        )
    }

    private fun rotationFor(path: String): Int {
        val cached = rotationCache[path]
        if (cached != null) return cached
        var rotation = 0
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(path)
            val raw = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)
            val parsed = raw?.toIntOrNull() ?: 0
            rotation = ((parsed % 360) + 360) % 360
            if (rotation != 0 && rotation != 90 && rotation != 180 && rotation != 270) {
                rotation = 0
            }
        } catch (_: Exception) {
            rotation = 0
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
            }
        }
        rotationCache[path] = rotation
        return rotation
    }

    private fun encodeVideo(spec: ProjectSpec, tempVideo: File): Pair<Long, Long> {
        var encoder = MediaCodec.createEncoderByType("video/avc")
        var muxer: MediaMuxer? = null
        var muxerStarted = false
        var muxerStopped = false
        var encoded = 0L
        var dropped = 0L
        try {
            val bitRate = (spec.width.toLong() * spec.height.toLong() * spec.frameRate * 0.2).toInt()
                .coerceIn(500_000, 12_000_000)
            fun buildEncoderFormat(semiPlanar: Boolean): MediaFormat {
                return MediaFormat.createVideoFormat("video/avc", spec.width, spec.height).apply {
                    setInteger(
                        MediaFormat.KEY_COLOR_FORMAT,
                        if (semiPlanar) {
                            MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420SemiPlanar
                        } else {
                            MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Planar
                        }
                    )
                    setInteger(MediaFormat.KEY_BIT_RATE, bitRate)
                    setInteger(MediaFormat.KEY_FRAME_RATE, spec.frameRate)
                    setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
                    setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, spec.width * spec.height * 2)
                }
            }
            var semiPlanar = true
            try {
                encoder.configure(buildEncoderFormat(true), null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            } catch (_: Exception) {
                try {
                    encoder.release()
                } catch (_: Exception) {
                }
                encoder = MediaCodec.createEncoderByType("video/avc")
                semiPlanar = false
                encoder.configure(buildEncoderFormat(false), null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            }
            encoder.start()
            val mx = MediaMuxer(tempVideo.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            muxer = mx
            var trackIndex = -1
            val encInfo = MediaCodec.BufferInfo()

            fun drainEncoder(wait: Boolean) {
                while (true) {
                    val idx = encoder.dequeueOutputBuffer(encInfo, if (wait) 10000 else 0)
                    if (idx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        if (!muxerStarted) {
                            trackIndex = mx.addTrack(encoder.outputFormat)
                            mx.start()
                            muxerStarted = true
                        }
                    } else if (idx >= 0) {
                        val buffer = encoder.getOutputBuffer(idx)
                        if (buffer != null && encInfo.size > 0 && muxerStarted) {
                            buffer.position(encInfo.offset)
                            buffer.limit(encInfo.offset + encInfo.size)
                            mx.writeSampleData(trackIndex, buffer, encInfo)
                            encoded += 1
                        }
                        encoder.releaseOutputBuffer(idx, false)
                        if ((encInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) return
                    } else {
                        return
                    }
                }
            }

            var pendingData: ByteArray? = null
            var pendingPts = 0L
            fun tryFeedPending(): Boolean {
                val data = pendingData ?: return true
                val idx = encoder.dequeueInputBuffer(0)
                if (idx < 0) return false
                val buffer = encoder.getInputBuffer(idx) ?: return false
                buffer.clear()
                buffer.put(data)
                encoder.queueInputBuffer(idx, 0, data.size, pendingPts, 0)
                pendingData = null
                return true
            }

            fun queueFrame(data: ByteArray, ptsUs: Long) {
                var guard = 0
                while (pendingData != null) {
                    if (!tryFeedPending()) {
                        drainEncoder(false)
                    }
                    guard += 1
                    if (guard > 10000) throw IllegalStateException("Video encoder stopped accepting frames.")
                    checkCancelled()
                }
                pendingData = data
                pendingPts = ptsUs
                if (!tryFeedPending()) {
                    drainEncoder(false)
                }
            }

            var lastPts = -1L
            for (segment in spec.videoClips) {
                checkCancelled()
                val extractor = MediaExtractor()
                var decoder: MediaCodec? = null
                try {
                    extractor.setDataSource(segment.sourcePath)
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
                    val format = sourceFormat
                        ?: throw IllegalArgumentException("Clip ${segment.clipId} has no video track: ${File(segment.sourcePath).name}")
                    extractor.selectTrack(trackIndex)
                    val rotation = rotationFor(segment.sourcePath)
                    val decoderFormat = MediaFormat()
                    decoderFormat.setString(MediaFormat.KEY_MIME, mime)
                    copyFormatValue(format, decoderFormat, MediaFormat.KEY_WIDTH)
                    copyFormatValue(format, decoderFormat, MediaFormat.KEY_HEIGHT)
                    copyFormatValue(format, decoderFormat, MediaFormat.KEY_FRAME_RATE)
                    copyFormatValue(format, decoderFormat, MediaFormat.KEY_MAX_INPUT_SIZE)
                    copyFormatValue(format, decoderFormat, MediaFormat.KEY_PROFILE)
                    copyFormatValue(format, decoderFormat, MediaFormat.KEY_LEVEL)
                    copyFormatValue(format, decoderFormat, "csd-0")
                    copyFormatValue(format, decoderFormat, "csd-1")
                    decoderFormat.setInteger(
                        MediaFormat.KEY_COLOR_FORMAT,
                        MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible
                    )
                    val dec = MediaCodec.createDecoderByType(mime)
                    decoder = dec
                    dec.configure(decoderFormat, null, null, 0)
                    dec.start()
                    val seekUs = maxOf(0L, segment.inUs - 500_000L)
                    extractor.seekTo(seekUs, MediaExtractor.SEEK_TO_CLOSEST_SYNC)
                    var inputEos = false
                    var outputEos = false
                    var segmentDone = false
                    val info = MediaCodec.BufferInfo()
                    while (!outputEos && !segmentDone) {
                        checkCancelled()
                        if (!inputEos) {
                            val inIdx = dec.dequeueInputBuffer(0)
                            if (inIdx >= 0) {
                                val inputBuffer = dec.getInputBuffer(inIdx)
                                if (inputBuffer == null) {
                                    dec.queueInputBuffer(inIdx, 0, 0, 0, 0)
                                } else {
                                    val size = extractor.readSampleData(inputBuffer, 0)
                                    if (size < 0) {
                                        dec.queueInputBuffer(inIdx, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                                        inputEos = true
                                    } else {
                                        dec.queueInputBuffer(inIdx, 0, size, extractor.sampleTime, 0)
                                        extractor.advance()
                                    }
                                }
                            }
                        }
                        val outIdx = dec.dequeueOutputBuffer(info, 10000)
                        if (outIdx >= 0) {
                            val srcPts = info.presentationTimeUs
                            val isEos = (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0
                            if (srcPts >= segment.outUs) {
                                segmentDone = true
                            } else if (srcPts >= segment.inUs && !isEos && info.size > 0) {
                                val handle = accountant.acquireFrame()
                                if (handle >= 0) {
                                    try {
                                        val image = dec.getOutputImage(outIdx)
                                        if (image != null) {
                                            try {
                                                val planar = YuvFrames.imageToPlanar(image)
                                                val transformed = YuvFrames.transform(
                                                    planar,
                                                    rotation,
                                                    spec.width,
                                                    spec.height
                                                )
                                                val data = YuvFrames.toLayout(transformed, semiPlanar)
                                                var outPts = segment.startUs +
                                                    ((srcPts - segment.inUs).toDouble() / segment.speed).toLong()
                                                if (outPts <= lastPts) outPts = lastPts + 1
                                                lastPts = outPts
                                                queueFrame(data, outPts)
                                                val frac = if (spec.durationUs > 0) {
                                                    outPts.toFloat() / spec.durationUs.toFloat()
                                                } else {
                                                    0f
                                                }
                                                progress(0.02f + 0.68f * frac, "Encoding video")
                                            } finally {
                                                try {
                                                    image.close()
                                                } catch (_: Exception) {
                                                }
                                            }
                                        }
                                    } finally {
                                        accountant.releaseFrame(handle)
                                    }
                                } else {
                                    dropped += 1
                                }
                            }
                            dec.releaseOutputBuffer(outIdx, false)
                            if (isEos) outputEos = true
                        }
                    }
                } finally {
                    try {
                        decoder?.stop()
                    } catch (_: Exception) {
                    }
                    try {
                        decoder?.release()
                    } catch (_: Exception) {
                    }
                    extractor.release()
                }
                drainEncoder(false)
            }

            var guard = 0
            while (pendingData != null) {
                if (!tryFeedPending()) {
                    drainEncoder(false)
                }
                guard += 1
                if (guard > 10000) throw IllegalStateException("Video encoder stopped accepting frames.")
                checkCancelled()
            }
            var videoEosQueued = false
            var videoEosGuard = 0
            while (!videoEosQueued) {
                val eosIdx = encoder.dequeueInputBuffer(10000)
                if (eosIdx >= 0) {
                    encoder.queueInputBuffer(eosIdx, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                    videoEosQueued = true
                } else {
                    drainEncoder(false)
                }
                videoEosGuard += 1
                if (videoEosGuard > 1000) throw IllegalStateException("Video encoder did not accept end of stream.")
                checkCancelled()
            }
            var encoderEos = false
            var drainGuard = 0
            while (!encoderEos) {
                checkCancelled()
                drainGuard += 1
                if (drainGuard > 1000) throw IllegalStateException("Video encoder did not finish.")
                val idx = encoder.dequeueOutputBuffer(encInfo, 10000)
                if (idx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    if (!muxerStarted) {
                        trackIndex = mx.addTrack(encoder.outputFormat)
                        mx.start()
                        muxerStarted = true
                    }
                } else if (idx >= 0) {
                    val buffer = encoder.getOutputBuffer(idx)
                    if (buffer != null && encInfo.size > 0 && muxerStarted) {
                        buffer.position(encInfo.offset)
                        buffer.limit(encInfo.offset + encInfo.size)
                        mx.writeSampleData(trackIndex, buffer, encInfo)
                        encoded += 1
                    }
                    encoder.releaseOutputBuffer(idx, false)
                    if ((encInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                        encoderEos = true
                    }
                }
            }
            if (muxerStarted) {
                mx.stop()
                muxerStopped = true
            }
            require(encoded > 0) { "Video encoding produced no frames. Check the source clips." }
            require(tempVideo.length() > 0) { "Video encoding produced an empty file." }
            return Pair(encoded, dropped)
        } finally {
            if (muxerStarted && !muxerStopped) {
                try {
                    muxer?.stop()
                } catch (_: Exception) {
                }
            }
            try {
                muxer?.release()
            } catch (_: Exception) {
            }
            try {
                encoder.stop()
            } catch (_: Exception) {
            }
            try {
                encoder.release()
            } catch (_: Exception) {
            }
        }
    }

    private fun copyFormatValue(from: MediaFormat, to: MediaFormat, key: String) {
        if (!from.containsKey(key)) return
        try {
            to.setInteger(key, from.getInteger(key))
            return
        } catch (_: Exception) {
        }
        try {
            to.setLong(key, from.getLong(key))
            return
        } catch (_: Exception) {
        }
        try {
            to.setFloat(key, from.getFloat(key))
            return
        } catch (_: Exception) {
        }
        try {
            val stringValue = from.getString(key)
            if (stringValue != null) {
                to.setString(key, stringValue)
            }
            return
        } catch (_: Exception) {
        }
        try {
            val bufferValue = from.getByteBuffer(key) ?: return
            val copy = ByteBuffer.allocateDirect(bufferValue.remaining())
            val duplicate = bufferValue.duplicate()
            copy.put(duplicate)
            copy.position(0)
            to.setByteBuffer(key, copy)
        } catch (_: Exception) {
        }
    }

    private fun encodeAudio(spec: ProjectSpec, tempAudio: File): Boolean {
        val usable = ArrayList<Pair<AudioSegment, Int>>()
        for (segment in spec.audioSegments) {
            val extractor = MediaExtractor()
            try {
                extractor.setDataSource(segment.sourcePath)
                var found = -1
                for (i in 0 until extractor.trackCount) {
                    val mime = extractor.getTrackFormat(i).getString(MediaFormat.KEY_MIME) ?: ""
                    if (mime.startsWith("audio/")) {
                        found = i
                        break
                    }
                }
                if (found >= 0) {
                    usable.add(Pair(segment, found))
                }
            } catch (_: Exception) {
            } finally {
                try {
                    extractor.release()
                } catch (_: Exception) {
                }
            }
        }
        if (usable.isEmpty()) return false

        val sampleRate = 44100
        val encoder = MediaCodec.createEncoderByType("audio/mp4a-latm")
        var muxer: MediaMuxer? = null
        var muxerStarted = false
        var muxerStopped = false
        var anySamples = false
        var totalFramesFed = 0L
        try {
            val encoderFormat = MediaFormat.createAudioFormat("audio/mp4a-latm", sampleRate, 2).apply {
                setInteger(MediaFormat.KEY_BIT_RATE, 128000)
                setInteger("aac-profile", 2)
                setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 8192)
            }
            encoder.configure(encoderFormat, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            encoder.start()
            val mx = MediaMuxer(tempAudio.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            muxer = mx
            var trackIndex = -1
            val encInfo = MediaCodec.BufferInfo()

            fun drainEncoder(wait: Boolean) {
                while (true) {
                    val idx = encoder.dequeueOutputBuffer(encInfo, if (wait) 10000 else 0)
                    if (idx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        if (!muxerStarted) {
                            trackIndex = mx.addTrack(encoder.outputFormat)
                            mx.start()
                            muxerStarted = true
                        }
                    } else if (idx >= 0) {
                        val buffer = encoder.getOutputBuffer(idx)
                        if (buffer != null && encInfo.size > 0 && muxerStarted) {
                            buffer.position(encInfo.offset)
                            buffer.limit(encInfo.offset + encInfo.size)
                            mx.writeSampleData(trackIndex, buffer, encInfo)
                            anySamples = true
                        }
                        encoder.releaseOutputBuffer(idx, false)
                        if ((encInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) return
                    } else {
                        return
                    }
                }
            }

            fun ptsForFrame(frameIndex: Long): Long {
                return frameIndex * 1_000_000L / sampleRate
            }

            fun feedPcm(shorts: ShortArray, frameCount: Int) {
                var offset = 0
                while (offset < frameCount) {
                    checkCancelled()
                    val chunkFrames = minOf(256, frameCount - offset)
                    var idx = encoder.dequeueInputBuffer(10000)
                    var guard = 0
                    while (idx < 0) {
                        drainEncoder(false)
                        idx = encoder.dequeueInputBuffer(10000)
                        guard += 1
                        if (guard > 1000) throw IllegalStateException("Audio encoder stopped accepting samples.")
                    }
                    val inputBuffer = encoder.getInputBuffer(idx)
                        ?: throw IllegalStateException("Audio encoder input buffer unavailable.")
                    inputBuffer.clear()
                    val shortBuffer = inputBuffer.asShortBuffer()
                    shortBuffer.put(shorts, offset * 2, chunkFrames * 2)
                    val pts = ptsForFrame(totalFramesFed)
                    encoder.queueInputBuffer(idx, 0, chunkFrames * 4, pts, 0)
                    totalFramesFed += chunkFrames
                    offset += chunkFrames
                    drainEncoder(false)
                }
            }

            fun feedSilence(frameCount: Long) {
                var remaining = frameCount
                val silence = ShortArray(256 * 2)
                while (remaining > 0) {
                    val chunk = minOf(256L, remaining).toInt()
                    feedPcm(silence, chunk)
                    remaining -= chunk
                }
            }

            for ((segment, audioTrack) in usable) {
                checkCancelled()
                progress(0.7f + 0.22f * (segment.startUs.toFloat() / maxOf(1L, spec.durationUs).toFloat()), "Encoding audio")
                val extractor = MediaExtractor()
                var decoder: MediaCodec? = null
                try {
                    extractor.setDataSource(segment.sourcePath)
                    extractor.selectTrack(audioTrack)
                    val audioFormat = extractor.getTrackFormat(audioTrack)
                    val sourceRate = if (audioFormat.containsKey(MediaFormat.KEY_SAMPLE_RATE)) {
                        audioFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                    } else {
                        44100
                    }
                    val sourceChannels = if (audioFormat.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) {
                        maxOf(1, audioFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT))
                    } else {
                        1
                    }
                    val mime = audioFormat.getString(MediaFormat.KEY_MIME) ?: "audio/mp4a-latm"
                    val dec = MediaCodec.createDecoderByType(mime)
                    decoder = dec
                    dec.configure(audioFormat, null, null, 0)
                    dec.start()
                    extractor.seekTo(segment.inUs, MediaExtractor.SEEK_TO_CLOSEST_SYNC)
                    var inputEos = false
                    var outputEos = false
                    val info = MediaCodec.BufferInfo()
                    while (!outputEos) {
                        checkCancelled()
                        if (!inputEos) {
                            val inIdx = dec.dequeueInputBuffer(0)
                            if (inIdx >= 0) {
                                val inputBuffer = dec.getInputBuffer(inIdx)
                                if (inputBuffer == null) {
                                    dec.queueInputBuffer(inIdx, 0, 0, 0, 0)
                                } else {
                                    val size = extractor.readSampleData(inputBuffer, 0)
                                    if (size < 0) {
                                        dec.queueInputBuffer(inIdx, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                                        inputEos = true
                                    } else {
                                        dec.queueInputBuffer(inIdx, 0, size, extractor.sampleTime, 0)
                                        extractor.advance()
                                    }
                                }
                            }
                        }
                        val outIdx = dec.dequeueOutputBuffer(info, 10000)
                        if (outIdx >= 0) {
                            val isEos = (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0
                            if (info.size > 0 && !isEos) {
                                val buffer = dec.getOutputBuffer(outIdx)
                                if (buffer != null) {
                                    val duplicate = buffer.duplicate()
                                    duplicate.position(info.offset)
                                    duplicate.limit(info.offset + info.size)
                                    val shortBuffer = duplicate.asShortBuffer()
                                    val sourceShorts = ShortArray(shortBuffer.remaining())
                                    shortBuffer.get(sourceShorts)
                                    val sourceFrames = sourceShorts.size / sourceChannels
                                    if (sourceFrames > 0) {
                                        val bufSrcUs = info.presentationTimeUs.toDouble()
                                        val bufTimelineUs = segment.startUs.toDouble() +
                                            (bufSrcUs - segment.inUs.toDouble()) / segment.speed
                                        val expectedTimelineUs = ptsForFrame(totalFramesFed).toDouble()
                                        val effectiveTimelineUs = maxOf(
                                            bufTimelineUs,
                                            segment.startUs.toDouble(),
                                            expectedTimelineUs
                                        )
                                        val srcUsAtEffective = segment.inUs.toDouble() +
                                            (effectiveTimelineUs - segment.startUs.toDouble()) * segment.speed
                                        var firstKept = (srcUsAtEffective - bufSrcUs) * sourceRate / 1_000_000.0
                                        if (firstKept < 0.0) firstKept = 0.0
                                        if (firstKept > sourceFrames) firstKept = sourceFrames.toDouble()
                                        var keepEnd = (segment.outUs.toDouble() - bufSrcUs) * sourceRate / 1_000_000.0
                                        if (keepEnd > sourceFrames) keepEnd = sourceFrames.toDouble()
                                        if (keepEnd > firstKept) {
                                            val gapFrames = ((effectiveTimelineUs - expectedTimelineUs) * sampleRate / 1_000_000.0)
                                                .toLong().coerceAtLeast(0L)
                                            if (gapFrames > 0) {
                                                feedSilence(gapFrames)
                                            }
                                            val step = segment.speed * sourceRate.toDouble() / sampleRate.toDouble()
                                            val outCapacity = (((keepEnd - firstKept) / step).toInt() + 2) * 2
                                            val stereo = ShortArray(outCapacity)
                                            var outFrames = 0
                                            var srcPos = firstKept
                                            while (srcPos < keepEnd) {
                                                val srcIndex = srcPos.toInt().coerceIn(0, sourceFrames - 1)
                                                val base = srcIndex * sourceChannels
                                                val left = sourceShorts[base].toInt()
                                                val right = if (sourceChannels >= 2) {
                                                    sourceShorts[base + 1].toInt()
                                                } else {
                                                    left
                                                }
                                                stereo[outFrames * 2] = left.toShort()
                                                stereo[outFrames * 2 + 1] = right.toShort()
                                                outFrames += 1
                                                srcPos += step
                                            }
                                            if (outFrames > 0) {
                                                feedPcm(stereo, outFrames)
                                            }
                                        }
                                    }
                                }
                            }
                            dec.releaseOutputBuffer(outIdx, false)
                            if (isEos) outputEos = true
                            if (info.presentationTimeUs >= segment.outUs && inputEos) {
                                outputEos = true
                            }
                        }
                    }
                } finally {
                    try {
                        decoder?.stop()
                    } catch (_: Exception) {
                    }
                    try {
                        decoder?.release()
                    } catch (_: Exception) {
                    }
                    extractor.release()
                }
                drainEncoder(false)
            }

            val audioEndUs = spec.audioSegments.maxOf { timelineEndUs(it.startUs, it.inUs, it.outUs, it.speed) }
            val fedEndUs = ptsForFrame(totalFramesFed)
            if (audioEndUs > fedEndUs) {
                val missing = (audioEndUs - fedEndUs) * sampleRate / 1_000_000L
                if (missing > 0) {
                    feedSilence(missing)
                }
            }
            var audioEosQueued = false
            var audioEosGuard = 0
            while (!audioEosQueued) {
                val eosIdx = encoder.dequeueInputBuffer(10000)
                if (eosIdx >= 0) {
                    encoder.queueInputBuffer(eosIdx, 0, 0, ptsForFrame(totalFramesFed), MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                    audioEosQueued = true
                } else {
                    drainEncoder(false)
                }
                audioEosGuard += 1
                if (audioEosGuard > 1000) throw IllegalStateException("Audio encoder did not accept end of stream.")
                checkCancelled()
            }
            var encoderEos = false
            var drainGuard = 0
            while (!encoderEos) {
                checkCancelled()
                drainGuard += 1
                if (drainGuard > 1000) throw IllegalStateException("Audio encoder did not finish.")
                val idx = encoder.dequeueOutputBuffer(encInfo, 10000)
                if (idx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    if (!muxerStarted) {
                        trackIndex = mx.addTrack(encoder.outputFormat)
                        mx.start()
                        muxerStarted = true
                    }
                } else if (idx >= 0) {
                    val buffer = encoder.getOutputBuffer(idx)
                    if (buffer != null && encInfo.size > 0 && muxerStarted) {
                        buffer.position(encInfo.offset)
                        buffer.limit(encInfo.offset + encInfo.size)
                        mx.writeSampleData(trackIndex, buffer, encInfo)
                        anySamples = true
                    }
                    encoder.releaseOutputBuffer(idx, false)
                    if ((encInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                        encoderEos = true
                    }
                }
            }
            if (muxerStarted) {
                mx.stop()
                muxerStopped = true
            }
            if (!anySamples || tempAudio.length() == 0L) {
                return false
            }
            return true
        } finally {
            if (muxerStarted && !muxerStopped) {
                try {
                    muxer?.stop()
                } catch (_: Exception) {
                }
            }
            try {
                muxer?.release()
            } catch (_: Exception) {
            }
            try {
                encoder.stop()
            } catch (_: Exception) {
            }
            try {
                encoder.release()
            } catch (_: Exception) {
            }
        }
    }

    private fun remux(videoFile: File, audioFile: File?, outputFile: File) {
        val videoExtractor = MediaExtractor()
        var audioExtractor: MediaExtractor? = null
        var muxer: MediaMuxer? = null
        var muxerStarted = false
        var muxerStopped = false
        try {
            videoExtractor.setDataSource(videoFile.absolutePath)
            val videoTrack = findTrack(videoExtractor, "video/")
            require(videoTrack >= 0) { "Encoded video has no video track." }
            videoExtractor.selectTrack(videoTrack)
            val videoFormat = videoExtractor.getTrackFormat(videoTrack)

            var audioTrack = -1
            var audioFormat: MediaFormat? = null
            if (audioFile != null && audioFile.exists() && audioFile.length() > 0) {
                val ex = MediaExtractor()
                ex.setDataSource(audioFile.absolutePath)
                val found = findTrack(ex, "audio/")
                if (found >= 0) {
                    audioTrack = found
                    audioFormat = ex.getTrackFormat(found)
                    ex.selectTrack(found)
                    audioExtractor = ex
                } else {
                    ex.release()
                }
            }

            val mx = MediaMuxer(outputFile.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            muxer = mx
            val outVideoTrack = mx.addTrack(videoFormat)
            val outAudioTrack = if (audioFormat != null) mx.addTrack(audioFormat) else -1
            mx.start()
            muxerStarted = true

            val videoReader = SampleReader(videoExtractor)
            val audioReader = audioExtractor?.let { SampleReader(it) }
            while (true) {
                checkCancelled()
                val videoTime = videoReader.currentTimeUs()
                val audioTime = audioReader?.currentTimeUs() ?: -1L
                if (videoTime < 0 && audioTime < 0) break
                if (audioReader == null || (videoTime >= 0 && (audioTime < 0 || videoTime <= audioTime))) {
                    val sample = videoReader.readCurrent()
                    if (sample != null) {
                        mx.writeSampleData(outVideoTrack, sample.buffer, sample.info)
                    }
                } else {
                    val sample = audioReader.readCurrent()
                    if (sample != null && outAudioTrack >= 0) {
                        mx.writeSampleData(outAudioTrack, sample.buffer, sample.info)
                    }
                }
            }
            mx.stop()
            muxerStopped = true
        } finally {
            if (muxerStarted && !muxerStopped) {
                try {
                    muxer?.stop()
                } catch (_: Exception) {
                }
            }
            try {
                muxer?.release()
            } catch (_: Exception) {
            }
            try {
                videoExtractor.release()
            } catch (_: Exception) {
            }
            try {
                audioExtractor?.release()
            } catch (_: Exception) {
            }
        }
    }

    private fun findTrack(extractor: MediaExtractor, prefix: String): Int {
        for (i in 0 until extractor.trackCount) {
            val mime = extractor.getTrackFormat(i).getString(MediaFormat.KEY_MIME) ?: ""
            if (mime.startsWith(prefix)) return i
        }
        return -1
    }

    private class SampleData(val buffer: ByteBuffer, val info: MediaCodec.BufferInfo)

    private inner class SampleReader(private val extractor: MediaExtractor) {
        private val buffer = ByteBuffer.allocateDirect(2 * 1024 * 1024)
        private var currentSize = -1
        private var currentPts = -1L
        private var currentFlags = 0

        init {
            advance()
        }

        fun currentTimeUs(): Long {
            return if (currentSize < 0) -1L else currentPts
        }

        fun readCurrent(): SampleData? {
            if (currentSize < 0) return null
            val info = MediaCodec.BufferInfo()
            info.offset = 0
            info.size = currentSize
            info.presentationTimeUs = currentPts
            info.flags = currentFlags
            val outBuffer = ByteBuffer.allocateDirect(currentSize)
            val duplicate = buffer.duplicate()
            duplicate.position(0)
            duplicate.limit(currentSize)
            outBuffer.put(duplicate)
            outBuffer.position(0)
            val result = SampleData(outBuffer, info)
            advance()
            return result
        }

        private fun advance() {
            buffer.clear()
            val size = extractor.readSampleData(buffer, 0)
            if (size < 0) {
                currentSize = -1
                currentPts = -1L
                currentFlags = 0
                return
            }
            currentSize = size
            currentPts = extractor.sampleTime
            currentFlags = if ((extractor.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC) != 0) {
                MediaCodec.BUFFER_FLAG_KEY_FRAME
            } else {
                0
            }
            extractor.advance()
        }
    }
}
