package com.proeditor.pro_video_editor_app

import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.nio.ByteBuffer
import kotlin.math.abs

data class ProbeResult(
    val width: Int,
    val height: Int,
    val durationMs: Long,
    val rotation: Int,
    val hasVideo: Boolean,
    val hasAudio: Boolean,
    val firstVideoPtsUs: Long,
    val firstAudioPtsUs: Long,
    val lastVideoPtsUs: Long,
    val lastAudioPtsUs: Long
)

@RunWith(AndroidJUnit4::class)
class MediaCodecExportTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val testContext = instrumentation.context
    private val targetContext = instrumentation.targetContext

    private fun copyAsset(name: String): File {
        val dir = File(targetContext.cacheDir, "test_inputs")
        dir.mkdirs()
        val out = File(dir, name)
        testContext.assets.open(name).use { input ->
            out.outputStream().use { output ->
                input.copyTo(output)
            }
        }
        return out
    }

    private fun clipJson(id: String, path: String, startSec: Double, inSec: Double, outSec: Double): String {
        return """{"id":"$id","source_path":"$path","proxy_path":null,"start_sec":$startSec,"in_sec":$inSec,"out_sec":$outSec,"speed":1.0,"reversed":false,"frozen":false,"opacity":1.0,"keyframes":[]}"""
    }

    private fun writeProject(name: String, width: Int, height: Int, clips: List<String>): File {
        val dir = File(targetContext.cacheDir, "test_projects")
        dir.mkdirs()
        val file = File(dir, name)
        val clipsJoined = clips.joinToString(",")
        val json = """{"schema_version":1,"id":"prj-test","name":"EmulatorTest","width":$width,"height":$height,"frame_rate":30.0,"duration_sec":0.0,"tracks":[{"id":"v1","kind":"Video","name":"Video 1","muted":false,"locked":false,"clips":[$clipsJoined]}],"markers":[],"created_at_unix_ms":0,"updated_at_unix_ms":0}"""
        file.writeText(json)
        return file
    }

    private fun runExport(projectFile: File, outputName: String): Pair<File, ExportStats> {
        val output = File(File(targetContext.cacheDir, "exports"), outputName)
        output.parentFile?.mkdirs()
        if (output.exists()) output.delete()
        val accountant = NativeFrameAccountant.create(0, 2, 4L * 1024L * 1024L)
        try {
            val exporter = MediaCodecProjectExporter(
                projectPath = projectFile.absolutePath,
                outputPath = output.absolutePath,
                accountant = accountant
            )
            val stats = exporter.export()
            return Pair(output, stats)
        } finally {
            accountant.close()
        }
    }

    private fun probe(file: File): ProbeResult {
        val retriever = MediaMetadataRetriever()
        var width = 0
        var height = 0
        var durationMs = 0L
        var rotation = 0
        try {
            retriever.setDataSource(file.absolutePath)
            width = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toIntOrNull() ?: 0
            height = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toIntOrNull() ?: 0
            durationMs = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
            rotation = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull() ?: 0
        } finally {
            retriever.release()
        }
        var hasVideo = false
        var hasAudio = false
        var firstVideo = -1L
        var lastVideo = -1L
        var firstAudio = -1L
        var lastAudio = -1L
        val extractor = MediaExtractor()
        try {
            extractor.setDataSource(file.absolutePath)
            for (index in 0 until extractor.trackCount) {
                val format = extractor.getTrackFormat(index)
                val mime = format.getString(MediaFormat.KEY_MIME) ?: ""
                val isVideo = mime.startsWith("video/")
                val isAudio = mime.startsWith("audio/")
                if (!isVideo && !isAudio) continue
                if (isVideo) hasVideo = true
                if (isAudio) hasAudio = true
                val single = MediaExtractor()
                try {
                    single.setDataSource(file.absolutePath)
                    single.selectTrack(index)
                    val buffer = ByteBuffer.allocateDirect(512 * 1024)
                    var first = -1L
                    var last = -1L
                    while (true) {
                        val size = single.readSampleData(buffer, 0)
                        if (size < 0) break
                        val pts = single.sampleTime
                        if (first < 0) first = pts
                        last = pts
                        single.advance()
                    }
                    if (isVideo) {
                        firstVideo = first
                        lastVideo = last
                    } else {
                        firstAudio = first
                        lastAudio = last
                    }
                } finally {
                    single.release()
                }
            }
        } finally {
            extractor.release()
        }
        return ProbeResult(width, height, durationMs, rotation, hasVideo, hasAudio, firstVideo, firstAudio, lastVideo, lastAudio)
    }

    @Test(timeout = 120_000)
    fun jniCoreLoadsAndAccountsFrames() {
        val slotBytes = 1024L * 1024L
        val accountant = NativeFrameAccountant.create(0, 2, slotBytes)
        try {
            assertEquals(slotBytes * 2, accountant.poolTotalBytes)
            val handle = accountant.acquireFrame()
            assertTrue("JNI pool acquire failed", handle >= 0)
            assertEquals(slotBytes, accountant.liveBytes())
            assertEquals(1, accountant.usedSlots())
            accountant.releaseFrame(handle)
            assertEquals(0L, accountant.liveBytes())
            assertEquals(0, accountant.usedSlots())
        } finally {
            accountant.close()
        }
    }

    @Test(timeout = 180_000)
    fun exportSplitAndTrimmedClipsWithAudio() {
        val source = copyAsset("sample_with_audio.mp4")
        val project = writeProject(
            "split_trim.json",
            320,
            240,
            listOf(
                clipJson("c1", source.absolutePath, 0.0, 0.5, 2.0),
                clipJson("c2", source.absolutePath, 1.5, 2.0, 3.0)
            )
        )
        val (output, stats) = runExport(project, "split_trim.mp4")
        assertTrue(output.exists() && output.length() > 0)
        assertTrue(stats.hasAudio)
        assertTrue(stats.framesEncoded >= 40)
        val result = probe(output)
        assertEquals(320, result.width)
        assertEquals(240, result.height)
        assertTrue(result.hasVideo)
        assertTrue(result.hasAudio)
        assertTrue(
            "duration ${result.durationMs}ms not within 2.5s +/-0.75s",
            abs(result.durationMs - 2500L) <= 750L
        )
        assertTrue("no video samples probed", result.firstVideoPtsUs >= 0)
        assertTrue("no audio samples probed", result.firstAudioPtsUs >= 0)
        val syncGapUs = abs(result.firstVideoPtsUs - result.firstAudioPtsUs)
        assertTrue("A/V start gap ${syncGapUs}us exceeds 250ms", syncGapUs <= 250_000L)
        assertTrue(
            "last video pts ${result.lastVideoPtsUs}us too far from 2.5s",
            result.lastVideoPtsUs in 1_600_000L..2_600_000L
        )
    }

    @Test(timeout = 180_000)
    fun exportSilentClipHasNoAudioTrack() {
        val source = copyAsset("sample_no_audio.mp4")
        val project = writeProject(
            "silent.json",
            176,
            144,
            listOf(clipJson("c1", source.absolutePath, 0.0, 0.0, 2.0))
        )
        val (output, stats) = runExport(project, "silent.mp4")
        assertTrue(output.exists() && output.length() > 0)
        assertFalse(stats.hasAudio)
        val result = probe(output)
        assertEquals(176, result.width)
        assertEquals(144, result.height)
        assertTrue(result.hasVideo)
        assertFalse(result.hasAudio)
        assertTrue(
            "duration ${result.durationMs}ms not within 2.0s +/-0.75s",
            abs(result.durationMs - 2000L) <= 750L
        )
    }

    @Test(timeout = 180_000)
    fun exportRotatedClipBakesRotationIntoPixels() {
        val source = copyAsset("sample_rotated.mp4")
        val project = writeProject(
            "rotated.json",
            360,
            540,
            listOf(clipJson("c1", source.absolutePath, 0.0, 0.0, 2.0))
        )
        val (output, stats) = runExport(project, "rotated.mp4")
        assertTrue(output.exists() && output.length() > 0)
        assertTrue(stats.hasAudio)
        val result = probe(output)
        assertEquals("rotated output width should be portrait", 360, result.width)
        assertEquals("rotated output height should be portrait", 540, result.height)
        assertTrue(result.hasVideo)
        assertTrue(result.hasAudio)
        assertTrue(
            "duration ${result.durationMs}ms not within 2.0s +/-0.75s",
            abs(result.durationMs - 2000L) <= 750L
        )
    }

    @Test(timeout = 180_000)
    fun exportMixedResolutionsFillsSilentAudioGap() {
        val withAudio = copyAsset("sample_with_audio.mp4")
        val silent = copyAsset("sample_no_audio.mp4")
        val project = writeProject(
            "mixed.json",
            320,
            240,
            listOf(
                clipJson("c1", withAudio.absolutePath, 0.0, 0.0, 2.0),
                clipJson("c2", silent.absolutePath, 2.0, 0.0, 2.0)
            )
        )
        val (output, stats) = runExport(project, "mixed.mp4")
        assertTrue(output.exists() && output.length() > 0)
        assertTrue(stats.hasAudio)
        val result = probe(output)
        assertEquals(320, result.width)
        assertEquals(240, result.height)
        assertTrue(result.hasVideo)
        assertTrue(result.hasAudio)
        assertTrue(
            "duration ${result.durationMs}ms not within 4.0s +/-0.75s",
            abs(result.durationMs - 4000L) <= 750L
        )
        assertTrue("no audio samples probed", result.firstAudioPtsUs >= 0)
        assertTrue(
            "audio should cover the silent second clip, last pts ${result.lastAudioPtsUs}us",
            result.lastAudioPtsUs > 3_000_000L
        )
        val syncGapUs = abs(result.firstVideoPtsUs - result.firstAudioPtsUs)
        assertTrue("A/V start gap ${syncGapUs}us exceeds 250ms", syncGapUs <= 250_000L)
    }
}
