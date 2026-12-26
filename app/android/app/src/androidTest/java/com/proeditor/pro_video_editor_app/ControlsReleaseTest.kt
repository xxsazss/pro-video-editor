package com.proeditor.pro_video_editor_app

import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import androidx.test.uiautomator.By
import androidx.test.uiautomator.UiDevice
import androidx.test.uiautomator.UiObject2
import androidx.test.uiautomator.Until
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.After
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.io.ByteArrayOutputStream

@RunWith(AndroidJUnit4::class)
class ControlsReleaseTest {
    private lateinit var device: UiDevice
    private var scenario: ActivityScenario<MainActivity>? = null

    @Before
    fun setUp() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        device = UiDevice.getInstance(instrumentation)
        val targetContext = instrumentation.targetContext
        // Flutter's Android Directory.systemTemp uses code_cache, while some
        // test runs also leave data in cache. Clear both before every launch.
        listOfNotNull(targetContext.cacheDir, targetContext.codeCacheDir, targetContext.filesDir)
            .forEach { dir -> File(dir, "pro_video_editor").deleteRecursively() }
        scenario = ActivityScenario.launch(MainActivity::class.java)
        waitForText("Import", 60000)
        waitForText("sample_clip.mp4", 60000)
        device.waitForIdle(1000)
    }

    @After
    fun tearDown() {
        scenario?.close()
        scenario = null
    }

    private fun waitForObject(timeoutMs: Long, finder: () -> UiObject2?): UiObject2? {
        val deadline = System.currentTimeMillis() + timeoutMs
        while (true) {
            val found = finder()
            if (found != null) return found
            if (System.currentTimeMillis() >= deadline) return null
            Thread.sleep(250)
        }
    }

    private fun findTextOrDescription(text: String): UiObject2? {
        return device.findObject(By.text(text)) ?: device.findObject(By.desc(text))
    }

    private fun findTextOrDescriptionContaining(part: String): UiObject2? {
        return device.findObject(By.textContains(part)) ?:
            device.findObject(By.descContains(part))
    }

    private fun waitForText(text: String, timeoutMs: Long = 20000): UiObject2 {
        val found = waitForObject(timeoutMs) { findTextOrDescription(text) }
        if (found == null) {
            val visible = (device.findObjects(By.textContains("")) +
                device.findObjects(By.descContains("")))
                .map { it.text?.takeIf { value -> value.isNotEmpty() } ?:
                    it.contentDescription }
                .filter { !it.isNullOrEmpty() }
                .distinct()
                .take(25)
            val pkg = device.currentPackageName
            val hierarchy = ByteArrayOutputStream()
            device.dumpWindowHierarchy(hierarchy)
            val accessibility = hierarchy.toString("UTF-8")
            throw AssertionError(
                "Timed out waiting for text or description: $text | foreground package: $pkg | visible labels: $visible | accessibility: ${accessibility.take(6000)}"
            )
        }
        return found
    }

    private fun tapText(text: String, timeoutMs: Long = 20000) {
        waitForText(text, timeoutMs).click()
    }

    private fun hasTextContaining(part: String, timeoutMs: Long = 20000): Boolean {
        return waitForObject(timeoutMs) { findTextOrDescriptionContaining(part) } != null
    }

    private fun playheadLabel(): String {
        val obj = waitForObject(5000) { findTextOrDescriptionContaining("| KF:") }
        return obj?.text?.takeIf { it.isNotEmpty() } ?: obj?.contentDescription ?: ""
    }

    private fun seekIntoClip(): Int {
        val deleteTop = waitForText("Delete").visibleBounds.top
        val width = device.displayWidth
        val before = playheadLabel()
        val offsets = listOf(300, 360, 420, 480, 540, 240, 600, 660, 180)
        for (offset in offsets) {
            val y = deleteTop - offset
            if (y <= 0) continue
            device.click(width * 6 / 10, y)
            device.waitForIdle(600)
            val now = playheadLabel()
            if (now.isNotEmpty() && now != before) return y
        }
        return -1
    }

    @Test(timeout = 240000)
    fun deleteRemovesClipAndEnablesUndo() {
        tapText("Delete")
        assertTrue(
            "Expected deleted status after Delete tap",
            hasTextContaining("deleted", 25000)
        )
        val undo = waitForText("Undo")
        assertTrue("Undo should be enabled after delete", undo.isEnabled)
    }

    @Test(timeout = 240000)
    fun undoRestoresDeletedClipAndEnablesRedo() {
        tapText("Delete")
        assertTrue(hasTextContaining("deleted", 25000))
        tapText("Undo")
        assertTrue(
            "Expected undone status after Undo tap",
            hasTextContaining("Undone", 25000)
        )
        val redo = waitForText("Redo")
        assertTrue("Redo should be enabled after undo", redo.isEnabled)
    }

    @Test(timeout = 240000)
    fun redoReappliesDelete() {
        tapText("Delete")
        assertTrue(hasTextContaining("deleted", 25000))
        tapText("Undo")
        assertTrue(hasTextContaining("Undone", 25000))
        tapText("Redo")
        assertTrue(
            "Expected redone status after Redo tap",
            hasTextContaining("Redone", 25000)
        )
    }

    @Test(timeout = 240000)
    fun saveShowsSavedStatus() {
        tapText("Save")
        assertTrue(
            "Expected saved status after Save tap",
            hasTextContaining("Project saved", 25000)
        )
    }

    @Test(timeout = 240000)
    fun playPauseToggleFlipsLabel() {
        tapText("Play")
        waitForText("Pause", 25000)
    }

    @Test(timeout = 240000)
    fun splitAtStartShowsVisibleError() {
        tapText("Split")
        assertTrue(
            "Split at playhead 0 must show a visible error dialog",
            hasTextContaining("playhead", 25000)
        )
    }

    @Test(timeout = 240000)
    fun moveLeftOnSingleClipShowsVisibleError() {
        tapText("Move left")
        assertTrue(
            "Move left with nowhere to move must show a visible error dialog",
            hasTextContaining("Something went wrong", 25000)
        )
    }

    @Test(timeout = 240000)
    fun moveRightOnSingleClipShowsVisibleError() {
        tapText("Move right")
        assertTrue(
            "Move right with nowhere to move must show a visible error dialog",
            hasTextContaining("Something went wrong", 25000)
        )
    }

    @Test(timeout = 240000)
    fun addKeyframeShowsOutcome() {
        tapText("+ KF")
        val ok = hasTextContaining("Keyframe added", 25000)
        val err = hasTextContaining("Something went wrong", 3000)
        assertTrue("Add keyframe must visibly succeed or visibly fail", ok || err)
    }

    @Test(timeout = 240000)
    fun splitAfterSeekSucceeds() {
        val y = seekIntoClip()
        assertTrue("Could not seek playhead into clip via timeline tap", y > 0)
        tapText("Split")
        assertTrue(
            "Expected split status after Split tap inside clip",
            hasTextContaining("Clip split", 25000)
        )
    }

    @Test(timeout = 240000)
    fun exportShowsVisibleOutcomeForSampleAsset() {
        tapText("Export")
        val failed = hasTextContaining("Export failed", 60000)
        val exporting = hasTextContaining("Exporting video", 3000)
        assertTrue(
            "Export must show progress or a visible failure, never silence",
            failed || exporting
        )
    }

    @Test(timeout = 240000)
    fun importOpensSystemPicker() {
        tapText("Import")
        val deadline = System.currentTimeMillis() + 20000
        var pkg = device.currentPackageName
        while (System.currentTimeMillis() < deadline &&
            pkg == "com.proeditor.pro_video_editor_app"
        ) {
            Thread.sleep(500)
            pkg = device.currentPackageName
        }
        assertTrue(
            "Import must open the system picker (package stayed $pkg)",
            pkg != "com.proeditor.pro_video_editor_app"
        )
        device.pressBack()
    }

    @Test(timeout = 240000)
    fun aiSheetShowsComingSoon() {
        tapText("AI")
        assertTrue(
            "AI sheet must show its Coming soon disclaimer",
            hasTextContaining("Coming soon", 25000)
        )
    }

    @Test(timeout = 240000)
    fun curveSheetOpens() {
        tapText("Curve")
        waitForText("Done", 25000)
    }

    @Test(timeout = 240000)
    fun tierToggleFlipsTooltip() {
        val lite = device.wait(Until.findObject(By.desc("Lite preview (tap for Pro)")), 20000)
        assertNotNull("Tier toggle (Lite) not found", lite)
        val liteBounds = lite.visibleBounds
        lite!!.click()
        device.waitForIdle(1000)
        val pro = device.wait(Until.findObject(By.desc("Pro preview (tap for Lite)")), 20000)
        if (pro == null) {
            val hierarchy = ByteArrayOutputStream()
            device.dumpWindowHierarchy(hierarchy)
            throw AssertionError(
                "Tier toggle did not flip to Pro; initial bounds=$liteBounds, foreground=${device.currentPackageName}, hierarchy=${hierarchy.toString("UTF-8").take(12000)}"
            )
        }
        assertNotNull("Tier toggle did not flip to Pro", pro)
    }

    @Test(timeout = 240000)
    fun timelineTapSeeksPlayhead() {
        val y = seekIntoClip()
        assertTrue("Timeline tap must move the playhead label", y > 0)
    }

    @Test(timeout = 240000)
    fun tailTrimDragShowsOutcome() {
        val y = seekIntoClip()
        assertTrue("Could not seek playhead into clip via timeline tap", y > 0)
        val width = device.displayWidth
        val tail = waitForObject(20000) { findTextOrDescriptionContaining("Trim tail") }
        assertNotNull("Tail trim handle not found", tail)
        val bounds = tail!!.visibleBounds
        val startX = bounds.centerX()
        val startY = bounds.centerY()
        val endX = (startX - width * 21 / 100).coerceAtLeast(1)
        device.swipe(startX, startY, endX, startY, 24)
        val trimmed = hasTextContaining("trimmed", 25000)
        val err = hasTextContaining("Something went wrong", 3000)
        assertTrue("Trim drag must visibly succeed or visibly fail", trimmed || err)
    }

    @Test(timeout = 240000)
    fun copyDebugLogCopiesReportToClipboard() {
        tapText("Debug log")
        val clipboard = InstrumentationRegistry.getInstrumentation().targetContext
            .getSystemService(android.content.Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
        val deadline = System.currentTimeMillis() + 20000
        var text = ""
        while (System.currentTimeMillis() < deadline) {
            val clip = clipboard.primaryClip
            if (clip != null && clip.itemCount > 0) {
                text = clip.getItemAt(0).coerceToText(
                    InstrumentationRegistry.getInstrumentation().targetContext
                ).toString()
            }
            if (text.contains("ABI") && text.contains("Native")) break
            Thread.sleep(500)
        }
        assertTrue(
            "Clipboard must contain a debug report with ABI and Native status, got: ${text.take(200)}",
            text.contains("ABI") && text.contains("Native")
        )
    }
}
